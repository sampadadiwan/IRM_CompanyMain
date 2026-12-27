# frozen_string_literal: true

# Approves a credit decision that is waiting, as its Approve button does (LoanCreditDecider.approve)
class JarvisApproveCreditDecision < JarvisLoanAction
  KEY = "approve_credit_decision"
  LABEL = "Approve a credit decision"
  ABOUT = "approves a credit decision that is waiting on a loan. Restructures are approved on the loan's page, where their figures are shown."
  KINDS = JarvisRequestCreditDecision::DECISIONS.merge("waiver" => "waiver").freeze
  FIELDS = [LOAN, Field.new(name: "decision", type: "list", label: "Decision", about: "which one, when more than one is waiting", in: KINDS.keys)].freeze
  def self.risk = "approves a credit decision"

  def problem
    return loan_problem if loan_problem
    return "No credit decision is waiting for approval on #{loan.name}." if waiting.empty?
    return "More than one is waiting on #{loan.name}: #{names(waiting.map(&:label))}. Say which." unless decision
    return "A restructure is approved on the loan's page, where its figures are shown." if decision.restructure?
    return decision_policy.approve_refusal.to_s.delete_suffix(".").concat(".") unless decision_policy.approve?

    refused_by { LoanCreditDecider.approve(LoanCreditDecision.find(decision.id), user:) }
  end

  # The figures as approving works them out today, which can differ from the day it was asked for
  def preview
    { "icon" => "circle-check", "tone" => "amber", "title" => "Approve: #{today.label.downcase} for #{loan.name}",
      "desc" => ["From #{day(today.effective_on)}", ("to #{day(today.until_on)}" if today.until_on)].compact.join(" "),
      "changes" => effect.fetch(:changes, []).map { |label, before, after| { "label" => label, "before" => before, "after" => after } },
      "notes" => ["Asked for by #{decision.requested_by&.full_name}: #{decision.reason.to_s.truncate(300)}", *effect.fetch(:notes, []), told].compact,
      "sources" => [loan_source, source(today.label, LOOKED_UP), source("Figures", "worked out now")] }
  end

  def apply
    result = LoanCreditDecider.approve(decision, user:)
    done!(result)
    result.decision
  end

  def figures
    { "decision" => decision.id, "amount" => today.amount_cents.to_s, "from" => today.effective_on.to_s, "until" => today.until_on.to_s, "reason" => decision.reason.to_s,
      "effect" => effect, "outstanding" => loan.outstanding_cents.to_s, "credit" => loan.credit_status }
  end

  private

  def waiting = @waiting ||= loan.loan_credit_decisions.where(status: "requested").to_a

  def decision
    @decision ||= begin
      found = inputs["decision"] ? waiting.select { |row| row.kind == KINDS[inputs["decision"]] } : waiting
      found.first if found.one?
    end
  end

  # The decision as its own check leaves it now, on a copy: nothing is saved
  def today = @today ||= LoanCreditDecider.preview(loan, kind: decision.kind, attrs: {}, decision: LoanCreditDecision.find(decision.id)).decision

  # What its review popup shows for this kind
  # @return [Hash] changes: [[label, before, after]], notes: sentences
  def effect
    @effect ||= case today.kind
                when "default" then { notes: ["#{cash(today.amount_cents.to_d)} of interest and fees not received is taken back out of income. The borrower still owes it.", "Interest stops counting as income from that day."] }
                when "performing" then { notes: ["Interest counts as income again from today."] }
                when "write_off" then write_off
                when "value" then value
                else { notes: [("#{cash(today.amount_cents)}." if today.amount_cents)].compact }
                end
  end

  def write_off
    sums = LoanWriteOffPreview.new(loan, on: today.effective_on, amount_cents: today.amount_cents)
    { changes: [["Principal owed", cash(sums.owed), cash(sums.left)],
                ["Unpaid interest and fees already due", cash(sums.unpaid_income), cash(sums.everything? ? 0 : sums.unpaid_income)],
                ["Value of the fund's holding", cash(sums.value_before), cash(sums.value_after)]],
      notes: ["Loss on the holding: #{FundLedgerFormat.money(sums.cost_lost, loan.fund.currency)}.", (sums.everything? ? "The loan is closed." : "Later payments are worked out again on what is left.")] }
  end

  # One price is kept for the whole firm. A fund the person can't open is counted, never named
  def value
    before = LoanHoldingPrice.new(loan).value_cents(LoanHoldingSale.held(loan))
    holders = LoanHolders.new(loan, user:)
    others = holders.visible.map(&:fund).reject { |fund| fund.id == loan.fund_id }.map(&:name)
    others << "#{holders.hidden_count} #{'fund'.pluralize(holders.hidden_count)} you can't open" if holders.hidden_count.positive?
    { changes: [["Value of the loan", cash(before), cash(today.amount_cents)]], notes: [("The holding of #{others.to_sentence} is revalued too." if others.any?)].compact }
  end

  def told
    asked = decision.requested_by
    asked&.active? && asked.id != user.id && LoanPolicy.new(asked, loan).show? ? "#{asked.full_name} is told. The borrower is not." : "The borrower is not told."
  end

  def decision_policy = @decision_policy ||= Pundit.policy!(user, decision)
end
