# frozen_string_literal: true

require "erb"

# Renders the system instruction (config/jarvis_instruction.md.erb) for one user: first name, firm name, today's date and financial year,
# the fixed rules and, after them, the firm's house rules (JarvisHouseRule). It carries no data. The names and the firm's
# preferences are user-editable text, so each is flattened to one short line before it goes into the instruction (no newline
# can start a new "rule"); the block says the fixed rules win.
module JarvisInstruction
  TEMPLATE = Rails.root.join("app/packs/ai/jarvis/config/jarvis_instruction.md.erb")
  NAME_MAX = 60
  STYLE_LINES = {
    "by_currency" => "Amounts arrive in this firm's style, crore and lakh for rupees and million and billion for other currencies: say each as its _spoken field has it.",
    "indian" => "Amounts arrive in this firm's style, crore and lakh whatever the currency: say each as its _spoken field has it. A KPI keeps the unit it was recorded in.",
    "international" => "Amounts arrive in this firm's style, million and billion whatever the currency: say each as its _spoken field has it. A KPI keeps the unit it was recorded in."
  }.freeze

  module_function

  # @param user [User]
  # @param entity [Entity]
  # @param page_ref [SupportAssistantPageRef, nil] the page the user is on, already re-checked as the user (JarvisPageContext)
  # @param house_rule [JarvisHouseRule, nil] the firm's rules to put after the fixed rules, nil for none (a firm that never saved any)
  # @param house_rules_version [Integer, nil] the version those rules are
  # @param offered [Array<String>, nil] the tools this user gets: a rule about lookups they do not have is left out. nil keeps every rule
  # @return [String]
  def render(user:, entity:, page_ref: nil, house_rule: nil, house_rules_version: nil, page_scope: nil, surface: nil, offered: nil)
    text = ERB.new(File.read(TEMPLATE), trim_mode: "-").result_with_hash(
      first_name: line(user.first_name), firm_name: line(entity.name),
      today: today_words, financial_year: financial_year_words(entity),
      # Phase 6: the firm's Outbox switch (and JarvisChanges) picks the rule about reminders; with it off Jarvis only reads (E251)
      outbox: (entity.permissions&.enable_agent_outbox? && JarvisChanges.on?(entity)) || false,
      # Managing distributions comes with Jarvis, but not for a user the policy refuses (no funds, an RM): they are told they can only look
      distributions: DistributionActionProposalPolicy.new(user, DistributionActionProposal).create?,
      # Tasks and notes, through a plan the person approves
      plans: JarvisPlanPolicy.new(user, JarvisPlan).create?,
      # D46 — "N answers ready" is said at the start only when there are some (the badge's own count: one COUNT)
      ready_count: ready_count(user),
      page: JarvisPageContext.instruction_for(page_ref, first_name: line(user.first_name)),
      scope_label: page_scope && line(JarvisPageScope.label(page_scope)),
      house_rule: house_rule, house_rules_version: house_rules_version, house_rule_lines: house_rule ? house_rule_lines(house_rule) : []
    )
    offered ? without_rules_for_others(text, offered) : text
  end

  # A rule line goes only when it names lookups and the user has none of them. A rule that says what to do WITHOUT a lookup always stays
  # ("When fund_ledger is not among your lookups, say that you cannot open the books here"), and so does the firm's own preferences block,
  # which names no lookup.
  def without_rules_for_others(text, offered)
    lookups = JarvisToolAllowlist.names
    text.lines.reject do |line|
      named = line.start_with?("- ") ? line.scan(/\b[a-z]+(?:_[a-z]+)+\b/).uniq & lookups : []
      named.any? && !named.intersect?(offered) && !line.match?(/not among your lookups|not offered/)
    end.join
  end

  # "Tuesday 22 December 2026 (2026-12-22)". A numeric date in the screen's format ("05/06/2026") can be read as two different days, and the
  # model works "last month" and "this quarter" out from it. English whatever the user's language: the whole instruction is.
  def today_words(date = Time.zone.today) = "#{date_words(date, weekday: true)} (#{date.iso8601})"

  # The firm's own financial year (EntitySetting: April in India, January in the US, unless the firm set another month)
  def financial_year_words(entity)
    setting = entity.entity_setting || EntitySetting.new
    start = setting.start_of_financial_year_date
    "#{date_words(start)} to #{date_words(start + 1.year - 1.day)} (#{start.iso8601} to #{(start + 1.year - 1.day).iso8601})"
  end

  def date_words(date, weekday: false)
    words = "#{date.day} #{I18n.t('date.month_names', locale: :en)[date.month]} #{date.year}"
    weekday ? "#{I18n.t('date.day_names', locale: :en)[date.wday]} #{words}" : words
  end

  # @return [Integer] deep answers waiting for the user; 0 for a firm whose front door is still the Support Assistant (no deep answers there)
  def ready_count(user)
    return 0 unless %w[both jarvis].include?(user.entity&.entity_setting&.jarvis_front_door)

    JarvisDeepRun.ready_count_for(user)
  end

  # The block's lines: the amount style, the decimals, the English switch, then each preference flattened to one line (E129)
  def house_rule_lines(rule)
    lines = [STYLE_LINES.fetch(rule.amount_style, STYLE_LINES["by_currency"]),
             "Use #{rule.spoken_decimals} #{'decimal'.pluralize(rule.spoken_decimals)} when speaking amounts.#{' An amount returned with two decimals (1.25 crore) keeps both.' if rule.spoken_decimals == 1}"]
    lines << "Always answer in English." if rule.answer_in_english
    lines + Array(rule.preferences).map { |text| line(text, max: JarvisHouseRule::PREFERENCE_MAX) }.compact_blank
  end

  def line(text, max: NAME_MAX)
    text.to_s.gsub(/[[:cntrl:]]+/, " ").squish.truncate(max)
  end
end
