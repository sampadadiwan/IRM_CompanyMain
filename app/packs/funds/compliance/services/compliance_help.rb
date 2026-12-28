# ⑧ The words behind every help popup on the compliance screens: the guides of three forms, what each result or status means, and
# what a button will do before it is pressed. All of it lives in config/locales/compliance_help.en.yml, so no view holds
# help text. A page name from the URL is only ever looked up in the fixed lists below.
# Worked examples H19, H21, H22, X15 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceHelp
  SCOPE = "compliance.help".freeze

  # The forms that open in a popup and carry their guide folded inside (_guide_details). Pages have no guide of their own
  GUIDES = %w[attach export signed].freeze

  # The "What do these mean?" popups
  MEANINGS = %w[results statuses duty_states].freeze

  Guide = Struct.new(:key, :name, :what, :steps, :example, :words, keyword_init: true)
  Meaning = Struct.new(:key, :label, :means, :to_do, keyword_init: true)
  Confirm = Struct.new(:title, :button, :cards, keyword_init: true)

  class << self
    # nil for a name that is not one of these forms
    def guide(page)
      return nil unless GUIDES.include?(page)

      words = I18n.t("#{SCOPE}.pages.#{page}")
      # steps_html holds <strong> around button names; it comes from the locale file only, never from a user
      Guide.new(key: page, name: words[:name], what: words[:what], steps: words[:steps_html].map(&:html_safe),
                example: words[:example], words: words[:words])
    end

    def meanings(list)
      return nil unless MEANINGS.include?(list)

      I18n.t("#{SCOPE}.meanings.#{list}").map { |key, m| Meaning.new(key: key.to_s, label: m[:label], means: m[:means], to_do: m[:do]) }
    end

    # What a button does, for its before-you-click popup. vars fill %{names} in the words
    def confirm(key, **vars)
      base = "#{SCOPE}.confirm.#{key}"
      cards = I18n.t("#{base}.cards").each_index.map { |i| card("#{base}.cards", i, vars) }
      Confirm.new(title: I18n.t("#{base}.title", **vars), button: I18n.t("#{base}.button"), cards:)
    end

    private

    # [tint, icon, title, text], as ReportBuilderHelper#action_summary draws them
    def card(base, index, vars)
      c = I18n.t(base)[index]
      [c[:tint], "ti-#{c[:icon]}", *[c[:title], c[:text]].map { |words| vars.empty? ? words : I18n.interpolate(words, vars) }]
    end
  end
end
