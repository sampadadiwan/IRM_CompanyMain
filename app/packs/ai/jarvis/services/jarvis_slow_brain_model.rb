# frozen_string_literal: true

# Which model answers a deep run (add-jarvis-slow-brain D35, with the owner's 2026-12-18 change: Gemini first).
#
# The ids live in config/jarvis_models.yml, never in Ruby. The choice is always a model whose provider key the FIRM has
# (LlmService.ruby_llm_chat falls back to CapHive's own credentials when a firm key is blank, which a deep run must never reach, X310):
#   1. the firm's pin (entity_settings.jarvis_slow_brain_model) when that model is on the firm's list (EntitySetting#available_llm_models)
#   2. else the first model of the ranking whose provider key the firm has
#   3. else nil: the run is not offered ("Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings.")
# OpenRouter is not in the ranking: a firm may still pin an OpenRouter model it has a key for.
module JarvisSlowBrainModel
  CONFIG = Rails.root.join("config/jarvis_models.yml")
  PROFILES = { full: "deep_ranking", quick: "fast_ranking" }.freeze
  # The one model of Jarvis reviews. Kept in Ruby on purpose: it is a rule, not a preference, so config/jarvis_models.yml cannot change it.
  REVIEW_MODEL = "gemini-3.8-flash"

  module_function

  # @param entity [Entity]
  # @param profile [Symbol] :full (deep) or :quick (the typed quick profile and the router's classifier)
  # @return [String, nil] a model id
  def for(entity, profile: :full)
    # Owner rule 2026-12-19: a review runs on Gemini 3.8 Flash and nothing else. No firm pin, no ranking, no other provider: the
    # firm's Gemini key or no review.
    return (REVIEW_MODEL if usable?(entity, REVIEW_MODEL)) if profile.to_s == "review"

    pin = entity.entity_setting&.jarvis_slow_brain_model.presence
    return pin if profile == :full && pin && usable?(entity, pin)

    ranking(profile).find { |model| usable?(entity, model) }
  end

  # @return [String, nil] the first other model of the ranking that the firm has a key for (the refusal retry, E332). Any other model,
  #   not only a later one: a pinned Claude that declines is retried on the firm's Gemini, which ranks first.
  def next_after(entity, model, profile: :full)
    # A declined review is never retried on another model (owner rule: Flash only)
    return nil if profile.to_s == "review"

    ranking(profile).find { |candidate| candidate != model && usable?(entity, candidate) }
  end

  # @return [Boolean] whether the model is on the firm's list (its provider's key is present on the firm)
  def usable?(entity, model)
    setting = entity.entity_setting
    return false unless setting

    setting.available_llm_models.any? { |_label, models| models.any? { |(_name, id)| id == model } }
  end

  # @return [Boolean] whether the model is a Claude model: the Anthropic-only request settings apply to it alone
  def anthropic?(model)
    LlmModels::PROVIDERS.dig(:anthropic, :models).any? { |(_name, id)| id == model }
  end

  # @return [Hash] the Anthropic settings (thinking, effort) from the config
  def anthropic_settings = config.fetch("anthropic").symbolize_keys

  def ranking(profile) = config.fetch(PROFILES.fetch(profile))

  def config = (@config ||= YAML.safe_load_file(CONFIG))

  # Tests change the file's content through a stub; a reload keeps them honest
  def reload! = (@config = nil)
end
