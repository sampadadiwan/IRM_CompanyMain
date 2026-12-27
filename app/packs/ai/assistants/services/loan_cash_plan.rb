# frozen_string_literal: true

# What borrowers are due to pay, month by month, beside what may go out: money still to be lent and the fund's own repayments to its lenders.
# Read by the loan_cash_plan lookup.
#
# Nothing is netted: money in and money out are separate lists, in their own currencies. Payments from loans in default, and payments
# already late, are never part of what is expected. The fund's bank balance, calls and expenses aren't known here, and the answer says so.
class LoanCashPlan < LoanLookup
  MONTHS = 6
  MOST_MONTHS = 24

  def call(months)
    @until = (on >> months.to_i.clamp(1, MOST_MONTHS)).end_of_month
    { fund: fund.name, from: on, to: @until, **shown(:months, month_rows), expected_in_all: totals(coming.reject { |due| default?(due) }.map { |due| money_of(due) }),
      in_all_from_loans_in_default: totals(coming.select { |due| default?(due) }.map { |due| money_of(due) }), already_late: already_late.presence,
      amount_not_known_yet: waiting_for_rate.presence, still_to_lend: still_to_lend.presence, own_repayments: own_repayments.presence, credit_lines: credit_lines.presence,
      left_out: "The fund's bank balance, capital calls, distributions and expenses. Money in and money out are not set against each other",
      view_link: "/funds/#{fund.id}/loan_dues" }.compact
  end

  private

  # ---------- Money due in ----------

  # Every payment not fully paid that falls by the end of the plan, late ones too. One query
  def dues
    @dues ||= LoanDue.where(loan_id: lent.map(&:id), state: LoanDue::UNPAID, due_on: ..@until).order(:due_on, :id)
                     .select(:id, :loan_id, :state, :due_on, :interest_cents, :principal_cents, :fee_cents, :settled_cents).to_a
  end

  # From today on, with an amount known and left to pay
  def coming = @coming ||= dues.select { |due| due.state != "waiting_for_rate" && due.due_on >= on && due.unpaid_cents.positive? }

  def late = @late ||= dues.select { |due| due.state != "waiting_for_rate" && due.due_on < on && due.unpaid_cents.positive? }

  def loan_of(due) = (@by_id ||= lent.index_by(&:id)).fetch(due.loan_id)

  def default?(due) = loan_of(due).in_default?

  def money_of(due) = [loan_of(due).currency, due.unpaid_cents]

  # A row for each month and currency: rupees and dollars never share one
  def month_rows
    coming.group_by { |due| [due.due_on.beginning_of_month, loan_of(due).currency] }.sort.map do |(month, currency), same|
      doubtful, expected = same.partition { |due| default?(due) }
      sum = ->(list) { loan_money_if_any(list.sum(0.to_d, &:unpaid_cents), currency) }
      # Expected, but from a borrower who is late today
      late_now = expected.select { |due| late_borrowers.include?(loan_of(due).portfolio_company_id) }
      { month: "#{I18n.t('date.month_names', locale: :en)[month.month]} #{month.year}", expected: sum.call(expected), payments: expected.size.nonzero?,
        of_that_from_borrowers_late_now: sum.call(late_now), from_loans_in_default: sum.call(doubtful),
        payment_list: same.map { |due| { borrower: loan_of(due).borrower_name, due_on: due.due_on, amount: loan_money(due.unpaid_cents, currency), in_default: (true if default?(due)) }.compact } }.compact
    end
  end

  def late_borrowers = @late_borrowers ||= late.to_set { |due| loan_of(due).portfolio_company_id }

  def already_late
    most_rows(late.group_by { |due| loan_of(due) }.map do |loan, theirs|
      { **loan_name(loan), overdue: loan_money(theirs.sum(0.to_d, &:unpaid_cents), loan.currency), oldest_due_on: theirs.map(&:due_on).min, in_default: (true if loan.in_default?) }.compact
    end)
  end

  # A floating payment has no amount until its rate is recorded: it is named, never counted as nothing
  def waiting_for_rate
    most_rows(dues.select { |due| due.state == "waiting_for_rate" }.map { |due| { borrower: loan_of(due).borrower_name, due_on: due.due_on } })
  end

  # ---------- Money that may go out ----------

  # Approved and not fully drawn, then what still needs an approval: only the first is promised
  def still_to_lend
    drawn = LoanDraw.where(loan_id: loans.map(&:id)).group(:loan_id).sum(:amount_cents)
    rows = loans.reject { |loan| loan.status == "closed" }.filter_map do |loan|
      left = loan.commitment_cents.to_d - drawn.fetch(loan.id, 0)
      next unless left.positive?

      { **loan_name(loan),
        left_to_lend: loan_money(left, loan.currency), approved: loan.active_version.present?, status: loan.status_label, credit_status: (loan.credit_label unless loan.credit_status == "performing"),
        starts_on: (LoanTerms.date(terms(loan)&.terms.to_h["issue_on"]) if drawn[loan.id].nil?), view_link: loan_link(loan) }.compact
    end
    most_rows(rows.sort_by { |row| [row[:approved] ? 0 : 1, row[:borrower]] })
  end

  def facilities = @facilities ||= Pundit.policy_scope!(user, FundFacility).where(fund_id: fund.id).reorder(:lender_name, :id).to_a

  # past: 0 — only what is still owed
  def lines = @lines ||= facilities.empty? ? [] : FundBorrowingFigures.new(fund, facilities, past: 0, on:).rows

  def credit_lines
    lines.map do |line|
      currency = line.facility.currency
      { lender: line.facility.lender_name, limit: loan_money(line.facility.limit_cents, currency), drawn: loan_money(line.drawn, currency), can_still_draw: loan_money(line.available, currency),
        last_day_to_draw: line.facility.ends_on }.compact
    end
  end

  # What the fund must pay back, each beside what borrowers are due to pay by then in the same currency. Both are running totals, so one
  # payment is never counted towards two repayments
  def own_repayments
    draws = lines.flat_map(&:draws).select { |draw| draw.owed_cents.positive? }.sort_by { |draw| [draw.due_on || Date.new(9999, 12, 31), draw.id] }
    owed_so_far = Hash.new(0.to_d)
    most_rows(draws.map do |draw|
      owed_so_far[draw.currency] += draw.owed_cents
      { lender: draw.lender_name, repay_by: draw.due_on, owed: loan_money(draw.owed_cents, draw.currency), late: (true if draw.due_on && draw.due_on < on), **beside(draw, owed_so_far[draw.currency]) }.compact
    end)
  end

  def beside(draw, owed)
    # Without a date, or past the end of the plan, there is nothing to set beside it
    return {} if draw.due_on.nil? || draw.due_on > @until

    by_then = totals(coming.reject { |due| default?(due) || due.due_on > draw.due_on }.map { |due| money_of(due) })
    same = by_then.find { |money| money[:currency] == draw.currency }&.fetch(:amount).to_d
    { due_from_borrowers_by_then: by_then, all_repayments_by_then: loan_money(owed, draw.currency), borrowers_payments_cover_it: same >= owed / 100 }
  end
end
