class DemoEntity
  # Scenario Studio (FundScenario) for one fund: the what-if questions a fund team really asks, using all five assumption types.
  #
  # Only the assumptions are typed in. Every figure comes from the app's own run job, sensitivity job and publisher, the same
  # ones the screens use. Each scenario starts from the fund's actuals at the last quarter close.
  class ScenarioDesk
    SENSITIVE = "Exit Aster Labs at 3x cost and pay out".freeze
    STRESS = "Stress: Urban Loom written off, Tandoor marked down".freeze
    FOLLOW_ON = "Kirana follow-on paid by a capital call".freeze

    # companies: the builder's lookup, short Indian name => the portfolio company's Investor record
    def initialize(entity:, market:, fund:, user:, as_of:, today:, company:, say:)
      @entity = entity
      @market = market
      @fund = fund
      @user = user
      @as_of = as_of
      @today = today
      @company = company
      @say = say
      @scenarios = {}
    end

    def run
      exit_and_distribute
      stress_case
      follow_on
      # The Sensitivity tab of the exit: fund IRR for each price and exit date
      exit_assumption = @scenarios[SENSITIVE].assumptions.find_by!(kind: "exit")
      FundScenarioSensitivityJob.perform_now(@scenarios[SENSITIVE].id, exit_assumption.id, @user.id)
      # One published, so the fund's ratios show a labelled scenario next to the reported figures; the rest stay drafts
      FundScenarioPublisher.new(@scenarios[SENSITIVE].reload).call
      @say.call("  #{@fund.name} · #{@scenarios.size} scenarios, one published")
      self
    end

    # [what, ok?]. Directions only: the figures themselves depend on today's date
    def checks
      computed = @scenarios.values.map { |scenario| [scenario, scenario.reload.current_result] }
      [["every scenario is computed, without warnings", computed.all? { |_, result| result&.ok? && result.warnings.blank? }],
       ["paying the exit out raises the fund's DPI", moved(SENSITIVE, "dpi").positive?],
       ["the stress case lowers the fund's TVPI", moved(STRESS, "tvpi").negative?],
       ["the follow-on adds a capital call to the fund's flows", follow_on_flows.any?],
       ["the exit's sensitivity grid is computed", @scenarios[SENSITIVE].sensitivity.to_h["values"].to_a.flatten.compact.any?],
       ["the published scenario wrote its own ratios", @scenarios[SENSITIVE].published? && @scenarios[SENSITIVE].fund_ratios.exists?]]
    end

    private

    # Exit must be added before distribute: distribute pays out only the exits listed above it
    def exit_and_distribute
      date = @today >> 6
      scenario(SENSITIVE, "What if we sell Aster Labs in six months at three times cost, and pay investors within 30 days?",
               [{ kind: "exit", company: "Aster", effective_date: date, params: { portion_pct: 100, price_basis: "multiple_of_cost", price_value: 3 } },
                { kind: "distribute", effective_date: date, params: { pct_of_proceeds: 90, lag_days: 30 } }])
    end

    def stress_case
      date = @today >> 3
      scenario(STRESS, "Downside for the advisory committee: how far do the fund's multiples fall?",
               [{ kind: "write_off", company: "Urban", effective_date: date },
                { kind: "revalue", company: "Tandoor", effective_date: date, params: { mode: "percent", percent: -25 } }])
    end

    # amount is in major units of the fund's currency: 2 "crores" of the story
    def follow_on
      scenario(FOLLOW_ON, "Does a further round in Kirana, called from investors, help or hurt the fund's IRR?",
               [{ kind: "follow_on", company: "Kirana", effective_date: @today >> 2, params: { amount: 2 * @market.unit, funding: "capital_call", markup_pct: 30 } }])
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
      flows = @scenarios[FOLLOW_ON].current_result&.flows.to_h.dig("fund", "scenario")
      FundScenarioFlows.load(flows).to_a.select { |flow| flow.label.start_with?("Capital call for") }
    end
  end
end
