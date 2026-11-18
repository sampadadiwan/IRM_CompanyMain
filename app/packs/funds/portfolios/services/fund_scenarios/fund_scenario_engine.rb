# Runs a FundScenario: baseline (actuals as of the date) -> assumptions applied in order -> the
# same metrics on both sides. Terminal values (FMV, cash, net current assets) are placed on the
# horizon date - the latest date any assumption reaches - so a 2027 exit is valued against NAV
# held flat until 2027. When the horizon is later than the as-of date, the bridge shows that
# holding period as its own step before the assumptions.
#
#   FundScenarioEngine.new(scenario).call            # => Hash stored on FundScenarioResult
#   result[:flows]                                   # => compact flows for the Cash flows tab (FundScenarioFlows)
class FundScenarioEngine
  VERSION = 3
  METRICS = %w[irr moic dpi rvpi tvpi].freeze

  attr_reader :scenario, :baseline

  # assumptions: override the scenario's enabled assumptions (sensitivity runs pass modified copies)
  def initialize(scenario, assumptions: nil, baseline: nil, xirr: nil)
    @scenario = scenario
    @assumptions = assumptions || scenario.assumptions.includes(:portfolio_company, :fund).select(&:enabled)
    @baseline = baseline || FundScenarioBaseline.new(scenario.fund, scenario.as_of_date)
    @xirr = xirr || FundScenarioXirr.new("fund_scenario_#{scenario.id}")
  end

  def call
    as_of = baseline.as_of
    horizon = horizon_date
    state = FundScenarioState.new(baseline)

    base_fund = fund_metrics(state, as_of)
    steps = []
    if horizon > as_of
      steps << { "label" => "Hold value to #{horizon}", "kind" => "time", "assumption_id" => nil,
                 "fund" => fund_metrics(state, horizon) }
    end
    @assumptions.each do |a|
      FundScenarioLevers.for(a).apply(state)
      steps << { "label" => "#{a.kind_label} · #{a.target_label}", "kind" => a.kind, "assumption_id" => a.id,
                 "fund" => fund_metrics(state, horizon) }
    end
    scenario_fund = steps.last ? steps.last["fund"] : base_fund

    base_state = FundScenarioState.new(baseline)
    cash_after = baseline.terminal[:cash] + state.cash_delta
    state.warnings << "Fund cash ends #{format_cents(cash_after)} below zero; fund the follow-on by capital call or add an exit" if cash_after.negative?

    {
      horizon_date: horizon,
      base_metrics: { "fund" => base_fund, "companies" => company_metrics(nil, as_of) },
      scenario_metrics: { "fund" => scenario_fund, "companies" => company_metrics(state, horizon) },
      steps:,
      warnings: state.warnings.uniq,
      flows: stored_flows(base_state, state, as_of, horizon)
    }
  end

  # Fund-level IRR only (sensitivity grid): skips company metrics and steps
  def fund_irr
    state = FundScenarioState.new(baseline)
    @assumptions.each { |a| FundScenarioLevers.for(a).apply(state) }
    fund_metrics(state, horizon_date)
  end

  def horizon_date
    dates = [baseline.as_of]
    exit_dates = []
    @assumptions.each do |a|
      lever = FundScenarioLevers.for(a)
      dates.concat(lever.horizon_dates(exit_dates))
      exit_dates << a.effective_date if a.kind == "exit"
    end
    dates.compact.max
  end

  private

  # Everything the Cash flows tab shows, built from data the run has already loaded (no extra queries)
  def stored_flows(base_state, state, as_of, horizon)
    {
      "fund" => { "base" => FundScenarioFlows.dump(fund_flows(base_state, as_of)), "scenario" => FundScenarioFlows.dump(fund_flows(state, horizon)) },
      "companies" => baseline.companies.keys.to_h do |id|
        [id.to_s, { "base" => FundScenarioFlows.dump(company_flows(nil, id, as_of)), "scenario" => FundScenarioFlows.dump(company_flows(state, id, horizon)) }]
      end
    }
  end

  def fund_flows(state, at)
    t = baseline.terminal
    terminal = [
      FundScenarioFlow.new(date: at, amount: t[:fmv] + state.fmv_delta, label: "FMV", source: :terminal),
      FundScenarioFlow.new(date: at, amount: t[:cash] + state.cash_delta, label: "Cash in Hand", source: :terminal),
      FundScenarioFlow.new(date: at, amount: t[:nca], label: "Net Current Assets", source: :terminal)
    ].reject { |f| f.amount.zero? }
    (baseline.fund_flows + state.lp_flows + terminal).sort_by(&:date)
  end

  def fund_metrics(state, at)
    c = baseline.components
    calls = state.calls_delta
    residual_delta = state.fmv_delta + state.cash_delta
    {
      "irr" => @xirr.call(fund_flows(state, at), "fund"),
      "moic" => ratio(c[:moic][0] + state.fmv_delta + state.sold_delta, c[:moic][1] + state.bought_delta),
      "dpi" => ratio(c[:dpi][0] + state.dist_delta, c[:dpi][1] + calls),
      "rvpi" => ratio(c[:rvpi][0] + residual_delta, c[:rvpi][1] + calls),
      "tvpi" => ratio(c[:tvpi][0] + residual_delta + state.dist_delta, c[:tvpi][1] + calls)
    }
  end

  def company_flows(state, id, _at)
    company = baseline.company(id)
    return [] unless company

    change = state&.company_changes&.[](id)
    return company.flows + [FundScenarioFlow.new(date: baseline.as_of, amount: company.terminal_fmv, label: "FMV", source: :terminal)] unless change

    company_at = [baseline.as_of, change.last_date].compact.max
    terminal = company.terminal_fmv + change.fmv_delta
    (company.flows + change.flows + [FundScenarioFlow.new(date: company_at, amount: terminal, label: "FMV", source: :terminal)]).sort_by(&:date)
  end

  def company_metrics(state, _at)
    baseline.companies.each_with_object({}) do |(id, company), h|
      change = state&.company_changes&.[](id)
      moic = if change
               ratio(company.moic_num + change.fmv_delta + change.sold, company.moic_den + change.bought)
             else
               ratio(company.moic_num, company.moic_den)
             end
      flows = company_flows(state, id, nil)
      irr = @xirr.call(flows, "company_#{id}")
      # Everything paid in and nothing back (e.g. written off): XIRR is undefined; the return is a total loss
      irr = -100.0 if irr.nil? && flows.any? { |f| f.amount.negative? } && flows.none? { |f| f.amount.positive? }
      h[id.to_s] = { "name" => company.name, "irr" => irr, "moic" => moic, "changed" => change.present? }
    end
  end

  def ratio(num, den)
    den.to_f.positive? ? (num.to_f / den).round(4) : nil
  end

  def format_cents(cents)
    Money.new(cents.abs, scenario.fund.currency).format(no_cents_if_whole: true)
  rescue StandardError
    (cents.abs / 100).round(2).to_s
  end
end
