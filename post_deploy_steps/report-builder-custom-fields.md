# Post-deploy steps — report-builder-custom-fields

None — the change is additive: no env flag, no migration, no rake task and no data to fix. Custom field columns
appear in the Report Builder for every firm as soon as the code is deployed, and existing reports are unchanged
until someone adds one. QA runs `openspec/changes/report-builder-custom-fields/qa-checklist.md` on staging as part of
the change's sign-off.
