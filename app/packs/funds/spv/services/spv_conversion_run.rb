# Creates the SPV and one commitment per planned row, all or nothing (design ⑤, D4, D5). Only a pending
# conversion is run, under a row lock, so a second run does nothing (E12, E13).
# Worked examples H6, H7, E12–E15, X14, X15 — openspec/changes/us-spv-vehicle-and-conversion/design.md#worked-examples
class SpvConversionRun
  # A refusal whose message the user is shown
  class Refused < StandardError; end

  # Always shown after "SPV was not created: "
  GENERIC_FAILURE = "Something went wrong on our side.".freeze

  def self.call(conversion)
    new(conversion).call
  end

  def initialize(conversion)
    @conversion = conversion
  end

  # true when the SPV was created; false when refused (the reason is on the conversion) or nothing to do
  def call
    created = false
    # DeferJobsToCommit: the operations queue jobs as they go; a rollback drops them
    DeferJobsToCommit.during do
      ActiveRecord::Base.transaction(requires_new: true) do
        @conversion.lock!
        next unless @conversion.pending?

        create_all
        created = true
      end
    end
    created
  rescue Refused => e
    record_failure(e.message)
  rescue StandardError => e
    # Recorded and shown, then re-raised to error reporting with the ids (no investor data)
    record_failure(GENERIC_FAILURE)
    ExceptionNotifier.notify_exception(e, data: { entity_id: @conversion.entity_id, spv_conversion_id: @conversion.id })
    raise
  end

  private

  def record_failure(message)
    Rails.logger.warn { "SpvConversionRun #{@conversion.id} failed: #{message}" }
    # reload: the rolled-back attributes must not be saved
    @conversion.reload
    @conversion.failed_with!(message) if @conversion.pending?
    false
  end

  def create_all
    # Security item 6: the job asks the policy again, for the user who confirmed
    raise Refused, "You are no longer allowed to create SPVs." unless SpvConversionPolicy.new(@conversion.user, @conversion).create?

    plan = build_plan
    raise Refused, plan.blockers.join(" ") unless plan.creatable?

    fund = create_fund(plan)
    plan.rows.each { |row| create_commitment(fund, row) }
    give_advisors_the_spv(fund, plan)
    @conversion.update!(status: "completed", fund_id: fund.id, completed_at: Time.zone.now, error_message: nil)
  end

  # X14 — rebuilt now, so anything that changed since the preview is caught
  def build_plan
    SpvConversionPlan.build(io: @conversion.investment_opportunity, template: @conversion.spv_template,
                            fund_name: @conversion.fund_name, commitment_date: @conversion.commitment_date,
                            own_conversion: @conversion)
  end

  def create_fund(plan)
    io = plan.io
    result = SpvFactory.call(template: plan.template, name: plan.fund_name, currency: io.currency,
                             user: @conversion.user, target_company: io.company_name)
    raise Refused, result.errors.to_sentence unless result.success?

    result.fund
  end

  def create_commitment(fund, row)
    commitment = CapitalCommitment.new(entity: fund.entity, fund:, investor: row.investor, investor_kyc: row.kyc,
                                       commitment_date: @conversion.commitment_date, fund_close: fund.spv_setting.fund_close_name,
                                       unit_type: fund.spv_setting.default_unit_type, folio_currency: fund.currency,
                                       orig_folio_committed_amount_cents: row.amount_cents, esign_emails: row.signatory_emails)
    refuse_blocked(commitment, row)

    # The operation behind the commitment screen: access rights, percentages, folders (D4)
    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    unless result.success?
      errors = commitment.errors.full_messages.presence || Array(result[:errors]).flatten.compact_blank
      raise Refused, "#{row.investor.investor_name}: #{errors.to_sentence.presence || 'could not be saved'}"
    end

    SpvConversionLine.create!(entity_id: fund.entity_id, spv_conversion: @conversion, expression_of_interest: row.eoi,
                              investor: row.investor, investor_kyc: row.kyc, capital_commitment: commitment,
                              amount_cents: row.amount_cents)
  end

  # An advisor who follows a client's interest on the opportunity keeps following it as a commitment (docs/rm_removal_plan.md,
  # piece B): the same personal access, for the same client only. Both links that make them that client's advisor must
  # still stand - the client's grant and this firm's approved contact - so nobody already removed comes back.
  def give_advisors_the_spv(fund, plan)
    client_ids = plan.rows.map { |row| row.investor.investor_entity_id }.uniq
    # The firm's own people (its entity) are not advisors of a client
    pairs = AccessRight.where(owner: plan.io, entity_id: client_ids - [fund.entity_id]).where.not(user_id: nil).distinct.pluck(:entity_id, :user_id)
    return if pairs.empty?

    user_ids = pairs.map(&:last)
    grants = InvestorAdvisor.where(entity_id: client_ids, user_id: user_ids).pluck(:entity_id, :user_id)
    approved = InvestorAccess.approved.where(entity_id: fund.entity_id, investor_entity_id: client_ids, user_id: user_ids).pluck(:investor_entity_id, :user_id)

    (pairs & grants & approved).each do |client_id, user_id|
      result = CreateAccessRightForInvestorAdvisor.call(entity_id: client_id, owner: fund, user_id:, access_type: "Fund", metadata: "investor_advisor")
      raise Refused, "An advisor could not be given the SPV: #{result[:errors]}" unless result.success?
    end
  end

  # X15 — the firm's own blocker rules on commitments stop the whole conversion, naming the investor
  def refuse_blocked(commitment, row)
    blocked = ValidationRuleEvaluator.call(record: commitment, entity: commitment.fund.entity).select(&:blocker?)
    return if blocked.empty?

    raise Refused, "#{row.investor.investor_name}: #{blocked.map(&:message).to_sentence}"
  end
end
