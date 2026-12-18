# frozen_string_literal: true

# What a firm's users may spend on deep answers (add-jarvis-slow-brain D36). Three numbers per firm in entity_settings (blank = the
# default; only CapHive super admins set them), checked under the user's row lock when a run starts (JarvisDeepRun.start!):
#
#   deep_runs_per_day            runs a user may start in a day (default 20, 1-200); one cancelled before a model call does not count
#   lookups_per_run              lookups one run may make (default 50, 10-100)
#   support_questions_per_day    the Support Assistant's daily count, shared with the window and WhatsApp (default 50, 1-500)
# plus one running deep answer per user at a time (fixed).
module JarvisDeepLimits
  Allowance = Struct.new(:deep_runs_per_day, :lookups_per_run, :questions_per_day)

  DEFAULTS = { deep_runs_per_day: 20, lookups_per_run: 50 }.freeze
  # The ceilings, keyed by the entity_settings column
  CEILINGS = { jarvis_deep_runs_per_day: 1..200, jarvis_deep_lookups_per_run: 10..100, support_questions_per_day: 1..500 }.freeze
  LABELS = { jarvis_deep_runs_per_day: "Jarvis deep answers a day", jarvis_deep_lookups_per_run: "Jarvis lookups per deep answer",
             support_questions_per_day: "Support Assistant questions a day" }.freeze
  # The quick profile (typed A/B without voice, phase 6): lookups and seconds
  QUICK_LOOKUPS = 10

  module_function

  # @param entity [Entity]
  # @return [Allowance] the firm's own numbers, or the defaults where blank
  def for(entity)
    setting = entity.entity_setting
    Allowance.new(setting&.jarvis_deep_runs_per_day || DEFAULTS[:deep_runs_per_day],
                  setting&.jarvis_deep_lookups_per_run || DEFAULTS[:lookups_per_run],
                  SupportAssistantLimits.daily_limit(entity))
  end

  # @param user [User]
  # @param agent [SupportAgent] the firm's Support Assistant (its question count is shared)
  # @return [Symbol, nil] :running, :deep_limit, :question_limit, or nil when a run may start
  def check(user, agent)
    return :running if JarvisDeepRun.active.exists?(user_id: user.id)
    return :deep_limit if runs_today(user) >= self.for(user.entity).deep_runs_per_day
    return :question_limit if SupportAssistantLimits.daily_limit_reached?(user, agent)

    nil
  end

  # @return [Integer] runs created today that count (indexed on user_id, created_at)
  def runs_today(user)
    JarvisDeepRun.where(user_id: user.id).counted_today.count
  end

  # @return [String] the words for a refusal key, with the firm's own number
  def message(key, entity)
    allowance = self.for(entity)
    case key
    when :running then "I'm still working on your last 'why' question — I'll tell you when it's ready."
    when :deep_limit then "You've reached today's limit of #{allowance.deep_runs_per_day} deep answers. Ask again tomorrow."
    else SupportAssistantLimits.daily_limit_message(entity)
    end
  end
end
