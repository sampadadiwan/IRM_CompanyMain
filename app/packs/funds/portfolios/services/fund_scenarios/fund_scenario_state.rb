# The running changes assumptions make to a FundScenarioBaseline, in fund-currency cents. Levers
# mutate it in order; FundScenarioEngine reads metrics from baseline + state after each one.
class FundScenarioState
  CompanyChange = Struct.new(:flows, :fmv_delta, :sold, :bought, :last_date, keyword_init: true)
  Proceeds = Struct.new(:date, :cents, :remaining, :company_id, keyword_init: true)

  attr_accessor :fmv_delta, :cash_delta, :dist_delta, :calls_delta, :sold_delta, :bought_delta
  attr_reader :lp_flows, :company_changes, :proceeds, :warnings, :baseline

  def initialize(baseline)
    @baseline = baseline
    @fmv_delta = @cash_delta = @dist_delta = @calls_delta = @sold_delta = @bought_delta = 0.0
    @lp_flows = []
    # Per company, copied from the baseline on first touch so levers can change them
    @holdings = {}
    @company_changes = {}
    @proceeds = []
    @warnings = []
  end

  def holdings_for(company_id, instrument_id = nil)
    list = company_holdings(company_id)
    instrument_id ? list.select { |h| h.instrument_id == instrument_id } : list
  end

  def add_holding(holding)
    company_holdings(holding.company_id) << holding
  end

  def company(company_id)
    @company_changes[company_id] ||= CompanyChange.new(flows: [], fmv_delta: 0.0, sold: 0.0, bought: 0.0, last_date: nil)
  end

  def touch_company(company_id, date)
    c = company(company_id)
    c.last_date = [c.last_date, date].compact.max
    c
  end

  private

  def company_holdings(company_id)
    @holdings[company_id] ||= baseline.holdings_for(company_id).map(&:dup)
  end
end
