# One computation of a FundScenario for a given inputs_digest. Metrics are plain JSON:
#   base_metrics / scenario_metrics: { "fund" => { "irr" =>, "moic" =>, "dpi" =>, "rvpi" =>, "tvpi" => },
#                                      "companies" => { "<id>" => { "name", "irr", "moic" } } }
#   steps: [{ "label", "kind", "assumption_id", "fund" => {...metrics after this step} }]
class FundScenarioResult < ApplicationRecord
  belongs_to :entity
  belongs_to :fund
  belongs_to :fund_scenario

  STATUSES = %w[queued running ok failed].freeze
  validates :status, inclusion: { in: STATUSES }

  def ok?
    status == "ok"
  end

  def pending?
    %w[queued running].include?(status)
  end

  def current?
    inputs_digest == fund_scenario.inputs_digest
  end

  def base_fund
    (base_metrics || {})["fund"] || {}
  end

  def scenario_fund
    (scenario_metrics || {})["fund"] || {}
  end

  def base_companies
    (base_metrics || {})["companies"] || {}
  end

  def scenario_companies
    (scenario_metrics || {})["companies"] || {}
  end
end
