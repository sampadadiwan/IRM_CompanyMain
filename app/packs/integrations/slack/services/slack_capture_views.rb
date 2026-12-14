# The Slack modal for "Save to CapHive" (slack-capture card ⑦, H6, H7, E12, E15, E16). All text the
# person typed or Slack sent is plain_text; nothing is mrkdwn-parsed except CapHive's own link.
module SlackCaptureViews
  CALLBACK = "caphive_capture".freeze
  KIND_LABELS = { "note" => "Note", "task" => "Task", "event" => "Calendar event" }.freeze

  module_function

  # defaults: kind, kinds, attrs (text, on, start_time, end_time), owners [[id, name]], owner [id, name],
  # hint, already {owner:, on:}; metadata: source + context, echoed back on submit
  def form(defaults, metadata)
    attrs = defaults[:attrs] || {}
    blocks = []
    if (already = defaults[:already]) # E12
      blocks << section("Already saved to #{already[:owner].last} on #{I18n.l(already[:on], format: :email, locale: :en)}. " \
                        "Saving again updates that #{KIND_LABELS.fetch(defaults[:kind], 'note').downcase}.")
    end
    if (place = metadata.dig("context", "place")).present?
      poster = metadata.dig("context", "poster")
      blocks << { type: "context", elements: [plain(poster.present? ? "Posted by #{poster} in #{place}" : "From #{place}")] }
    end
    blocks << kind_block(defaults)
    blocks << owner_block(defaults)
    blocks << input("on", "Date", { type: "datepicker", action_id: "on", initial_date: (attrs[:on] || Time.zone.today).iso8601 },
                    hint: "The note's date, the task's due date or the event's day")
    blocks << input("text", "Text", { type: "plain_text_input", action_id: "text", multiline: true,
                                      initial_value: attrs[:text].to_s.first(3000) }.compact_blank)
    blocks << input("assignee", "Assign to (tasks)", { type: "users_select", action_id: "assignee" }, optional: true)
    blocks << input("start", "Starts (events)", timepicker("start", attrs[:start_time]), optional: true)
    blocks << input("end", "Ends (events)", timepicker("end", attrs[:end_time]), optional: true)
    { type: "modal", callback_id: CALLBACK, title: plain("Save to CapHive"), submit: plain("Save"), close: plain("Cancel"),
      private_metadata: metadata.to_json.first(3000), blocks: }
  end

  def kind_block(defaults)
    options = Array(defaults[:kinds]).map { |key| option(KIND_LABELS.fetch(key, key.humanize), key) }
    initial = options.find { |o| o[:value] == defaults[:kind] } || options.first
    input("kind", "Save as", { type: "static_select", action_id: "kind", options:, initial_option: initial }.compact)
  end

  # Several matches → those investors to pick from (E15); otherwise search as you type
  def owner_block(defaults)
    owners = Array(defaults[:owners])
    element = if owners.any?
                { type: "static_select", action_id: "owner", options: owners.first(20).map { |id, name| option(name, id) } }
              else
                { type: "external_select", action_id: "owner", min_query_length: 0 }
              end
    chosen = defaults[:owner] || (owners.first if owners.size == 1)
    element[:initial_option] = option(chosen.last, chosen.first) if chosen
    input("owner", "Investor", element, hint: defaults[:hint])
  end

  # H7 — the view after saving
  def saved(message, url)
    { type: "modal", callback_id: CALLBACK, title: plain("Save to CapHive"), close: plain("Done"),
      blocks: [{ type: "section", text: { type: "mrkdwn", text: "#{escape(message)} <#{url}|Open in CapHive>" } }] }
  end

  def input(block_id, label, element, optional: false, hint: nil)
    { type: "input", block_id:, optional:, label: plain(label), element:, hint: (plain(hint) if hint) }.compact
  end

  def timepicker(action_id, time)
    { type: "timepicker", action_id:, initial_time: time&.strftime("%H:%M") }.compact
  end

  def section(text) = { type: "section", text: plain(text) }
  def plain(text) = { type: "plain_text", text: text.to_s.first(150).presence || " " }
  def option(text, value) = { text: plain(text.to_s.first(75)), value: value.to_s }

  def escape(text) = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
end
