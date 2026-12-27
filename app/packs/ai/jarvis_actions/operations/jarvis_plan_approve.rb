# frozen_string_literal: true

# The one approval of a plan. Called only by the person's own signed-in request (JarvisPlansController#approve): Jarvis has no tool that
# reaches it (X9). In one transaction, with the plan locked:
#
#   1. still an open draft (E7), of the version on the person's screen (H3), and unaltered since it was written (X5)
#   2. a risky step needs a passkey; the server decides that from the catalogue, never the browser (X8)
#   3. every step is asked again: allowed, possible, and the same figures as were shown (E1). If not, nothing starts and the card is redrawn
#   4. marked running, with who, when and how
# After the commit the job starts.
class JarvisPlanApprove
  # redraw: the card on screen is out of date and must be replaced
  Result = Struct.new(:ok, :sentence, :redraw, keyword_init: true) do
    def ok? = ok == true
  end

  # Approved plans a firm may start in a day: a stop on a loop, far above real use
  DAILY_PLANS = 200

  OLD_VERSION = "This card is out of date: the plan was changed. Nothing was done. Read the new one and approve that."
  MOVED = "Something changed after this card was made. Nothing was done. The card now shows how things stand: read it and approve again."
  ALTERED = "This plan doesn't match what you were shown. Nothing was done. Ask Jarvis again."
  LAPSED = "This plan is from an earlier day. Nothing was done. Ask Jarvis again."
  NEEDS_PASSKEY = "This plan needs your passkey. Nothing was done."
  NOT_STARTED = "The plan could not be started. Nothing was done. Press Finish the rest to try again."
  TOO_MANY = "Your firm has reached today's limit of #{DAILY_PLANS} Jarvis plans. Nothing was done.".freeze

  def self.call(**) = new(**).call

  # @param version [String, Integer] the version the person was looking at
  # @param assertion [String, nil] the passkey's answer
  def initialize(plan:, user:, version:, assertion: nil, ip: nil, user_agent: nil)
    @plan = plan
    @user = user
    @version = version.to_i
    @assertion = assertion
    @ip = ip
    @user_agent = user_agent
  end

  def call
    result = JarvisPlan.transaction do
      @plan.lock!
      @plan.steps.reset
      refusal || begin
        start!
        nil
      end
    end
    # Outside the lock: it writes a new version for the person to read
    JarvisPlanner.new(@user).refresh(@plan) if result&.sentence == MOVED
    result || run
  end

  private

  def refusal
    state_refusal || proof_refusal || continued_refusal || (refuse(MOVED, redraw: true) if @plan.steps.any? { |step| step.refusal_for(@user) })
  end

  def state_refusal
    return refuse(JarvisPlan.words(ApprovalConfirmation::USED), redraw: true) unless @plan.draft?
    return refuse(LAPSED, redraw: true) if @plan.lapsed?
    return refuse(OLD_VERSION, redraw: true) unless @plan.version == @version
    return refuse(ALTERED) unless @plan.digest_intact?

    refuse(TOO_MANY) if JarvisPlan.where(entity_id: @plan.entity_id, approved_at: Time.zone.now.beginning_of_day..).count >= DAILY_PLANS
  end

  def proof_refusal
    @proof = ApprovalConfirmation::Result.new(confirmed: true, how: "click")
    return unless @plan.passkey_needed?
    return refuse(NEEDS_PASSKEY) if @assertion.blank?

    @proof = ApprovalConfirmation.call(approval: @plan, user: @user, assertion: @assertion)
    refuse(JarvisPlan.words(@proof.refusal)) unless @proof.confirmed?
  end

  # Finishing a stopped plan closes it. If that already happened, its steps must not be done twice
  def continued_refusal
    return unless @plan.continues_plan

    @plan.continues_plan.lock!
    refuse("The plan this one finishes has already been finished or dismissed. Nothing was done.") unless @plan.continues_plan.stopped?
  end

  def start!
    @plan.continues_plan&.update!(status: "closed")
    @proof.credential&.used!(@proof.sign_count.to_i)
    @plan.update!(status: "running", approved_at: Time.current, approval_method: @proof.how, webauthn_credential: @proof.credential,
                  ip: @ip, user_agent: @user_agent&.truncate(255))
  end

  def run
    JarvisPlanRunJob.perform_later(@plan.id)
    Result.new(ok: true, sentence: "Started. #{@plan.steps.size} #{'step'.pluralize(@plan.steps.size)}.")
  rescue StandardError => e
    # The queue is down: said now, not left running for ever
    ExceptionNotifier.notify_exception(e, data: { jarvis_plan_id: @plan.id, what: "JarvisPlanApprove#run" })
    @plan.reload.update!(status: "stopped", outcome: NOT_STARTED, finished_at: Time.current) if @plan.reload.running? && @plan.steps.reset.none?(&:saved?)
    refuse(NOT_STARTED, redraw: true)
  end

  def refuse(sentence, redraw: false) = Result.new(ok: false, sentence:, redraw:)
end
