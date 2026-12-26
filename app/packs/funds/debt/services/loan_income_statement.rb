# ④ What a loan earned month by month, and how interest receivable and principal moved. Works everything out from dues,
# draws and receipts, in the loan's currency, and saves nothing.
#
# Income of a month = what fell due in it + the change in accrued interest. The last day of a month counts in that month
# (Q1), so equal payments give equal months; until then the current month reads as the loan page does. A receipt is never
# income: it only moves the balance, in the month it arrived. For every month and for the total:
#   opening + earned − received (− PIK added to the loan) = closing = unpaid + accrued − paid early
# The left side is summed from movements and the right side is read afresh at each date, so `balanced` is a real check.
#
# Worked examples H30, H31 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanIncomeStatement
  DEFAULT_MONTHS = 12
  FLOWS = %i[interest pik fees received added tax].freeze

  # One month, or the total. Balances (overdue, accrued, ahead, closing) are those at `to`
  Row = Struct.new(:from, :to, :opening, *FLOWS, :closing, :overdue, :overdue_principal, :due_today, :unpaid_income, :accrued, :ahead,
                   :so_far, :waiting, keyword_init: true) do
    def earned = interest + pik + fees

    def adds_up? = opening + earned - received - added == closing
  end

  Principal = Struct.new(:opening, :lent, :added, :repaid, :closing, keyword_init: true) do
    def adds_up? = opening + lent + added - repaid == closing
  end

  # choices — the months the user can pick from; waiting — the first payment whose rate isn't recorded
  Result = Struct.new(:from, :to, :months, :total, :principal, :choices, :waiting, :balanced, keyword_init: true) do
    def lent? = choices.any?
  end

  # from, to — any day of the first and last month; nil is the last 12 months to date
  # step     — cents in the smallest amount shown (1,000 rupees when shown in lakhs), so shown months add up
  def self.call(loan, from: nil, to: nil, step: 1, today: Time.zone.today) = new(loan, from, to, step, today).call

  def initialize(loan, from, to, step, today)
    @loan = loan
    @step = step
    @today = today
    # Read once; every month below is worked out in memory
    @draws = loan.loan_draws.to_a
    @first_lent = @draws.map(&:drawn_on).min
    @dues = loan.loan_dues.live.to_a
    @receipts = loan.loan_receipts.live.eager_load(:loan_receipt_matches).to_a
    # [date received, match], for what was settled by a past date
    @matches = @receipts.flat_map { |r| r.loan_receipt_matches.map { |m| [r.received_on, m] } }
    @matches_of = @matches.group_by { |_, m| m.loan_due_id }
    @choices = @first_lent ? months_between(@first_lent, today) : []
    @from, @to = period(from, to)
  end

  def call
    # Nothing lent: the payments are only a plan, so nothing is earned or owed
    return Result.new(months: [], choices: [], total: zero_row, principal: Principal.new(**Principal.members.index_with { 0.to_d }), balanced: true) if @choices.empty?

    rows = months_between(@from, @to).map { |month| row(month) }
    principal = principal_moves
    balanced = rows.all?(&:adds_up?) && principal.adds_up?
    rows = round_rows(rows)
    principal = round_principal(principal)
    total = total_row(rows)
    balanced &&= [*rows, total, principal].all?(&:adds_up?)
    report_mismatch unless balanced
    Result.new(from: @from, to: @to, months: rows, total:, principal:, choices: @choices, waiting: waiting_dues(@from, last_day(@to)).first, balanced:)
  end

  private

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
    matched = @matches.select { |on, _| on.between?(month, to) }.map(&:last)
    pik_due = due.sum(0.to_d, &:pik_cents)
    pik = pik_due + now[:accrued_pik] - before[:accrued_pik]
    Row.new(
      from: month, to:, opening: before[:receivable], closing: now[:receivable],
      interest: due.sum(0.to_d, &:interest_cents) + (now[:accrued] - now[:accrued_pik]) - (before[:accrued] - before[:accrued_pik]),
      pik:, fees: due.sum(0.to_d, &:fee_cents),
      # The interest and fees a receipt settled; principal and money on account are not income
      received: matched.sum(0.to_d) { |m| m.interest_cents + m.fee_cents }, added: pik_due,
      tax: @receipts.select { |r| r.received_on.between?(month, to) }.sum(0.to_d, &:tax_cents),
      so_far: month == @today.beginning_of_month, waiting: waiting_dues(month, to).any?,
      **now.slice(:overdue, :overdue_principal, :due_today, :unpaid_income, :accrued, :ahead)
    )
  end

  # Where the loan stood at the end of `date`, from receipts dated by then, not from today's stored state
  def balances(date)
    (@balances ||= {})[date] ||= begin
      due, later = @dues.partition { |d| owed_on(d) <= date }
      unpaid = due.map { |d| [d, unpaid_parts(d, date)] }
      # A payment due today isn't late until the day is over (E24); on a past date the day is over
      today, late = unpaid.partition { |d, _| owed_on(d) == @today }
      income = unpaid.sum(0.to_d) { |_, parts| parts[:income] }
      accrued = accrued_on(date)
      ahead = later.sum(0.to_d) { |d| paid_parts(d, date)[:income] }
      { overdue: late.sum(0.to_d) { |_, parts| parts.values.sum }, overdue_principal: late.sum(0.to_d) { |_, parts| parts[:principal] },
        due_today: today.sum(0.to_d) { |_, parts| parts.values.sum }, unpaid_income: income, ahead:,
        accrued:, accrued_pik: accrued_on(date, pik_only: true), receivable: income + accrued - ahead }
    end
  end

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
  PikOnly = Struct.new(:period_from, :original_on, :due_on, :interest_cents, :pik_cents)

  def accrued_on(date, pik_only: false)
    return 0.to_d if date < @first_lent

    # Q1: a month's last day belongs to it, also when that day is today
    whole_day = date == date.end_of_month
    dues = @dues.select { |d| d.kind == "scheduled" }
    if pik_only
      dues = dues.select { |d| d.pik_cents.positive? }
      return 0.to_d if dues.empty?

      return LoanAccrual.as_of(@loan, date, dues: dues.map { |d| PikOnly.new(d.period_from, d.original_on, d.due_on, 0.to_d, d.pik_cents) }, whole_day:)
    end
    LoanAccrual.as_of(@loan, date, dues:, whole_day:)
  end

  # A period that has begun without its floating rate earns nothing yet, so its months are too low
  def waiting_dues(from, to)
    @dues.select { |d| d.state == "waiting_for_rate" && d.period_from <= to && d.original_on >= from }.sort_by(&:period_from)
  end

  def principal_on(date)
    lent = @draws.select { |d| d.drawn_on <= date }.sum(0.to_d, &:amount_cents)
    added = @dues.select { |d| owed_on(d) <= date }.sum(0.to_d, &:pik_cents)
    repaid = @matches.select { |on, _| on <= date }.sum(0.to_d) { |_, m| m.principal_cents } +
             @receipts.select { |r| r.received_on <= date }.sum(0.to_d, &:early_principal_cents)
    { lent:, added:, repaid:, balance: lent + added - repaid }
  end

  def principal_moves
    before = principal_on(@from - 1)
    after = principal_on(last_day(@to))
    Principal.new(opening: before[:balance], closing: after[:balance], **%i[lent added repaid].index_with { |k| after[k] - before[k] })
  end

  # ---------- What is shown ----------

  def shown(cents) = (cents / @step).round * @step

  # Shown in lakhs, 8.087 + 7.427 + 8.360 reads 8.09 + 7.43 + 8.36 = 23.88 against 23.87. The two end balances are
  # rounded as they are, and each column's last month takes the difference, so every sum on the screen holds (H31)
  def round_rows(rows)
    totals = FLOWS.index_with { |key| shown(rows.sum(&key)) }
    opening = shown(rows.first.opening)
    settle(totals, shown(rows.last.closing) - opening, plus: %i[interest pik fees], minus: %i[received added])
    columns = FLOWS.index_with { |key| spread(rows.map(&key), totals[key]) }
    rows.each_with_index.map do |row, i|
      flows = columns.transform_values { |values| values[i] }
      balances = %i[overdue overdue_principal due_today unpaid_income accrued ahead].index_with { |key| shown(row[key]) }
      closing = opening + flows.values_at(:interest, :pik, :fees).sum - flows.values_at(:received, :added).sum
      rounded = Row.new(**row.to_h, **flows, **balances, opening:, closing:)
      opening = closing
      rounded
    end
  end

  def round_principal(principal)
    flows = %i[lent added repaid].index_with { |key| shown(principal[key]) }
    opening = shown(principal.opening)
    closing = shown(principal.closing)
    settle(flows, closing - opening, plus: %i[lent added], minus: %i[repaid])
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
