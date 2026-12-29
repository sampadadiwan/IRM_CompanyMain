# ⑨ Everything the Loan Review shows for one fund on one day, as plain values that can be kept in its report. Every figure
# is read from the service that the screens use, so the review and the screens agree. Nothing is worked out by the AI.
# Worked examples H-GE, E-GF — openspec/changes/debt-fund-management/phase9-agents.md#44-loan-review-loanreviewagent-one-fund-per-run-mondays
class LoanReviewFigures
  MONTHS_AHEAD = 3
  ENDING_WITHIN = 90
  # What the covenant list says needs someone
  COVENANT_STATES = %w[breach missing untestable due warning].freeze
  # The lists that are reason enough for an email (E-GF). Income and undrawn loans are there every week
  NEWS = %w[late expected repayments covenants maturities].freeze

  def self.news?(figures) = NEWS.any? { |key| figures.to_h[key].present? }

  def initialize(fund, user:, on: Time.zone.today)
    @fund = fund
    @user = user
    @on = on
    @list = LoanAttentionList.new(fund, user, on)
  end

  # @return [Hash] with string keys; money in cents, dates as ISO text
  def call
    parts = { "late" => late, "expected" => expected, "undrawn" => undrawn, "repayments" => repayments, "covenants" => covenants, "maturities" => maturities }
    { "on" => @on.iso8601, "until" => ahead.iso8601, "currency" => @fund.currency, **parts, "income" => income, "totals" => totals(parts), "missing" => currencies.missing }
  end

  private

  def ahead = @on >> MONTHS_AHEAD

  def currencies = @list.currencies

  # Late payments by loan, as the Overview and Dues count them
  def late
    @list.loans.filter_map do |loan|
      row = @list.late[loan.id] or next
      { **line(loan, row.cents), "since" => row.since.iso8601, "days" => row.days, "payments" => row.payments, "in_default" => loan.in_default? }
    end
  end

  def expected
    dues = LoanDue.where(loan_id: LoanAttentionList.lent(Loan.where(id: @list.loans.map(&:id))).select(:id), due_on: @on..ahead, state: %w[open part waiting_for_rate]).order(:due_on, :id)
    loans = @list.loans.index_by(&:id)
    dues.filter_map do |due|
      # A payment without its rate has a date and no amount yet
      waiting = due.state == "waiting_for_rate"
      { **line(loans.fetch(due.loan_id), waiting ? 0 : due.unpaid_cents), "due_on" => due.due_on.iso8601, "waiting" => waiting } if waiting || due.unpaid_cents.positive?
    end
  end

  # Agreed and not lent yet: money the fund may have to find
  def undrawn
    drawn = LoanDraw.where(loan_id: @list.loans.map(&:id)).group(:loan_id).sum(:amount_cents)
    @list.loans.select { |loan| loan.status.in?(%w[approved active]) && !loan.interest_stopped? }.filter_map do |loan|
      left = loan.commitment_cents - drawn.fetch(loan.id, 0)
      line(loan, left) if left.positive?
    end
  end

  # What the fund itself must pay back, late ones included
  def repayments
    return [] unless FundFacility.any_for?(@fund)

    Pundit.policy_scope!(@user, FundBorrowing).outstanding.where(fund_id: @fund.id, due_on: ..ahead).includes(:fund_facility).order(:due_on, :id).map do |draw|
      { "borrowing_id" => draw.id, "lender" => draw.lender_name, "cents" => draw.owed_cents.to_i, "currency" => draw.currency, "due_on" => draw.due_on.iso8601, "late" => draw.due_on < @on }
    end
  end

  def covenants
    open = @list.loans.reject { |loan| loan.status == "closed" }
    LoanCovenantList.new(open, user: @user, on: @on).current.select { |row| row.state.in?(COVENANT_STATES) }.map do |row|
      covenant = row.covenant
      # A result that is due has no figure yet; the others are about the latest one
      test = row.latest unless row.state == "due"
      show = ->(value) { value && LoanCovenantLimit.text(value, covenant.unit, row.loan.currency) }
      { **line(row.loan, 0), "covenant" => covenant.name, "state" => row.state, "date" => (test&.test_on || covenant.next_test_on)&.iso8601, "value" => show.call(test&.value), "limit" => show.call(test&.limit_used),
                             "compare" => covenant.compare }.compact
    end
  end

  def maturities
    @list.loans.select { |loan| loan.status == "active" }.filter_map do |loan|
      ends = @list.terms_of(loan)&.maturity_on
      { **line(loan, loan.outstanding_cents), "ends_on" => ends.iso8601 } if ends&.between?(@on, @on + ENDING_WITHIN)
    end
  end

  # Earned against received this quarter, as the loan report has it
  def income
    report = LoanReport.new(@fund, user: @user, from: @on.beginning_of_quarter, to: @on, by: "quarter")
    total = report.total
    { "from" => report.from.iso8601, "to" => report.to.iso8601, "earned" => total.income.to_i, "due" => total.due.to_i, "received" => total.received.to_i, "receivable" => total.receivable.to_i }
  end

  # In the fund's currency; loans in a currency without a rate are left out and named in "missing"
  def totals(parts)
    %w[late expected undrawn repayments].index_with do |key|
      currencies.total(parts[key].group_by { |row| row["currency"] }.transform_values { |rows| rows.sum(0.to_d) { |row| row["cents"] } }).to_i
    end
  end

  def line(loan, cents) = { "loan_id" => loan.id, "borrower" => loan.borrower_name, "loan" => loan.name, "cents" => cents.to_i, "currency" => loan.currency }
end
