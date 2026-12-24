# DR drill safety — Report

> **Audience:** the reviewer of this fix. **Companions:** [Tasks](tasks.md) · [QA checklist](qa-checklist.md)
> Line numbers are as of `5a7879caae` (`git show 5a7879caae:<path>`).

## Summary

- A drill could be aimed at the live environment, its restore could be wiped by a cron tick, and a restore by hand on a
  drill server could start a second backup writer.
- The readiness check also stopped counting new passed drills. All four are fixed; a failed drill can now be torn down safely.

## The Feature — how it is meant to work

- `aws:dr_drill` rebuilds an environment in its DR region from S3 backups, verifies it and destroys it.
- It uses the same engine as a real recovery (`setup_infra`), so a drill proves the real path.
- The live environment must be untouched throughout.

### Key concepts

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Stack | One environment in one region | `production-ap-south-2` | Pulumi state |
| Home region | Where the environment normally runs | `ap-south-1` | `AWS_REGION` in `.env.<env>` |
| Staging folder | Where a backup or restore keeps its working files | `/tmp/xb_4312` | The database server |
| Writer lock | Held by whichever backup is running | — | `/var/lock/db_backup_xtra_writer.lock` |
| Armed | This server may write backups; exactly one may | — | `/etc/db_backup_enabled` |
| Drill mark | This server is a drill copy | `DR_DRILL_STACK=ap-south-2` | `.env` on the drill branch |

## Symptom

| | |
|---|---|
| **What is seen** | Found by review on 24 Dec 2026, not by an incident |
| **Reproduce** | Run `db_backup_xtra.sh incr` on an unarmed host with another `/tmp/xb_*` folder: the folder is deleted, then it prints "not armed" |
| **Who is affected** | Anyone running a drill or a recovery; users only if #1 happens |
| **How often** | #2: when a `:00`/`:30` tick lands in the restore (about 6 min on production) |
| **Since when** | #2 in restores: since the schedule is installed before the restore (Nov 2026). #4: since the Teardown column (8 Nov 2026) |

## Root Cause

1. **No region check.** `lib/tasks/aws.rake:39` defaults `setup_infra`'s region to `AWS_REGION`, the live one; `:381`
   accepts any region for a drill. The restore then deletes the database (`lib/tasks/db_backup_xtra.sh:625`).
2. **Clean-up before the checks.** `db_backup_xtra.sh:809` ran `rm -rf /tmp/xb_*` before the armed check and the lock,
   and restores took no lock. `lib/tasks/backup_db.rake:91` did the same over SSH.
3. **The mark was ignored.** `lib/tasks/backup_db.rake:145` looked only at `DR_DRILL=true`, which a hand-run restore lacks.
5. **Updates raced the deploy.** A new server catches up on missed updates at a random time after boot. One updated `libc6`
   and restarted SSH during `deploy:cleanup` (`dr_drill_in_2026_12_24_0906`). Nothing paused them.
4. **Exact column count.** `aws.rake` `dr_readiness` required 7 cells; rows with a teardown have 8.

**Why it was hard to see:** drills always passed the right region; a wiped restore looks like a download error; and the
readiness check still showed an older pass.

## Blast Radius

| Also touches this code | Changed? | Needs checking |
|---|---|---|
| Real recovery (`aws:setup_infra`) into the DR region | Only the new check | Next staging drill |
| Rebuilding in place (US) | Needs `ALLOW_LIVE_STACK=<stack>` | X5, E1 |
| Nightly full and 30-min incrementals (baked script) | Lock first, then clean-up | X6, X7, E3 |
| `DbRestoreJob` verifier | Its restore now takes the lock | Next scheduled run |
| `dr:verify`'s drill checks | No: `drill?` is unchanged | `dr_backup_schedule.feature` |
| Live boxes' older `/home/ubuntu/backup_db.sh` | No | Not covered; see Risks |

## Fix

### How it works today

```mermaid
sequenceDiagram
    participant C as Cron tick
    participant S as Backup script
    participant T as /tmp/xb_*
    participant R as Running restore
    R->>T: downloads the backup
    C->>S: incr
    rect rgb(253,236,234)
        S->>T: delete everything
        S-->>C: "not armed, skipping"
        R-->>R: files gone, restore fails, old database already deleted
    end
```

### How it works after the fix

```mermaid
sequenceDiagram
    participant C as Cron tick
    participant S as Backup script
    participant T as /tmp/xb_*
    participant R as Running restore
    R->>R: takes the lock
    R->>T: downloads the backup
    C->>S: incr
    rect rgb(232,245,233)
        S-->>C: not armed, or lock held: skip, touch nothing
        R->>T: finishes
    end
```

### What changes

| # | Before | After | Where |
|---|---|---|---|
| 1 | Any region accepted | Live stack refused, by home region or DNS | `Dr::LiveStack`, `AwsUtils#dr_live_stack_guard!` |
| 2 | Clean-up, then checks; restores unlocked | Lock, then clean-up; restores take the lock | `db_backup_xtra.sh` `start_work`, `run_baked_restore` |
| 3 | Only `DR_DRILL` keeps backups off | The drill mark does too | `Dr::BackupSchedule.never_arm?` |
| 4 | 7-cell rows only | Any row | `Dr::DrillLog.last_passed` |
| 6 | Updates could run during a recovery | Paused on new servers, on again when the run ends | `Dr::AutoUpdates`, `setup_infra` |
| 7 | Old data only warned, after 72 h, from row times | Age read from inside the backup; production fails above 90 min | `Dr::RestoredData`, `db:restore_all_remote` |
| 8 | No page was opened as a user | Smoke tests end the drill | `dr_smoke_test`, `smoke/` |
| 9 | Servers verified one by one; FAQs imported then overwritten; Ruby re-checked with apt | In parallel; skipped; checked on disk | `config/deploy.rb` |
| 10 | A forgotten or half-removed drill went unnoticed | Powers off after 3 h; AWS swept after teardown | `schedule_drill_shutdown`, `report_dr_leftovers` |
| 5 | Failed drills destroyed by hand | Guarded task, dry run by default | `aws:dr_drill_teardown` |

## Verification

All in `features/ops/dr_drill_safety.feature`.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Normal drill | Users on Mumbai | Drill Hyderabad | Allowed |
| E1 | Rebuild in place | Exact override set | Rebuild the live stack | Allowed |
| E2 | DNS unreadable | A real recovery | Rebuild the DR stack | Allowed, with a warning |
| E3 | Leftover files | Nothing running | Next backup | Cleared |
| X1 | Wrong region | Users on Mumbai | Drill Mumbai | Refused |
| X2 | After a failover | DNS points at Hyderabad | Drill Hyderabad | Refused |
| X3 | Cannot tell | Lookup failed | Drill | Refused |
| X4 | Override on a drill | Override set | Drill the live stack | Refused |
| X5 | Default region | No override | Rebuild the live stack | Refused, names the override |
| X6 | Tick on an unarmed host | Restore running | `incr` | Files untouched |
| X7 | Tick beside a full | Full running | `incr` | Files untouched |
| X8 | Restore beside a backup | Lock held | `restore_primary` | Refused, database intact |
| X9 | Restore by hand on a drill server | Mark, no flag | Restore | Backups stay off |
| X10 | Row with a teardown | 8-cell row | Readiness | Counted |
| H2 | Update already running | Service busy for 2 checks | Pause | Waits, then paused |
| E4 | Paused during a run | Paused 12 min | Verify | OK |
| X11 | Update mid-deploy | New server | Recovery starts | Timers stopped, started at the end |
| H3 | Fresh data | Production, 32 min | Verify | OK |
| E5 | Night-time gap | Production, 71 min | Verify | Warning |
| E6 | Stale staging backup | 180 min | Verify | Warning, never a failure |
| X13 | Old data | Production, 96 min, or a new backup holding old data | Verify | Fails |
| X14 | Age unprovable | Production, no heartbeat | Verify | Fails |
| X12 | Updates stayed off | Off, or paused 10 h | Verify | Warning |

**Fails against the old code:** the staging drill of 24 Dec 2026, 09:06, failed this way (X11). Also X6 and X7 (reproduced by running the old script on 24 Dec 2026).

## Security

| Item | How the fix meets it | Test |
|---|---|---|
| Destructive action on live data | Refused before anything changes; drills have no override | X1–X5 |
| Copies of client data left behind | Failed drills have a teardown command | QA B2 |

## Risks and Rollout

- **The refusal blocks a genuine recovery** → recoveries continue when lookups fail (E2) and have an override (E1).
- **The live-stack lookups, SSH clean-up and teardown task are untested against AWS** → proven by the next staging drill.
- **Restoring directly on a database server** (`sudo db_backup_xtra.sh restore_primary`) still arms it, even on a drill
  server: the drill mark lives on the app servers. Use the rake task there.
- **A server holding an older installed script keeps the bug** until it is updated (post-deploy step).

| | |
|---|---|
| **Safe to deploy alone?** | Yes |
| **Data backfill?** | No |
| **Both regions together?** | No |
| **Rollback** | Revert the commit |

### Post-deploy steps

| Step | Environment | What to do | Done when |
|---|---|---|---|
| update-backup-script | all | `rake "xtrabackup:install_format_switch[<env>]"`, then `EXECUTE=1` | "already the repo version", or no baked script on the box |

## Spec Impact

**None.** The specs already say a drill never touches the live environment.
