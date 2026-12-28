# Slack's verified request bodies → InboundRequest (slack-capture card ⑦). No database access.
# Slash commands are form fields; interactivity (shortcut, option search, form submit, kind change) sends one
# `payload` JSON field. Channel ids and message timestamps are format-checked before use.
module SlackInboundParser
  CHANNEL = /\A[CGD][A-Z0-9]{2,20}\z/
  TS = /\A\d{9,11}\.\d{6}\z/
  TEAM_DOMAIN = /\A[a-z0-9-]{1,60}\z/

  module_function

  def command(params, simulated:)
    raise IntegrationProvider::InboundInvalid, "command" unless params["command"].to_s == "/caphive"

    parsed = SlackCommandParser.call(params["text"])
    InboundRequest.build(provider_key: "slack", account_key: params["team_id"].to_s, simulated:, external_user_id: params["user_id"].to_s,
                         action: parsed.action, kind: parsed.kind || "note", owner_name: parsed.owner_name, attrs: parsed.attrs,
                         context: { "place" => place(params["channel_name"]) }.compact,
                         raw: { "surface" => "command", "trigger_id" => params["trigger_id"], "response_url" => params["response_url"] })
  end

  def interaction(payload, simulated:)
    case payload["type"]
    when "message_action" then shortcut(payload, simulated)
    when "block_suggestion" then suggestion(payload, simulated)
    when "view_submission" then submission(payload, simulated)
    when "block_actions" then kind_switch(payload, simulated)
    else raise IntegrationProvider::InboundInvalid, "type"
    end
  end

  # "Save as" changed on the open form: show that kind's fields (views.update). Only our form's kind select.
  def kind_switch(payload, simulated)
    view = payload["view"] || {}
    action = Array(payload["actions"]).first || {}
    raise IntegrationProvider::InboundInvalid, "callback" unless view["callback_id"] == SlackCaptureViews::CALLBACK
    raise IntegrationProvider::InboundInvalid, "action" unless action["action_id"] == "kind" && action["block_id"] == "kind"
    raise IntegrationProvider::InboundInvalid, "view" unless view["id"].to_s.match?(/\A[A-Z0-9]{2,30}\z/)

    InboundRequest.build(provider_key: "slack", account_key: payload.dig("team", "id").to_s, simulated:, external_user_id: payload.dig("user", "id").to_s,
                         action: :switch_kind, kind: action.dig("selected_option", "value").to_s,
                         raw: { "surface" => "switch", "view_id" => view["id"], "view_hash" => view["hash"].to_s, "view" => view })
  end

  # H6 — the message shortcut: prepare the form for this message
  def shortcut(payload, simulated)
    channel = payload["channel"] || {}
    message = payload["message"] || {}
    source = source_id(channel["id"], message["ts"])
    InboundRequest.build(provider_key: "slack", account_key: payload.dig("team", "id").to_s, simulated:, external_user_id: payload.dig("user", "id").to_s,
                         action: :prepare, kind: "note", source:, attrs: { on: Time.zone.today },
                         context: { "place" => place(channel["name"]), "poster_id" => message["user"].presence,
                                    "permalink" => permalink(payload.dig("team", "domain"), channel["id"], message["ts"]) }.compact,
                         raw: { "surface" => "shortcut", "trigger_id" => payload["trigger_id"], "response_url" => payload["response_url"],
                                "message_text" => message["text"].to_s, "files" => Array(message["files"]).size })
  end

  def suggestion(payload, simulated)
    InboundRequest.build(provider_key: "slack", account_key: payload.dig("team", "id").to_s, simulated:, external_user_id: payload.dig("user", "id").to_s,
                         action: :search, query: payload["value"].to_s.first(100), raw: { "surface" => "suggestion" })
  end

  # H7 — the form submitted; metadata is re-validated (only our own fields, formats checked)
  def submission(payload, simulated)
    view = payload["view"] || {}
    raise IntegrationProvider::InboundInvalid, "callback" unless view["callback_id"] == SlackCaptureViews::CALLBACK

    values = view.dig("state", "values") || {}
    pick = ->(block, key) { values.dig(block, block, key) }
    meta = JSON.parse(view["private_metadata"].presence || "{}")
    source = meta["source"].to_s
    source = nil unless source.match?(%r{\A[CGD][A-Z0-9]{2,20}/\d{9,11}\.\d{6}\z})
    on = date(pick.call("on", "selected_date"))
    attrs = { text: pick.call("text", "value").to_s, on:, due: on, assignee_external_id: pick.call("assignee", "selected_user"),
              start_time: time(on, pick.call("start", "selected_time")), end_time: time(on, pick.call("end", "selected_time")) }.compact
    context = (meta["context"].is_a?(Hash) ? meta["context"] : {}).slice("place", "poster", "permalink").transform_values { |v| v.to_s.first(200) }
    context.delete("permalink") unless context["permalink"].to_s.match?(%r{\Ahttps://[a-z0-9-]+\.slack\.com/archives/})
    InboundRequest.build(provider_key: "slack", account_key: payload.dig("team", "id").to_s, simulated:, external_user_id: payload.dig("user", "id").to_s,
                         action: :save, kind: pick.call("kind", "selected_option")&.dig("value").to_s.presence || "note",
                         owner_id: pick.call("owner", "selected_option")&.dig("value").to_s.presence || 0, attrs:, source:, context:,
                         raw: { "surface" => "submission" })
  rescue JSON::ParserError
    raise IntegrationProvider::InboundInvalid, "metadata"
  end

  def source_id(channel_id, ts)
    return nil unless channel_id.to_s.match?(CHANNEL) && ts.to_s.match?(TS)

    "#{channel_id}/#{ts}"
  end

  def permalink(domain, channel_id, ts)
    return nil unless domain.to_s.match?(TEAM_DOMAIN) && source_id(channel_id, ts)

    "https://#{domain}.slack.com/archives/#{channel_id}/p#{ts.delete('.')}"
  end

  def place(channel_name)
    name = channel_name.to_s.first(80)
    return nil if name.blank? || name == "directmessage" || name == "privategroup"

    name.start_with?("#") ? name : "##{name}"
  end

  def date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def time(day, value)
    return nil unless day && value.to_s.match?(/\A\d{2}:\d{2}\z/)

    Time.zone.parse("#{day.iso8601} #{value}")
  end
end
