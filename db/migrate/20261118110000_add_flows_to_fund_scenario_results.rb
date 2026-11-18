# Scenario Studio: the cash flows behind each result, saved by FundScenarioRunJob so the Cash flows
# tab reads them instead of rebuilding the fund's actuals inside a page request. Actual flows are
# combined per date and type (XIRR only depends on the net amount on each date), so this stays small.
class AddFlowsToFundScenarioResults < ActiveRecord::Migration[8.1]
  def change
    add_column :fund_scenario_results, :flows, :json
  end
end
