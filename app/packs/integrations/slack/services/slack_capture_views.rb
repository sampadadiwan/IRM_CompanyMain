# The Slack modal for "Save to CapHive" (slack-capture card ⑦, H6, H7, E12, E15, E16). All text the
# person typed or Slack sent is plain_text; nothing is mrkdwn-parsed except CapHive's own link.
module SlackCaptureViews
  CALLBACK = "caphive_capture".freeze
  KIND_LABELS = { "note" => "Note", "task" => "Task", "event" => "Calendar event" }.freeze
  # Fields only one kind uses (block ids); the date's label says what it is for that kind
  KIND_FIELDS = %w[assignee start end].freeze
  DATE_LABELS = { "note" => ["Date", "The note's date"], "task" => ["Due date", "When the task is due"],
                  "event" => ["Day", "The event's day"] }.freeze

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
    kind = kind_block(defaults)
    blocks << kind
    blocks << owner_block(defaults)
    chosen = kind.dig(:element, :initial_option, :value)
    blocks << date_block(chosen, attrs[:on] || Time.zone.today)
    blocks << input("text", "Text", { type: "plain_text_input", action_id: "text", multiline: true,
                                      initial_value: attrs[:text].to_s.first(3000) }.compact_blank)
    blocks.concat(kind_fields(chosen, attrs))
    { type: "modal", callback_id: CALLBACK, title: plain("Save to CapHive"), submit: plain("Save"), close: plain("Cancel"),
      private_metadata: metadata.to_json.first(3000), blocks: }
  end

  # "Save as" changed (block_actions): the same form with the chosen kind's fields only. Every other block is
  # kept as it came back from Slack with the same block_id, so Slack keeps what the person already entered.
  # The view is the one Slack sent back (ours, signed); only Slack's own view fields are passed on.
  def switched(view, kind)
    blocks = Array(view["blocks"]).reject { |b| KIND_FIELDS.include?(b["block_id"]) }.map do |block|
      case block["block_id"]
      when "kind" then block.deep_merge("element" => { "initial_option" => kind_option(block, kind) }.compact)
      when "on" then block.merge(date_block(kind, nil).slice(:label, :hint).deep_stringify_keys)
      else block
      end
    end
    at = (blocks.index { |b| b["block_id"] == "text" } || (blocks.size - 1)) + 1
    blocks.insert(at, *kind_fields(kind, {}).map(&:deep_stringify_keys))
    view.slice("type", "callback_id", "title", "submit", "close", "private_metadata").merge("blocks" => blocks)
  end

  def kind_fields(kind, attrs)
    case kind
    when "task"
      assignee = { type: "users_select", action_id: "assignee" }
      [input("assignee", "Assign to", assignee, optional: true, hint: "Who in CapHive does the task. Left empty, it is yours.")]
    when "event" then [input("start", "Starts", timepicker("start", attrs[:start_time]), optional: true),
                       input("end", "Ends", timepicker("end", attrs[:end_time]), optional: true)]
    else []
    end
  end

  def date_block(kind, on)
    label, hint = DATE_LABELS.fetch(kind, DATE_LABELS["note"])
    input("on", label, { type: "datepicker", action_id: "on", initial_date: on&.iso8601 }.compact, hint:)
  end

  # "Save as" tells CapHive when it changes (dispatch_action), so the form can show that kind's fields
  def kind_block(defaults)
    options = Array(defaults[:kinds]).map { |key| option(KIND_LABELS.fetch(key, key.humanize), key) }
    initial = options.find { |o| o[:value] == defaults[:kind] } || options.first
    input("kind", "Save as", { type: "static_select", action_id: "kind", options:, initial_option: initial }.compact).merge(dispatch_action: true)
  end

  def kind_option(block, kind)
    Array(block.dig("element", "options")).find { |o| o["value"] == kind }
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
