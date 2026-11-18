# Sensitivity grid for one Exit assumption: fund IRR for each (price value, exit date) pair, with
# every other assumption as it is. The baseline is built once and shared by all cells.
class FundScenarioSensitivityJob < ApplicationJob
  queue_as :low
  sidekiq_options retry: 0

  MULTIPLIERS = [0.5, 0.75, 1.0, 1.25, 1.5].freeze
  DATE_SHIFTS_MONTHS = [0, 6, 12, 18, 24].freeze

  def perform(scenario_id, assumption_id, user_id = nil)
    scenario = FundScenario.find(scenario_id)
    target = scenario.assumptions.find(assumption_id)
    enabled = scenario.assumptions.includes(:portfolio_company, :fund).select(&:enabled)
    baseline = FundScenarioBaseline.new(scenario.fund, scenario.as_of_date)
    xirr = FundScenarioXirr.new("fund_scenario_sens_#{scenario.id}")

    base_value = target.decimal_param(:price_value).to_f
    rows = MULTIPLIERS.map { |m| (base_value * m).round(2) }.uniq
    cols = DATE_SHIFTS_MONTHS.map { |months| target.effective_date >> months }

    values = rows.map do |price|
      cols.map do |date|
        variant = target.dup
        variant.id = target.id
        variant.params = target.params.merge("price_value" => price.to_s)
        variant.effective_date = date
        list = enabled.map { |a| a.id == target.id ? variant : a }
        list << variant unless target.enabled
        FundScenarioEngine.new(scenario, assumptions: list, baseline:, xirr:).fund_irr["irr"]
      end
    end

    scenario.update!(sensitivity: {
                       "assumption_id" => target.id, "metric" => "irr", "basis" => target.param(:price_basis) || "multiple_of_cost",
                       "base_irr" => FundScenarioEngine.new(scenario, assumptions: [], baseline:, xirr:).fund_irr["irr"],
                       "rows" => rows, "cols" => cols.map(&:to_s), "values" => values,
                       "current" => [base_value.round(2), target.effective_date.to_s], "computed_at" => Time.zone.now.iso8601
                     })
  rescue StandardError => e
    scenario&.update_columns(sensitivity: { "error" => e.message.truncate(300), "computed_at" => Time.zone.now.iso8601 })
    UserAlert.new(user_id:, message: "Sensitivity grid failed: #{e.message.truncate(200)}", level: "danger").broadcast if user_id
  ensure
    scenario&.broadcast_sensitivity
  end
end
