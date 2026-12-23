# Post-deploy steps — fix-notifications-nil-delivery-counts

None — no env flag, migration, rake task or data fix. The Notifications list answers a wildcard `Accept: */*`
request with the page and its delivery cards instead of an error as soon as the code is deployed. Nothing is
stored that the old code cannot read, so a rollback is a plain revert. QA runs
`openspec/changes/fix-notifications-nil-delivery-counts/qa-checklist.md` on staging as part of the change's sign-off
(rows B1, B2 and R2 need MySQL, so they cannot be covered by the automated tests).
