# ⑦ Works out one period of a fund's loans: each loan's figures, what blocks the close, what to look at, and the journal it
# would post. Saves nothing, and running it again gives the same answer, so the approver's figures can be compared with
# the ones that were sent.
#
# Income and receivable are LoanIncomeStatement's, the same as the loan's Income tab, never worked out a second time:
#   income     = fell due + earned to the period's end − earned to the end of the period before
#   receivable = receivable before + income − received − interest added to the loan (PIK, or by a restructure)
# A discount is shown in a column of its own, so the rest ties to the Income tab.
# Worked examples H63, H65, H66, E57–E61, X38, X42 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanCloseBuilder
  # Amounts in the loan's currency, except receivable_fund and `lines`. units — of the holding, on the last day.
  # due, received_of_due — payments due in the period, and what of them had come in by its end
  Row = Struct.new(:loan, :outstanding, :fell_due, :accrued, :accrued_before, :opening, :received, :income, :discount, :unpaid, :receivable,
                   :value, :value_typed, :rate, :receivable_fund, :due, :received_of_due, :units, :lines, keyword_init: true) do
    # As saved in loan_period_figures
    def attributes
      { outstanding_cents: outstanding, fell_due_cents: fell_due, accrued_cents: accrued, accrued_before_cents: accrued_before, opening_cents: opening, received_cents: received,
        income_cents: income, discount_cents: discount, unpaid_cents: unpaid, receivable_cents: receivable, value_cents: value, value_typed:, exchange_rate: rate,
        receivable_fund_cents: receivable_fund }
    end

    # Nothing owed, earned or received: a loan repaid earlier
    def empty? = [outstanding, opening, received, income, discount, receivable, due].all?(&:zero?)
  end
  # action: { label:, path: } where it can be fixed
  Problem = Struct.new(:text, :action, keyword_init: true)
  Result = Struct.new(:rows, :blockers, :warnings, :lines, :ledger, keyword_init: true) do
    def ok? = blockers.empty?
  end

  # @param values [Hash{Integer => Numeric}] loan id => value in cents typed with the close
  def self.call(fund, from:, to:, values: {}, on: Time.zone.today) = new(fund, from, to, values, on).call

  # For a saved close, with the values typed for it
  def self.for(close)
    call(close.fund, from: close.period_from, to: close.period_to, values: close.loan_period_figures.select(&:value_typed).to_h { |f| [f.loan_id, f.value_cents] })
  end

  def initialize(fund, from, to, values, on)
    @fund = fund
    @from = from
    @to = to
    @values = values
    @on = on
    @records = LoanRecords.for(fund, to:)
    @blockers = []
    @warnings = []
  end

  def call
    check_period
    rows = @records.loans.filter_map { |loan| row(loan) }
    check_values(rows)
    check_decisions
    lines = rows.each_with_object(Hash.new(0.to_d)) { |row, sum| row.lines.each { |key, cents| sum[key] += cents } }.reject { |_, cents| cents.zero? }
    ledger = LoanJournalBuilder.on?(@fund, @to)
    check_ledger(lines) if ledger
    check_first(rows) if ledger
    check_typed_entry
    Result.new(rows:, blockers: @blockers, warnings: @warnings, lines: ledger ? lines : {}, ledger:)
  end

  private

  def block(text, label = nil, path = nil) = @blockers << Problem.new(text:, action: path && { label:, path: })

  def warn_of(text, label = nil, path = nil) = @warnings << Problem.new(text:, action: path && { label:, path: })

  # ---------- The figures of one loan ----------

  def row(loan)
    result = @records.statement(loan, from: @from, to: @to)
    check_statement(loan, result)
    total = result.total
    accrued = total.accrued
    accrued_before = @records.accrued(loan, @from - 1)
    # H55: what a default takes back comes off the income of its month, and so does counted interest that was forgiven
    income = total.earned - total.reversed - total.forgiven
    uplift = uplift_moves(loan)
    cash = @records.cash(loan, @from, @to)
    figures = Row.new(loan:, outstanding: result.principal.closing, fell_due: income - accrued + accrued_before, accrued:, accrued_before:, opening: total.opening,
                      received: total.received, income:, discount: uplift.income, unpaid: total.unpaid_income, receivable: total.closing,
                      value: @values[loan.id]&.to_d || price(loan), value_typed: @values.key?(loan.id), rate: rate(loan), due: cash.due, received_of_due: cash.received,
                      units: units_of(loan))
    check_opening(figures)
    figures.receivable_fund = in_fund(figures.receivable, figures.rate)
    figures.lines = journal_lines(figures, uplift)
    figures unless figures.empty?
  end

  def check_statement(loan, result)
    name = loan.borrower_name
    if (due = result.waiting)
      benchmark = loan.active_version&.terms&.dig("interest", "benchmark")
      block("#{name} needs the #{benchmark || 'benchmark'} rate of #{I18n.l(due.period_from)}", "Record rate",
            routes.fund_benchmark_rates_path(@fund, { benchmark:, rate_on: due.period_from.iso8601 }.compact))
    end
    block("The income of #{name} doesn't add up, and this has been reported. The period can't be closed until it is put right", "Open loan", income_path(loan)) unless result.balanced
    block("There is no #{loan.currency} to #{@fund.currency} exchange rate for #{I18n.l(@to)}, needed for #{name}") if rate(loan).nil?
  end

  # Something dated in a closed period changed all the same. Closing on top of it would hide the difference
  def check_opening(row)
    saved = previous[row.loan.id]&.first
    # A cent or two is only rounding, when a payment was worked out again after a draw or an early repayment
    return if saved.nil? || (saved - row.opening).abs <= 5

    money = ->(cents) { FundLedgerFormat.money(cents, row.loan.currency) }
    block("Interest receivable of #{row.loan.borrower_name} was #{money.call(saved)} when the period before was closed, and is now worked out as #{money.call(row.opening)}. " \
          "Reopen that period first", "Open that period", routes.fund_loan_period_closes_path(@fund, period_to: (@from - 1).iso8601))
  end

  def uplift_moves(loan)
    LoanUplift.new(loan, @records, since: first_day).moves(@from, @to)
  end

  # Amounts are income from the first period the fund ever closed
  def first_day = @first_day ||= [LoanPeriodClose.first_day(@fund.id), @from].compact.min

  # What this loan adds to the journal, in the fund's currency. Receipts have their own journals, so what they took off the
  # receivable is put back here; the change that is left and isn't income is interest that joined the principal, or the exchange
  # rate: both are already in the holding's unrealised gain
  def journal_lines(row, uplift)
    before = previous[row.loan.id]&.last || in_fund(row.opening, row.rate)
    received = @records.receipts(row.loan).select { |receipt| receipt.received_on.between?(@from, @to) }
                       .sum(0.to_d) { |receipt| (LoanInterestDistribution.income_of(receipt) * (receipt.exchange_rate || 1)).round }
    receivable = row.receivable_fund - before + received
    income = in_fund(row.income + row.discount, row.rate)
    # H68: discount and PIK given back by principal that no receipt's journal has moved yet
    moved = @records.receipts(row.loan).select { |receipt| receipt.received_on.between?(@from, @to) }.sum(0.to_d, &:uplift_cents)
    back = in_fund(uplift.given_back - moved, row.rate)
    { receivable:, income:, unrealised: receivable - income + back, realised: -back }
  end

  def in_fund(cents, rate) = (cents.to_d * (rate || 0)).round

  # { loan id => [receivable in its own currency, and in the fund's] } as the last close saved them
  def previous
    @previous ||= begin
      last = LoanPeriodClose.locked.where(fund_id: @fund.id, period_to: @from - 1).first
      last ? last.loan_period_figures.pluck(:loan_id, :receivable_cents, :receivable_fund_cents).to_h { |id, own, fund| [id, [own, fund]] } : {}
    end
  end

  # The day's own rate, one lookup per currency; nil when there is none
  def rate(loan) = loan.currency == @fund.currency ? 1.to_d : (@rates ||= {}).fetch(loan.currency) { |code| @rates[code] = rate_of(code) }

  def rate_of(currency)
    FxRateResolver.lookup(entity_id: @fund.entity_id, from: currency, to: @fund.currency, as_of: @to, policy: SourcePolicy.for(@fund), store: false)&.rate&.to_d
  end

  # ---------- What the holdings are worth ----------

  # In the loan's currency, from an accepted price dated in the period. An older one was for an earlier close
  def price(loan)
    cents = prices[loan.investment_instrument_id]
    (units_of(loan) * cents).round(2) if cents
  end

  def units_of(loan)
    @units ||= PortfolioInvestment.where(aggregate_portfolio_investment_id: @records.loans.filter_map(&:aggregate_portfolio_investment_id), investment_date: ..@to)
                                  .unscope(:order).group(:aggregate_portfolio_investment_id).sum(:quantity)
    @units.fetch(loan.aggregate_portfolio_investment_id, 0).to_d
  end

  # { instrument id => price of a unit }: the same choice as PriceResolver, for every loan in one query
  def prices
    @prices ||= begin
      ranked = Valuation.where(investment_instrument_id: @records.loans.map(&:investment_instrument_id), owner_type: "Investor", owner_id: @records.loans.map(&:portfolio_company_id),
                               valuation_date: @from..@to, source: SourcePolicy.for(@fund).price_sources)
                        .unscope(:order).select("valuations.investment_instrument_id", "valuations.per_share_value_cents",
                                                Arel.sql("ROW_NUMBER() OVER (PARTITION BY valuations.investment_instrument_id ORDER BY valuations.valuation_date DESC, " \
                                                         "#{PriceResolver::SOURCE_RANK_SQL}, valuations.id DESC) AS price_rank"))
      Valuation.unscoped.from(ranked, :valuations).where("valuations.price_rank = 1").pluck(:investment_instrument_id, :per_share_value_cents).to_h.transform_values(&:to_d)
    end
  end

  # ---------- What blocks the close ----------

  def check_period
    block("#{label} ends on #{I18n.l(@to)}, so it can't be closed yet") if @to > @on
    last = LoanPeriodClose.latest(@fund.id)
    return if last.nil? || @from == last.period_to + 1

    if @from <= last.period_to
      block("#{label} is already closed")
    else
      missing = LoanPeriods.after(last, LoanSetting.for(@fund))
      block("Close #{LoanPeriodClose.label(missing.first, missing.last)} first", "Open that period", routes.fund_loan_period_closes_path(@fund, period_to: missing.last.iso8601))
    end
  end

  # X38: every loan still owed has a value dated in the period
  def check_values(rows)
    rows.select { |row| row.value.nil? && row.outstanding.positive? }.each do |row|
      block("#{row.loan.borrower_name} needs a value", "Enter value", routes.values_fund_loan_period_closes_path(@fund, period_to: @to.iso8601))
    end
  end

  # Anything still waiting that would change the period: a credit decision, or new terms
  def check_decisions
    loans = @records.loans.index_by(&:id)
    loans.each_value do |loan|
      loan.loan_credit_decisions.select { |decision| decision.requested? && decision.effective_on <= @to }.each do |decision|
        block("#{decision.label} for #{loan.borrower_name}, from #{I18n.l(decision.effective_on)}, is waiting for approval", "Review", routes.loan_path(loan, tab: "credit-tab"))
      end
      loan.versions.select { |version| version.submitted? && version.version_no > 1 && version.effective_from && version.effective_from <= @to }.each do |version|
        block("Changed terms for #{loan.borrower_name}, from #{I18n.l(version.effective_from)}, are waiting for approval", "Review terms", routes.loan_path(loan))
      end
    end
  end

  # X42, and accounts only the fund can choose
  def check_ledger(lines)
    locked = FinancialStatement.locked.where(fund_id: @fund.id, end_date: @to..).order(:end_date).first
    block("Unlock the #{LoanPeriodClose.label(locked.start_date, locked.end_date)} statement first", "Open statement", routes.financial_statement_path(locked)) if locked
    missing = LoanLedgerAccounts.new(@fund).missing(lines.keys)
    block("Choose the fund's #{missing.to_sentence} #{'account'.pluralize(missing.size)} in the ledger set-up", "Open ledger", routes.fund_ledger_setting_path(fund_id: @fund.id)) if missing.any?
    behind = LoanJournalBuilder.receipts_behind(@fund, @from, @to)
    return if behind.empty?

    count = behind.values.sum
    warn_of("#{count} #{'receipt'.pluralize(count)} of this period #{count == 1 ? 'has' : 'have'} no approved journal, so the ledger's interest receivable stays too high until " \
            "#{count == 1 ? 'it is' : 'they are'} approved", "Open journals", routes.fund_ledger_journals_path(fund_id: @fund.id, view: "all"))
  end

  # What was receivable before the first close was never posted, but later receipts will take it off the ledger's balance
  def check_first(rows)
    before = rows.sum { |row| in_fund(row.opening, row.rate) }
    return if before.zero? || LoanPeriodClose.locked.exists?(fund_id: @fund.id)

    warn_of("#{FundLedgerFormat.money(before, @fund.currency)} of interest was already receivable on #{I18n.l(@from - 1)}. This close doesn't post it, so the ledger needs it " \
            "in the opening balance or in a journal of its own", "Open journals", routes.fund_ledger_journals_path(fund_id: @fund.id, view: "all"))
  end

  # E59: loan interest typed by hand as well would be counted twice in the fund's value
  def check_typed_entry
    entry = @fund.fund_account_entries.where(name: "Net Current Assets", reporting_date: ..@to).order(reporting_date: :asc).last
    return if entry.nil? || entry.amount_cents.to_d.zero?

    warn_of("The fund has a Net Current Assets entry of #{FundLedgerFormat.money(entry.amount_cents, @fund.currency)}, dated #{I18n.l(entry.reporting_date)}. " \
            "Once this period is closed, loan interest is added to the fund's value by itself. If that entry includes loan interest, take it out, or it counts twice",
            "Open entry", routes.account_entry_path(entry))
  end

  def label = LoanPeriodClose.label(@from, @to)

  def income_path(loan) = routes.loan_path(loan, tab: "income-tab")

  def routes = Rails.application.routes.url_helpers
end
