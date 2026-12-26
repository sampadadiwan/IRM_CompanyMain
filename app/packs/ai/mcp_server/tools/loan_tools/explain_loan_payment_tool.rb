# frozen_string_literal: true

# MCP tool: why one payment of a loan is what it is — its interest, what changed part-way through it, and what was
# received. The parts are the ones saved with the payment (LoanScheduleBuilder#earned_parts), never worked out again.
# Worked examples H-MB, E-MB — openspec/changes/debt-fund-management/phase7-assistant.md § 5
class ExplainLoanPaymentTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "explain_loan_payment"

  def self.call(server_context:, loan_id:, due_on:)
    dates = loan_dates(due_on, nil)
    return error(dates) if dates.is_a?(String)

    # X-MB
    loan, message = loan_record(server_context[:user], loan_id)
    return error(message) unless loan

    # A payment and a charge can fall on one day. A weekend may have moved the payment, so its agreed date finds it too
    dues = loan.loan_dues.live.preload(:loan_terms_version, live_matches: :loan_receipt).to_a
    date = dates.first
    found = dues.select { |due| due.due_on == date }.presence || dues.select { |due| due.original_on == date }
    return error(no_payment(loan, dues, date)) if found.empty?

    found.each { |due| due.association(:loan).target = loan }
    json({ **loan_name(loan), payments: found.map { |due| explain(loan, due) },
                              not_lent_yet: ("Nothing has been lent on this loan yet, so its payments are only a plan" if loan.loan_draws.none?), view_link: loan_link(loan) }.compact)
  end

  # Says which dates there are, so the next question can be right
  def self.no_payment(loan, dues, date)
    near = dues.map(&:due_on).uniq.min_by(3) { |day| (day - date).abs }.sort
    dates = " The nearest are due on #{near.map(&:iso8601).to_sentence}" if near.any?
    "#{loan.borrower_name} has no payment due on #{date.iso8601} on this loan.#{dates}"
  end

  def self.explain(loan, due)
    currency = loan.currency
    waiting = due.state == "waiting_for_rate"
    state, late = ListLoanPaymentsTool.state_of(due)
    { due_on: due.due_on, what_for: loan_words.loan_due_for(due), state:, days_late: late, total: (loan_money(due.total_cents, currency) unless waiting),
      interest: loan_money_if_any(due.interest_cents, currency), principal: loan_money_if_any(due.principal_cents, currency), fee: loan_money_if_any(due.fee_cents, currency),
      interest_added_to_the_loan: loan_money_if_any(due.pik_cents, currency), **(due.kind == "charge" ? charge(due) : schedule(loan, due)),
      received: receipts(due, currency), nothing_received: (true if due.live_matches.empty?),
      still_owed: (loan_money(due.unpaid_cents, currency) unless waiting) }.compact
  end

  def self.charge(due) = { charge_type: loan_words.loan_charge_name(due), reason: loan_text(due.charge_reason), charged_from: due.charged_from, charged_to: due.charged_to }.compact

  # H-MB — what the interest is on, at which rate, and for which days
  def self.schedule(loan, due)
    version = due.loan_terms_version || loan.active_version
    { interest_from: due.period_from, interest_to: due.original_on, rate_a_year: loan_words.loan_rate(version), counted_by: method_of(version),
      money_lent: money_lent(loan, due), changed_part_way: parts(loan, due), waiting_for: waiting(due, version),
      first_agreed_total: (loan_money(due.original_total_cents, loan.currency) if due.original_total_cents != due.total_cents) }.compact
  end

  def self.method_of(version)
    LoanTerms::METHODS[version.terms.dig("interest", "method")] unless version.nil? || version.uploaded?
  end

  # What was owed when these days began. For a payment still to come, what is owed today
  def self.money_lent(loan, due)
    on = [due.period_from, Time.zone.today].min
    { **loan_money(LoanIncomeStatement.principal_at(loan, on), loan.currency), on: }
  end

  # E-MB — the first part is the interest had nothing changed; each other part is what a change added or took away
  def self.parts(loan, due)
    return if due.earned_from.blank?

    changes = changes_of(loan)
    due.earned_from.each_with_index.map do |(from, interest, pik), index|
      { from:, interest: loan_money(interest, loan.currency), interest_added_to_the_loan: loan_money_if_any(pik, loan.currency),
        because: index.zero? && Date.iso8601(from) == due.period_from ? "On what was owed at the start" : changes[Date.iso8601(from)] }.compact
    end
  end

  # { date => what happened to the loan that day }, from its own records
  def self.changes_of(loan)
    found = Hash.new { |hash, date| hash[date] = [] }
    loan.loan_draws.each { |draw| found[draw.drawn_on] << "More was lent" }
    loan.loan_receipts.live.each do |receipt|
      found[receipt.received_on] << (loan_words.loan_receipt_kind(receipt)&.first || "Part of the loan was repaid early") if receipt.early_principal_cents.positive? || receipt.added_principal_cents.positive?
    end
    loan.versions.each do |version|
      found[version.effective_from] << "New terms" if version.approved && version.version_no > 1 && version.effective_from
      Array(version.terms.dig("interest", "steps")).each { |step| found[LoanTerms.date(step["from"])] << "The rate changed, as agreed" }
    end
    found.transform_values { |causes| causes.uniq.to_sentence.presence }.tap { |hash| hash.default = nil }
  end

  def self.waiting(due, version)
    "#{version.terms.dig('interest', 'benchmark')} for #{due.period_from.iso8601}" if due.state == "waiting_for_rate" && version
  end

  def self.receipts(due, currency)
    due.live_matches.map do |match|
      receipt = match.loan_receipt
      { on: receipt.received_on, amount: loan_money(match.total_cents, currency), kind: loan_words.loan_receipt_kind(receipt)&.first, reference: loan_text(receipt.reference) }.compact
    end.presence
  end
end
