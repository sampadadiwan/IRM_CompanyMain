class DemoEntity
  # Scenario Studio (FundScenario) for one fund: the what-if questions a fund team really asks, using all five assumption types.
  #
  # Only the assumptions are typed in. Every figure comes from the app's own run job, sensitivity job and publisher, the same
  # ones the screens use. Each scenario starts from the fund's actuals at the last quarter close.
  class ScenarioDesk
    TIMES = { 1.5 => "1.5x", 2 => "2x", 2.5 => "2.5x", 3 => "3x" }.freeze
    TIMES_IN_WORDS = { 1.5 => "one and a half times", 2 => "two times", 2.5 => "two and a half times", 3 => "three times" }.freeze
    MONTHS = { 6 => "six", 9 => "nine", 12 => "twelve" }.freeze
    # A company as its scenario's title has it, by the short name the story uses
    CALLED = { "Aster" => "Aster Labs", "Urban" => "Urban Loom" }.freeze

    # { sell:, stress:, follow_on: } => the scenarios' names. plans: Setup's :scenarios
    def self.names(plans)
      called = ->(company) { CALLED.fetch(company, company) }
      { sell: "Exit #{called.call(plans[:sell][0])} at #{TIMES.fetch(plans[:sell][1])} cost and pay out",
        stress: "Stress: #{called.call(plans[:write_off])} written off, #{called.call(plans[:mark_down][0])} marked down",
        follow_on: "#{called.call(plans[:follow_on][0])} follow-on paid by a capital call" }
    end

    # companies: the builder's lookup, short Indian name => the portfolio company's Investor record
    def initialize(entity:, market:, fund:, user:, as_of:, today:, company:, plans:, say:)
      @entity = entity
      @market = market
      @fund = fund
      @user = user
      @as_of = as_of
      @today = today
      @company = company
      @plans = plans
      @names = self.class.names(plans)
      @say = say
      @scenarios = {}
    end

    def run
      exit_and_distribute
      stress_case
      follow_on
      # The Sensitivity tab of the exit: fund IRR for each price and exit date
      exit_assumption = @scenarios[@names[:sell]].assumptions.find_by!(kind: "exit")
      FundScenarioSensitivityJob.perform_now(@scenarios[@names[:sell]].id, exit_assumption.id, @user.id)
      # One published, so the fund's ratios show a labelled scenario next to the reported figures; the rest stay drafts
      FundScenarioPublisher.new(@scenarios[@names[:sell]].reload).call
      @say.call("  #{@fund.name} · #{@scenarios.size} scenarios, one published")
      self
    end

    # [what, ok?]. Directions only: the figures themselves depend on today's date
    def checks
      computed = @scenarios.values.map { |scenario| [scenario, scenario.reload.current_result] }
      [["every scenario is computed, without warnings", computed.all? { |_, result| result&.ok? && result.warnings.blank? }],
       ["paying the exit out raises the fund's DPI", moved(@names[:sell], "dpi").positive?],
       ["the stress case lowers the fund's TVPI", moved(@names[:stress], "tvpi").negative?],
       ["the follow-on adds a capital call to the fund's flows", follow_on_flows.any?],
       ["the exit's sensitivity grid is computed", @scenarios[@names[:sell]].sensitivity.to_h["values"].to_a.flatten.compact.any?],
       ["the published scenario wrote its own ratios", @scenarios[@names[:sell]].published? && @scenarios[@names[:sell]].fund_ratios.exists?]]
    end

    private

    # Exit must be added before distribute: distribute pays out only the exits listed above it
    def exit_and_distribute
      company, times, months = @plans[:sell]
      date = @today >> months
      scenario(@names[:sell], "What if we sell #{CALLED.fetch(company, company)} in #{MONTHS.fetch(months)} months at #{TIMES_IN_WORDS.fetch(times)} cost, and pay investors within 30 days?",
               [{ kind: "exit", company:, effective_date: date, params: { portion_pct: 100, price_basis: "multiple_of_cost", price_value: times } },
                { kind: "distribute", effective_date: date, params: { pct_of_proceeds: 90, lag_days: 30 } }])
    end

    def stress_case
      date = @today >> 3
      company, percent = @plans[:mark_down]
      scenario(@names[:stress], "Downside for the advisory committee: how far do the fund's multiples fall?",
               [{ kind: "write_off", company: @plans[:write_off], effective_date: date },
                { kind: "revalue", company:, effective_date: date, params: { mode: "percent", percent: } }])
    end

    # amount is in major units of the fund's currency: "crores" of the story
    def follow_on
      company, crores, markup_pct = @plans[:follow_on]
      scenario(@names[:follow_on], "Does a further round in #{CALLED.fetch(company, company)}, called from investors, help or hurt the fund's IRR?",
               [{ kind: "follow_on", company:, effective_date: @today >> 2, params: { amount: crores * @market.unit, funding: "capital_call", markup_pct: } }])
    end

    # As the screens do it: the scenario, its assumptions in order, then a run of the engine
    def scenario(name, description, assumptions)
      record = FundScenario.create!(entity: @entity, fund: @fund, user: @user, as_of_date: @as_of, name: @market.local(name),
                                    description: @market.local(description))
      assumptions.each do |attrs|
        company = attrs[:company] && @company.call(attrs[:company])
        record.assumptions.create!(attrs.except(:company).merge(portfolio_company: company, params: attrs.fetch(:params, {}).stringify_keys))
      end
      result = record.request_run!(user_id: @user.id)
      raise "Scenario #{record.name}: #{result.status} #{result.error_message}" unless result.ok?

      @scenarios[name] = record
    end

    # Scenario figure less the actual one; 0 (so the check fails) when either is missing
    def moved(name, metric)
      result = @scenarios[name].current_result
      base = result&.base_fund&.[](metric)
      changed = result&.scenario_fund&.[](metric)
      base && changed ? changed - base : 0
    end

    def follow_on_flows
      flows = @scenarios[@names[:follow_on]].current_result&.flows.to_h.dig("fund", "scenario")
      FundScenarioFlows.load(flows).to_a.select { |flow| flow.label.start_with?("Capital call for") }
    end
  end
end
