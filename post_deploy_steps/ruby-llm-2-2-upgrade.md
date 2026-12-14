# Post-deploy steps — ruby-llm-2-2-upgrade

RubyLLM 2.2.3 and the new Gemini models (commit 18aa2d223a). Each server keeps its own list of AI models:

- **The saved list wins.** `~/.cache/ruby_llm/models.json`, written by the refresh task, is read at boot instead of
  the list that ships with the gem. A server refreshed before this release can still have a list without Gemini 4 or
  Gemini 3.8 Flash, the model new agents start on.
- **Gemini 4 Neon is in neither.** It is newer than the gem's own list, so every server needs the refresh.
- A model missing from the list fails with "Unknown model".

## all

### refresh-ai-models — Refresh the AI model list on every app server
1. On **each** app server, as `ubuntu` (the user the app runs as), in the current release:
   ```
   RAILS_ENV=<env> bundle exec rake irm:ruby_llm:refresh_models
   ```
   It only asks the AI providers for their model lists, and saves the result on that server and in the database.
2. Still on each server, check that the new models are found:
   ```
   RAILS_ENV=<env> bin/rails runner 'p %w[gemini-4-carbon gemini-4-neon gemini-4-hydrogen gemini-3.8-flash].map { |m| RubyLLM.models.find(m).id }'
   ```
   It prints the four names. "Unknown model" means the refresh did not work on that server.
3. Running processes keep the old list until they restart. From your machine, at a quiet time:
   ```
   bundle exec cap <env> puma:ensure_clean_restart sidekiq:restart
   ```
   Puma restarts on all app servers at about the same time, so users may see an error for a few seconds. Sidekiq finishes its
   running jobs first.

Done when step 2 prints the four names on every app server and both services have restarted.
