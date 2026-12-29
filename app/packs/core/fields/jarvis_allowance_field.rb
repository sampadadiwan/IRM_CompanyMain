require "administrate/field/number"

# One of a firm's Jarvis allowances in Admin › Entity settings (design D9; add-jarvis-slow-brain D36 adds the three deep-answer ones). A
# number, or blank for "use the default": the form shows the default and the ceiling as a hint and a tooltip so a super admin sees what
# blank means without opening code.
class JarvisAllowanceField < Administrate::Field::Number
  # Deep-answer columns => their default (the Support Assistant's daily count is the Support Assistant's own default)
  DEEP_DEFAULTS = { "jarvis_deep_runs_per_day" => -> { JarvisDeepLimits::DEFAULTS[:deep_runs_per_day] },
                    "jarvis_deep_lookups_per_run" => -> { JarvisDeepLimits::DEFAULTS[:lookups_per_run] },
                    "support_questions_per_day" => -> { SupportAssistantLimits::DAILY_QUESTION_LIMIT } }.freeze

  # @return [Symbol] the JarvisLimits key, e.g. :lookups_per_minute for jarvis_lookups_per_minute
  def limit_key
    attribute.to_s.delete_prefix("jarvis_").to_sym
  end

  def deep? = DEEP_DEFAULTS.key?(attribute.to_s)

  def default_value = deep? ? DEEP_DEFAULTS.fetch(attribute.to_s).call : JarvisLimits::DEFAULTS.fetch(limit_key)

  def ceiling = deep? ? JarvisDeepLimits::CEILINGS.fetch(attribute) : JarvisLimits::CEILINGS.fetch(limit_key)

  # "Blank = default 30 (1 to 120)"
  def hint
    range = ceiling.end ? "#{ceiling.begin} to #{ceiling.end}" : "at least #{ceiling.begin}"
    "Blank = default #{default_value} (#{range})"
  end
end
