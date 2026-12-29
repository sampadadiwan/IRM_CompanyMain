# 🔴 Recovery stopped at step 2 · Create servers, network and load balancer

**Failed** · DR drill · production (in) → ap-south-2 · 24 Dec 2026, 15:59–16:02 UTC · run by thimmaiah@Inspiron

| 2:43 | — | — | — |
|:-:|:-:|:-:|:-:|
| Recovery time (RTO): command start to verified · promised ~10 min | Database restore (primary + replica together) | Checks passed · 0 warnings · 0 failed | Recovery point (RPO): data lost · promised 30 min |

## In plain words

- The rebuild of production in ap-south-2 stopped at step 2 (Create servers, network and load balancer).
- It stopped before verification, so no checks ran.
- This was a drill: the live site was not touched and nothing was switched over. The rebuilt servers are still running until they are torn down.

## Recovery point and time vs what we promise clients

| | Objective | Promised to clients | This run |
|:-:|---|---|---|
| ❌ | **Recovery point (RPO)**: How much data a real recovery would lose | 30 minutes, while backup-freshness alerts are green | not reached: the run stopped before the restore |
| ❌ | **Recovery time (RTO)**: How long until users are served again | about 10 minutes for a staging-sized dataset, scaling with database size | not reached: stopped at step 2 · Create servers, network and load balancer |

The recovery time shown is the rebuild. A customer's full wait also includes noticing the outage, deciding to recover and switching DNS. Promises: Security questionnaire H3/H4 (docs/gtm/prerequisites/E2_security_questionnaire.md).

## Needs attention

1 item

| | Check | Seen on | What it means | What to do |
|:-:|---|---|---|---|
| ❌ | Step 2 · Create servers, network and load balancer | — | The recovery stopped here. | The Pulumi error names the resource. "Locked" means another run is in progress. Full output: docs/operations/dr/runs/dr_drill_production_in_2026_12_24_2129.log |

## What the recovery did, step by step

| | # | Step | Start (UTC) | Took |
|:-:|:-:|---|---|---|
| ✅ | 1 | Prepare the infrastructure settings | 15:59:47 | **0:03** |
| ❌ | 2 | Create servers, network and load balancer | 15:59:50 | **—** |

**What each step does**

- **1 · Prepare the infrastructure settings**: Points the DR stack at the newest server images and the DR region. *If it fails:* Run rake aws:dr_readiness — usually a missing server image or setting.
- **2 · Create servers, network and load balancer**: Pulumi creates the app servers, the database primary and replica, the load balancer and its certificate. *If it fails:* The Pulumi error names the resource. "Locked" means another run is in progress.

## Verification: what was proven

Not reached: the run stopped before verification, so no checks ran.
## What the rebuild time does and does not include

- **Included:** Creating the servers · Installing the app · Restoring the database · Rebuilding search · Every check above
- **Not included:** Noticing the outage · Deciding to recover · Switching the domain to the new servers (DNS) and the minutes it takes to spread

So the time customers would actually wait is the rebuild time plus those three.

## Proof you can check yourself

| Claim | Evidence | How to check |
|---|---|---|

## Words used in this report

| | |
|---|---|
| Drill | A rehearsal: the same steps as a real recovery, in a separate copy, with the live site untouched. |
| Rebuild time | From starting the recovery command to every check passing. |
| Recovery point (RPO) | The moment the data was recovered to (the newest backup); the minutes between it and the start of the recovery are the data a real recovery would lose. |
| Recovery time (RTO) | How long until users are served again. The figure here is the rebuild, from the recovery command to a verified stack; noticing the outage, deciding to recover and the DNS switch come on top. |
| Armed | A database allowed to write backups. Exactly one may, and in a drill none. |
| Full transcript | docs/operations/dr/runs/dr_drill_production_in_2026_12_24_2129.log: every command and its output. |

---
<sub>Generated 24 Dec 2026 16:02 UTC by <code>rake aws:dr_drill</code></sub>
