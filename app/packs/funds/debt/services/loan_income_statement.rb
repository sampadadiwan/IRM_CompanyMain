# ④ What a loan earned month by month, and how interest receivable and principal moved. Works everything out from dues,
# draws and receipts, in the loan's currency, and saves nothing.
#
# Income of a month = what fell due in it + the change in accrued interest. The last day of a month counts in that month
# (Q1), so equal payments give equal months; until then the current month reads as the loan page does. A receipt is never
# income: it only moves the balance, in the month it arrived. For every month and for the total:
#   opening + earned − received (− added to the loan − forgiven − reversed) = closing = unpaid + accrued − paid early
# The left side is summed from movements and the right side is read afresh at each date, so `balanced` is a real check.
#
# A loan that has been in default counts differently, and LoanNonAccrual says how: the interest never received is reversed
# in the month of the default, and later money is income when it arrives. Money after a write-off is a recovery: income
# in full. What is overdue doesn't change, because the borrower still owes it.
#
# A restructure settles interest without money: forgiven, or added to the loan (H-C, H-D, E-C —
# openspec/changes/debt-fund-management/phase4-restructure.md). Neither is received; what came in earlier stays received.
#
# Worked examples H30, H31 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H55, E49 — business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanIncomeStatement
  DEFAULT_MONTHS = 12
  FLOWS = %i[interest pik fees recovery received added forgiven reversed tax].freeze
  # The flows that raise interest receivable, and those that lower it
  RAISE = %i[interest pik fees recovery].freeze
  LOWER = %i[received added forgiven reversed].freeze
  # What lowers principal, in the order shown
  REPAID = %i[repaid forgiven swapped written_off].freeze

  # One month, or the total. Balances (overdue, accrued, ahead, closing) are those at `to`
  Row = Struct.new(:from, :to, :opening, *FLOWS, :closing, :overdue, :overdue_principal, :due_today, :unpaid_income, :accrued, :ahead,
                   :so_far, :waiting, keyword_init: true) do
    def earned = interest + pik + fees + recovery

    def adds_up? = opening + earned - received - added - forgiven - reversed == closing
  end

  Principal = Struct.new(:opening, :lent, :added, *REPAID, :closing, keyword_init: true) do
    def adds_up? = opening + lent + added - to_h.values_at(*REPAID).sum == closing
  end

  # choices — the months the user can pick from; waiting — the first payment whose rate isn't recorded; stops — the times in
  # these months when interest didn't count, as [from, first day it counted again or nil]
  Result = Struct.new(:from, :to, :months, :total, :principal, :choices, :waiting, :balanced, :stops, keyword_init: true) do
    def lent? = choices.any?
  end

  # from, to — any day of the first and last month; nil is the last 12 months to date
  # step     — cents in the smallest amount shown (1,000 rupees when shown in lakhs), so shown months add up
  # records  — LoanRecords, when many loans are worked out at once and their rows are read already
  def self.call(loan, from: nil, to: nil, step: 1, today: Time.zone.today, records: nil) = new(loan, from, to, step, today, records).call

  # Principal owed at the end of a past day, from what was dated by then
  def self.principal_at(loan, date, records: nil) = new(loan, nil, nil, 1, Time.zone.today, records).principal_on(date)[:balance]

  def initialize(loan, from, to, step, today, records = nil)
    @loan = loan
    @step = step
    @today = today
    # Read once; every month below is worked out in memory
    @draws = loan.loan_draws.to_a
    @first_lent = @draws.map(&:drawn_on).min
    @dues = records ? records.dues(loan) : loan.loan_dues.live.to_a
    @receipts = records ? records.receipts(loan) : loan.loan_receipts.live.eager_load(:loan_receipt_matches).to_a
    # [date received, match], for what was settled by a past date
    @matches = @receipts.flat_map { |r| r.loan_receipt_matches.map { |m| [r.received_on, m] } }
    @matches_of = @matches.group_by { |_, m| m.loan_due_id }
    @non_accrual = non_accrual
    @choices = @first_lent ? months_between(@first_lent, today) : []
    @from, @to = period(from, to)
  end

  def call
    # Nothing lent: the payments are only a plan, so nothing is earned or owed
    return Result.new(months: [], choices: [], total: zero_row, principal: Principal.new(**Principal.members.index_with { 0.to_d }), balanced: true, stops: []) if @choices.empty?

    rows = months_between(@from, @to).map { |month| row(month) }
    principal = principal_moves
    balanced = rows.all?(&:adds_up?) && principal.adds_up?
    rows = round_rows(rows)
    principal = round_principal(principal)
    total = total_row(rows)
    balanced &&= [*rows, total, principal].all?(&:adds_up?)
    report_mismatch unless balanced
    Result.new(from: @from, to: @to, months: rows, total:, principal:, choices: @choices, waiting: waiting_dues(@from, last_day(@to)).first, balanced:,
               stops: @periods.select { |from, to| from <= last_day(@to) && (to.nil? || to > @from) })
  end

  def principal_on(date)
    lent = @draws.select { |d| d.drawn_on <= date }.sum(0.to_d, &:amount_cents)
    receipts = @receipts.select { |r| r.received_on <= date }
    added = @dues.select { |d| owed_on(d) <= date }.sum(0.to_d, &:pik_cents) + receipts.sum(0.to_d, &:added_principal_cents)
    forgiven, swapped = %w[forgiven swapped].map { |kind| principal_in(receipts.select { |r| r.kind == kind }) }
    repaid = principal_in(receipts.reject(&:non_cash?))
    written_off = @given_up_on ? @loan.written_off_cents(on: date).to_d : 0.to_d
    { lent:, added:, repaid:, forgiven:, swapped:, written_off:, balance: lent + added - repaid - forgiven - swapped - written_off }
  end

  private

  def principal_in(receipts) = receipts.sum(0.to_d) { |r| r.early_principal_cents + r.loan_receipt_matches.sum(0.to_d, &:principal_cents) }

  # Nil for almost every loan: one that was never in default or written off is worked out as before, with no more queries
  # than the one that says so
  def non_accrual
    decided = @loan.loan_credit_decisions.select { |d| d.status == "approved" }
    @periods = decided.any? { |d| d.kind == "default" } ? @loan.non_accrual_periods : []
    @given_up_on = decided.select { |d| d.kind == "write_off" }.map(&:effective_on).max
    return if @first_lent.nil? || (@periods.empty? && @given_up_on.nil?)

    LoanNonAccrual.new(@loan, dues: @dues, receipts: @receipts, periods: @periods, given_up_on: @given_up_on)
  end

  def months_between(from, to)
    first = from.beginning_of_month
    (0..(((to.year - first.year) * 12) + to.month - first.month)).map { |n| first >> n }
  end

  # Kept inside the months the loan has had; the wrong way round is read the right way round
  def period(from, to)
    return if @choices.empty?

    last = (to || @today).beginning_of_month.clamp(@choices.first, @choices.last)
    first = (from&.beginning_of_month || (last << (DEFAULT_MONTHS - 1))).clamp(@choices.first, @choices.last)
    [first, last].minmax
  end

  # The current month runs to today
  def last_day(month) = [month.end_of_month, @today].min

  def row(month)
    to = last_day(month)
    before = balances(month - 1)
    now = balances(to)
    due = @dues.select { |d| owed_on(d).between?(month, to) }
    # Interest and fees settled in the month: with money, by adding them to the loan, or by forgiving them
    settled = @matches.select { |on, _| on.between?(month, to) }.group_by { |_, m| m.loan_receipt.non_cash? ? m.loan_receipt.kind : "cash" }
                      .transform_values { |list| list.sum(0.to_d) { |_, m| m.interest_cents + m.fee_cents } }
    pik_due = due.sum(0.to_d, &:pik_cents)
    pik = pik_due + now[:accrued_pik] - before[:accrued_pik]
    arrived = @receipts.select { |r| r.received_on.between?(month, to) }
    # H57: money after a write-off pays no due, so it is income and received at once
    recovery = arrived.select { |r| r.kind == "recovery" }.sum(0.to_d, &:gross_cents)
    Row.new(
      from: month, to:, opening: before[:receivable], closing: now[:receivable],
      interest: due.sum(0.to_d, &:interest_cents) + (now[:accrued] - now[:accrued_pik]) - (before[:accrued] - before[:accrued_pik]),
      pik:, fees: due.sum(0.to_d, &:fee_cents), recovery:, reversed: 0.to_d,
      # The interest and fees a receipt settled; principal and money on account are not income
      received: settled.fetch("cash", 0.to_d) + recovery, added: pik_due + settled.fetch("added", 0.to_d), forgiven: settled.fetch("forgiven", 0.to_d),
      tax: arrived.sum(0.to_d, &:tax_cents),
      so_far: month == @today.beginning_of_month, waiting: waiting_dues(month, to).any?,
      **now.slice(:overdue, :overdue_principal, :due_today, :unpaid_income, :accrued, :ahead),
      # H55, E49: what counts as income, and what was taken back
      **@non_accrual&.moves(month - 1, to).to_h
    )
  end

  # Where the loan stood at the end of `date`, from receipts dated by then, not from today's stored state
  def balances(date)
    (@balances ||= {})[date] ||= begin
      due, later = @dues.partition { |d| owed_on(d) <= date }
      unpaid = due.map { |d| [d, unpaid_parts(d, date)] }
      # A payment due today isn't late until the day is over (E24); on a past date the day is over
      today, late = unpaid.reject { |d, _| given_up?(d, date) }.partition { |d, _| owed_on(d) == @today }
      income = unpaid.sum(0.to_d) { |_, parts| parts[:income] }
      accrued = accrued_on(date)
      ahead = later.sum(0.to_d) { |d| paid_parts(d, date)[:income] }
      { overdue: late.sum(0.to_d) { |_, parts| parts.values.sum }, overdue_principal: late.sum(0.to_d) { |_, parts| parts[:principal] },
        due_today: today.sum(0.to_d) { |_, parts| parts.values.sum }, unpaid_income: income, ahead:,
        accrued:, accrued_pik: accrued_on(date, pik_only: true), receivable: income + accrued - ahead, **counted_balances(date) }
    end
  end

  # The same balances for a loan that has been in default: only what counts as income
  def counted_balances(date)
    return {} if @non_accrual.nil?

    at = @non_accrual.at(date)
    { unpaid_income: at.unpaid, ahead: at.ahead, accrued: at.accrued, receivable: at.receivable }
  end

  # Owed no more from the day it was written off
  def given_up?(due, date) = due.state == "written_off" && @given_up_on.present? && date >= @given_up_on

  # A payment dated before the money went out is owed from the day it did
  def owed_on(due) = [due.due_on, @first_lent].max

  def paid_parts(due, date)
    paid = @matches_of.fetch(due.id, []).select { |on, _| on <= date }.map(&:last)
    { income: paid.sum(0.to_d) { |m| m.interest_cents + m.fee_cents }, principal: paid.sum(0.to_d, &:principal_cents) }
  end

  def unpaid_parts(due, date)
    paid = paid_parts(due, date)
    { income: [due.interest_cents + due.fee_cents - paid[:income], 0].max, principal: [due.principal_cents - paid[:principal], 0].max }
  end

  # The parts of a due LoanAccrual reads, with the PIK alone
  PikOnly = Struct.new(:period_from, :original_on, :due_on, :interest_cents, :pik_cents, :earned_from)

  def accrued_on(date, pik_only: false)
    return 0.to_d if date < @first_lent

    # Q1: a month's last day belongs to it, also when that day is today
    whole_day = date == date.end_of_month
    dues = @dues.select { |d| d.kind == "scheduled" }
    if pik_only
      dues = dues.select { |d| d.pik_cents.positive? }
      return 0.to_d if dues.empty?

      return LoanAccrual.earned(@loan, date, dues: dues.map { |d| PikOnly.new(d.period_from, d.original_on, d.due_on, 0.to_d, d.pik_cents, d.pik_earned_from) }, whole_day:)
    end
    LoanAccrual.earned(@loan, date, dues:, whole_day:)
  end

  # A period that has begun without its floating rate earns nothing yet, so its months are too low
  def waiting_dues(from, to)
    @dues.select { |d| d.state == "waiting_for_rate" && d.period_from <= to && d.original_on >= from }.sort_by(&:period_from)
  end

  def principal_moves
    before = principal_on(@from - 1)
    after = principal_on(last_day(@to))
    Principal.new(opening: before[:balance], closing: after[:balance], **[:lent, :added, *REPAID].index_with { |k| after[k] - before[k] })
  end

  # ---------- What is shown ----------

  def shown(cents) = (cents / @step).round * @step

  # Shown in lakhs, 8.087 + 7.427 + 8.360 reads 8.09 + 7.43 + 8.36 = 23.88 against 23.87. The two end balances are
  # rounded as they are, and each column's last month takes the difference, so every sum on the screen holds (H31)
  def round_rows(rows)
    totals = FLOWS.index_with { |key| shown(rows.sum(&key)) }
    opening = shown(rows.first.opening)
    settle(totals, shown(rows.last.closing) - opening, plus: RAISE, minus: LOWER)
    columns = FLOWS.index_with { |key| spread(rows.map(&key), totals[key]) }
    rows.each_with_index.map do |row, i|
      flows = columns.transform_values { |values| values[i] }
      balances = %i[overdue overdue_principal due_today unpaid_income accrued ahead].index_with { |key| shown(row[key]) }
      closing = opening + flows.values_at(*RAISE).sum - flows.values_at(*LOWER).sum
      rounded = Row.new(**row.to_h, **flows, **balances, opening:, closing:)
      opening = closing
      rounded
    end
  end

  def round_principal(principal)
    flows = [:lent, :added, *REPAID].index_with { |key| shown(principal[key]) }
    opening = shown(principal.opening)
    closing = shown(principal.closing)
    settle(flows, closing - opening, plus: %i[lent added], minus: REPAID)
    Principal.new(opening:, closing:, **flows)
  end

  # Makes the rounded flows explain the rounded change in the balance: the largest one takes the difference
  def settle(flows, change, plus:, minus:)
    gap = change - flows.values_at(*plus).sum + flows.values_at(*minus).sum
    return if gap.zero?

    key = (plus + minus).max_by { |k| flows[k].abs }
    flows[key] += plus.include?(key) ? gap : -gap
  end

  # The last month with an amount takes the rounding, never an empty month after it
  def spread(values, total)
    last = values.rindex { |v| !v.zero? }
    rounded = values.map { |v| shown(v) }
    rounded[last] = total - (rounded.sum - rounded[last]) if last
    rounded
  end

  # Movements add up; balances are those at the end of the period
  def total_row(rows)
    Row.new(**rows.last.to_h, from: rows.first.from, opening: rows.first.opening, waiting: rows.any?(&:waiting), **FLOWS.index_with { |key| rows.sum(&key) })
  end

  def zero_row = Row.new(**(Row.members - %i[from to so_far waiting]).index_with { 0.to_d })

  # The screen says so too: a wrong figure must never look like a right one
  def report_mismatch
    ErrorReport.notify(StandardError.new("Loan income doesn't add up"), entity_id: @loan.entity_id, loan_id: @loan.id, from: @from, to: @to)
  end
end
