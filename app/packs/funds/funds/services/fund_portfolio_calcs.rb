class FundPortfolioCalcs < FundRatioCalcs
  attr_accessor :portfolio_company_irr_map, :portfolio_company_metrics_map, :api_irr_map

  delegate :ratio_formulas, to: :@fund

  def initialize(fund, end_date, synthetic_investments: [])
    @fund  = fund
    @model = fund # FundRatioCalcs delegates portfolio_investments/aggregate_portfolio_investments to :model
    @end_date = end_date
    @synthetic_investments = synthetic_investments
    super()
  end

  def ratio_formula_level
    "Fund"
  end

  def total_investment_costs_cents
    # FP-G11: the cost of what the fund still holds, in one grouped read. It used to run AggregatePortfolioInvestment#as_of
    # for every holding (about 8 queries each, plus 2 per sell) only to read cost_of_remaining_cents, which as_of works out as
    # bought amount + cost of sold + transferred amount over the holding's investments up to the end date
    # (aggregate_portfolio_investment.rb as_of: buys are quantity > 0, "sells" everything else). Same rows
    # (the holding's own, `before(end_date)`, default proforma scope), same three sums, added across the holdings.
    holdings = @fund.aggregate_portfolio_investments.unscope(:order).select(:id)
    rows = PortfolioInvestment.before(@end_date).where(aggregate_portfolio_investment_id: holdings).unscope(:order)
    count, bought, cost_of_sold, transferred = rows.pick(
      Arel.sql("COUNT(*)"),
      Arel.sql("COALESCE(SUM(CASE WHEN quantity > 0 THEN amount_cents ELSE 0 END), 0)"),
      Arel.sql("COALESCE(SUM(CASE WHEN quantity > 0 THEN 0 ELSE cost_of_sold_cents END), 0)"),
      Arel.sql("COALESCE(SUM(CASE WHEN quantity > 0 THEN transfer_amount_cents ELSE 0 END), 0)")
    )
    # Review finding 3: a fund with no holdings costs the Integer 0, as the per-holding loop's `ticc = 0` did (the cast
    # sums below would give BigDecimal 0.0)
    return 0 if count.zero?

    # Review finding 2: the per-holding as_of RAISED on these rows (and the ratio job failed); SUM would count them
    # silently, so they are detected here, in one cheap read, and raise the same kind of error
    raise_on_unreadable_investments(rows)
    # Cast to the columns' type, as the per-record sums had (decimal), then added
    [["amount_cents", bought], ["cost_of_sold_cents", cost_of_sold], ["transfer_amount_cents", transferred]]
      .sum { |column, value| PortfolioInvestment.type_for_attribute(column).cast(value) }
  end

  def fmv_cents
    @fmv_cents ||= fmv_on_date
  end

  def total_investment_sold_cents
    @total_investment_sold_cents ||= PortfolioInvestment.total_investment_sold_cents(@fund, @end_date)
  end

  # FP-G8: the payments the fund's distributions (DPI, TVPI) count: completed, dated on or before the end date
  # @return [ActiveRecord::Relation<CapitalDistributionPayment>]
  def completed_distribution_payments
    @fund.capital_distribution_payments.completed.where(payment_date: ..@end_date)
  end

  # FP-G8: the entry one of the fund's value lines (Cash In Hand, Net Current Assets, Estimated Carry) is read from:
  # the fund's latest entry of that name on or before the end date
  # @return [AccountEntry, nil]
  def value_entry(name)
    value_entry_scope(name).where(reporting_date: ..@end_date).order(reporting_date: :asc).last
  end

  # FP-G8 / review finding 1: the entries of that name value_entry picks from, before the date cut (RatioParts reads the
  # later-dated ones from this same scope)
  # @return [ActiveRecord::Relation<AccountEntry>]
  def value_entry_scope(name)
    @fund.fund_account_entries.where(name:)
  end

  # FP-G8: the remittances paid in counts: verified, by the date they were paid
  # @return [ActiveRecord::Relation<CapitalRemittance>]
  def collected_remittances
    @fund.capital_remittances.verified.where(paid_in_date_column => ..@end_date)
  end

  # FP-G8: the commitments the fund's committed capital adds up
  # @return [ActiveRecord::Relation<CapitalCommitment>]
  def committed_commitments
    @fund.capital_commitments
  end

  def distribution_cents
    # FP-G8: gross payable less reinvestment over the one scope (distribution_amount_sql, one SUM in one read)
    @distribution_cents ||= distribution_cents_of(completed_distribution_payments)
  end

  # FP-G8 / review finding 1: the fund counts a distribution payment as gross payable less reinvested
  def distribution_amount_sql
    "(capital_distribution_payments.gross_payable_cents - capital_distribution_payments.reinvestment_with_fees_cents)"
  end

  # FP-G8 / review finding 1: the fund counts a remittance by the date it was paid
  def paid_in_date_column
    :payment_date
  end

  def cash_in_hand_cents
    @cash_in_hand_cents ||= value_entry("Cash In Hand")&.amount_cents || 0
  end

  def net_current_assets_cents
    # Loan interest is a receivable of the fund, in no entry of its own. 0 without a closed loan period, so a fund without
    # loans has the entry alone, as before
    @net_current_assets_cents ||= (value_entry("Net Current Assets")&.amount_cents || 0) + loan_interest_cents
  end

  # H69: interest receivable on the fund's loans, from its last closed period
  def loan_interest_cents = @loan_interest_cents ||= LoanInterestInValue.cents(@fund, @end_date)

  def estimated_carry_cents
    @estimated_carry_cents ||= value_entry("Estimated Carry")&.amount_cents || 0
  end

  def collected_cents
    @collected_cents ||= collected_remittances.sum(:collected_amount_cents)
  end

  def committed_cents
    @committed_cents ||= committed_commitments.sum(:committed_amount_cents)
  end

  def dpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    dc = distribution_cents
    dc, cc = apply_static_formulas('DPI', dc, cc, use_tracking_currency, ratio_formula_level, label: label)
    cc.positive? ? (dc / cc.to_f) : 0
  end

  def rvpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    total_val = fmv_cents + net_current_assets_cents + cash_in_hand_cents
    total_val, cc = apply_static_formulas('RVPI', total_val, cc, use_tracking_currency, ratio_formula_level, label: label, fmv: fmv_cents)

    cc.positive? ? (total_val / cc.to_f) : 0
  end

  def tvpi(use_tracking_currency: false, label: nil)
    cc = collected_cents
    dc = distribution_cents
    rv = fmv_cents + net_current_assets_cents + cash_in_hand_cents

    numerator = dc + rv
    numerator, cc = apply_static_formulas('TVPI', numerator, cc, use_tracking_currency, ratio_formula_level, label: label, fmv: fmv_cents)

    cc.positive? ? (numerator / cc.to_f) : 0
  end

  # CHECK WHY NO LABEL
  def portfolio_value_to_cost(use_tracking_currency: false)
    ticc = total_investment_costs_cents
    fmv = fmv_cents
    fmv, ticc = apply_static_formulas('Portfolio Value to Cost', fmv, ticc, use_tracking_currency, ratio_formula_level, fmv: fmv_cents)
    ticc.positive? ? fmv / ticc.to_f : 0
  end

  def paid_in_to_committed_capital(use_tracking_currency: false, label: nil)
    ccm = committed_cents
    clc = collected_cents
    clc, ccm = apply_static_formulas('PIC', clc, ccm, use_tracking_currency, ratio_formula_level, label: label)
    ccm.positive? ? clc / ccm.to_f : 0
  end

  def gross_portfolio_irr(return_cash_flows: false, use_tracking_currency: false, label: nil)
    cf = XirrCashflow.new

    # Get the buy cash flows
    buy_pis = @fund.portfolio_investments.buys.before(@end_date)
    buy_pis.find_each do |buy|
      amount = convert_amount(@fund, buy.amount_cents, buy.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(-1 * amount, date: buy.investment_date, notes: "Bought Amount") if amount.positive?
    end

    # Adjust StockConversion - if the PI has been converted, remove the old PI from the cashflows
    Rails.logger.debug "#########StockConversion#########"
    @fund.stock_conversions.where(conversion_date: ..@end_date).find_each do |sc|
      quantity = sc.from_quantity
      pi = sc.from_portfolio_investment
      amount = convert_amount(@fund, quantity * pi.cost_cents, pi.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(amount, date: pi.investment_date, notes: "StockConversion #{pi.portfolio_company_name} #{quantity}")
    end

    # Get the sell cash flows
    @fund.portfolio_investments.sells.where(investment_date: ..@end_date).find_each do |sell|
      amount = convert_amount(@fund, sell.amount_cents, sell.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(amount, date: sell.investment_date, notes: "Sold Amount") if amount.positive?
    end

    # loop over all apis
    @fund.aggregate_portfolio_investments.each do |api|
      portfolio_cashflows = api.portfolio_cashflows.actual.where(payment_date: ..@end_date)
      portfolio_cashflows.each do |pcf|
        amount = convert_amount(@fund, pcf.amount_cents, pcf.payment_date, use_tracking_currency)
        cf << XirrTransaction.new(amount, date: pcf.payment_date, notes: "Portfolio Income") if amount.positive?
      end
    end

    skip_portfolio_fmv = apply_formula_cashflows(cf, "Gross Portfolio IRR", use_tracking_currency, "Fund", label: label)

    fmv_val = 0.0
    unless skip_portfolio_fmv
      # Get the FMV only if no matching ratio formula has skip_portfolio_fmv set to true
      fmv_val = convert_amount(@fund, fmv_on_date, @end_date, use_tracking_currency)

      cf << XirrTransaction.new(fmv_val, date: @end_date, notes: "FMV on Date") if fmv_val.positive?
    end

    cf.each { |cash_flow| Rails.logger.debug { "#{cash_flow.date}, #{cash_flow.amount}, #{cash_flow.notes}" } }

    # FP-G1: the flows as finished, for the stored working (Gross Portfolio IRR keeps its own 0 for one-sign flows: FP-G3 is XIRR only)
    working_recorder&.irr_flows(cf, { fmv_cents: fmv_val.to_f })
    lxirr = XirrApi.new.xirr(cf, "gross_portfolio_irr")
    xirr_val = (lxirr * 100).round(2)
    cash_flows = return_cash_flows ? cf : nil
    { xirr: xirr_val, cash_flows: }
  end

  def add_synthetic_investment_cashflows(cashflows, moic_data, synthetic_investments, portfolio_company_id, use_tracking_currency)
    return if synthetic_investments.blank?

    synthetic_investments.select { |si| si.portfolio_company_id == portfolio_company_id && si.investment_date <= @end_date }.each do |si|
      amount_cents = convert_amount(@fund, si.amount_cents, si.investment_date, use_tracking_currency)
      if si.quantity.positive?
        cashflows << XirrTransaction.new(-1 * amount_cents, date: si.investment_date, notes: "Buy #{si.portfolio_company_name} #{si.quantity}")
        moic_data[:total_bought] += amount_cents
      elsif si.quantity.negative?
        cashflows << XirrTransaction.new(amount_cents, date: si.investment_date, notes: "Sell #{si.portfolio_company_name} #{si.quantity}")
        moic_data[:total_sold] += amount_cents
      end
      moic_data[:total_fmv] += si.compute_fmv_cents_on(si.investment_date)
    end
  end

  def portfolio_company_irr(return_cash_flows: false, scenarios: nil, use_tracking_currency: false, synthetic_investments: [], label: nil)
    @portfolio_company_irr_map = {}

    portfolio_company_ids = @fund.portfolio_investments.pluck(:portfolio_company_id).uniq
    portfolio_company_ids.each do |portfolio_company_id|
      @portfolio_company_id = portfolio_company_id
      portfolio_company = Investor.find(portfolio_company_id)
      portfolio_investments = @fund.portfolio_investments.where(portfolio_company_id: portfolio_company_id).before(@end_date)

      cf, moic_data = get_company_cashflows_and_moic_data(portfolio_investments, portfolio_company_id, use_tracking_currency: use_tracking_currency, scenarios: scenarios, label: label)
      add_synthetic_investment_cashflows(cf, moic_data, synthetic_investments, portfolio_company_id, use_tracking_currency)
      cf = cf.reject { |cashflow| cashflow.notes.start_with?("FMV") } if synthetic_investments.present?

      lxirr = XirrApi.new.xirr(cf, "portfolio_company_irr:#{portfolio_company_id}")
      xirr_val = lxirr ? (lxirr * 100).round(2) : 0

      total_amount = synthetic_investments.present? ? moic_data[:total_sold] : moic_data[:total_amount]
      moic = moic_data[:total_bought].positive? ? (total_amount / moic_data[:total_bought].to_f).round(2) : 0
      Rails.logger.debug { "#{portfolio_company_id} xirr = #{xirr_val}, moic = #{moic}" }

      cash_flows = return_cash_flows ? cf : nil
      @portfolio_company_irr_map[portfolio_company_id] = { name: portfolio_company.investor_name, xirr: xirr_val, moic: moic, cash_flows: cash_flows }
    end
    @portfolio_company_irr_map
  end

  def get_company_cashflows_and_moic_data(portfolio_investments, portfolio_company_id, use_tracking_currency: false, scenarios: nil, label: nil)
    @portfolio_company_id = portfolio_company_id
    cf = XirrCashflow.new
    total_bought = 0.to_d
    total_fmv = 0.to_d
    total_sold = 0.to_d

    portfolio_investments.select { |pi| pi.quantity.positive? }.each do |buy|
      amount = convert_amount(@fund, buy.amount_cents, buy.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(-1 * amount, date: buy.investment_date, notes: "Buy #{buy.portfolio_company_name} #{buy.quantity}")
      total_bought += amount
    end

    @fund.stock_conversions.where(conversion_date: ..@end_date, from_portfolio_investment_id: portfolio_investments.pluck(:id)).find_each do |sc|
      quantity = sc.from_quantity
      pi = sc.from_portfolio_investment
      amount = convert_amount(@fund, quantity * pi.cost_cents, pi.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(amount, date: pi.investment_date, notes: "StockConversion #{pi.portfolio_company_name} #{quantity}")
      # The converted cost left this holding: it now sits in the to-holding, which is counted as a
      # buy (same company) or in the other company's MOIC (merger). from_quantity is always
      # positive, so the old `total_bought += amount` counted that cost twice and halved the MOIC.
      total_bought -= amount
    end

    portfolio_investments.select { |pi| pi.quantity.negative? }.each do |sell|
      amount = convert_amount(@fund, sell.amount_cents, sell.investment_date, use_tracking_currency)
      cf << XirrTransaction.new(amount, date: sell.investment_date, notes: "Sell #{sell.portfolio_company_name} #{sell.quantity}")
      total_sold += amount
    end

    skip_portfolio_fmv = apply_formula_cashflows(cf, "XIRR", use_tracking_currency, "PortfolioCompany", label: label)

    @fund.aggregate_portfolio_investments.where(portfolio_company_id: portfolio_company_id).find_each do |api|
      api.portfolio_cashflows.actual.where(portfolio_company_id: portfolio_company_id, payment_date: ..@end_date).find_each do |pcf|
        amount = convert_amount(@fund, pcf.amount_cents, pcf.payment_date, use_tracking_currency)
        cf << XirrTransaction.new(amount, date: pcf.payment_date, notes: "Portfolio Income") if amount.positive?
      end
      fmv_val = fmv_on_date(api, scenarios: scenarios).round(4)
      fmv_val = convert_amount(@fund, fmv_val, @end_date, use_tracking_currency)
      cf << XirrTransaction.new(fmv_val, date: @end_date, notes: "FMV api: #{api}") if fmv_val != 0 && !skip_portfolio_fmv
      total_fmv += fmv_val
      Rails.logger.debug { "#{api.id} fmv = #{fmv_val}" }
    end

    total_amount = total_fmv + total_sold
    total_amount, total_bought = apply_static_formulas('MOIC', total_amount, total_bought, use_tracking_currency, "PortfolioCompany", label: label, fmv: total_fmv)

    moic_data = { total_bought: total_bought, total_sold: total_sold, total_fmv: total_fmv, total_amount: total_amount }
    [cf, moic_data]
  end

  def portfolio_company_metrics(return_cash_flows: false, use_tracking_currency: false, label: nil)
    @portfolio_company_metrics_map = {}

    @fund.aggregate_portfolio_investments.pluck(:portfolio_company_id).uniq.each do |portfolio_company_id|
      @portfolio_company_id = portfolio_company_id
      portfolio_company = Investor.find(portfolio_company_id)

      bought_amount = 0
      total_fmv = 0
      total_sold = 0
      cost_of_remaining = 0
      cash_flows = []
      @fund.aggregate_portfolio_investments.where(portfolio_company_id:).find_each do |api|
        api_as_of = api.as_of(@end_date, quantity_parts: quantity_parts_for(api))
        api_fmv = convert_amount(@fund, api_as_of.fmv_cents, @end_date, use_tracking_currency)
        total_fmv += api_fmv
        api_bought = convert_amount(@fund, api_as_of.bought_amount_cents, @end_date, use_tracking_currency)
        bought_amount += api_bought
        api_sold = convert_amount(@fund, api_as_of.sold_amount_cents, @end_date, use_tracking_currency)
        total_sold += api_sold
        api_cost_of_remaining = convert_amount(@fund, api_as_of.cost_of_remaining_cents, @end_date, use_tracking_currency)
        cost_of_remaining += api_cost_of_remaining
        cash_flows << { api: api.to_s, fmv: api_fmv, bought_amount: api_bought, sold_amount: api_sold, cost_of_remaining: api_cost_of_remaining }
        Rails.logger.debug { "API: #{api.id}, FMV: #{api_as_of.fmv}, Bought: #{api_as_of.bought_amount}, Sold: #{api_as_of.sold_amount}" }
      end

      Rails.logger.debug { "Portfolio Company: #{portfolio_company_id}, Total FMV: #{total_fmv}, Total Sold: #{total_sold}, Bought Amount: #{bought_amount}, Cost of Remaining: #{cost_of_remaining}" }

      total_val = total_fmv + total_sold
      total_val, bought_amount = apply_static_formulas('MOIC', total_val, bought_amount, use_tracking_currency, "PortfolioCompany", label: label, fmv: total_fmv)
      adj_fmv, adj_cost_of_remaining = apply_static_formulas('Value to Cost', total_fmv, cost_of_remaining, use_tracking_currency, "PortfolioCompany", label: label, fmv: total_fmv)

      next unless adj_cost_of_remaining.positive?

      value_to_cost = adj_fmv.to_d / adj_cost_of_remaining.to_d
      moic = bought_amount.positive? ? (total_val.to_d / bought_amount.to_d) : 0
      cash_flows = [] unless return_cash_flows

      @portfolio_company_metrics_map[portfolio_company_id] = {
        name: portfolio_company.investor_name,
        value_to_cost: value_to_cost,
        moic: moic,
        cash_flows: cash_flows
      }
    end
    @portfolio_company_metrics_map
  end

  def api_irr(return_cash_flows: false, scenarios: nil, use_tracking_currency: false)
    @api_irr_map = {}

    @fund.aggregate_portfolio_investments.each do |api|
      portfolio_company_id = api.portfolio_company_id
      portfolio_investments = api.portfolio_investments.where(portfolio_company_id:).before(@end_date)
      next if portfolio_investments.blank?

      cf = XirrCashflow.new
      portfolio_investments.filter { |pi| pi.quantity.positive? }.each do |buy|
        buy = buy.as_of(@end_date)
        amount = convert_amount(@fund, buy.amount_cents, buy.investment_date, use_tracking_currency)
        cf << XirrTransaction.new(-1 * amount, date: buy.investment_date, notes: "Buy #{buy.portfolio_company_name} #{buy.quantity}")
      end

      @fund.stock_conversions.where(conversion_date: ..@end_date, from_portfolio_investment_id: portfolio_investments.pluck(:id)).find_each do |sc|
        quantity = sc.from_quantity
        pi = sc.from_portfolio_investment.as_of(@end_date)
        amount = convert_amount(@fund, quantity * pi.cost_cents, pi.investment_date, use_tracking_currency)
        cf << XirrTransaction.new(amount, date: pi.investment_date, notes: "StockConversion #{pi.portfolio_company_name} #{quantity}")
      end

      portfolio_investments.filter { |pi| pi.quantity.negative? }.each do |sell|
        sell = sell.as_of(@end_date)
        amount = convert_amount(@fund, sell.amount_cents, sell.investment_date, use_tracking_currency)
        cf << XirrTransaction.new(amount, date: sell.investment_date, notes: "Sell #{sell.portfolio_company_name} #{sell.quantity}")
      end

      api.portfolio_cashflows.actual.where(payment_date: ..@end_date).find_each do |pcf|
        amount = convert_amount(@fund, pcf.amount_cents, pcf.payment_date, use_tracking_currency)
        cf << XirrTransaction.new(amount, date: pcf.payment_date, notes: "Portfolio Income") if amount.positive?
      end

      fmv_val = convert_amount(@fund, fmv_on_date(api, scenarios:), @end_date, use_tracking_currency).round(4)
      cf << XirrTransaction.new(fmv_val, date: @end_date, notes: "FMV api: #{api}") if fmv_val != 0

      # There are no API level ratio formulas
      apply_formula_cashflows(cf, "IRR", use_tracking_currency, nil)

      lxirr = XirrApi.new.xirr(cf, "api_irr:#{api.id}")
      xirr_val = lxirr ? (lxirr * 100).round(2) : 0
      cash_flows = return_cash_flows ? cf : nil
      @api_irr_map[api.id] = { name: api.to_s, xirr: xirr_val, cash_flows: }
    end
    @api_irr_map
  end

  def api_cost_to_value(return_cash_flows: false)
    @api_cost_map = {}

    @fund.aggregate_portfolio_investments.each do |api|
      api_as_of = api.as_of(@end_date, quantity_parts: quantity_parts_for(api))
      cost_of_remaining = api_as_of.cost_of_remaining.to_f
      fmv = api_as_of.fmv.to_f
      sold_amount = api_as_of.sold_amount.to_f
      bought_amount = api_as_of.bought_amount.to_f

      total_val = fmv + sold_amount
      adj_total_val, bought_amount = apply_static_formulas('MOIC', total_val, bought_amount, false, nil, fmv: fmv)
      adj_fmv, adj_cost_of_remaining = apply_static_formulas('Value to Cost', fmv, cost_of_remaining, false, nil, fmv: fmv)

      next unless adj_cost_of_remaining.positive?

      cash_flows = ({ bought_amount: bought_amount, fmv: fmv, sold_amount: sold_amount, cost_of_remaining: cost_of_remaining } if return_cash_flows)

      # Legacy Bug: API MOIC was returning absolute FMV in cents + (sold/bought) ratio instead of a proper multiple.
      # Reverting to buggy version to keep tests passing, as XLSX expectations rely on this.
      # Proper formula should be: moic = total_val / bought_amount.to_f
      moic = bought_amount.positive? ? (adj_total_val / bought_amount.to_f) : 0.0

      @api_cost_map[api.id] = { name: api.to_s, value_to_cost: (adj_fmv / adj_cost_of_remaining), moic: moic, cash_flows: }
    end
    @api_cost_map
  end

  def fmv_on_date(aggregate_portfolio_investment = nil, scenarios: nil)
    total_fmv_on_end_date_cents = 0
    # Each holding's valuation is looked up by its instrument and company (AggregatePortfolioInvestment#accepted_valuation_on): loaded
    # with the holdings, not two queries per holding (a Jarvis fund review of fund 366 ran 86 of them computing XIRR, Dec 19, 2026)
    apis = aggregate_portfolio_investment ? [aggregate_portfolio_investment] : @fund.aggregate_portfolio_investments.includes(:fund, :investment_instrument, :portfolio_company)
    apis.each do |api|
      fmv_on_end_date_cents = holding_fmv_cents(api)
      fmv_on_end_date_cents = (fmv_on_end_date_cents * (1 + (scenarios[api.id.to_s]["percentage_change"].to_f / 100))).round(4) if api && scenarios && scenarios[api.id.to_s].present? && scenarios[api.id.to_s]["percentage_change"].present?
      total_fmv_on_end_date_cents += fmv_on_end_date_cents
    end
    total_fmv_on_end_date_cents
  end

  # A holding's FMV at @end_date, worked out once per calculation: RVPI, TVPI, XIRR (fund and per company),
  # the IRR and cost maps all value the same holdings, and nothing they do changes a valuation or a
  # quantity. Still per holding and only when asked, so a holding with no valuation raises exactly where
  # it did before.
  def holding_fmv_cents(api)
    @holding_fmv_cents ||= {}
    @holding_fmv_cents.fetch(api.id) { @holding_fmv_cents[api.id] = api.fmv_on_date(@end_date, parts: quantity_parts_for(api)) }
  end

  # A holding's bought / converted / sold quantities at @end_date (AggregatePortfolioInvestment#net_quantity_parts),
  # read for all of the fund's holdings in three grouped queries the first time any is asked for. nil for a
  # holding outside the fund, which then reads its own as before.
  def quantity_parts_for(api)
    @quantity_parts ||= AggregatePortfolioInvestment.net_quantity_parts_by_id(@fund.aggregate_portfolio_investments.to_a, @end_date)
    @quantity_parts[api.id]
  end

  def xirr(net_irr: false, return_cash_flows: false, adjustment_cash: 0, scenarios: nil, use_tracking_currency: false, label: nil, not_defined_as_nil: false)
    super(model: @fund, net_irr:, return_cash_flows:, adjustment_cash:, scenarios:, use_tracking_currency:, label:, level: ratio_formula_level, not_defined_as_nil:)
  end

  def moic(synthetic_investments: [], use_tracking_currency: false, return_cash_flows: false, label: nil)
    super(model: @fund, synthetic_investments:, use_tracking_currency:, return_cash_flows:, label:, level: ratio_formula_level)
  end

  private

  # Review finding 2 (FP-G11): the rows the old per-holding AggregatePortfolioInvestment#as_of could not read, and the error
  # it raised on each: a NULL quantity (`quantity.positive?` on nil: NoMethodError), a sell (quantity not positive) with
  # a NULL cost_of_sold_cents (`amount_cents.abs + nil`, `sells.sum(&:cost_of_sold_cents)`: TypeError), a buy with a NULL
  # amount or transfer amount (`buys.sum`: TypeError), and a sell whose bought lot is deleted or proforma
  # (`a.bought_pi.base_cost_cents` on nil: NoMethodError). The "No valuation found" error of the old path is raised by
  # fmv_cents, which every caller reads first, so it is not repeated here.
  # @param rows [ActiveRecord::Relation<PortfolioInvestment>] the holdings' investments dated on or before the end date
  def raise_on_unreadable_investments(rows)
    no_quantity, sell_no_cost, buy_no_transfer, no_amount = rows.pick(
      Arel.sql("COUNT(CASE WHEN quantity IS NULL THEN 1 END)"),
      Arel.sql("COUNT(CASE WHEN quantity <= 0 AND cost_of_sold_cents IS NULL THEN 1 END)"),
      Arel.sql("COUNT(CASE WHEN quantity > 0 AND transfer_amount_cents IS NULL THEN 1 END)"),
      # Round-2 finding 5: a buy or a sell with no amount or no base amount. The old as_of raised NoMethodError on each
      # (nil arithmetic inside the investment's own as_of, before the sums); proven on rolled-back rows for all four cases
      Arel.sql("COUNT(CASE WHEN quantity IS NOT NULL AND (amount_cents IS NULL OR base_amount_cents IS NULL) THEN 1 END)")
    )
    raise NoMethodError, "undefined method 'positive?' for nil: #{no_quantity} portfolio investment(s) of fund #{@fund.id} have no quantity" if no_quantity.positive?
    raise NoMethodError, "undefined method for nil: #{no_amount} portfolio investment(s) of fund #{@fund.id} have no amount or base amount" if no_amount.positive?
    raise TypeError, "nil can't be coerced into Integer: #{sell_no_cost} sell(s) of fund #{@fund.id} have no cost of sold" if sell_no_cost.positive?
    raise TypeError, "nil can't be coerced into Integer: #{buy_no_transfer} buy(s) of fund #{@fund.id} have no transfer amount" if buy_no_transfer.positive?

    sells = rows.where("quantity <= 0").select(:id)
    return unless PortfolioAttribution.where(sold_pi_id: sells).left_joins(:bought_pi).exists?(portfolio_investments: { id: nil })

    raise NoMethodError, "undefined method 'base_cost_cents' for nil: a sell of fund #{@fund.id} was attributed to a purchase that is deleted or proforma"
  end
end
