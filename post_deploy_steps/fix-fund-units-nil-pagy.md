# Post-deploy steps — fix-fund-units-nil-pagy

None — no env flag, migration, rake task or data fix. The Fund Units list answers a wildcard `Accept: */*` request
and `?all=true` with the first page instead of an error as soon as the code is deployed. Nothing is stored that the
old code cannot read, so a rollback is a plain revert. QA runs
`openspec/changes/fix-fund-units-nil-pagy/qa-checklist.md` on staging as part of the change's sign-off.
