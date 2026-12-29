module LlmModels
  # Curated list of current models per provider.
  # key_field maps to the column on EntitySetting that holds the API key.
  # A provider only appears in the UI if that key is present on the entity.
  PROVIDERS = {
    openai: {
      key_field: :openai_api_key,
      label: "OpenAI",
      models: [
        ["GPT-5.5",      "gpt-5.5"],
        ["GPT-5.5 Pro",  "gpt-5.5-pro"],
        ["GPT-5.4",      "gpt-5.4"],
        ["GPT-5.4 Pro",  "gpt-5.4-pro"],
        ["GPT-5.4 Mini", "gpt-5.4-mini"],
        ["GPT-5.4 Nano", "gpt-5.4-nano"],
        ["GPT-5 Mini",   "gpt-5-mini"],
        ["GPT-5 Nano",   "gpt-5-nano"]
      ]
    },
    anthropic: {
      key_field: :anthropic_api_key,
      label: "Anthropic",
      models: [
        # Claude 5.5 (add-jarvis-slow-brain): a Claude model is used for deep answers only when a firm pins one
        ["Claude Opus 5.5",   "claude-opus-5-5"],
        ["Claude Sonnet 5.5", "claude-sonnet-5-5"],
        ["Claude Haiku 5.5",  "claude-haiku-5-5"],
        ["Claude Opus 4.7",   "claude-opus-4-7"],
        ["Claude Sonnet 4.6", "claude-sonnet-4-6"],
        ["Claude Haiku 4.5",  "claude-haiku-4-5-20251001"]
      ]
    },
    gemini: {
      key_field: :gemini_api_key,
      label: "Google Gemini",
      # Gemini 4 Neon is newer than the list bundled with ruby_llm 2.2.3: a server needs
      # `rake irm:ruby_llm:refresh_models` (then a restart) or it fails with "Unknown model".
      models: [
        ["Gemini 4 Carbon",   "gemini-4-carbon"],
        ["Gemini 4 Neon",     "gemini-4-neon"],
        ["Gemini 4 Hydrogen", "gemini-4-hydrogen"],
        # The default for new agents (SupportAgent#llm_model) and for Jarvis; like Neon it needs the registry refresh
        ["Gemini Helium",     "gemini-helium"],
        ["Gemini 3.8 Flash",  "gemini-3.8-flash"],
        ["Gemini 3.7 Flash",  "gemini-3.7-flash"],
        ["Gemini 3 Flash",    "gemini-3-flash-preview"]
      ]
    },
    openrouter: {
      key_field: :openrouter_api_key,
      label: "OpenRouter",
      models: [
        ["Kimi K2",            "moonshotai/kimi-k2"],
        ["Kimi K2 Thinking",   "moonshotai/kimi-k2-thinking"],
        ["Qwen 3.6 Flash",     "qwen/qwen3.6-flash"],
        ["Qwen 3.6 Plus",      "qwen/qwen3.6-plus"],
        ["Qwen 3.6 Max",       "qwen/qwen3.6-max-preview"],
        ["Qwen 3 Max",         "qwen/qwen3-max"],
        ["Qwen 3 Coder",       "qwen/qwen3-coder"],
        ["DeepSeek R1",        "deepseek/deepseek-r1"],
        ["DeepSeek V4 Flash",  "deepseek/deepseek-v4-flash"],
        ["DeepSeek V4 Pro",    "deepseek/deepseek-v4-pro"],
        ["MiniMax M2.7",       "minimax/minimax-m2.7"]
      ]
    }
  }.freeze
end
