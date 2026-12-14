# Post-deploy steps — capital-call-excluded-investors

Excluded investors in a capital call, the "Other investors make up any shortfall" checkbox and the cap at undrawn
commitment. The migration runs with the deploy; calls that exist on release day are never capped, so nothing needs
switching on. Design: `openspec/changes/capital-call-excluded-investors/design.md#post-deploy-steps`.

## all

### faq-import — Add the new capital call FAQs to FAQ Manager
```
bin/rails guide_faqs:import_markdown
bin/rails guide_search:reindex
```
Adds the new "excluded investors" questions from the Capital Calls user guide as published FAQ entries (existing
entries, including ones edited in FAQ Manager, are left alone), then rebuilds the FAQ search index. Done when
FAQ Manager lists "How do I leave an investor out of one capital call (excused investor)?".

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/capital-call-excluded-investors/qa-checklist.md` on the staging build and record the sign-off.
