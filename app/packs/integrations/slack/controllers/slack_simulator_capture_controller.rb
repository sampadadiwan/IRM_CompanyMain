# The simulated Slack's side of capture in the console (integration-showcase M1): a simulated user uses
# "Save to CapHive" on a message, types /caphive, or fills in and submits the form CapHive opened.
# Each one is a signed Slack request to CapHive's real inbound endpoint (SlackMockCaller); CapHive's
# answers (views.open, replies) land back in the simulated workspace. Access as the console (D6).
class SlackSimulatorCaptureController < ApplicationController
  before_action :load_connection
  after_action :verify_authorized

  # POST …/slack/shortcut — Save to CapHive on a message
  def shortcut
    message = records.of_type("Message").find(params[:message_id])
    response = caller_for.message_action(message, acting_user)
    finish(reply_text(response) || "Form opened", tab: "View")
  end

  # POST …/slack/command — /caphive …
  def command
    response = caller_for.slash_command(params[:text].to_s.first(3000), acting_user)
    finish(reply_text(response) || "Form opened", tab: reply_text(response) ? "Message" : "View")
  end

  # POST …/slack/forms/:view_id/submit — the person presses Save on the form
  def submit
    view = records.of_type("View").find(params[:view_id])
    values = params.permit(:kind, :owner, :on, :text, :assignee, :start, :end).to_h
    response = caller_for.view_submission(view, values, acting_user)
    result = submission_result(response)
    view.update!(fields: view.fields.merge("status" => result[:ok] ? "submitted" : "open", "result" => result[:text].first(2000)),
                 updated_by: current_user)
    finish(result[:text], tab: "View", level: result[:ok] ? :notice : :alert)
  end

  # GET …/slack/forms/:view_id/options?q= — investors the acting user may pick (block_suggestion)
  def options
    view = records.of_type("View").find(params[:view_id])
    user = simulated_user(view.fields["user"])
    body = ActiveRecord::Base.connected_to(role: :writing) { JSON.parse(caller_for.block_suggestion(params[:q], user).body) }
    render json: Array(body["options"]).map { |o| { id: o["value"], name: o.dig("text", "text") } }
  rescue JSON::ParserError
    render json: []
  end

  private

  def load_connection
    @connection = IntegrationConnection.find(params[:connection_id])
    authorize @connection.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless @connection.simulated? && @connection.provider == "slack"
  end

  def records = @connection.integration_simulated_records.live
  def caller_for = SlackMockCaller.new(@connection)

  def acting_user
    simulated_user(params[:as_user])
  end

  def simulated_user(external_id)
    records.of_type("User").find_by!(external_id: external_id.to_s)
  end

  def reply_text(response)
    body = JSON.parse(response.body.presence || "{}")
    body["text"].presence
  rescue JSON::ParserError
    "CapHive answered #{response.status}"
  end

  def submission_result(response)
    body = JSON.parse(response.body.presence || "{}")
    case body["response_action"]
    when "update" then { ok: true, text: body.dig("view", "blocks", 0, "text", "text").to_s.gsub(/<([^|>]+)\|([^>]+)>/, '\2') }
    when "errors" then { ok: false, text: body["errors"].values.join(" ") }
    else { ok: response.status == 200, text: "CapHive answered #{response.status}" }
    end
  rescue JSON::ParserError
    { ok: false, text: "CapHive answered #{response.status}" }
  end

  def finish(message, tab:, level: :notice)
    redirect_to integration_simulator_console_path(@connection, tab:), level => message.to_s.truncate(300)
  end
end
