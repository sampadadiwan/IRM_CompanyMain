# Post-deploy steps — add-jarvis-wow

Jarvis's briefings ("Brief me"), IC decks, stage mode, chart reveal and "open / show me" ship switched off for every firm
(briefing kinds are off per firm; stage mode needs CapHive's per-firm switch). These steps check the 15-minute sweep, prepare
Demo Capital on staging and confirm nothing is on in production. Design: `openspec/changes/add-jarvis-wow/design.md`.

## staging_in

### jarvis-wow-seed — Seed Demo Capital for stage mode and briefings
Marks Demo Capital allowed on stage, switches three briefing kinds on, adds Fund IX and an expired KYC.
```
bundle exec rake jarvis:seed_demo
```
Done when it prints "Demo Capital ready".

### jarvis-wow-stage-script — Run the 3-minute stage script
On Demo Capital in stage mode: briefing, who is late, a question in Hindi, "how do you know", then three slides. Done when the
script runs end to end and has been recorded.

### jarvis-wow-qa — Run the QA checklist
Run `openspec/changes/add-jarvis-wow/qa-checklist.md` on the staging build and fill in the sign-off table.

## production

### jarvis-wow-cron — Confirm the briefing sweep is scheduled
The sweep that notices overdue calls, expired KYCs, large payments and new documents must run. In a Rails console on the primary
app server:
```
Sidekiq::Cron::Job.find("JarvisBriefingSweepJob")&.cron
```
Done when it prints `*/15 * * * *` in this region.

### jarvis-wow-prod-off — Confirm stage mode and briefings are still off
Both are off by default; only product-approved firms are switched on. In a Rails console:
```
EntitySetting.where(jarvis_stage_allowed: true).count
JarvisHouseRule.all.count { |r| r.briefing_kinds.present? }
```
Done when both print 0 in this region, or only the approved firms.
