# XIRR over FundScenarioFlow lists via the xirr_py service (XirrApi), memoised per run so the same
# cash flows are never sent twice. Returns a percentage rounded to 2 places, or nil when the flows
# have no inflow or no outflow (XIRR is undefined).
class FundScenarioXirr
  def initialize(caller_prefix)
    @caller_prefix = caller_prefix
    @memo = {}
  end

  def call(flows, tag)
    flows = flows.reject { |f| f.amount.to_f.zero? }
    return nil if flows.none? { |f| f.amount.positive? } || flows.none? { |f| f.amount.negative? }

    key = flows.map { |f| [f.date.to_s, f.amount.to_f.round(2)] }.sort
    return @memo[key] if @memo.key?(key)

    cf = XirrCashflow.new
    flows.each { |f| cf << XirrTransaction.new(f.amount, date: f.date, notes: f.label) }
    value = XirrApi.new.xirr(cf, "#{@caller_prefix}:#{tag}")
    @memo[key] = value.nil? ? nil : (value.to_f * 100).round(2)
  end
end
