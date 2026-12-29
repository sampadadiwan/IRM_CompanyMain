# frozen_string_literal: true

# Approves a call, as its Approve button does: the firm's approval rules, then CapitalCallApprove (CapitalCallApproval)
class JarvisApproveCapitalCall < JarvisCallAction
  KEY = "approve_capital_call"
  LABEL = "Approve a capital call"
  ABOUT = "approves a call whose notices have been read and approved."
  FIELDS = [CALL].freeze
  def self.risk = "approves the call"

  def problem
    return call_problem if call_problem
    return "#{call.name} is already approved." if call.approved

    changed_in_plan || person_problem || readiness_problem
  end

  def preview
    { "icon" => "circle-check", "tone" => "green", "title" => "Approve #{call.name}", "desc" => "#{amounts} #{call.fund.name}, due #{day(call.due_date)}.".squish,
      "notes" => ["Investors are not emailed.", ("Colleagues on the next step of the call's journey may be." if on_journey?), *warnings].compact, "sources" => [call_source] }
  end

  def apply
    result = CapitalCallApproval.call(capital_call: call, user:)
    raise Failed, "#{call.name} was not approved: #{result.errors}" unless result.success?

    call
  end

  # What is being approved: the call as the card describes it, and every folio's amounts
  def figures
    # The step that made the call has compared it with the card
    return {} if from_step?("capital_call_id")

    { **details, "folios" => remittances(call).pluck(:id, :call_amount_cents, :other_fee_cents).map { |id, cents, fees| "#{id}:#{cents.round}:#{fees.to_d.round}" }.sort }
  end

  private

  def person_problem
    # E8, E9, E10, D12 — whoever made the call can't approve it, and for a call this plan makes that is always this person
    return "Your firm requires a second approver, and you prepared #{call.name}. Request approval from a colleague instead." if call.maker_checker_on? && (promised_call? || policy(call).awaiting_second_approver?)
    return if policy_allows?(call, :approve?)

    "You need the Approver role to approve #{call.name}."
  end

  def readiness_problem
    return READ_FIRST if notices_made_in_plan?
    # D12 — only a call that sends no notices can be made and approved in one go
    return "#{call.name} emails notices, so they must be made and read before it is approved. Approve it in a second plan, or create it with no notices." if promised_call? && call.send_call_notice_flag
    return "The amounts of #{call.name} are still being worked out. Try again in a minute." if amounts_missing?
    return "#{call.name} has no amounts yet, so there is nothing to approve." if !promised_call? && remittances(call).none?
    return "#{count_of(unread_notices, 'notice')} of #{call.name} #{unread_notices == 1 ? 'is' : 'are'} not approved yet. Read and approve #{unread_notices == 1 ? 'it' : 'them'} on screen first." if unread_notices.positive?

    rules.select(&:blocker?).map(&:message).join(" ").presence
  end

  def policy(record) = Pundit.policy!(user, record)

  # The firm's own rules for approving a call. Nothing to ask of one that does not exist yet
  def rules = @rules ||= promised_call? ? [] : ValidationRuleEvaluator.call(record: call, entity: user.entity)

  def warnings = rules.select(&:warning?).map { |rule| rule.message.to_s.truncate(300) }

  def amounts
    return "" if promised_call?

    folios, cents, fees = remittances(call).pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(call_amount_cents), 0)"), Arel.sql("COALESCE(SUM(other_fee_cents), 0)"))
    "#{money(cents, call.fund.currency)}#{" and #{money(fees, call.fund.currency)} of other fees" if fees.to_d.positive?} from #{count_of(folios, 'folio')}."
  end
end
