# Disaster Recovery Guide

**Scope:** This is the operational runbook for a disaster recovery (DR) event: how to
assess the situation, what to run, what happens at each step, and what must be
verified before declaring recovery complete. It also covers planned region
migrations, which use the same machinery.

**Audience:** An operator with access to the AWS accounts, this repository, and
the sibling `IRM-Infra` repository. No prior DR experience is assumed; every
step is a single command with its effects documented.

**Last updated:** 2026-12-24 · **Last verified by drill:** staging, production IN and production US 2026-12-24 (see
`docs/operations/dr/dr_drills.md`)

### Related documents

| Document | Contents |
|---|---|
| `docs/operations/dr/db_backup_system.md` | How database backups obtain credentials and buckets, from AMI build to runtime. Written for newcomers. |
| `docs/operations/dr/review/` | Design rationale for each DR hardening decision. |
| `docs/operations/dr/dr_drills.md` | Drill history with measured recovery times. |
| `lib/tasks/Caphive infra setup.md` | Full environment setup runbook. |

### Recovery objectives

| Metric | Target | Basis |
|---|---|---|
| **RTO** (Recovery Time Objective — time to restore service) | ~10 minutes for staging-sized data, unattended; scales with database size | Measured by drill: 8.7 minutes including automated post-recovery verification (2026-07-10) |
| **RPO** (Recovery Point Objective — maximum data loss) | 30 minutes | Incremental backup cadence — **valid only while the backup freshness alert is green** (see §3) |

---

## 1. Emergency Quick Reference: a Real Outage

**Set up new servers in the other region, then point users at them.** The old servers are not touched.

**A drill proves steps 2 to 4. Steps 1 and 5 to 10 happen only in a real outage, and have never been rehearsed.**

```mermaid
flowchart LR
  A["1 Decide"] --> C["2 Rebuild<br/>~20-25 min"] --> D["3 Read the<br/>report"] --> E["4 Smoke test"]
  E --> F["5 Switch DNS<br/>users arrive"] --> G["6 Check as<br/>a user"] --> H["7 Backups"] --> I["8 Merge the<br/>branch"] --> J["9 Protect the<br/>new region"] --> B["10 Stop the<br/>old servers"]
  style C fill:#d1e7dd
  style D fill:#d1e7dd
  style E fill:#d1e7dd
```

Green: the same as a drill.

**One command does steps 1 to 7 and opens the pull request for step 8, asking you twice.** It has not been used in a real outage yet; the steps
below are the same work by hand, if it fails. How it works: [dr_automation_plan.md](dr_automation_plan.md), step 4.

```bash
DRY_RUN=1 bundle exec rake "aws:dr_recover[production.in]"   # is it really down? Changes nothing
bundle exec rake "aws:dr_recover[production.in]"             # the recovery. Stopped halfway? Run it again
```

| # | Step | India (Mumbai lost) | US (us-east-1 lost) |
|---|---|---|---|
| 1 | **Decide.** The whole region is down and not coming back soon. One server or one database down is not this: §2 | A person decides | Same |
| 2 | **Rebuild**, from a clean, up-to-date `main` | Command A | Command A |
| 3 | **Read the report** `docs/operations/dr/runs/<branch>.html`. Data older than 90 min shows ❌ although the site is up: decide whether to accept the loss | | |
| 4 | **Smoke test** the new site before anyone sees it | Command B | Command B |
| 5 | **Switch DNS.** From here users are on the new site | Command C | Command C |
| 6 | **Check as a user** on the real address: sign in, open a document, upload one, send one email | | |
| 7 | **Check that new backups arrive** in the recovery region's own bucket ⚠️ gap 2 below | | |
| 8 | **Merge the recovery branch into `main`**, or the next deploy goes to the dead servers | `dr_prod_in_<date>` | `dr_prod_us_<date>` |
| 9 | **Protect the new region**: monitoring, copies in the other direction, new images (§9) | | |
| 10 | **Stop the old servers when the lost region is back.** They don't know they were replaced: they would send emails and run timed jobs from old data | Command D | Command D |

```bash
# Optional, 1 min. During an outage the checks that read the lost region show ❌: that does not stop a recovery
bundle exec rake "aws:dr_readiness[production, in, ap-south-2, production.in]"

# A. Rebuild
RAILS_ENV=production bundle exec rake "aws:setup_infra[production, AppServer, DB-Redis-ES, ap-south-2, in, production.in, dr_prod_in_<date>]"
RAILS_ENV=production bundle exec rake "aws:setup_infra[production, AppServer, DB-Redis-ES, us-east-2, us, production.us, dr_prod_us_<date>]"

# B. Smoke test, before DNS
bundle exec rake "aws:dr_smoke[in, ap-south-2, production.in, production]"
bundle exec rake "aws:dr_smoke[us, us-east-2, production.us, production]"

# C. Switch DNS: shows every record it will move, asks for yes, and prints how to go back
bundle exec rake "aws:dns_cutover[production, ap-south-2, in]"
bundle exec rake "aws:dns_cutover[production, us-east-2, us]"

# D. Only after users have moved. Stops the old servers, never deletes them. Without EXECUTE=1 it only lists them
EXECUTE=1 bundle exec rake "aws:dr_stop_old_site[production.in, ap-south-1]"
EXECUTE=1 bundle exec rake "aws:dr_stop_old_site[production.us, us-east-1]"
```

### Step 5: what the DNS switch moves, or how to do it by hand

Command C has never been run for real. If it fails nothing has changed: do it by hand. In Route 53, open the zone and point **each** of these at the new load balancer (its name is in the run's transcript,
and in EC2 → Load Balancers in the recovery region). Users move over within about 5 minutes. Checked 24 Dec 2026:

| Zone | Record | Type today | Change |
|---|---|---|---|
| `caphive.com` | `app`, `www`, `*` | CNAME | The value, to the new load balancer's name |
| `caphive.com` | `caphive.com` itself | A, alias | The alias target, to the new load balancer |
| `caphive.us` | `*` (this is what `app.caphive.us` uses) | CNAME | The value, to the new load balancer's name |
| `caphive.us` | `caphive.us` itself | A, alias | The alias target, to the new load balancer |

### Known gaps in a real outage

| # | Gap | Effect | Until it is fixed |
|---|---|---|---|
| 1 | `aws:dns_cutover` was rewritten on 25 Dec 2026 and not yet run against Route 53 | It may be refused; it changes everything or nothing | By hand, above |
| 2 | The new database sends its backups to the **lost** region's bucket, until `xtrabackup:provision_recovery_bucket[<env>]` has been run once for that site | If that region's S3 is down, **no new backups are made** | Run it with `EXECUTE=1`; on the day too, then `cap production_<in or us> recovery:first_full_backup` |
| 3 | India email is not approved by Amazon in Hyderabad | The new site sends through Mumbai, so no email if Mumbai's email is down | Amazon support case; then `ready: true` in `config/regions.yml` |

### Drill and real recovery: what is different

Both run the same code (`setup_infra`) for the rebuild.

| | Drill (`aws:dr_drill`) | Real recovery (`aws:setup_infra`) |
|---|---|---|
| Live site | Running and untouched | Down, and not touched by the recovery. Stop it when its region is back (step 10) |
| Email, WhatsApp, webhooks | Blocked | **Sent for real** |
| Timed jobs | Off | **On** |
| New database backups | Never switched on | **Switched on** |
| Error alerts | Tagged "DR DRILL", no WhatsApp | Page as normal |
| Backup used | The recovery region's copy | The newer of the two regions, chosen automatically |
| Smoke test | Runs by itself | You run it (step 4) |
| DNS | Never changed | **You switch it** (step 5) |
| Branch | `dr_drill_...`, **never** merged | `dr_prod_...`, **must** be merged |
| Servers afterwards | Destroyed; power off after 3 hours if forgotten | They are the live site: never run a teardown on them |

How to run a drill: §12. Where the database and documents come from: §11.

## 2. Scenario Assessment

Match the failure to the response before running anything. Most incidents do
not require full DR.

| Failure | Response | DNS change required |
|---|---|---|
| One app server down | Not a DR event. Run `pulumi up` on the stack (recreates the instance), then `cap <stage> deploy`. | No |
| Database primary down or corrupt; region healthy | Restore in place: single command on the DB server (§6), or promote the replica. | No |
| Entire primary region lost (compute) | **Full DR**: one-command rebuild in the backup region (§5). | Yes (§8) |
| Primary region's **S3** also unreachable | Full DR, restoring from the **replicated backup bucket** (§5 with the bucket override in §6). | Yes (§8) |
| Bad deploy or application-level data damage | Not covered by this guide. Use a point-in-time restore from a chosen backup chain: `restore_from_primary <full_key> [incr_key]` on the DB server. | No |

**Region pairs:** IN production runs in ap-south-1 (Mumbai) with ap-south-2
(Hyderabad) as the DR region. US runs in us-east-1 with us-east-2 as the
DR region (drill passed 2026-12-24). Staging mirrors the IN topology.

## 3. Readiness Verification

DR readiness is a testable property, not an assumption. One read-only command
checks every prerequisite and prints a scorecard:

```bash
rake "aws:dr_readiness[<stack>, <variant>, <dr-region>, <env>]"

# Examples:
rake "aws:dr_readiness[production, in, ap-south-2, production.in]"
rake "aws:dr_readiness"    # defaults: staging, in, $AWS_BACKUP_REGION
```

It completes in about 30 seconds, prints ✅ / ⚠️ / ❌ per check, and exits
non-zero on any hard failure, making it suitable for cron or CI. Run it
quarterly at minimum, and always before a planned migration.

| Check | Why it must be true | Remediation when ❌ |
|---|---|---|
| Backup freshness (primary and replica buckets) | Actual RPO equals the age of the newest backup — a restore recovers only what is in the bucket. The replica-bucket check proves backups survive a region loss. *Incident history: staging backups stopped silently on 2026-06-08 and a later drill restored 30-day-old data; this check exists to make that impossible to miss.* | Re-arm the backup cron on the DB primary. Backfill the replica bucket once: `aws s3 sync s3://<bucket>-backup-xtra s3://<bucket>-replica-backup-xtra` |
| Replica backups locked | The DR-region replica buckets (backups + documents) carry S3 Object Lock in **COMPLIANCE mode, 30 days**: nothing replicated there can be deleted or have its lock shortened by any key, AWS root included, for 30 days. Without it, the app's own keys (S3 full access) could delete every backup version in both regions. Fails if the lock is off, in GOVERNANCE mode (the app keys can bypass it), or shorter than 30 days. | `rake "aws:lock_replica_buckets[<env>]"` (dry run), then `EXECUTE=1` (permanent: Object Lock cannot be turned off), then `PROVE=1`. Production needs `ALLOW_PRODUCTION=1` and a separate go-ahead |
| Three AMIs present in the DR region (warns if older than 8 days) | Recovery launches instances from these images; stale images mean slow post-restore catch-up. | Confirm the weekly `aws:create_and_copy_ami` cron ran; bake manually if needed (`PACKER_AWS_REGION=<region> rake "packer:build_env[...]"`). |
| SSM backup parameters in the DR region | The baked backup script reads its credentials and bucket from SSM **in the instance's own region**. | `rake "xtrabackup:seed_ssm_params[<env>, <region>]"` |
| Pulumi stack configuration complete | `pulumi up` aborts on any missing key — better discovered now than mid-incident. | `rake "aws:setup_pulumi_config[...]"`; for a brand-new region also set `DOMAIN_NAME` and `AWS_KEY_NAME`. |
| Pulumi state backend reachable | If the backend or its login is broken, `pulumi up` is impossible for every stack. | Log in per `IRM-Infra/PULUMI_STATE.md` (backend URL and SSM passphrase documented there). A missing stack in a brand-new region only warns — `setup_infra` creates it. |
| EC2 key pair in the DR region | Pulumi does not create key pairs; instances cannot launch without one. | EC2 → Key Pairs → create or import, matching the stack file's `key_name`. |
| Route 53 hosted zone for the domain | Required for both ACM certificate validation and the DNS cutover. | Create the zone (one-time, global). |
| Local files (`.env.<env>`, credentials pair, sibling `IRM-Infra` checkout) | The orchestration runs from the operator's machine. | Restore from the secrets store; clone the infrastructure repository as a sibling directory. |
| Drill recency (warns if older than 100 days) | An untested DR plan is a hypothesis, not a capability. | `TEARDOWN=true rake "aws:dr_drill[<variant>]"` |

In addition to this on-demand scorecard, the hourly `DbBackupFreshnessJob`
(staging and production) alerts continuously on backup staleness.

## 4. Declaring a Disaster

Declare full DR when the primary region cannot serve traffic and will not
recover soon. Requirements to execute:

- A machine with both repositories checked out as sibling directories
- The affected environment's AWS access keys (staging and production are
  **separate AWS accounts**)
- Pulumi login
- 30–60 minutes

Nothing in the recovery depends on the failed region except the backup bucket,
and §6 covers the case where that is also unreachable.

## 5. Executing Recovery

```bash
export AWS_ACCESS_KEY_ID=<env keys>
export AWS_SECRET_ACCESS_KEY=...

RAILS_ENV=production rake "aws:setup_infra[production, AppServer, DB-Redis-ES, ap-south-2, in, production.in, dr_prod_in_<date>]"
```

The seventh argument (the branch name) makes the run fully unattended. The
sequence, in order:

```mermaid
sequenceDiagram
    autonumber
    actor Op as Operator (one command)
    participant Rake as aws:setup_infra
    participant AWS as DR region
    participant Git as origin
    participant App as New app servers
    participant DB as New DB primary + replica

    Rake->>AWS: pulumi up (VPC, 2 app servers, DB + replica, observability, ALB, certificate)
    Rake->>Rake: rewrite credentials (DB_HOST / DB_HOST_REPLICA), .env, deploy IPs
    Rake->>Git: commit ONLY those 3 files to <branch>, push
    Rake->>App: Capistrano: clean assets, IRM:setup, deploy <branch> (both servers)
    Rake->>App: IRM:start_boot_services (xirr_py, prometheus_exporter — see §7)
    Rake->>App: nginx maintenance mode (puma and sidekiq stopped)
    par primary and replica restore in parallel
        App->>DB: restore primary from S3 (baked script, [primary]-prefixed stream)
        Note over DB: success arms the backup cron — backups resume automatically
    and
        App->>DB: restore replica from S3 (backup cron disarmed, [replica]-prefixed stream)
    end
    App->>DB: reset replication (reads the restored primary's binlog — after both finish)
    Rake->>App: rake db:migrate (replays migrations newer than the backup)
    Rake->>App: queue the search rebuild (background job, the run moves on)
    Rake->>App: nginx: traffic on (no users arrive until DNS is cut over — §8)
    Rake->>App: recovery:verify — the stack must PROVE it serves (§7) or the run fails
```

Operational notes:

- The database restore is the longest step; its duration scales with database
  size. The primary and replica restore **in parallel**, so wall time is the
  slower of the two rather than their sum.
- Any failure aborts loudly with the failing step named. The infrastructure
  stays up for diagnosis.
- Re-running the same command **converges**: Pulumi makes no changes to
  existing resources, and the configuration commit is skipped if nothing
  changed.

## 6. Database Restore — Variants

The restore runs automatically inside §5. The manual forms below exist for
in-place recovery (§2) and for the S3-region-loss case. All of them run on the
DB server, reached via an app server — DB servers accept SSH only from app
servers.

```bash
# Standard restore (backup bucket reachable):
sudo /usr/local/bin/db_backup_xtra.sh restore_primary

# Primary region's S3 unreachable — restore from the DR-region replica bucket.
# From an app server:
# (replica bucket names differ per environment: AWS_S3_BUCKET_REPLICA_XTRA in
#  .env.<env>, else "<AWS_S3_BUCKET_REPLICA>-backup-xtra")
rake "db:restore_primary_remote[<replica-backup-bucket>, <dr-region>]"
# Or directly on the DB server:
sudo env BUCKET_OVERRIDE=<replica-backup-bucket> AWS_REGION_OVERRIDE=<dr-region> \
     /usr/local/bin/db_backup_xtra.sh restore_primary

# Both boxes in parallel, then replication reset (what §5 runs internally):
rake "db:restore_all_remote"                       # from an app server
```

> ⚠️ **The existing MySQL data directory is deleted FIRST, before the backup is
> downloaded** (`purge_datadir`: the disk cannot hold both). If the download then
> fails, this box has no local database and the restore must be re-run. Never
> run `restore_primary` on a box whose data you may still need: promote the
> replica instead (`dr:fix:promote_replica`).

A restore takes the same lock as the backups. If a backup is running it waits up
to 5 minutes, then stops with "nothing was changed".

If MySQL fails to start on the restored data, there is no local rollback copy by
design: re-run the restore, or restore an earlier point in the chain with
`restore_from_primary <full_key> [incr_key]`. The prepared data is left staged
in `/tmp/xb_*/primary_restore` for inspection.

> This previously parked the old datadir as `<datadir>.bak.<timestamp>` and
> never deleted it. Nothing reclaimed those copies, so repeated restores on one
> box accumulated a full datadir each — five drill re-runs put 7.4G on a 20G
> volume, and the next restore failed with "No space left on device".
> `prune_parked_datadirs` still removes any such copies left by older versions
> of the script at the start of every restore.

## 7. Post-Recovery Verification

Verification is automated and enforced. `aws:setup_infra` runs
`cap <stage> recovery:verify` as its final step, so a DR run — and therefore
any drill — only reports success if every app server proves it is actually
serving. Both layers can also be run by hand at any time:

```bash
# Inside the servers — every app server plus the DB servers:
LB=true bundle exec cap staging_in recovery:verify

# At the edge — the ALB itself, before any DNS change:
rake "aws:dr_verify_edge[staging, ap-south-2]"
```

`recovery:verify` executes `rake dr:verify` on each app server, which checks:

| Layer | Checks |
|---|---|
| Daemons on the app server | nginx active; puma processes present; sidekiq registered in Redis; prometheus_exporter running (started automatically if down) |
| Full serving chain (HTTP to localhost with the production Host header) | `/health_check/db_check`, `redis_check`, `elastic_check`, `disk_check`, `xirr_check` — each request exercises nginx → puma → Rails → that dependency |
| Application level | Migrations current; how old the restored data was when the recovery started (§11; over 90 minutes **fails** in production); S3 application bucket reachable with the application's own credentials |
| DB server (via SSH from the app server — the only route in) | mysqld active; `elasticsearch` and `redis-stack-server` containers running; backup cron **armed** (`/etc/db_backup_enabled`) on the primary; cron file installed |
| Replica (only on stacks that have one) | mysqld active; backup cron **disarmed** (one writer per backup chain); live write-to-primary → read-from-replica round trip via `ReplicationHealthJob` |

```mermaid
sequenceDiagram
    participant Op as Operator / setup_infra
    participant Cap as cap recovery:verify
    participant App as App server (rake dr:verify)
    participant Ngx as nginx → puma → Rails
    participant DBx as DB server (SSH)
    participant ALB as aws:dr_verify_edge

    Op->>Cap: final step of every DR run
    Cap->>App: rake dr:verify (each app server, in sequence)
    App->>App: nginx / puma / sidekiq / prometheus_exporter
    App->>Ngx: HTTP to localhost /health_check/* (production Host header)
    Ngx-->>App: 200 = that dependency is reachable THROUGH the app
    App->>App: migrations current, data freshness, S3 head_bucket
    App->>DBx: SSH: mysqld, docker ps, /etc/db_backup_enabled
    DBx-->>App: primary ARMED, replica DISARMED
    App->>App: live replication round trip (if replica configured)
    App-->>Cap: exit 0 only with zero failures (otherwise the DR run FAILS)
    Op->>ALB: aws:dr_verify_edge — HTTP to the ALB directly
    ALB-->>Op: 200 → safe to run aws:dns_cutover
```

**Why the first-boot service checks exist:** the `every :reboot` crontab
entries (prometheus_exporter and the `xirr_py` container — see
`config/schedule.rb`) are installed by Capistrano **after** a fresh instance
has already booted, so they do nothing until the next reboot. Puma and sidekiq
are not cron-started at all: they are systemd units, started by the deploy's
own restart hooks and enabled for boot (see
[Process Supervision](../process_supervision.md)); `xirr_py` and
`prometheus_exporter` are not. `aws:setup_infra` therefore runs
`cap <stage> IRM:start_boot_services` immediately after deploying, which starts
exactly those two services and is a no-op when they are already running.
`dr:verify` still fails (xirr) or warns (prometheus) if they are down, which
catches instances built outside `setup_infra`. The DB server is not affected:
its Elasticsearch and Redis `@reboot` entries are baked into the AMI's crontab
before first boot.

**Manual checks before DNS cutover:**

- [ ] `rake s3:check_backup_freshness` a few hours after recovery — proves the
  first backup from the recovered primary actually landed
- [ ] Data sanity: the latest records match the RPO expectation (compare
  against the backup timestamp the restore printed)

**Manual checks after DNS cutover:**

- [ ] Logins and one critical business flow work end to end on the real domain
- [ ] ALB target group reports both app servers healthy
- [ ] Email delivers. It is set up in advance, by IRM-Infra's email stack for this region (`email_region.py`), and
  `aws:dr_readiness` says if anything is missing. Never set `manage_ses` on a recovery stack: it would overwrite the
  live region's email DNS record
- [ ] Monitoring repointed: `rake aws:generate_prometheus_yml`,
  `rake grafana:provision`

### The run report

Every run (drill or real) writes `docs/operations/dr/runs/<branch>.html` and
`.md` (OpenSpec `dr-drill-report-redesign`). Both come from one model, so they
always agree. The sections, in order:

1. **The answer:** passed or failed (or the step it stopped at), plus four
   figures: recovery time (RTO), database restore, checks passed, and recovery
   point (RPO): the minutes of changes lost.
1a. **Recovery point and time vs what we promise clients:** the backup the
   database was restored to and the rebuild time, each compared with the
   security-questionnaire promises (RPO 30 min, RTO about 10 min;
   `Dr::ReportCatalog::PROMISES`) and marked met / not met / not reached. A
   missed promise also appears under Needs attention.
2. **In plain words:** what was rebuilt, what was proven, the data loss, and
   whether it was a drill.
3. **Needs attention:** the failed step, then failed checks, then warnings.
   Each appears once, naming its servers, with "Should be / Found" and "What
   to do".
4. **Steps:** plain names, times, and "What this does / if it fails".
5. **Verification:** checks grouped by layer, one column per server, each
   with "What it proves".
6. **Scope, evidence, glossary.**

The explanations live in `Dr::ReportCatalog` (`lib/dr/report_catalog.rb`).
A new `dr:verify` check or `setup_infra` step without an entry fails
`features/ops/dr_drill_report.feature`; an unknown check is shown under
"Other checks" rather than dropped. The HTML is light only and opens offline.

## 8. DNS Cutover

> It moves every record on the old load balancer, not only `app.` (§1, step 5). What comes next: [dr_automation_plan.md](dr_automation_plan.md).

The cutover is deliberately manual and runs last — going live is a human
decision, and drills never touch DNS. Run it only after §7 passes.

```bash
rake "aws:dns_cutover[production, <dr-region>, in]"
```

The task lists the records it will move, requires a typed `yes`, saves the way back, and then moves them in one
change. Traffic shifts as DNS TTLs expire. Confirm with `dig app.<domain>` — it
should resolve to the new ALB.

## 9. Post-Recovery Actions

In the first days after a recovery or migration. What is left at any moment: `rake "aws:dr_protect[<env>]"` (read-only).

1. **Re-establish DR for the new primary region.** Run
   `rake "aws:provision_s3_buckets[<env>]"` (backup replication now flows in
   the opposite direction), re-seed SSM parameters in the new backup region,
   and confirm the weekly AMI cron targets it (`AWS_BACKUP_REGION`).
2. **Deal with the old region when it returns.** Either `pulumi destroy` its
   stack or keep it as the new standby. Rotate any credentials the incident
   may have exposed.
3. **Merge the DR branch** (`dr_prod_in_<date>`). It holds the credential and
   IP state that is now production reality.
4. **Record and review.** Log the event and measured recovery time in
   `docs/operations/dr/dr_drills.md`; hold a retrospective against this guide and update it
   wherever reality diverged.

## 10. Known Limitations

- **Actual RPO is the age of the newest backup**, not the 30-minute design
  target, if the freshness alert was firing and ignored. Check the alert
  channel before trusting the restore.
- **An environment built without a restore never arms backups.** Arming is a
  side effect of `restore_primary`. Empty-database setups must arm manually:
  `sudo touch /etc/db_backup_enabled` on the primary.
- **DR database servers are clones of the live DB box, not Packer builds.**
  The weekly `aws:create_and_copy_ami[DB-Redis-ES]` snapshots the running box.
  That box predates the bake: it has no baked script or schedule, and it backs
  up through an old `ubuntu` crontab job (`/home/ubuntu/backup_db.sh`) that has
  the live bucket hard-coded and **ignores the armed marker**. Every DR clone,
  primary and replica, boots with that job. Since 2026-11 (OpenSpec
  `fix-dr-backup-cron-after-restore`) the recovery handles this itself:
  - right after `pulumi up`, `setup_infra` strips the old job from both new DB
    boxes (best effort, through an app server);
  - every restore strips it again, installs the script at `/usr/local/bin` if
    the box has no baked copy, and installs the baked schedule
    (`/etc/cron.d/irm-db-backup`). The primary gets it before the restore, the
    replica only after it is disarmed;
  - `dr:verify` **fails** an armed primary with no schedule, a primary with two
    writers, and a replica with any old job. A live box backed up only by the
    old job gets a warning.
  - every restore also clears the clone's stale LSN checkpoint
    (`/var/lib/xtrabackup/lsndir`), so the first incremental bases on the
    newest full in S3. Otherwise the chain written after a DR could not be
    restored until the next 23:00 full;
  - **drills never arm.** `aws:dr_drill` sets `DR_DRILL=true`: the drill
    primary gets the schedule but no marker, because the live box is still
    writing the same bucket. `dr:verify` expects "NOT armed (drill)". When
    running verify by hand on drill boxes, prefix `DR_DRILL=true`.
  - **Residual risk:** a clone can still fire one hourly `:00` job in the
    ~2–3 minutes between boot and the early strip. Building the weekly DB AMI
    from Packer closes it fully (follow-up).

  ```mermaid
  flowchart LR
      Live["Live DB box<br/>old backup_db.sh job"] -->|weekly snapshot| AMI["DR AMI"]
      AMI -->|pulumi up| Clone["DR primary + replica<br/>(old job aboard)"]
      Clone -->|"setup_infra: early strip"| S1["old job removed"]
      S1 -->|"restore: strip again,<br/>install script + schedule"| S2["one writer:<br/>armed primary"]
      S2 -->|dr:verify| V["❌ if no schedule,<br/>two writers, or replica job"]
  ```
- **Search (Elasticsearch) is not backed up; the recovery rebuilds it in the background.**
  Since 2026-11 (OpenSpec `fix-dr-search-index-after-restore`), phase 8 queues
  `SearchReindexJob` (`cap <stage> recovery:reindex_search_later`) while the site
  is in maintenance and the run moves on: users get the site at once and search
  results fill in as the job runs. The job records its progress in the Rails
  cache; `dr:verify`'s "Search index populated" reports it (queued / running,
  x of N / finished) rather than waiting. An incomplete index is a **warning,
  never a failure**. Search being *unreachable* still fails the run ("Search
  reachable"). The run therefore does not prove the rebuild finished; re-run
  `recovery:verify` later to see the final state.
  - **Not rebuilt:** `AccountEntryIndex`. The live app does not maintain it
    (its callback is commented out, "too much data"), and it is ~7.6M rows,
    93% of all search documents.
  - **Don't use `rake chewy:reset` here.** Chewy looks for indexes in
    `app/chewy`, but this app keeps them in `app/packs/**/models`, so it
    resets nothing and exits 0. Re-run one index with
    `ONLY=FolderIndex bundle exec cap <stage> recovery:reindex_search`.
  - The reindex adds its own time to the recovery; each drill report shows it
    as a separate phase.
- **Email from the recovery region needs Amazon's approval, which takes time.** Until Amazon grants it and
  `config/regions.yml` marks that region's email ready, the recovered app sends through the original region.
- **Pulumi's records of the recovery servers are kept in the recovery region** (production, since 2026-12-24), so a
  rebuild needs nothing from the lost region. The commands choose the bucket by themselves
  (`AwsUtils#pulumi_state_home`, `IRM-Infra/PULUMI_STATE.md`). Staging keeps them in Mumbai.

## 11. Where the Data Comes From: Database Backups and Documents

A rebuilt stack starts empty. Its data comes from two places, and they are handled differently because the
database is **read once**, while documents are **read and written all day**.

> **Read the Status column.** ✅ works today. 🔨 is agreed and being built. 📝 is a proposal that needs approval.
> Until the 🔨 and 📝 rows are done, **a recovery still reads Mumbai's S3** unless you follow
> "If Mumbai's S3 is down today" below.

### Key concepts

| Concept | In one line | Example (production IN) |
|---|---|---|
| Primary region | Where the live site runs | Mumbai, `ap-south-1` |
| Recovery region | Where it is rebuilt | Hyderabad, `ap-south-2` |
| Backup bucket | Database backups, written by the live database server | `docs.caphive.com.production-backup-xtra` |
| Backup copy | S3's automatic copy of it in the recovery region | `docs.caphive.com.production-backup-xtra-ap-south2` |
| Document bucket | Every uploaded or generated file | `docs.caphive.com.production` |
| Document copy | S3's automatic copy of it | `docs.caphive.com.production.ap-south-2` |
| Full / incremental | A complete backup every night at 23:00 UTC / the changes since that full, every 30 min | `2026-12-23_230001-full`, `2026-12-24_040001-incr` |
| Heartbeat | The time, saved into the live database every 5 minutes (production only) | 03:55 UTC |

### The whole picture

```mermaid
flowchart LR
  subgraph M["Mumbai"]
    DB["Live database"] -->|"every 30 min"| B1["Backup bucket"]
    APP["Live app"] <--> D1["Document bucket"]
  end
  subgraph H["Hyderabad"]
    B2["Backup copy"]
    D2["Document copy"]
    NDB["Rebuilt database"]
    NAPP["Rebuilt app"]
  end
  B1 -. "copied by S3" .-> B2
  D1 -. "copied by S3" .-> D2
  B1 --> C{"Newer readable<br/>backup?"}
  B2 --> C
  C -->|"once, before anything<br/>is deleted"| NDB
  D2 <-->|"all day"| NAPP
```

### Database backups: how they are loaded

| Step | What happens | Status |
|---|---|---|
| 1. Choose the source | Compare the newest complete backup in each region and use the newer one | ✅ Proven from Mumbai by the staging drill of 24 Dec 2026; not yet from the copy |
| 2. Choose the backup | The newest complete full, plus the newest complete incremental taken against it | ✅ |
| 3. Load it | Primary and replica database servers restore the same backup, at the same time | ✅ |
| 4. Record its age | The backup's finish time and the heartbeat are read before the site comes back | ✅ |
| 5. Reconnect the replica | It follows the new primary | ✅ |
| 6. Judge the age | `dr:verify` passes, warns or fails (below) | ✅ |
| 7. Start new backups | A real recovery turns them on. A drill never does | ✅ They go to the primary region's bucket |
| 8. Send new backups to a Hyderabad bucket | So they do not depend on Mumbai | 📝 |

**Choosing the source (`Dr::BackupSource`).** The choice is made once per run, before any database is deleted, and shown in the
report. See it at any time, without changing anything: `rake "aws:dr_backup_source[production.in]"`.

| Primary region | Backup used |
|---|---|
| Reachable, and its newest complete backup is as new as the copy's, or newer | Primary region |
| Reachable, but its newest is older or incomplete | Recovery region's copy |
| No answer within about 10 seconds | Recovery region's copy |
| Neither can be read | None: stop, with nothing deleted |

- **Why not simply "use Mumbai if it is fresh"?** Backups stop when the live site does. Two hours into an outage Mumbai's
  newest is two hours old, yet it may still be the best there is. So the two are compared with each other.
- **Complete means:** no piece missing, every file closed by its end piece, and the last-written files present. If the primary
  region answers, its listing is compared with the copy's too. A half-uploaded backup is passed over for the one before.
- **An incremental is only used with its own full:** the full's end position must equal the incremental's start position.
- **One gap:** with the primary region down, a file missing *entirely* from the copy may only show when the restore fails.
  Re-run with the backup before it, by name: `restore_from_primary <full_key> [incr_key]` (§2).
- **`SOURCE=recovery`** forces the copy. Production drills use it by default: Mumbai is healthy during a drill, so
  otherwise the fallback would never be tested.
- **Staging always uses Mumbai.** Its backup copy is also in Mumbai, so there is nothing in Hyderabad to read.
- **US:** the same rule, between `us-east-1` and the `us-east-2` copy. Proven from the copy by the US drills of 24 Dec 2026.

**How old may the data be?** Measured from the start of the recovery. The older of the backup and the heartbeat counts.

| Age | Production | Staging |
|---|---|---|
| Up to 60 min | ✅ | ✅ |
| 60–90 min | ⚠️ | ⚠️ |
| Over 90 min | ❌ | ⚠️ |
| No heartbeat in the data | ❌ | Not needed |

- **Why 90, not 60:** no incremental runs between the 23:00 full and 00:00 UTC. With the upload, a healthy backup can
  be about 70 minutes old just after midnight UTC (05:30 IST).
- **In a real recovery ❌ does not mean the site is down.** It is up on old data. Decide whether to accept the loss
  before switching DNS.

**Worked example.** Mumbai fails at 10:10 UTC and the recovery starts at 10:25.

| | Newest complete backup | |
|---|---|---|
| Mumbai's S3 | No answer | Skipped after 10 seconds |
| Hyderabad's copy | 10:00 incremental, on the 23:00 full | **Used** |
| Heartbeat inside it | 09:55 | Data is 30 min old at 10:25: ✅ |
| Really lost | Changes from about 10:00 to 10:10 | About 10 minutes of work |

### Documents: how they are handled

**The rule: after a real recovery the app uses the Hyderabad copy, even if Mumbai looks healthy.** If Mumbai's S3 failed
an hour later, the recovered site would break again.

| Situation | Files are read from | New files, changes and deletes | Status |
|---|---|---|---|
| Real recovery, production | Hyderabad copy | Saved in Hyderabad | ✅ Reading proven by the drill of 24 Dec 2026; saving not yet |
| Production drill | Hyderabad copy | None expected | ✅ |
| Staging drill | Mumbai | None expected | ✅ |

**A drill does not write documents:** its smoke tests are read-only and its timed jobs are off. So writes are not blocked
(decided 24 Dec 2026). If you sign in to a drill copy by hand, only look: it uses the real document bucket.

**What must be ready before production can use the copy** (checked 24 Dec 2026):

| Gap | Effect | Fix | Status |
|---|---|---|---|
| The copy did not accept uploads from web pages (no CORS rules) | Uploading fails | The live bucket's CORS rules, copied to it | ✅ India and US |
| Files in the copy are locked for 30 days | Deleted files are kept for 30 days. The app's form upload works; `s3_multipart` does not | Tested on a bucket with the same lock | ✅ |
| Copying has no time guarantee | The newest few files may be missing | S3 timed copying (aims for 15 minutes) | 📝 |
| Only files added after copying was switched on are copied | Older files may be missing | Compare both buckets once; copy what is missing | 📝 |

**Going back to Mumbai (📝).** Files added during the recovery exist only in Hyderabad. Copy them back **before** moving
users, then compare the two buckets.

### If the lost region's S3 is down too

| Part | What happens | Status |
|---|---|---|
| Pulumi's records | Read from the recovery region | ✅ |
| Database | The restore gets no answer and uses the copy | ✅ Copy proven by drills |
| Documents | The recovery region's own bucket | ✅ |
| New backups | Fail: they still go to the lost region | ⚠️ §1, gap 2 |

**Nobody has yet rebuilt with the primary region truly cut off.** Drills use the recovery region's copies while the primary is healthy.

### Security

| Risk | How it is handled |
|---|---|
| Someone deletes the backups | The Hyderabad copies are locked for 30 days, for everyone |
| A drill changes real files | Nothing in a drill writes documents; people signing in by hand only look |
| Client data left behind | Servers and disks are destroyed after a drill, then AWS is checked for leftovers |
| A drill contacts clients | Email, WhatsApp, SMS and push are held back on drill servers |

### Questions

- **Why do the two databases restore separately, not one from the other?** It halves the slowest step, and both use the same backup.
- **Are search results in the backup?** No. Search is rebuilt from the database in the background (§10).
- **Does a passing drill prove we can lose Mumbai?** No. It still reads Mumbai today. Only a production drill with
  `SOURCE=recovery` and Mumbai blocked will prove it.

## 12. Running a Drill

A drill rebuilds an environment in Hyderabad from real backups, proves it works, and destroys it. In Claude Code, the
`dr-drill` skill drives all of it.

```bash
# 1. Ready? (read-only)
bundle exec rake "aws:dr_readiness[staging, in, ap-south-2, staging.in]"
# 2. Drill, then destroy
TEARDOWN=true bundle exec rake "aws:dr_drill[in, ap-south-2, staging.in, staging]"
# Production: a deliberate choice, every time
CONFIRM_PRODUCTION=true TEARDOWN=true bundle exec rake "aws:dr_drill[in, ap-south-2, production.in, production]"
```

```mermaid
flowchart LR
  A["Checks<br/>not the live stack,<br/>nothing else running"] --> B["Build servers<br/>pause updates"]
  B --> C["Install the app"] --> D["Restore data<br/>record its age"] --> E["Verify<br/>every server"]
  E --> F["Smoke test<br/>as a signed-in user"] --> G["Destroy"] --> H["Ask AWS:<br/>anything left?"]
  E -->|fails| K["Kept for diagnosis<br/>powers off after 3 h"]
  F -->|fails| K
```

| | |
|---|---|
| **Before you start** | Commit your changes: the servers deploy the committed code. The site's `SMOKE_*` login must be in `.env.secrets` |
| **While it runs** | Leave the checkout alone: the drill switches branches in it |
| **Follow it** | `tail -f docs/operations/dr/runs/<branch>.log` |
| **Smoke test** | Opens the pages under the live address, but sends every request to the drill's load balancer. DNS is not used and the live site is not touched |
| **Result** | `docs/operations/dr/runs/<branch>.md` and `.html`, and a row in `dr_drills.md` |
| **How often** | Suggested, not yet agreed: staging after any change to DR code, production every quarter |
| **What it does not prove** | Noticing the outage, deciding, the DNS switch, and losing Mumbai (§11) |

**Failed?** The servers are kept so you can look. Then destroy them:

```bash
bundle exec rake "aws:dr_drill_teardown[in, ap-south-2, staging.in, staging]"             # shows what would go
EXECUTE=1 bundle exec rake "aws:dr_drill_teardown[in, ap-south-2, staging.in, staging]"
```

### What a drill does differently from a real recovery

`aws:dr_drill`'s 4th argument is `stack` (default `staging`). Passing
`production` runs the identical unattended sequence against the real
production Pulumi stack in the DR region, using live production backups and
credentials — it is a genuine DR exercise against the production AWS account,
not staging at larger scale. It requires `CONFIRM_PRODUCTION=true` in addition
to the argument, so a staging command can't be turned into a production run by
a copy-paste mistake:

```bash
CONFIRM_PRODUCTION=true TEARDOWN=true \
  rake "aws:dr_drill[in, ap-south-2, production.in, production]"
```

- **It refuses to collide, and a refusal is not logged as a drill.**
  - A second drill from the same checkout is refused at once (a local run lock).
  - Before `pulumi up` it reads the stack's Pulumi lock. If another run holds it, it names who and since when. If the lock is *stale* (the process is gone), it prints the exact `cd ../IRM-Infra && pulumi cancel --stack <stack> --yes`. It never cancels by itself.
- **It never pages anyone.** The drill branch's `.env` gets `DR_DRILL_STACK=<region>`. Drill error mail is tagged `[Error][DR DRILL <region>]`, and critical WhatsApp alerts are off on drill servers. A real recovery sets none of this.
- **It stops its own servers before teardown.** On PASSED with `TEARDOWN=true`, puma, sidekiq and cron on the drill servers are stopped first. This runs only while the deploy file still names exactly the drill's servers, before switching back to the original branch, where it would name the live ones. Then `pulumi destroy` runs.
- **It never contacts users** (OpenSpec `fix-dr-drill-contacts-users`). On a drill server, and only there, email is intercepted, requests to WhatsApp (WATI), SMS (Twilio) and push (Expo) are answered locally, no timed jobs are registered, and the drill deploy clears the cron. Verify shows "Drill cannot contact users" with a count of what was held back. Every drill server logs `🛑 DRILL STACK (<region>): all outgoing contact suppressed` at boot.
  - **The real app is never affected:** all of this keys on `DR_DRILL_STACK`, which only a drill branch's `.env` has. A test fails if any committed `.env` file carries it.
  - **Side effect:** sign-in codes are suppressed too. To sign in to a drill copy by hand, use a user without a second login step.
- **It never arms backups** (`DR_DRILL=true`); see §10. A restore run by hand on
  a drill server does not arm them either (its `DR_DRILL_STACK` mark is enough).
- **It refuses the live stack**: the environment's own region, or any stack the
  app's DNS points at. There is no override for a drill. `aws:setup_infra`
  refuses too, unless `ALLOW_LIVE_STACK=<stack>-<region>` is set to rebuild in place.
- **Automatic updates are paused on the new servers** until the run ends, pass or fail
  (`Dr::AutoUpdates`): one restarted SSH and failed the 24 Dec 2026 drill. A real
  recovery does the same. `recovery:verify` warns about a server where they stayed off.
- **It checks how old the restored data is**, read from inside the backup before the site
  comes back (`Dr::RestoredData`): the backup's finish time and, in production, the heartbeat
  the live site saves every 5 minutes. Production warns above 60 minutes and **fails above 90**;
  staging only warns. It is not 60 because backups pause for an hour around the 23:00 UTC full.
  In a real recovery a failure here means "decide before the DNS switch": the site is already up.
- **A forgotten drill switches itself off**: its app and database servers power off after 3 hours.
  After a teardown, AWS itself is asked what is left in the region.
- **It ends with the smoke tests**: signed in as the demo user, through the new load
  balancer, before teardown (`smoke/README.md`). They need that site's `SMOKE_*` login in
  `.env.secrets`; without it the drill refuses to start. In a real recovery run
  `rake "aws:dr_smoke[in, <region>, <env>, <stack>]"` before `aws:dns_cutover`.
- **A failed drill is kept for diagnosis.** Destroy it afterwards with
  `rake "aws:dr_drill_teardown[in, <region>, <env>, <stack>]"` (dry run), then `EXECUTE=1`.
- **The end-of-run checks prove all of this.** Verify shows "Drill stack marked (no pages)" in a drill, and fails a *real* recovery that is marked as one (it would never page). It also shows "Backup checkpoint fresh": the first backup after the restore must base on the restored data. Teardown happens after the report is written, so its outcome (services stopped · N resources destroyed) goes into the drill's row in `dr_drills.md`.

`docs/operations/dr/dr_drills.md` and the drill-recency check in `aws:dr_readiness` both key
on `stack`, so a passed staging drill is never read as satisfying production's
recency requirement (or vice versa).
