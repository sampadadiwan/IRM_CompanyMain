# 🔴 Recovery stopped at step 5 · Install the app on both servers

**Failed** · DR drill · production (us) → us-east-2 · 24 Dec 2026, 06:44–06:52 UTC · run by thimmaiah@Inspiron

| 7:42 | — | — | — |
|:-:|:-:|:-:|:-:|
| Recovery time (RTO): command start to verified · promised ~10 min | Database restore (primary + replica together) | Checks passed · 0 warnings · 0 failed | Recovery point (RPO): data lost · promised 30 min |

## In plain words

- The rebuild of production in us-east-2 stopped at step 5 (Install the app on both servers).
- It stopped before verification, so no checks ran.
- This was a drill: the live site was not touched and nothing was switched over. The rebuilt servers are still running until they are torn down.

## Recovery point and time vs what we promise clients

| | Objective | Promised to clients | This run |
|:-:|---|---|---|
| ❌ | **Recovery point (RPO)**: How much data a real recovery would lose | 30 minutes, while backup-freshness alerts are green | not reached: the run stopped before the restore |
| ❌ | **Recovery time (RTO)**: How long until users are served again | about 10 minutes for a staging-sized dataset, scaling with database size | not reached: stopped at step 5 · Install the app on both servers |

The recovery time shown is the rebuild. A customer's full wait also includes noticing the outage, deciding to recover and switching DNS. Promises: Security questionnaire H3/H4 (docs/gtm/prerequisites/E2_security_questionnaire.md).

## Needs attention

1 item

| | Check | Seen on | What it means | What to do |
|:-:|---|---|---|---|
| ❌ | Step 5 · Install the app on both servers | — | The recovery stopped here. Error: RuntimeError: Command failed with status 1: branch=dr_drill_production_us_2026_12_24_1214 LB=true SKIP_NOTIFICATION=true SKIP_MIGRATE=true bundle exec cap production_us IRM:setup | The Capistrano error names the server and the task that failed. Full output: docs/operations/dr/runs/dr_drill_production_us_2026_12_24_1214.log |

## What the recovery did, step by step

| | # | Step | Start (UTC) | Took |
|:-:|:-:|---|---|---|
| ✅ | 1 | Prepare the infrastructure settings | 06:44:57 | **0:13** |
| ✅ | 2 | Create servers, network and load balancer | 06:45:10 | **3:52** |
| ✅ | 3 | Point the app at the new servers | 06:49:02 | **1:08** |
| ✅ | 4 | Save those settings on a recovery branch | 06:50:10 | **0:02** |
| ❌ | 5 | Install the app on both servers | 06:50:12 | **—** |

**What each step does**

- **1 · Prepare the infrastructure settings**: Points the DR stack at the newest server images and the DR region. *If it fails:* Run rake aws:dr_readiness — usually a missing server image or setting.
- **2 · Create servers, network and load balancer**: Pulumi creates the app servers, the database primary and replica, the load balancer and its certificate. *If it fails:* The Pulumi error names the resource. "Locked" means another run is in progress.
- **3 · Point the app at the new servers**: Writes the new database, Redis and search addresses into the app's settings and deploy file, waits for the servers to accept SSH, and removes old backup jobs copied from the live box. *If it fails:* A missing address means the Pulumi output is incomplete — re-run; an SSH timeout names the server.
- **4 · Save those settings on a recovery branch**: Commits only those settings to the recovery branch and pushes it, so the servers deploy exactly this code. *If it fails:* Check git access to origin and that the working tree had no conflicting edits.
- **5 · Install the app on both servers**: Installs Ruby, gems and the app on every app server. The longest step after the restore. *If it fails:* The Capistrano error names the server and the task that failed.

## Verification: what was proven

Not reached: the run stopped before verification, so no checks ran.
## What the rebuild time does and does not include

- **Included:** Creating the servers · Installing the app · Restoring the database · Rebuilding search · Every check above
- **Not included:** Noticing the outage · Deciding to recover · Switching the domain to the new servers (DNS) and the minutes it takes to spread

So the time customers would actually wait is the rebuild time plus those three.

## Proof you can check yourself

| Claim | Evidence | How to check |
|---|---|---|
| Infrastructure provisioned in us-east-2 | Pulumi update #0 — succeeded, 2026-12-24T06:45:25.000Z → 2026-12-24T06:48:55.000Z | `pulumi stack history --stack production-us-east-2` (server-side record, Pulumi console) |
| Database instances launched in us-east-2 | i-0a6f009d1556c8c50 (10.0.4.176, launched 2026-12-24T06:47:08Z); i-0b47b1c3431e5f350 (10.0.3.207, launched 2026-12-24T06:47:06Z) | CloudTrail `RunInstances` events in us-east-2; `aws ec2 describe-instances --region us-east-2` |
| Recovered stack endpoints | app servers 18.217.144.116, 18.223.188.36; DB primary 10.0.3.207, replica 10.0.4.176 | `pulumi stack output --stack production-us-east-2` |
| Drill servers silent from the start | no copied app, job or scheduler ran before the drill's own version; monitoring cut off from the internet | transcript, phase 3 |
| Application code deployed | commit `95deb2604feaffe23020ff3b65abed6ea01536bd` on branch `dr_drill_production_us_2026_12_24_1214` (pushed to origin) | `git log -1 95deb2604f`; GitHub branch push timestamp |

## Words used in this report

| | |
|---|---|
| Drill | A rehearsal: the same steps as a real recovery, in a separate copy, with the live site untouched. |
| Rebuild time | From starting the recovery command to every check passing. |
| Recovery point (RPO) | The moment the data was recovered to (the newest backup); the minutes between it and the start of the recovery are the data a real recovery would lose. |
| Recovery time (RTO) | How long until users are served again. The figure here is the rebuild, from the recovery command to a verified stack; noticing the outage, deciding to recover and the DNS switch come on top. |
| Armed | A database allowed to write backups. Exactly one may, and in a drill none. |
| Full transcript | docs/operations/dr/runs/dr_drill_production_us_2026_12_24_1214.log: every command and its output. |

---
<sub>Generated 24 Dec 2026 06:52 UTC by <code>rake aws:dr_drill</code></sub>
