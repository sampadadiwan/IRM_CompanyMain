# Post-deploy steps — add-jarvis-console

Jarvis Phase 1 (comparisons, charts, tiles, house rules, Jarvis activity, typed questions) ships switched off for every firm,
like Phase 0. These steps check the release and run the Phase 1 exit test on the made-up Demo Capital firm on staging.
Design: `openspec/changes/add-jarvis-console/design.md`.

## staging_in

### jarvis-console-restart — Restart Puma and Sidekiq
The release adds `app/packs/ai/jarvis/views/jarvis_house_rules` and `jarvis_turns` and migrations; a restart is what makes the
new folders load. Done when both are restarted and Settings shows "Jarvis house rules" and "Jarvis activity" for a company
admin of a firm with Jarvis on.

### jarvis-console-seed — Add the comparison data to Demo Capital
```
bundle exec rake jarvis:seed_demo
```
Adds Saffron Foods, Kestrel Labs and Nilgiri Health with quarterly Revenue and EBITDA, and the extra investors for name
questions. Safe to run again (nothing is added twice). Done when it prints "Demo Capital ready".

### jarvis-console-demo — Run demo script steps 1-4 and score the console set
As a Demo Capital GP, run steps 1-4 of the demo script and the 12 questions of the console set, then:
```
bundle exec rake jarvis:score SET=console SESSION_IDS=<the session ids of the run>
```
Done when the score table is shared with product.

### jarvis-console-qa — Run the QA checklist
Run `openspec/changes/add-jarvis-console/qa-checklist.md` on the staging build and record the sign-off.

## production

### jarvis-console-docs-index — Confirm the documents index was built
This release adds an online index (`ALGORITHM=INPLACE, LOCK=NONE`) on the very large `documents` table. After the deploy, in a
Rails console:
```
ActiveRecord::Base.connection.index_exists?(:documents, [:entity_id, :created_at])
```
Done when it returns true in IN and US.

### jarvis-console-prod-off — Confirm Jarvis is still off
Nothing to switch on. Confirm no firm has the Jarvis permission ticked unless product decided so (Admin › Entities).
