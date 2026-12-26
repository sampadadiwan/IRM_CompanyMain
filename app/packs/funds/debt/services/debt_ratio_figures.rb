# ⑤ The named figures behind the loan ratios, for one fund on one date, loan by loan and in the fund's currency. Read
# from the draws, payments, receipts, terms, prices and approved decisions dated by then: the balances stored on a loan
# are today's only, so they are never used. Each table is read once, whatever the number of loans, and only when a
# ratio asks for it.
#
# A figure that isn't known (no value, no benchmark rate, no exchange rate) is a Missing, never 0. DebtRatioCalcs then
# says so instead of showing a wrong ratio.
#
# Not knowable for a past date: payments replaced since, draws corrected since, and receipts recorded late. The working
# saved with a ratio is the record of what was known on the day it ran.
# Worked examples H58, H60, E51–E54 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class DebtRatioFigures
  # what: "value" reads "no value for Kaveri Logistics"
  Missing = Struct.new(:what)
  Due = Struct.new(:id, :loan_id, :kind, :state, :due_on, :interest, :principal, :fee, :pik) do
    def total = interest + principal + fee
  end
  # added — unpaid interest a restructure made part of the loan
  Receipt = Struct.new(:id, :loan_id, :received_on, :kind, :gross, :early_principal, :added) do
    def cash? = LoanReceipt::NON_CASH.exclude?(kind)
  end
  Match = Struct.new(:loan_id, :due_id, :received_on, :kind, :fee, :interest, :principal) do
    def total = fee + interest + principal

    # Forgiven, added to the loan or swapped: it settles a payment, but no money came in
    def cash? = LoanReceipt::NON_CASH.exclude?(kind)
  end

  # These are about what is still owed on the date. The others count every loan ever lent, repaid ones too
  OWED_ONLY = %w[principal yearly_interest fair_value principal_years largest_borrower principal_spread].freeze
  # Paid in this many months before the date: the last 12 month-ends
  MONTHS = 12

  attr_reader :fund, :on

  # @param loans [Array<Loan>, nil] when the caller has already loaded the fund's loans
  def self.call(fund, end_date, loans: nil) = new(fund, end_date, loans)

  def initialize(fund, end_date, loans)
    @fund = fund
    @on = end_date.to_date
    @given = loans
    @amounts = {}
  end

  # Loans money was lent on by the date, repaid and closed ones included
  def loans = @loans ||= all_loans.select { |loan| draws.key?(loan.id) }

  # The loans a figure is about
  def covered(figure) = figure.in?(DebtRatioDefinitions::FUND_FIGURES) ? [] : loans.select { |loan| OWED_ONLY.exclude?(figure) || owed(loan).positive? }

  # One loan's figure, in hundredths of the fund's currency
  # @return [BigDecimal, Missing]
  def amount(figure, loan)
    (@amounts[figure] ||= {}).fetch(loan.id) { @amounts[figure][loan.id] = in_fund_currency(own_amount(figure, loan), loan) }
  end

  # A figure of the whole fund, already in its currency
  def fund_amount(figure) = figure == "income_distributed" ? income_distributed : average_paid_in

  def counted?(filter, loan)
    case filter
    when "all" then true
    when "accruing" then stopped_on(loan).nil?
    when "non_accrual" then stopped_on(loan).present?
    when "overdue_30" then days_overdue(loan) >= 30
    # Day 90 is included
    when "overdue_90" then days_overdue(loan) >= 90
    when "floating" then floating?(loan)
    when "settled_after_default" then defaulted_on(loan).present? && !owed(loan).positive?
    end
  end

  # Why a loan is in or out, as a code and its facts. DebtRatioWorking puts it into words when shown, so its date reads
  # the way each reader's dates do
  # @return [Hash, nil] nil when there is nothing to explain
  def reason(filter, loan)
    days = days_overdue(loan) if filter.in?(%w[accruing overdue_30 overdue_90])
    case filter
    when "accruing"
      return { code: "non_accrual", on: stopped_on(loan).iso8601 } if stopped_on(loan)

      { code: "late_but_earning", days: } if days.positive?
    when "non_accrual" then stopped_on(loan) ? { code: "non_accrual", on: stopped_on(loan).iso8601 } : { code: "earning" }
    when "overdue_30", "overdue_90" then days.positive? ? { code: "overdue", days: } : { code: "not_overdue" }
    when "floating" then { code: "fixed_rate" } unless floating?(loan)
    when "settled_after_default" then { code: "not_settled" } unless counted?(filter, loan)
    end
  end

  # The borrower who owes the most, all their loans together; the lower id on a tie, so a rerun gives the same answer.
  # Loans whose exchange rate isn't known are left out here, but the ratio then can't be calculated anyway
  def largest_borrower_id
    return @largest_borrower_id if defined?(@largest_borrower_id)

    totals = covered("principal").group_by(&:portfolio_company_id).transform_values do |theirs|
      theirs.map { |loan| amount("principal", loan) }.grep_v(Missing).sum(0.to_d)
    end
    @largest_borrower_id = totals.min_by { |id, cents| [-cents, id] }&.first
  end

  private

  # ---------- Each figure of one loan, in the loan's own currency ----------

  def own_amount(figure, loan)
    case figure
    when "principal", "largest_borrower" then owed(loan)
    when "yearly_interest" then yearly_interest(loan)
    when "fair_value" then fair_value(loan)
    when "pik_interest" then quarter_dues(loan, scheduled: true).sum(0.to_d, &:pik)
    when "interest_income" then known_dues(loan, scheduled: true) { |due| due.interest + due.pik }
    when "dues_in_period" then known_dues(loan, &:total)
    when "received_on_dues" then quarter_dues(loan).sum(0.to_d) { |due| paid_on(due).select(&:cash?).sum(0.to_d, &:total) }
    when "written_off_net" then written_off_net(loan)
    when "principal_lent" then lent(loan, on)
    when "recovered" then recovered(loan)
    when "principal_at_default" then defaulted_on(loan) ? principal_on(loan, defaulted_on(loan)) : 0.to_d
    when "principal_years" then principal_years(loan)
    when "principal_spread" then floating?(loan) ? owed(loan) * (LoanTerms.number(interest_terms(loan)["spread_pct"]) || 0) / 100 : 0.to_d
    end
  end

  def in_fund_currency(own, loan)
    return own if own.is_a?(Missing)

    currencies.convert(own, loan.currency) || Missing.new("#{loan.currency} to #{fund.currency} rate")
  end

  def owed(loan) = (@owed ||= {})[loan.id] ||= principal_on(loan, on)

  # Lent, plus interest added to the loan, less principal received and written off by then. A payment settled before its
  # date has added its interest already
  def principal_on(loan, date)
    received = matches.fetch(loan.id, []).select { |match| match.received_on <= date }
    settled = received.to_set(&:due_id)
    added = dues.fetch(loan.id, []).select { |due| due.due_on <= date || settled.include?(due.id) }.sum(0.to_d, &:pik)
    # Repaid early, forgiven or swapped, less the interest a restructure added
    early = receipts.fetch(loan.id, []).select { |receipt| receipt.received_on <= date }.sum(0.to_d) { |receipt| receipt.early_principal - receipt.added }
    [lent(loan, date) + added - received.sum(0.to_d, &:principal) - early - loan.written_off_cents(on: date).to_d, 0.to_d].max
  end

  def lent(loan, date) = draws.fetch(loan.id, []).select { |drawn_on, _| drawn_on <= date }.sum(0.to_d, &:last)

  # Principal x the yearly rate in force, interest added to the loan (PIK) included
  def yearly_interest(loan)
    version = terms_of(loan) or return Missing.new("approved terms")
    return yearly_from_list(version) if version.uploaded?

    cash = floating?(loan) ? floating_rate(loan, version) : fixed_rate(loan)
    cash.is_a?(Missing) ? cash : owed(loan) * (cash + (LoanTerms.number(interest_terms(loan)["pik_rate_pct"]) || 0)) / 100
  end

  # The last step-up on or before the date
  def fixed_rate(loan)
    interest = interest_terms(loan)
    step = Array(interest["steps"]).rfind { |s| LoanTerms.date(s["from"]) <= on }
    rate = LoanTerms.number(step ? step["rate_pct"] : interest["rate_pct"])
    # All of the interest is added to the loan, so there is no cash rate
    rate ||= 0.to_d if LoanTerms.number(interest["pik_rate_pct"])
    rate || Missing.new("interest rate")
  end

  # The builder decides the reset, floor and cap, as it does for the payments
  def floating_rate(loan, version)
    benchmark = interest_terms(loan)["benchmark"]
    lines = LoanScheduleBuilder.call(terms: version.terms, rates: { benchmark => benchmark_rates.fetch(benchmark, []) }, today: on)
                               .select { |line| line.period_from <= on && line.period_to > line.period_from }
    # Past its maturity and still unpaid, a loan keeps its last period's rate
    line = lines.find { |l| l.period_to > on } || lines.last
    line&.rate_pct || Missing.new("#{benchmark} rate")
  end

  # A payment list has no rate: its interest for this period, as if it were earned for a year
  def yearly_from_list(version)
    begun = Array(version.terms["lines"]).select { |line| LoanTerms.date(line["period_from"]) <= on }
    line = begun.find { |l| LoanTerms.date(l["due_on"]) > on } || begun.last or return Missing.new("payment period")
    days = (LoanTerms.date(line["due_on"]) - LoanTerms.date(line["period_from"])).to_i
    days.positive? ? LoanTerms.cents(line["interest"]).to_d * 365 / days : Missing.new("payment period")
  end

  # Units held x the newest price the fund accepts, both by the date
  def fair_value(loan)
    price = prices[loan.investment_instrument_id]
    price ? units.fetch(loan.aggregate_portfolio_investment_id, 0).to_d * price : Missing.new("value")
  end

  # Payments that fell due from the start of the quarter to the date
  def quarter_dues(loan, scheduled: false)
    dues.fetch(loan.id, []).select { |due| due.due_on.between?(on.beginning_of_quarter, on) && (!scheduled || due.kind == "scheduled") }
  end

  # A payment still waiting for its benchmark has no amount yet, so the total isn't known
  def known_dues(loan, scheduled: false, &)
    list = quarter_dues(loan, scheduled:)
    return Missing.new("#{interest_terms(loan)['benchmark'] || 'benchmark'} rate") if list.any? { |due| due.state == "waiting_for_rate" }

    list.sum(0.to_d, &)
  end

  # Only money that came after the write-off lowers the loss. A settlement before it was principal, and is already
  # outside the amount written off
  def written_off_net(loan)
    back = receipts.fetch(loan.id, []).select { |receipt| receipt.kind == "recovery" }.sum(0.to_d, &:gross)
    [loan.written_off_cents(on:).to_d + forgiven(loan) - back, 0.to_d].max
  end

  # Principal forgiven in a restructure is lost like principal written off. Swapped principal isn't: the fund has the shares
  def forgiven(loan)
    matches.fetch(loan.id, []).select { |match| match.kind == "forgiven" }.sum(0.to_d, &:principal) +
      receipts.fetch(loan.id, []).select { |receipt| receipt.kind == "forgiven" }.sum(0.to_d, &:early_principal)
  end

  def recovered(loan)
    since = defaulted_on(loan) or return 0.to_d
    matches.fetch(loan.id, []).select { |match| match.cash? && match.received_on >= since }.sum(0.to_d, &:principal) +
      receipts.fetch(loan.id, []).select { |receipt| receipt.cash? && receipt.received_on >= since }.sum(0.to_d, &:early_principal)
  end

  # Principal x years until it is due, late principal counting as 0 years. The payments carry interest not yet added to
  # the loan too, so their average is applied to what is owed today
  def principal_years(loan)
    left = dues.fetch(loan.id, []).reject { |due| due.state == "written_off" }.filter_map do |due|
      unpaid = due.principal - paid_on(due).sum(0.to_d, &:principal)
      [unpaid, [(due.due_on - on).to_i, 0].max] if unpaid.positive?
    end
    total = left.sum(0.to_d, &:first)
    return Missing.new("repayment dates") unless total.positive?

    owed(loan) * left.sum(0.to_d) { |unpaid, days| unpaid * days } / total / 365
  end

  # ---------- How a loan stands on the date ----------

  # Since when it earns no interest in the books, or nil
  def stopped_on(loan) = loan.non_accrual_periods.find { |from, to| from <= on && (to.nil? || on < to) }&.first

  # The last default approved by the date, whether or not it was cured since
  def defaulted_on(loan) = loan.non_accrual_periods.map(&:first).select { |from| from <= on }.max

  # From the oldest payment not fully paid by the date. Due that day is not late (E24)
  def days_overdue(loan)
    (@days_overdue ||= {})[loan.id] ||= begin
      oldest = dues.fetch(loan.id, []).select { |due| due.due_on < on && due.state != "waiting_for_rate" && due.total > paid_on(due).sum(0.to_d, &:total) }.map(&:due_on).min
      oldest ? (on - oldest).to_i : 0
    end
  end

  def floating?(loan) = interest_terms(loan)["type"] == "floating"

  # In force on the date. Not simply the active version: a change approved for a later date is active already
  def terms_of(loan)
    list = versions.fetch(loan.investment_instrument_id, [])
    list.rfind { |version| version.effective_from.nil? || version.effective_from <= on } || list.first
  end

  def interest_terms(loan) = terms_of(loan)&.terms.to_h["interest"].to_h

  # What was received by the date against one payment
  def paid_on(due) = (@paid_by_due ||= matches.values.flatten.group_by(&:due_id)).fetch(due.id, [])

  # ---------- The fund's own figures ----------

  # Income only: principal handed back is not a yield
  def income_distributed
    CapitalDistributionPayment.where(fund_id: fund.id, completed: true, payment_date: ((on << MONTHS) + 1)..on).sum(:income_cents).to_d
  end

  # The paid-in total at each of the last 12 month-ends, averaged. A younger fund counts the month-ends since its first
  # payment, so months before it existed don't pull the average down
  def average_paid_in
    # As the fund's own DPI and TVPI count it: verified calls, by payment date
    paid = FundPortfolioCalcs.new(fund, on).collected_remittances.unscope(:order).group(:payment_date).sum(:collected_amount_cents)
    ends = (0..MONTHS).map { |n| (on.beginning_of_month << n).end_of_month }.select { |day| day <= on }.first(MONTHS)
    ends = ends.select { |day| paid.any? { |paid_on, _| paid_on <= day } }
    return 0.to_d if ends.empty?

    ends.sum(0.to_d) { |day| paid.sum(0.to_d) { |paid_on, cents| paid_on <= day ? cents.to_d : 0.to_d } } / ends.size
  end

  # ---------- One read per table ----------

  def all_loans
    @all_loans ||= begin
      list = @given || Loan.where(fund_id: fund.id).order(:borrower_name, :id).to_a
      # Loan#non_accrual_periods and #written_off_cents read these
      ActiveRecord::Associations::Preloader.new(records: list, associations: :loan_credit_decisions).call if list.any?
      list
    end
  end

  # { loan id => [[date, cents], …] }
  def draws
    @draws ||= LoanDraw.where(loan_id: all_loans.map(&:id), drawn_on: ..on).pluck(:loan_id, :drawn_on, :amount_cents)
                       .group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
  end

  def dues
    @dues ||= LoanDue.live.where(loan_id: loans.map(&:id))
                     .pluck(:id, :loan_id, :kind, :state, :due_on, :interest_cents, :principal_cents, :fee_cents, :pik_cents)
                     .map { |row| Due.new(*row) }.group_by(&:loan_id)
  end

  def receipts = money_in.first

  def matches = money_in.last

  # Receipts by the date, each with the payments it settled, in one query. A receipt comes once per payment settled
  def money_in
    @money_in ||= begin
      rows = LoanReceipt.live.where(loan_id: loans.map(&:id), received_on: ..on).left_joins(:loan_receipt_matches)
                        .pluck(:id, :loan_id, :received_on, :kind, :cash_cents, :tax_cents, :early_principal_cents, :added_principal_cents,
                               "loan_receipt_matches.loan_due_id", "loan_receipt_matches.fee_cents", "loan_receipt_matches.interest_cents", "loan_receipt_matches.principal_cents")
      once = rows.uniq(&:first).map { |id, loan_id, received_on, kind, cash, tax, early, added| Receipt.new(id, loan_id, received_on, kind, cash + tax, early, added) }
      # Columns of the joined table arrive as the database sends them, so they are made exact here
      settled = rows.filter_map { |row| Match.new(row[1], row[8], row[2], row[3], *row.last(3).map(&:to_d)) if row[8] }
      [once.group_by(&:loan_id), settled.group_by(&:loan_id)]
    end
  end

  # Approved versions only, oldest first
  def versions
    @versions ||= LoanTermsVersion.where(investment_instrument_id: loans.map(&:investment_instrument_id), status: %w[active superseded])
                                  .order(:version_no).group_by(&:investment_instrument_id)
  end

  # { benchmark => [[date, pct], …] }, for every floating loan at once
  def benchmark_rates
    @benchmark_rates ||= BenchmarkRate.where(entity_id: fund.entity_id, benchmark: loans.filter_map { |loan| interest_terms(loan)["benchmark"] }.uniq, rate_on: ..on)
                                      .order(:rate_on).pluck(:benchmark, :rate_on, :rate_pct)
                                      .group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
  end

  # { holding id => units }. A sale has minus units
  def units
    @units ||= PortfolioInvestment.where(aggregate_portfolio_investment_id: loans.filter_map(&:aggregate_portfolio_investment_id), investment_date: ..on)
                                  .unscope(:order).group(:aggregate_portfolio_investment_id).sum(:quantity)
  end

  # { instrument id => price per unit }: PriceResolver's choice, for every loan in one query. Newest first, and on one
  # date manual, then market, then cost
  def prices
    @prices ||= begin
      ranked = Valuation.where(investment_instrument_id: loans.map(&:investment_instrument_id), owner_type: "Investor", owner_id: loans.map(&:portfolio_company_id),
                               valuation_date: ..on, source: SourcePolicy.for(fund).price_sources)
                        .unscope(:order).select("valuations.investment_instrument_id", "valuations.per_share_value_cents",
                                                Arel.sql("ROW_NUMBER() OVER (PARTITION BY valuations.investment_instrument_id ORDER BY valuations.valuation_date DESC, " \
                                                         "#{PriceResolver::SOURCE_RANK_SQL}, valuations.id DESC) AS price_rank"))
      Valuation.unscoped.from(ranked, :valuations).where("valuations.price_rank = 1").pluck(:investment_instrument_id, :per_share_value_cents).to_h
    end
  end

  def currencies = @currencies ||= LoanFundCurrency.new(fund, on:)
end
