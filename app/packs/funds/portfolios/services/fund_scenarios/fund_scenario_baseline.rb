# The fund's actuals as of a date, decomposed so assumptions can change them:
#   fund_flows   - LP-perspective flows (calls, distributions, ratio-formula flows) excluding terminal values
#   terminal     - { fmv:, cash:, nca: } cents that the fund XIRR adds on the as-of date
#   components   - ratio numerators/denominators (FundScenarioCalcs#fund_ratio_components)
#   holdings     - one per AggregatePortfolioInvestment: quantity, cost of remaining, FMV as of the date
#   companies    - per portfolio company: its non-terminal flows, terminal FMV and MOIC components
# Everything comes from FundPortfolioCalcs, so a scenario with no assumptions reproduces the
# fund's computed ratios.
class FundScenarioBaseline
  Holding = Struct.new(:api_id, :company_id, :instrument_id, :name, :quantity, :cost_cents, :fmv_cents, keyword_init: true)
  Company = Struct.new(:id, :name, :flows, :terminal_fmv, :moic_num, :moic_den, keyword_init: true)
  TERMINAL_NOTES = { "FMV" => :fmv, "Cash in Hand" => :cash, "Net Current Assets" => :nca }.freeze

  attr_reader :fund, :as_of, :fund_flows, :terminal, :components, :holdings, :companies

  def initialize(fund, as_of)
    @fund = fund
    @as_of = as_of
    @calcs = FundScenarioCalcs.new(fund, as_of)
    build_fund
    build_holdings
    build_companies
  end

  def holding_for(company_id, instrument_id = nil)
    holdings.select { |h| h.company_id == company_id && (instrument_id.nil? || h.instrument_id == instrument_id) }
  end

  private

  def build_fund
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
    @components = @calcs.fund_ratio_components.transform_values { |pair| pair.map(&:to_f) }
  end

  def build_holdings
    @holdings = fund.aggregate_portfolio_investments.includes(:investment_instrument).map do |api|
      api_as_of = api.as_of(as_of)
      Holding.new(api_id: api.id, company_id: api.portfolio_company_id, instrument_id: api.investment_instrument_id,
                  name: api.to_s, quantity: api_as_of.quantity.to_f, cost_cents: api_as_of.cost_of_remaining_cents.to_f,
                  fmv_cents: api_as_of.fmv_cents.to_f)
    end
  end

  def build_companies
    ids = fund.portfolio_investments.distinct.pluck(:portfolio_company_id)
    names = Investor.where(id: ids).pluck(:id, :investor_name).to_h
    @companies = ids.each_with_object({}) do |company_id, h|
      pis = fund.portfolio_investments.where(portfolio_company_id: company_id).before(as_of)
      next unless pis.exists?

      cf, moic_data = @calcs.get_company_cashflows_and_moic_data(pis, company_id)
      terminal, flows = cf.partition { |t| t.notes.start_with?("FMV api:") }
      h[company_id] = Company.new(
        id: company_id, name: names[company_id],
        flows: flows.map { |t| FundScenarioFlow.new(date: t.date, amount: t.amount, label: t.notes, source: :actual) },
        terminal_fmv: terminal.sum(&:amount).to_f,
        moic_num: moic_data[:total_amount].to_f, moic_den: moic_data[:total_bought].to_f
      )
    end
  end
end
