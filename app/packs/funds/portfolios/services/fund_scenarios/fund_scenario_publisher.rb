# Publish: copy a scenario's current result into FundRatio rows (fund IRR/MOIC/DPI/RVPI/TVPI and
# each portfolio company's IRR/MOIC), dated to the horizon date. The ratios' computation_context is
# the scenario, so their `scenario` label is the scenario name and never "Default" - the fund's
# reported ratios are not touched. Republishing replaces the earlier rows. Investors never see them
# (FundRatioPolicy::Scope excludes FundScenario contexts).
class FundScenarioPublisher
  class NotCurrent < StandardError; end

  FUND_METRICS = { "irr" => ["IRR", "%"], "moic" => %w[MOIC x], "dpi" => %w[DPI x], "rvpi" => %w[RVPI x], "tvpi" => %w[TVPI x] }.freeze
  COMPANY_METRICS = { "irr" => ["IRR", "%"], "moic" => %w[MOIC x] }.freeze

  def initialize(scenario)
    @scenario = scenario
  end

  def call
    result = @scenario.current_result
    raise NotCurrent, "Results are out of date. Wait for the recompute to finish, then publish." unless result&.ok?

    end_date = result.horizon_date || @scenario.as_of_date
    kept = []
    FundRatio.transaction do
      FUND_METRICS.each do |key, (name, unit)|
        kept << save_ratio(@scenario.fund, name, result.scenario_fund[key], unit, end_date)
      end
      result.scenario_companies.each do |company_id, metrics|
        COMPANY_METRICS.each do |key, (name, unit)|
          kept << save_ratio(Investor.find(company_id), name, metrics[key], unit, end_date)
        end
      end
      kept.compact!
      @scenario.fund_ratios.where.not(id: kept.map(&:id)).destroy_all
      @scenario.update!(status: "published", published_at: Time.zone.now, published_digest: result.inputs_digest)
    end
    FundRatio.update_latest(@scenario.fund, end_date)
    kept
  end

  private

  def save_ratio(owner, name, value, unit, end_date)
    return nil if value.nil?

    ratio = FundRatio.find_or_initialize_by(owner:, computation_context: @scenario, name:, fund: @scenario.fund, entity: @scenario.entity)
    rounded = value.to_f.round(2)
    ratio.assign_attributes(value: rounded, display_value: unit == "%" ? "#{rounded} %" : "#{rounded} x", end_date:)
    ratio.save!
    ratio
  end
end
