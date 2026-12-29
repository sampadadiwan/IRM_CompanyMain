# frozen_string_literal: true

# MCP tool: everything about one loan — its terms in words, what was lent and is owed, the fund's holding, covenants and
# credit decisions. A fixed number of queries whatever the loan's history (design § 7: at most 20).
class GetLoanTool < ApplicationMcpTool
  extend McpLoanSupport

  ontology "get_loan"

  # Newest first; a loan rarely has more
  DECISIONS = 10
  # Of each covenant, two years of quarters: with four, the first test of "over the last year" was missing
  LAST_TESTS = 8

  def self.call(server_context:, loan_id:)
    user = server_context[:user]
    # X-MB
    loan, message = loan_record(user, loan_id)
    return error(message) unless loan

    json({ **loan_name(loan), fund: loan.fund.name, fund_id: loan.fund_id, **standing(loan), terms: terms(loan), terms_draft: terms_draft(loan, user), position: position(loan), draws: draws(loan),
                              holding: holding(loan), covenants: covenants(loan, user), credit_decisions: decisions(loan), view_link: loan_link(loan) }.compact)
  end

  def self.standing(loan)
    closed = loan.status == "closed"
    { status: loan.status_label, credit_status: (loan.credit_label unless closed),
      what_that_means: (LoanCreditHelper::CREDIT_MEANING[loan.credit_status] if loan.status == "active"),
      interest_not_counted_from: (loan.non_accrual_from unless closed) }
  end

  # The version in force, or the latest while none is approved yet
  def self.terms(loan)
    version = loan.active_version || loan.latest_version
    return if version.nil?

    waiting = loan.latest_version if loan.latest_version != version
    { version: version.version_no, status: version.status_label, applies_from: version.effective_from, matures_on: version.maturity_on, rate: loan_words.loan_rate(version), rate_now: rate_now(loan, version),
      in_words: LoanTermsDescriber.call(version.terms, currency: loan.currency),
      newer_version: waiting && "Version #{waiting.version_no}: #{waiting.status_label}",
      sent_back_because: loan_text(loan.latest_version.rejection_reason),
      seniority: version.seniority.presence, security: loan_text(version.security_note), rating: version.rating.presence }.compact
  end

  # A floating loan's whole rate for the interest running now. Set where that interest began, as LoanScheduleBuilder does: a rate recorded since
  # counts from the next payment. Nothing when no rate was recorded in the week up to it, as the payment then waits for one
  def self.rate_now(loan, version)
    interest = version.terms["interest"].to_h
    return if interest["type"] != "floating" || loan.status != "active"

    began = loan.loan_dues.live.where(kind: "scheduled", period_from: ..Time.zone.today).maximum(:period_from)
    set_on, benchmark = began && BenchmarkRate.series(loan.entity_id, interest["benchmark"]).rfind { |on, _| on.between?(began - 7, began) }
    return if benchmark.nil?

    { whole_rate: loan_words.loan_pct(LoanBook.all_in(interest, benchmark)), benchmark: interest["benchmark"], benchmark_rate: loan_words.loan_pct(benchmark), benchmark_recorded_for: set_on, counts_from: began }
  end

  # What the loan's description still leaves open, as on its Describe page. Nothing once the draft was used: its terms are the loan's then
  def self.terms_draft(loan, user)
    draft = Pundit.policy_scope!(user, LoanTermsDraft).where(loan_id: loan.id).order(id: :desc).first
    return if draft.nil? || draft.status == "used"

    open = ->(kind) { draft.open_items(kind).filter_map { |item| loan_text(item["text"]) }.presence }
    { status: draft.status, unanswered_questions: open.call("question"), unconfirmed_assumptions: open.call("assumption"), to_check: open.call("check"),
      view_link: "/loan_terms_drafts/#{draft.id}" }.compact
  end

  # As on the loan's page: what is late is read from the payments today, the rest is the stored position
  def self.position(loan)
    currency = loan.currency
    dues = loan.loan_dues.live.preload(:live_matches).to_a
    late = loan_words.loan_late(loan, dues)
    { loan_amount: loan_money(loan.commitment_cents, currency), lent: loan_money(loan.drawn_cents, currency),
      # As the page's Undrawn card: nothing can be lent before the terms are approved
      left_to_draw: loan_money(loan.active_version && loan.status != "closed" ? loan.undrawn_cents : 0, currency),
      outstanding: loan_money(loan.outstanding_cents, currency), overdue: loan_money(late ? late[:cents] : 0, currency), overdue_is_made_of: (overdue_parts(dues, currency) if late),
      overdue_since: late&.dig(:from), days_late: late && (Time.zone.today - late[:from]).to_i,
      interest_earned_not_yet_due: loan_money(loan.accrued_interest_cents, currency), kept_on_account: loan_money_if_any(loan.on_account_cents, currency),
      next_due_on: loan.next_due_on, next_due: next_due(loan), **so_far(loan, dues), worked_out_at: loan.position_at }.compact
  end

  # Which part of the overdue money is interest and which principal
  def self.overdue_parts(dues, currency)
    late = dues.select { |due| due.state.in?(LoanDue::UNPAID) && due.due_on < Time.zone.today }
    parts = late.map(&:left_by_part)
    %i[interest principal fee].index_with { |part| loan_money_if_any(parts.sum(0.to_d) { |left| left[part] }, currency) }.compact.presence
  end

  # Since the loan began: what came back of the principal, and the interest that was added to the loan instead of being paid (PIK)
  def self.so_far(loan, dues)
    receipts = loan.loan_receipts.live.cash
    repaid = LoanReceiptMatch.where(loan_receipt_id: receipts.unscope(:order).select(:id)).sum(:principal_cents) + receipts.sum(:early_principal_cents)
    added = dues.select { |due| due.pik_cents.positive? && due.due_on <= Time.zone.today }
    { principal_repaid_so_far: loan_money_if_any(repaid, loan.currency), interest_added_to_the_loan_so_far: loan_money_if_any(added.sum(0.to_d, &:pik_cents), loan.currency), times_interest_was_added: (added.size if added.any?) }
  end

  def self.next_due(loan)
    return if loan.next_due_on.nil?

    loan.next_due_cents.zero? ? "Waiting for rate" : loan_money(loan.next_due_cents, loan.currency)
  end

  def self.draws(loan) = loan.loan_draws.map { |draw| { lent_on: draw.drawn_on, amount: loan_money(draw.amount_cents, loan.currency) } }

  # E-MA — the holding is valued in the loan's currency and in the fund's
  def self.holding(loan)
    holding = loan.aggregate_portfolio_investment
    return if holding.nil?

    { value: loan_money(holding.instrument_currency_fmv_cents, loan.currency),
      value_in_fund_currency: (loan_money(holding.fmv_cents, loan.fund.currency) if loan.currency != loan.fund.currency),
      units: holding.quantity.to_f, view_link: "/aggregate_portfolio_investments/#{holding.id}" }.compact
  end

  def self.covenants(loan, user)
    rows = LoanCovenantList.new([loan], user:).rows
    tests = last_tests(rows.map { |row| row.covenant.id })
    rows.map do |row|
      covenant = row.covenant
      figure = ->(value) { LoanCovenantLimit.text(value, covenant.unit, loan.currency) }
      level = loan_words.loan_covenant_level(row) if covenant.kind == "figure"
      { name: covenant.name, state: loan_words.loan_covenant_state(row), limit: level && "#{LoanCovenantLimit::COMPARES[covenant.compare]} #{figure.call(level.limit)}",
        latest_result: (figure.call(row.latest.value) if row.latest&.value), tested_on: row.latest&.test_on,
        next_test_on: (covenant.next_test_on unless covenant.ended_on),
        last_tests: tests.fetch(covenant.id, []).map { |test| past_test(test, figure) }.presence, what_to_do: loan_words.loan_covenant_open_line(row) }.compact
    end
  end

  def self.past_test(test, figure)
    { tested_on: test.test_on, result: (figure.call(test.value) if test.value), state: LoanCovenantList::RESULTS[test.result],
      fix_by: (test.fix_by if test.result == "breach"), note: loan_text(test.note) }.compact
  end

  # The results that count, newest first, in one query for all of the loan's covenants
  def self.last_tests(covenant_ids)
    LoanCovenantTest.counting.where(loan_covenant_id: covenant_ids).order(test_on: :desc, id: :desc).group_by(&:loan_covenant_id).transform_values { |tests| tests.first(LAST_TESTS) }
  end

  # What the amount of each kind of decision is. A restructure says its own in words (agreed)
  AMOUNTS = { "default" => :interest_taken_out_of_income, "value" => :new_value, "write_off" => :principal_written_off }.freeze

  def self.decision_amount(row, currency)
    name = AMOUNTS[row.kind]
    return {} unless name && row.amount_cents

    amount = { name => loan_money(row.amount_cents, currency) }
    # Asked for and not decided: what the borrower would still owe, so that nobody subtracts it from a shortened figure
    row.kind == "write_off" && row.open? ? amount.merge(principal_left_if_approved: loan_money([row.loan.outstanding_cents.to_d - row.amount_cents, 0].max, currency)) : amount
  end

  def self.decisions(loan)
    rows = loan.loan_credit_decisions.reorder(id: :desc).preload(:requested_by, :decided_by).limit(DECISIONS).to_a
    rows.map do |row|
      row.association(:loan).target = loan
      { decision: row.label, status: row.status_label, applies_from: row.effective_on, applies_to: row.until_on, **decision_amount(row, loan.currency),
        agreed: (row.restructure_words if row.restructure?), reason: loan_text(row.reason), note: loan_text(row.decision_note),
        asked_for_by: row.requested_by&.full_name, decided_by: row.decided_by&.full_name }.compact
    end
  end
end
