# Post-deploy steps — default-model-gemini-helium

## all
### refresh-models — Load gemini-helium into the model list
```
bin/rails irm:ruby_llm:refresh_models
```
The gem's bundled list does not know `gemini-helium`. Then restart Puma and Sidekiq. Without this, every default-model
call fails with "Unknown model". Support agents already saved with `gemini-3.8-flash` keep it; only new ones and code
defaults move.
