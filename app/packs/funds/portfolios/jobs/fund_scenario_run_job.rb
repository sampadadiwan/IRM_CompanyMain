# Computes one FundScenarioResult and pushes the refreshed results panel to anyone viewing the
# scenario. Results are keyed by the scenario's inputs digest, so a rerun of unchanged inputs is
# never queued (FundScenario#request_run!).
class FundScenarioRunJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 0

  def perform(result_id, user_id = nil)
    result = FundScenarioResult.find_by(id: result_id)
    return unless result

    scenario = result.fund_scenario
    # The inputs changed again before this ran: a newer result row covers them
    if result.inputs_digest != scenario.inputs_digest
      result.update!(status: "failed", error_message: "Superseded by later changes")
      return
    end

    result.update!(status: "running")
    output = FundScenarioEngine.new(scenario).call
    result.update!(status: "ok", computed_at: Time.zone.now, error_message: nil, **output)
  rescue StandardError => e
    Rails.logger.error { "FundScenarioRunJob #{result_id}: #{e.class} #{e.message}\n#{e.backtrace&.first(10)&.join("\n")}" }
    result&.update_columns(status: "failed", error_message: e.message.truncate(500), updated_at: Time.zone.now)
    UserAlert.new(user_id:, message: "Scenario #{scenario&.name}: could not compute - #{e.message.truncate(200)}", level: "danger").broadcast if user_id
  ensure
    result&.fund_scenario&.broadcast_results
  end
end
