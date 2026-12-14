# ⑤ The recipes: turns CapHive's own records (and approved manual journals) into legs on the fund's system accounts,
# summed at each cut-off date. Nothing is stored (design D1). One grouped query per recipe — the large tables
# (capital_remittances, capital_remittance_payments, capital_distribution_payments) are only ever summed in SQL
# (CLAUDE.md large-table hygiene). Records dated before go-live never count (D4: the opening journal stands in).
#
# balances(context, cut_offs:) → { account_id => { cut_off_key => cents } }, cut_offs e.g.
#   { "end" => 30 Jun 2026, "opening" => 31 Mar 2026, "ytd_opening" => 31 Mar 2026 }
#
# Recipes (natural sign; every recipe balances by construction):
#   Calls         Drawdown receivable +call · Contributions +call (or +(call − fee) · Fee payable +fee)    H16, E36, E37
#                 Other Fees: Drawdown receivable +other · Other fees collected +other                       E79
#   Collections   Bank +paid · Drawdown receivable −paid                                                     H16, E35
#   Distributions Distributions −gross · Bank −net · TDS payable +tax · Contributions +reinvested ·
#                 Fee payable +(gross − net − tax − reinvested)                                              E38, E39
#   Trades        buy: Investments at cost +amount · Bank −amount (a stock conversion's new row is not a buy, E80)
#                 sale: Bank +proceeds · Investments at cost −cost sold · Realised gain +(proceeds − cost) (D12) E45, E46
#   Holdings      FV adjustment and Change in unrealised gain both move by Δ(fair value − remaining cost)   (D13) E46, E47
#   Journals      approved lines as typed (the opening journal on the go-live eve included)                  H9
#   Splits        part of a recipe line moves to the account the fund picked (FundLedgerSplitter)            H30–H33
# Worked examples H7–H9, H16, E35–E39, E45–E47 — openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2
class FundLedgerLegDeriver
  # Raised with the recipe's name so a failed statements run says which part of the ledger broke
  class RecipeError < StandardError; end

  # Holding values are the expensive part (fmv_on_date per holding); cached per fund, date and data version
  HOLDINGS_CACHE_TTL = 1.hour

  def self.balances(context, cut_offs:)
    new(context, cut_offs).balances
  end

  def initialize(context, cut_offs)
    @context = context
    @fund = context.fund
    @cut_offs = cut_offs
    @balances = Hash.new { |h, k| h[k] = cut_offs.keys.index_with { 0.to_d } }
  end

  def balances
    recipe(:calls) { calls }
    recipe(:collections) { collections }
    recipe(:distributions) { distributions }
    recipe(:trades) { trades }
    recipe(:holdings) { holdings }
    recipe(:journals) { journals }
    recipe(:splits) { splits }
    @balances.to_h
  end

  # Transactions page (H23 / E65): the holdings' change in fair value minus cost between two dates — the valuation
  # transaction (Fair value adjustment ↔ Change in unrealised gain) the ledger works out as one change (D13)
  def self.unrealised_change(context, from:, to:)
    deriver = new(context, {})
    deriver.unrealised_at(to) - deriver.unrealised_at(from)
  end

  # Σ (fair value − remaining cost) of the fund's holdings at a date (public for unrealised_change)
  def unrealised_at(date)
    Rails.cache.fetch(["fund_ledger_unrealised", @fund.id, date.iso8601, holdings_version], expires_in: HOLDINGS_CACHE_TTL) do
      # Holdings with something bought by the date, in one query (not one exists? per holding); the others have no value yet
      bought = PortfolioInvestment.where(fund_id: @fund.id, investment_date: ..date).distinct.pluck(:aggregate_portfolio_investment_id)
      holdings = AggregatePortfolioInvestment.where(id: bought).includes(:fund, :portfolio_company, :investment_instrument).to_a
      # Every holding's bought / converted / sold quantities at the date in three grouped queries (the batch
      # FundPortfolioCalcs uses), instead of as_of reading its own four per holding; same figures
      quantity_parts = AggregatePortfolioInvestment.net_quantity_parts_by_id(holdings, date)
      holdings.sum do |holding|
        # E91: bought but not valued yet (e.g. bought mid-quarter, first valued at quarter end) — carried at cost, so no
        # paper gain or loss; the statements warn (FundLedgerWarnings fl_unvalued_holdings)
        next 0.to_d unless holding.accepted_valuation_on(date)

        holding.as_of(date, quantity_parts: quantity_parts[holding.id]).unrealized_gain_cents.to_d
      end
    end
  end

  private

  def recipe(name)
    yield
  rescue StandardError => e
    raise RecipeError, "Fund ledger (#{name.to_s.humanize}): #{e.message}"
  end

  def go_live = @context.go_live_date

  def last_date = @cut_offs.values.max

  # Adds sign × sums[key] to the system account's account (one the fund doesn't have is skipped: the switch-on
  # check requires every system account a recipe needs, so this only happens for amounts that are zero)
  def add(kind, sums, sign = 1)
    account_id = @context.system_account_id(kind)
    return if account_id.nil?

    sums.each { |key, cents| @balances[account_id][key] += sign * cents.to_d }
  end

  # One row of conditional sums: for each column and cut-off, SUM(column) over rows dated on or before the cut-off.
  # Column and date-column names are constants of this class ("table.column"), turned into Arel attributes; dates are
  # bound by Arel — no SQL is built by string interpolation (design Security item 5).
  # Returns { column => { cut_off_key => cents } }
  def sums(scope, date_column, columns)
    date_attr = arel_column(date_column)
    selects = columns.flat_map { |column| @cut_offs.values.map { |date| conditional_sum(date_attr, arel_column(column), date) } }
    values = Array(scope.unscope(:order).pick(*selects))
    columns.each_with_index.to_h do |column, i|
      [column, @cut_offs.keys.each_with_index.to_h { |key, j| [key, values[(i * @cut_offs.size) + j].to_d] }]
    end
  end

  def arel_column(qualified)
    table, column = qualified.split(".", 2)
    Arel::Table.new(table)[column]
  end

  # COALESCE(SUM(CASE WHEN date <= cut-off THEN column ELSE 0 END), 0)
  def conditional_sum(date_attr, column_attr, date)
    case_node = Arel::Nodes::Case.new.when(date_attr.lteq(date)).then(column_attr).else(0)
    Arel::Nodes::NamedFunction.new("COALESCE", [Arel::Nodes::Sum.new([case_node]), Arel::Nodes.build_quoted(0)])
  end

  def combine(*parts, &)
    @cut_offs.keys.index_with { |key| yield(*parts.map { |p| p[key] }) }
  end

  # H16 / E36 / E37: the call is owed from its due date
  def calls
    scope = CapitalRemittance.joins(:capital_call)
                             .where(fund_id: @fund.id, capital_calls: { deleted_at: nil, due_date: go_live..last_date })
    s = sums(scope, "capital_calls.due_date",
             %w[capital_remittances.call_amount_cents capital_remittances.capital_fee_cents capital_remittances.other_fee_cents])
    called = s["capital_remittances.call_amount_cents"]
    fee = s["capital_remittances.capital_fee_cents"]
    other = s["capital_remittances.other_fee_cents"]
    add("drawdown_receivable", called)
    # E79: Other Fees are charged on top of the call — owed by investors from the due date, held in Other fees
    # collected until paid onward (or split to the fund's own income account, H30)
    add("drawdown_receivable", other)
    add("other_fees", other)
    if @context.fee_treatment == "manager"
      # E37: the fee part was collected for the manager — owed to them, not investors' capital
      add("contributions", combine(called, fee) { |c, f| c - f })
      add("fee_payable", fee)
    else
      # E36: the whole called amount is a contribution
      add("contributions", called)
    end
  end

  # H16 / E35: cash arrives on the payment date; a payment after the end date isn't in this period
  def collections
    # Review #6: only payments of live remittances of live calls (as the Calls recipe and the drill-down)
    scope = CapitalRemittancePayment.joins(capital_remittance: :capital_call)
                                    .where(fund_id: @fund.id, payment_date: go_live..last_date,
                                           capital_remittances: { deleted_at: nil }, capital_calls: { deleted_at: nil })
    paid = sums(scope, "capital_remittance_payments.payment_date", %w[capital_remittance_payments.amount_cents])
           .values.first
    add("bank", paid)
    add("drawdown_receivable", paid, -1)
  end

  # E38 / E39: only completed payments; the residual after net, tax and reinvestment is other deductions (LLD spike)
  def distributions
    scope = CapitalDistributionPayment.joins(:capital_distribution)
                                      .where(fund_id: @fund.id, completed: true, payment_date: go_live..last_date,
                                             capital_distributions: { deleted_at: nil })
    cols = %w[gross_payable_cents net_payable_cents tax_with_fees_cents reinvestment_with_fees_cents].map { |c| "capital_distribution_payments.#{c}" }
    s = sums(scope, "capital_distribution_payments.payment_date", cols)
    gross, net, tax, reinvested = cols.map { |c| s[c] }
    add("distributions", gross, -1)
    add("bank", net, -1)
    add("tds_payable", tax)
    add("contributions", reinvested)
    add("fee_payable", combine(gross, net, tax, reinvested) { |g, n, t, r| g - n - t - r })
  end

  # E45 / E46: buys and sales on the investment date; realised gain is computed, never read (D12)
  def trades
    # E80: a stock conversion's new row carries the converted cost, not new money — never a second purchase
    base = PortfolioInvestment.where(fund_id: @fund.id, investment_date: go_live..last_date, conversion_date: nil)
    bought = sums(base.where("portfolio_investments.quantity > 0"), "portfolio_investments.investment_date",
                  %w[portfolio_investments.amount_cents]).values.first
    sold = sums(base.where("portfolio_investments.quantity < 0"), "portfolio_investments.investment_date",
                %w[portfolio_investments.amount_cents portfolio_investments.cost_of_sold_cents])
    proceeds = sold["portfolio_investments.amount_cents"]
    # cost_of_sold_cents is stored negative (LLD spike)
    cost_sold = sold["portfolio_investments.cost_of_sold_cents"].transform_values(&:abs)
    add("investments_cost", bought)
    add("bank", bought, -1)
    add("bank", proceeds)
    add("investments_cost", cost_sold, -1)
    add("realised_gain", combine(proceeds, cost_sold) { |p, c| p - c })
  end

  # E46 / E47: FV adjustment = Σ (fair value − remaining cost) of the holdings; its change since the go-live eve is
  # the change in unrealised gain. A sold holding leaves the sum, so its earlier paper gain reverses exactly once (D13)
  def holdings
    return unless @context.system_account_id("fv_adjustment")

    base_value = unrealised_at(@context.base_date)
    change = @cut_offs.transform_values { |date| unrealised_at(date) - base_value }
    add("fv_adjustment", change)
    add("unrealised_gain", change)
  end

  # Changes to this fund's holdings or to the valuations of the instruments it holds bump the cache key — not a
  # valuation anywhere else in the company (before: any valuation of the entity reset every fund's cache)
  def holdings_version
    @holdings_version ||= begin
      instruments = AggregatePortfolioInvestment.where(fund_id: @fund.id).select(:investment_instrument_id)
      [PortfolioInvestment.unscoped.where(fund_id: @fund.id).maximum(:updated_at),
       Valuation.unscoped.where(investment_instrument_id: instruments).maximum(:updated_at)].map { |t| t&.to_i }.join("-")
    end
  end

  # H30–H33: the fund's splits move part of a recipe line to the account the fund picked — the line's system account
  # gives up exactly what the split's account takes (FundLedgerSplitter), from the transaction's date on
  def splits
    FundLedgerSplitter.new(@context, from: go_live, to: last_date).carves.each do |carve|
      parent_id = @context.system_account_id(carve.parent_kind)
      @cut_offs.each do |key, date|
        next if carve.date > date

        @balances[parent_id][key] += carve.parent_delta if parent_id
        @balances[carve.account_id][key] += carve.amount_cents
      end
    end
  end

  # H9: approved lines only, from the go-live eve (the opening balance) to the last cut-off
  def journals
    scope = FundLedgerJournalLine.joins(:journal)
                                 .where(fund_ledger_journals: { fund_id: @fund.id, status: "approved",
                                                                journal_date: @context.base_date..last_date })
    date_attr = arel_column("fund_ledger_journals.journal_date")
    amount_attr = arel_column("fund_ledger_journal_lines.amount_cents")
    selects = @cut_offs.values.map { |date| conditional_sum(date_attr, amount_attr, date) }
    scope.group(:financial_statement_account_id).pluck(:financial_statement_account_id, *selects).each do |account_id, *values|
      @cut_offs.keys.each_with_index { |key, i| @balances[account_id][key] += values[i].to_d }
    end
  end
end
