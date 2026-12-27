# ⑧ The words behind every help popup on the compliance screens: page guides, what each result or status means, and
# what a button will do before it is pressed. All of it lives in config/locales/compliance_help.en.yml, so no view holds
# help text. A page name from the URL is only ever looked up in the fixed lists below.
# Worked examples H19, H21, H22, X15 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceHelp
  SCOPE = "compliance.help".freeze

  # Page guide → the user guide's section for it
  GUIDES = {
    "home" => "compliance-home", "approvals" => "approvals", "fund" => "room-left", "register" => "the-register", "item" => "the-register",
    "result" => "how-to-read-a-result", "duties" => "duties", "facts" => "facts-to-confirm", "document" => "facts-to-confirm",
    "packs" => "packs-and-versions", "pack" => "packs-and-versions", "version" => "packs-and-versions", "attach" => "fund-packs",
    "draft" => "describe-a-check-in-words", "setup" => "setup", "fund_pack" => "fund-packs", "export" => "the-register",
    "signed" => "packs-and-versions", "onboarding" => "getting-started"
  }.freeze

  # The "What do these mean?" popups
  MEANINGS = %w[results statuses duty_states].freeze

  # Which guide a page's header button opens: "controller#action", else the controller
  PAGES = {
    "compliance_home" => "home", "compliance_requests" => "approvals", "compliance_register_items" => "register",
    "compliance_register_items#show" => "item", "compliance_results" => "result", "compliance_duties" => "duties",
    "document_facts" => "facts", "document_facts#show" => "document", "document_facts#new" => "document",
    "compliance_packs" => "packs", "compliance_packs#show" => "pack", "compliance_packs#new" => "pack",
    "compliance_pack_versions" => "version", "compliance_check_drafts" => "draft", "compliance_entity_setups" => "setup",
    "fund_compliance_packs" => "fund_pack", "fund_compliance_packs#fund_tab" => "fund", "compliance_onboarding" => "onboarding"
  }.freeze

  Guide = Struct.new(:key, :name, :what, :steps, :example, :words, :anchor, keyword_init: true)
  Meaning = Struct.new(:key, :label, :means, :to_do, keyword_init: true)
  Confirm = Struct.new(:title, :button, :cards, keyword_init: true)

  class << self
    def page_for(controller, action)
      PAGES["#{controller}##{action}"] || PAGES[controller]
    end

    # nil for a name that is not one of the pages (X15)
    def guide(page)
      return nil unless GUIDES.key?(page)

      words = I18n.t("#{SCOPE}.pages.#{page}")
      # steps_html holds <strong> around button names; it comes from the locale file only, never from a user
      Guide.new(key: page, name: words[:name], what: words[:what], steps: words[:steps_html].map(&:html_safe),
                example: words[:example], words: words[:words], anchor: GUIDES.fetch(page))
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
