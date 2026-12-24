# One command for disaster recovery

> **Status: design for approval.** Nothing here is built. Specs, low-level design and tasks follow once [design.md](design.md) is approved.
> Depends on `fix-dr-drill-safety`.

## Why

- The drill is the most tested recovery path we have, but it cannot be used for a real outage: it leaves backups off,
  blocks user email and may destroy what it built.
- The real path (`aws:setup_infra`) uses the same engine, but no drill has run it **without the primary region**. With
  Mumbai's S3 down it fails three ways: Pulumi state, the database backups and the documents all come from Mumbai.

## What changes

- One command, two modes: `aws:dr[env, rehearse]` and `aws:dr[env, recover]`.
- Both read everything from the DR region, so every rehearsal proves the real case.
- The release to deploy is the one that was live, not whatever is checked out.
- The old names stay and call the new command.

## Workflow journey

| Step | Rehearse | Recover |
|---|---|---|
| 1. Check | `aws:dr_readiness` | Same |
| 2. Start | `rake "aws:dr[production.in, rehearse]"` | `rake "aws:dr[production.in, recover]"`, then type the stack name |
| 3. Rebuild and verify | Same engine, same checks | Same |
| 4. Report | RTO and RPO against the promise | Same |
| 5. Go live | Never | `aws:dns_cutover`, typed confirmation |
| 6. Afterwards | Destroyed; `KEEP=true` keeps it | Backups already running in the DR region |

## Not included

- US: no DR stack exists. It gets the same command once one does.
- Automatic failover. Declaring a disaster and switching DNS stay human decisions.
- A database-only failure: promoting the replica loses almost no data and stays the first choice.
