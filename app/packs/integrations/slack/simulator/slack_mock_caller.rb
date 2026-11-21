# Slack calling CapHive (integration-simulated-systems D10): form-encoded bodies signed exactly as
# Slack signs them — X-Slack-Request-Timestamp plus X-Slack-Signature = "v0=" + HMAC-SHA256 of
# "v0:<timestamp>:<body>" with the app's signing secret
# (https://api.slack.com/authentication/verifying-requests-from-slack). Simulated connections use the
# simulated app's signing secret. First used by slack-capture. Worked example H8.
class SlackMockCaller < IntegrationMockCaller
  SIGNING_SECRET = "simulated-signing-secret".freeze

  def self.sign(body, timestamp, secret: SIGNING_SECRET)
    "v0=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "v0:#{timestamp}:#{body}")}"
  end

  PATH = "/integrations/inbound/slack".freeze

  # ── Slack's capture requests, as Slack shapes them (slack-capture card ⑦) ──
  # user: a simulated User record; message: a simulated Message record
  def message_action(message, user)
    channel = message.fields["channel"].to_s.delete_prefix("#")
    payload = base(user).merge(type: "message_action", callback_id: "save_to_caphive", trigger_id: trigger(user),
                               response_url: "https://hooks.slack.com/actions/#{team_id}/1/sim",
                               channel: { id: channel_id, name: channel },
                               message: { type: "message", ts: message.external_id, text: message.fields["text"].to_s,
                                          user: message.fields["user"].presence || user.external_id })
    interact(payload)
  end

  def slash_command(text, user)
    deliver_form(path: PATH, params: { command: "/caphive", text:, team_id:, team_domain: "simulated", user_id: user.external_id,
                                       user_name: user.fields["name"], channel_id:, channel_name: channel_name,
                                       trigger_id: trigger(user), response_url: "https://hooks.slack.com/commands/#{team_id}/1/sim" })
  end

  def block_suggestion(query, user)
    interact(base(user).merge(type: "block_suggestion", action_id: "owner", block_id: "owner", value: query.to_s))
  end

  # values: { "kind" =>, "owner" =>, "on" =>, "text" =>, "assignee" =>, "start" =>, "end" => } from the console form
  def view_submission(view_record, values, user)
    view = view_record.fields["view"] || {}
    state = {
      "kind" => { "kind" => { "type" => "static_select", "selected_option" => option(values["kind"]) } },
      "owner" => { "owner" => { "type" => "external_select", "selected_option" => option(values["owner"]) } },
      "on" => { "on" => { "type" => "datepicker", "selected_date" => values["on"].presence } },
      "text" => { "text" => { "type" => "plain_text_input", "value" => values["text"].to_s } },
      "assignee" => { "assignee" => { "type" => "users_select", "selected_user" => values["assignee"].presence } },
      "start" => { "start" => { "type" => "timepicker", "selected_time" => values["start"].presence } },
      "end" => { "end" => { "type" => "timepicker", "selected_time" => values["end"].presence } }
    }
    interact(base(user).merge(type: "view_submission", view: { id: view_record.external_id, callback_id: view["callback_id"],
                                                               private_metadata: view["private_metadata"], state: { values: state } }))
  end

  # A Slack request with form params (slash commands; interactivity sends payload=<json>)
  def deliver_form(path:, params:, timestamp: Time.current.to_i)
    body = URI.encode_www_form(params)
    deliver(path:, body:, headers: { "CONTENT_TYPE" => "application/x-www-form-urlencoded",
                                     "HTTP_X_SLACK_REQUEST_TIMESTAMP" => timestamp.to_s,
                                     "HTTP_X_SLACK_SIGNATURE" => self.class.sign(body, timestamp) })
  end

  private

  def interact(payload) = deliver_form(path: PATH, params: { payload: payload.to_json })

  def base(user)
    { team: { id: team_id, domain: "simulated" }, user: { id: user.external_id, name: user.fields["name"] }, api_app_id: "ASIMULATED" }
  end

  def team_id = connection.inbound_account_key.presence || connection.settings_hash["team_id"].to_s
  def channel_id = connection.settings_hash["channel_id"].presence || "CSIM00001"
  def channel_name = connection.settings_hash["channel"].to_s.delete_prefix("#").presence || "simulated"
  def trigger(user) = "TRIGSIM.#{SecureRandom.hex(4)}.#{user.external_id}"
  def option(value) = value.present? ? { "value" => value.to_s } : nil
end
