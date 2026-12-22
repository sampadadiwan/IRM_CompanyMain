# frozen_string_literal: true

# Applies a CONFIRMED proposal: the only place Jarvis's side of the app changes a distribution. The person has already proved they meant
# this proposal (ApprovalConfirmation); here the world is looked at again, because up to five minutes have passed.
#
#   in one transaction, proposal locked, then the distribution:
#     1. still open and unexpired (a double tap finds it used)
#     2. the user may still do it and nothing is in the way (DistributionActionPlan, so CapitalDistributionPolicy)
#     3. the figures are the ones they were shown (fingerprint); anything else is refused, never "close enough"
#     4. approve / rename / create are saved here
#   after the commit: the same background jobs the page's buttons start
#
# Every action runs the code its button runs; none is written again here.
class DistributionActionConfirm
  Result = Struct.new(:ok, :sentence, :distribution, keyword_init: true) do
    def ok? = ok == true
  end

  CHANGED = "The distribution changed after you were shown it. Nothing was done. Ask Jarvis again to see today's figures."
  NOT_STARTED = "It was confirmed but could not be started. Use the button on the distribution's page."

  def self.call(**) = new(**).call

  # @param proposal [DistributionActionProposal]
  # @param confirmation [ApprovalConfirmation::Result]
  def initialize(proposal:, user:, confirmation:, ip: nil, user_agent: nil)
    @proposal = proposal
    @user = user
    @confirmation = confirmation
    @ip = ip
    @user_agent = user_agent
  end

  def call
    outcome = nil
    Audited.audit_class.as_user(@user) do
      ApplicationRecord.transaction do
        @proposal.lock!
        outcome = used || (@proposal.creates? ? create : act)
      end
      outcome = start(outcome) if outcome.ok?
    end
    outcome
  end

  private

  def used
    return Result.new(ok: false, sentence: DistributionActionProposal.words(ApprovalConfirmation::USED)) unless @proposal.proposed?

    Result.new(ok: false, sentence: DistributionActionProposal.words(ApprovalConfirmation::EXPIRED)) if @proposal.expired?
  end

  # The person must ask again: the proposal is closed with the reason
  def refuse(sentence)
    @proposal.update!(status: "refused", result: { "refused" => sentence })
    Result.new(ok: false, sentence:)
  end

  def act
    # Locked, so a figure can't change between the check and the save. Found in the user's scope again: access may have been taken away
    @dist = Pundit.policy_scope!(@user, CapitalDistribution).find_by(id: @proposal.capital_distribution_id)
    return refuse("The distribution is no longer available to you.") unless @dist

    @dist.lock!
    plan = DistributionActionPlan.new(@user, @dist, @proposal.options)
    action = plan.action(@proposal.action_key)
    return refuse("#{action.reason} Nothing was done.") unless action.available?
    return refuse(CHANGED) unless same?(plan.facts.fingerprint(@proposal.action_key))

    # The job completes the payments that were waiting now, not one that appears later
    @last_payment_id = plan.facts.unpaid.maximum(:id) if @proposal.action_key == "mark_payments_completed"
    # Likewise the emails: exactly the payments shown, although more may be completed before the job runs
    @email_payment_ids = plan.facts.to_email.unscope(:order).pluck(:id) if @proposal.action_key == "email_investors"
    save_now ? confirmed : refuse("#{@dist.errors.full_messages.to_sentence}. Nothing was done.")
  end

  # @return [Boolean] true for an action that is only started, after the commit
  def save_now
    case @proposal.action_key
    when "approve"
      @dist.approved = true
      @dist.approved_by_user = @user
      @dist.save
    when "edit_details" then @dist.update(@proposal.options.slice("title", "distribution_date").compact_blank)
    else true
    end
  end

  def create
    fund = Pundit.policy_scope!(@user, Fund).find_by(id: @proposal.fund_id)
    return refuse("The fund is no longer available to you.") unless fund

    draft = DistributionDraft.new(@user, fund, @proposal.options)
    # Also asks CapitalDistributionPolicy#create? and that the name is still free
    problem = draft.problem
    return refuse("#{problem} Nothing was created.") if problem
    return refuse(CHANGED) unless same?(draft.fingerprint)

    @dist = draft.build
    CapitalDistributionCreate.call(capital_distribution: @dist).success? ? confirmed : refuse("#{@dist.errors.full_messages.to_sentence}. Nothing was created.")
  end

  def same?(fingerprint) = ActiveSupport::SecurityUtils.secure_compare(fingerprint, @proposal.fingerprint)

  def confirmed
    @proposal.update!(status: "confirmed", confirmation_method: @confirmation.how, webauthn_credential_id: @confirmation.credential&.id,
                      confirmed_at: Time.current, ip: @ip, user_agent: @user_agent&.truncate(255), result: { "capital_distribution_id" => @dist.id })
    @confirmation.credential&.used!(@confirmation.sign_count.to_i)
    Result.new(ok: true, distribution: @dist)
  end

  # Outside the transaction: a job must never run before what it reads is committed. A failure to start is told, not swallowed
  def start(outcome)
    sentence = send("start_#{@proposal.action_key}")
    @proposal.record_result!("said" => sentence)
    outcome.sentence = sentence
    outcome
  rescue StandardError => e
    ExceptionNotifier.notify_exception(e, data: { distribution_action_proposal_id: @proposal.id, what: "DistributionActionConfirm#start" })
    @proposal.record_result!("not_started" => e.class.name)
    # What was saved stays saved, so an approval is never reported as not done
    saved = %w[approve edit_details create_distribution].include?(@proposal.action_key)
    Result.new(ok: saved, distribution: @dist, sentence: saved ? "#{@dist} was saved, but its follow-up work did not start. Check its page." : NOT_STARTED)
  end

  # ---- What each button does once its change is saved --------------------------------------------------------------------------------

  def start_approve
    @dist.journey_progress!(actor: @user)
    "#{@dist} is approved."
  end

  def start_edit_details
    # As CapitalDistributionsController#update: payments take the new date and fees are worked out again
    CapitalDistributionDateChangeJob.perform_later(@dist.id, @user.id) if @dist.saved_change_to_distribution_date?
    ["#{@dist} was updated.", (MakerCheckerNotices.withdrawn_sentence if @dist.approval_withdrawn?)].compact.join(" ")
  end

  # The payments job is started by the record's own after_create_commit
  def start_create_distribution = "#{@dist} is created. Its payments are being made now. It is not approved yet."

  def start_request_approval
    _kind, message = MakerCheckerNotices.request_flash(MakerCheckerNotices.request(@dist, @user), @dist)
    message
  end

  def start_generate_notices
    CapitalDistributionPaymentDocJob.perform_later(@dist.id, nil, @user.id)
    "The notices for #{@dist} are being made. They need approving before they can be emailed."
  end

  def start_mark_payments_completed
    DistributionPaymentsCompletedJob.perform_later(@proposal.id, @last_payment_id)
    "The payments of #{@dist} are being marked completed. You will be told on screen when it finishes."
  end

  def start_email_investors
    CapitalDistributionPaymentNotificationJob.perform_later(@dist.id, @user.id, @email_payment_ids)
    "The emails for #{@dist} are being sent. You will be told on screen when it finishes."
  end

  def start_redeem_units
    FundUnitsJob.perform_later(@dist.id, "CapitalDistribution", @dist.title, @user.id)
    "The units for #{@dist} are being redeemed. You will be told on screen when it finishes."
  end

  def start_recompute_fees
    CapitalDistributionPaymentRecomputeFeesJob.perform_later(@dist.id, @user.id)
    "The fees of #{@dist} are being worked out again. You will be told on screen when it finishes."
  end
end
