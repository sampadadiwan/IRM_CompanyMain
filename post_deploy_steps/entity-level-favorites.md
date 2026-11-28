# Post-deploy steps — entity-level-favorites

None — the migration backfills each favorite's firm from its creator and its `target_digest` from its link, and keeps
every existing favorite "Only me". Favorites whose creator has no firm are removed by the migration (they could never
be listed under the firm scope). No flag, rake task or data fix. QA runs
`openspec/changes/archive/2026-11-28-entity-level-favorites/qa-checklist.md` on staging as part of the change's sign-off.
