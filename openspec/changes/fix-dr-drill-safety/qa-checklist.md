# DR drill safety — QA checklist

> No screens change. Every row is **(dev)**: run from a machine with the staging keys. H/E/X logic is covered by
> `features/ops/dr_drill_safety.feature`; these rows prove the parts that reach AWS.

| ☐ | ID | What to check | Steps | Expected | Pass / Fail |
|---|---|---|---|---|---|
| ☐ | B1 | Live staging is refused | `rake "aws:dr_drill[in, ap-south-1, staging.in, staging]"` | "refusing to drill"; nothing created; no new row in the drill log | |
| ☐ | H1 | A normal drill runs | The `dr-drill` skill, staging | "is not serving users", then PASSED | |
| ☐ | B2 | A leftover stack can be destroyed | `rake "aws:dr_drill_teardown[in, ap-south-2, staging.in, staging]"`, then `EXECUTE=1` | Dry run lists it; then "N resources destroyed" | |
| ☐ | X6 | A tick does not hurt a restore | During a drill's restore, on the DB server: `sudo /usr/local/bin/db_backup_xtra.sh incr` | "not armed"; the restore finishes | |
| ☐ | X10 | Readiness sees the drill | `rake "aws:dr_readiness"` after H1 | "last passed 0d ago" | |
| ☐ | R1 | Normal backups continue | `rake "s3:check_backup_freshness[staging.in]"` the next day | Within thresholds | |

Dates, mobile width, tenant isolation, page speed: N/A, no screens or emails touched.

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
