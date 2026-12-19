# frozen_string_literal: true

# The cut-offs a review runs with for one firm and one review kind (owner, Dec 19, 2026: a firm shapes its reviews with a free-text
# template). The catalogue (config/jarvis_review_settings.yml) says what may change and its default; the firm's applied template
# (JarvisHouseRule#review_templates, checked by JarvisReviewTemplate) says what it changed. A review only ever reads values that passed
# that check, so a cut-off moves but every figure is still worked out in Ruby.
#
#   settings = JarvisReviewSettings.for(entity, "capital_call")
#   settings[:due_soon_days]          # 5 when the firm's template says so, else 7 (the catalogue default)
#   settings.hidden?(:tiles, "Due date")
#   settings.wording                  # ["Open with the call's purpose."], for the writer only
#   settings.version                  # 3, or nil when the firm has no template for this kind
class JarvisReviewSettings
  CATALOGUE_PATH = Rails.root.join("app/packs/ai/jarvis/config/jarvis_review_settings.yml")
  HIDE_GROUPS = %w[sections tiles tables].freeze
  TYPES = %w[days count percent kpis].freeze
  KPI_NAME = 60

  # @return [Hash{String => Hash}] kind => { "title", "settings", "hide" }; checked once when loaded
  def self.catalogue
    @catalogue ||= YAML.safe_load_file(CATALOGUE_PATH).each_value do |kind|
      kind["settings"].each_value { |spec| raise ArgumentError, "type #{spec['type']}" unless TYPES.include?(spec["type"]) }
    end.freeze
  end

  def self.kinds = catalogue.keys

  # The text a firm starts from: every setting at today's default, one per line, in the words the reader is shown. Editing a number is
  # the simplest template there is; anything else the firm adds is read the same way.
  def self.starter_text(kind)
    spec = catalogue.fetch(kind.to_s)
    spec["settings"].map do |_key, setting|
      value = setting["type"] == "kpis" ? Array(setting["default"]).join(", ") : setting["default"]
      "#{setting['label']}: #{value}"
    end.join("\n")
  end

  # @param entity [Entity]
  # @param kind [String] a review kind with a catalogue entry
  # @return [JarvisReviewSettings]
  def self.for(entity, kind)
    applied = JarvisHouseRule.for(entity).review_template(kind)
    new(kind, applied)
  end

  # @param applied [Hash, nil] the firm's applied template for this kind ("settings", "hidden", "wording", "version", "applied_at")
  def initialize(kind, applied = nil)
    @kind = kind.to_s
    @spec = self.class.catalogue.fetch(@kind)
    @applied = applied.to_h
  end

  # The firm's value when its applied template set one, else the catalogue default. An unknown key is a bug, not a firm's choice.
  def [](key)
    spec = @spec["settings"].fetch(key.to_s)
    @applied.fetch("settings", {}).fetch(key.to_s, spec["default"])
  end

  # A tile or table is matched by the start of its name ("KPIs" hides "KPIs, report to Sep 30, 2026"); a section by its whole title
  def hidden?(group, name)
    list = Array(@applied.dig("hidden", group.to_s))
    return list.include?(name.to_s) if group.to_s == "sections"

    list.any? { |hidden| name.to_s.start_with?(hidden) }
  end

  def wording = Array(@applied["wording"])

  def version = @applied["version"]

  def applied_at = @applied["applied_at"]

  def template? = @applied.present?

  # What the card's "How I know" says and the review stores: which template shaped it
  def summary
    return nil unless template?

    changed = @applied.fetch("settings", {}).size + HIDE_GROUPS.sum { |group| Array(@applied.dig("hidden", group)).size }
    { "version" => version, "applied_at" => applied_at, "changed" => changed, "wording" => wording.size }
  end
end
