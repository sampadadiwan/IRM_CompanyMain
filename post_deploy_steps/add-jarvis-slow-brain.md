# Post-deploy steps — add-jarvis-slow-brain

Jarvis's slow brain (deep answers on the strongest model the firm has a key for, how-to answers from the user guides, typed
mode and the front door) ships with every firm on the Support Assistant front door. These steps refresh the model list, check
the schedule, set up the made-up Demo Capital firm on staging and confirm nothing switched on in production. Design:
`openspec/changes/add-jarvis-slow-brain/design.md`.

## all

### jarvis-sb-models — Refresh the model list
Claude Opus 5.5, Sonnet 5.5 and Haiku 5.5 are newer than the model list bundled with the gem.
```
bundle exec rake irm:ruby_llm:refresh_models
```
Then restart web and Sidekiq. Done when `RubyLLM.models.find("claude-opus-5-5")` works in a Rails console.

### jarvis-sb-restart — Restart web and Sidekiq
New config files and classes under `app/packs/ai/jarvis` are not loaded by a running process. Restart both. Done when a deep run
starts on the demo firm (or, in production, when the Sidekiq web page lists the new jobs).

### jarvis-sb-schedule — Confirm the stuck-run sweep is scheduled
Lost deep runs are failed by a sweep every 10 minutes. In a Rails console:
```
Sidekiq::Cron::Job.find("JarvisDeepRunSweepJob")&.cron
```
Done when it prints `every 10 minutes`.

## staging_in

### jarvis-sb-seed — Seed Demo Capital and the 30 gold scenarios
```
bundle exec rake jarvis:seed_demo
bundle exec rake jarvis:gold:scenarios
```
Done when the second command prints "30 scenarios ready".

### jarvis-sb-baseline — Live gold score for both engines
Needs Demo Capital's own Gemini and Anthropic keys (Admin › Entities).
```
bundle exec rake jarvis:gold:score ENGINE=both MODE=live
```
Share the summary with product. This is the phase exit test (Jarvis at least Support Assistant + 10, no outright failures).

### jarvis-sb-both — Switch Demo Capital's front door to Both
Admin › Entities › Demo Capital › Jarvis › Front door: Both. Done when a typed "why" question on Demo Capital offers Dig deeper
and the deep card appears.

### jarvis-sb-qa — Run the QA checklist
Run `openspec/changes/add-jarvis-slow-brain/qa-checklist.md` on the staging build and fill in the sign-off table.

## production_in

### jarvis-sb-topics-in — Count what the Support Assistant is asked
Counts only, no text. The output confirms the three checklists (design D51).
```
bundle exec rake jarvis:support_topics DAYS=90
```
Send the counts to product.

### jarvis-sb-prod-off-in — Confirm every front door is still Support Assistant
Nothing switches on at release. In a Rails console:
```
EntitySetting.where.not(jarvis_front_door: "support_assistant").count
```
Done when it prints 0, or only the firms product approved.

## production_us

### jarvis-sb-topics-us — Count what the Support Assistant is asked
```
bundle exec rake jarvis:support_topics DAYS=90
```
Send the counts to product (the US region has its own data; do not copy values from IN).

### jarvis-sb-prod-off-us — Confirm every front door is still Support Assistant
In a Rails console:
```
EntitySetting.where.not(jarvis_front_door: "support_assistant").count
```
Done when it prints 0, or only the firms product approved.
