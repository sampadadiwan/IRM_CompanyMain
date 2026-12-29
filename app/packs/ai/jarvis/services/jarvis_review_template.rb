# frozen_string_literal: true

# Checks a firm's review template (owner, Dec 19, 2026: free text, "clarify first" → the design in
# docs/modules/ai/jarvis/jarvis_review_templates_design.md). The reader model maps each line of the firm's text to an item; nothing it
# says is trusted. Every item is checked here against the catalogue (JarvisReviewSettings.catalogue) and becomes one of:
#
#   setting   { "line", "outcome" => "setting", "key" => "due_soon_days", "value" => 5, "label", "default" }
#   hide      { "line", "outcome" => "hide", "group" => "tables", "name" => "Investors not paid" }
#   wording   { "line", "outcome" => "wording", "text" => "Open with the call's purpose." }   only how the review is written
#   cannot    { "line", "outcome" => "cannot", "reason" => "…" }                               shown, never applied
#
# A value out of range, an unknown key or name, or a wording line that recommends an investment decision is turned into "cannot" with
# the reason, so what the admin sees in the preview is exactly what Apply will store. Apply runs the same check again on what the page
# posts back (the preview travels through the browser), so a crafted post can only ever store catalogue values.
module JarvisReviewTemplate
  MAX_TEXT = 4000
  MAX_LINES = 40
  MAX_WORDING = 10
  WORDING_MAX = 200
  OUTCOMES = %w[setting hide wording cannot].freeze

  Check = Struct.new(:items, :settings, :hidden, :wording, keyword_init: true) do
    def appliable? = items.any? { |item| item["outcome"] != "cannot" }
  end

  module_function

  # @param kind [String]
  # @param raw [Array<Hash>] the reader's items (or the page's posted copy of a preview)
  # @return [Check] items in the order given, plus what Apply would store
  def check(kind, raw)
    spec = JarvisReviewSettings.catalogue.fetch(kind.to_s)
    items = Array(raw).first(MAX_LINES).filter_map { |item| item_of(spec, item.to_h.stringify_keys) }
    applied = items.reject { |item| item["outcome"] == "cannot" }
    settings = applied.select { |item| item["outcome"] == "setting" }.to_h { |item| [item["key"], item["value"]] }
    hidden = JarvisReviewSettings::HIDE_GROUPS.index_with { |group| applied.select { |i| i["outcome"] == "hide" && i["group"] == group }.map { |i| i["name"] }.uniq }
    wording = applied.select { |item| item["outcome"] == "wording" }.pluck("text").uniq.first(MAX_WORDING)
    Check.new(items: items, settings: settings, hidden: hidden.compact_blank, wording: wording)
  end

  def item_of(spec, item)
    line = item["line"].to_s.squish.truncate(300)
    return nil if line.blank?

    case item["outcome"].to_s
    when "setting" then setting_of(spec, line, item)
    when "hide" then hide_of(spec, line, item)
    when "wording" then wording_of(line, item)
    else cannot(line, item["reason"].to_s.squish.truncate(200).presence || "This is not something a review can change.")
    end
  end

  def setting_of(spec, line, item)
    key = item["key"].to_s
    setting = spec["settings"][key]
    return cannot(line, "This review has no such setting.") unless setting

    value = value_of(setting, item["value"])
    return cannot(line, range_reason(setting)) if value.nil?

    { "line" => line, "outcome" => "setting", "key" => key, "value" => value, "label" => setting["label"], "default" => setting["default"] }
  end

  # @return [Integer, Array<String>, nil] nil when the value is not a whole number in range (or not a KPI list)
  def value_of(setting, raw)
    if setting["type"] == "kpis"
      # A KPI is a name ("Revenue"), never a bare number the reader mistook for one
      names = Array(raw).map { |name| name.to_s.squish.truncate(JarvisReviewSettings::KPI_NAME) }.grep(/\p{L}/).uniq(&:downcase)
      return names.presence&.first(setting["max"])
    end

    number = Integer(raw.to_s.strip, exception: false)
    number if number&.between?(setting["min"], setting["max"])
  end

  def range_reason(setting)
    return "Name at least one KPI." if setting["type"] == "kpis"

    "#{setting['label']} must be a whole number from #{setting['min']} to #{setting['max']}."
  end

  def hide_of(spec, line, item)
    group = item["group"].to_s
    name = Array(spec.dig("hide", group)).find { |known| known.casecmp?(item["name"].to_s.squish) }
    return cannot(line, "This review has no #{group.singularize.presence || 'part'} by that name.") unless name

    { "line" => line, "outcome" => "hide", "group" => group, "name" => name }
  end

  # Wording changes how the review is written, never what it finds. One that asks for an investment recommendation is refused, the
  # same words the verifier refuses in a finding.
  def wording_of(line, item)
    text = item["text"].to_s.squish.presence || line
    return cannot(line, "Jarvis never recommends an investment decision.") if JarvisReviewNumbers::RECOMMENDATION.match?(text)

    { "line" => line, "outcome" => "wording", "text" => text.truncate(WORDING_MAX) }
  end

  def cannot(line, reason) = { "line" => line, "outcome" => "cannot", "reason" => reason }
end
