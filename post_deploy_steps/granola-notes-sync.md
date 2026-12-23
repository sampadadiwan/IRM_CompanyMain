# Post-deploy steps — granola-notes-sync

Granola is off for every firm after the deploy. No migration, credential or cron change. Design:
`openspec/changes/granola-notes-sync/design.md`.

## staging_in

### granola-qa-checklist — Run the QA checklist
Run `openspec/changes/granola-notes-sync/qa-checklist.md` with a simulated Granola connection and record the sign-off.

### granola-real-key — Try a real Granola key
Follow `docs/modules/integrations/live_testing/granola.md` with a test workspace (Business or Enterprise plan), never a
client's. GR-M8 answers the two open questions in the design; write the answers there before the production pilot.

## production

### granola-pilot — Switch Granola on for one pilot firm
Admin › Entities › the firm › Edit: tick **Granola** under **Enabled integrations**. Done when that firm's company admin
sees **Connect** on Granola's card in Settings › Integrations. Tell them partners can connect their own from My profile.

### granola-guide-faqs — Load the new FAQs
```
bin/rails guide_faqs:import_markdown REFRESH=1
bin/rails guide_search:reindex
```
Done when the FAQ Manager lists the Granola questions of the Integrations guide.
