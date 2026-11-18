# The fund's actuals as of a date, decomposed so assumptions can change them:
#   fund_flows   - LP-perspective flows (calls, distributions, ratio-formula flows) excluding terminal values
#   terminal     - { fmv:, cash:, nca: } cents that the fund XIRR adds on the as-of date
#   components   - ratio numerators/denominators (FundScenarioCalcs#fund_ratio_components)
#   holdings_for - per company: one entry per AggregatePortfolioInvestment (quantity, cost, FMV as of the date)
#   company(id)  - one portfolio company's non-terminal flows, terminal FMV and MOIC components
# Everything comes from FundPortfolioCalcs, so a scenario with no assumptions reproduces the fund's
# computed ratios. Every part is built on first use: the Cash flows tab needs only the fund flows (or
# one company), and assumptions need holdings only for the companies they touch.
class FundScenarioBaseline
  Holding = Struct.new(:api_id, :company_id, :instrument_id, :name, :quantity, :cost_cents, :fmv_cents, keyword_init: true)
  Company = Struct.new(:id, :name, :flows, :terminal_fmv, :moic_num, :moic_den, keyword_init: true)
  TERMINAL_NOTES = { "FMV" => :fmv, "Cash in Hand" => :cash, "Net Current Assets" => :nca }.freeze

  attr_reader :fund, :as_of

  def initialize(fund, as_of)
    @fund = fund
    @as_of = as_of
    @calcs = FundScenarioCalcs.new(fund, as_of)
    @holdings = {}
    @companies = {}
  end

  def fund_flows
    build_fund_flows unless @fund_flows
    @fund_flows
  end

  def terminal
    build_fund_flows unless @terminal
    @terminal
  end

  def components
    @components ||= @calcs.fund_ratio_components.transform_values { |pair| pair.map(&:to_f) }
  end

  # Holdings of one company, optionally one instrument
  def holdings_for(company_id, instrument_id = nil)
    list = @holdings[company_id] ||= build_holdings(company_id)
    instrument_id ? list.select { |h| h.instrument_id == instrument_id } : list
  end

  def company_ids
    @company_ids ||= fund.portfolio_investments.distinct.pluck(:portfolio_company_id)
  end

  # nil when the fund had no investment in the company by the as-of date
  def company(company_id)
    return @companies[company_id] if @companies.key?(company_id)

    @companies[company_id] = build_company(company_id)
  end

  # All companies with investments by the as-of date, keyed by id
  def companies
    company_ids.each { |id| company(id) }
    @companies.compact
  end

  private

  def build_fund_flows
    _irr, cf = @calcs.xirr(return_cash_flows: true)
    @terminal = { fmv: 0.0, cash: 0.0, nca: 0.0 }
    @fund_flows = []
    cf.each do |t|
      key = TERMINAL_NOTES[t.notes]
      if key && t.date == as_of
        @terminal[key] += t.amount
      else
        @fund_flows << FundScenarioFlow.new(date: t.date, amount: t.amount, label: t.notes, source: :actual)
      end
    end
  end

  def build_holdings(company_id)
    fund.aggregate_portfolio_investments.where(portfolio_company_id: company_id).includes(:investment_instrument).map do |api|
      api_as_of = api.as_of(as_of)
      Holding.new(api_id: api.id, company_id:, instrument_id: api.investment_instrument_id, name: api.to_s,
                  quantity: api_as_of.quantity.to_f, cost_cents: api_as_of.cost_of_remaining_cents.to_f,
                  fmv_cents: @calcs.fmv_on_date(api).to_f)
    end
  end

  def build_company(company_id)
    # Preload what the cash-flow code reads per investment (instrument, company, fund)
    pis = fund.portfolio_investments.where(portfolio_company_id: company_id).before(as_of).includes(:investment_instrument, :portfolio_company, :fund)
    return nil unless pis.exists?

    cf, moic_data = @calcs.get_company_cashflows_and_moic_data(pis, company_id)
    terminal, flows = cf.partition { |t| t.notes.start_with?("FMV api:") }
    Company.new(
      id: company_id, name: company_names[company_id],
      flows: flows.map { |t| FundScenarioFlow.new(date: t.date, amount: t.amount, label: t.notes, source: :actual) },
      terminal_fmv: terminal.sum(&:amount).to_f,
      moic_num: moic_data[:total_amount].to_f, moic_den: moic_data[:total_bought].to_f
    )
  end

  def company_names
    @company_names ||= Investor.where(id: company_ids).pluck(:id, :investor_name).to_h
  end
end
