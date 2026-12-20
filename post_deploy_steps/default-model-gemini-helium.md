# Gemini Helium is the default model

1. `rake irm:ruby_llm:refresh_models` (the gem's bundled list does not know `gemini-helium`), then restart Puma and Sidekiq.
   Without it, every default-model call fails with "Unknown model".
2. Support agents already saved with `gemini-3.8-flash` keep it; only new ones and code defaults move.
