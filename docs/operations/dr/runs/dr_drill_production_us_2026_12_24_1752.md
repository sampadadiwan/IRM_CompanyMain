# 🟢 Production recovered in us-east-2 and verified: 22:54

**Passed** · DR drill · production (us) → us-east-2 · 24 Dec 2026, 12:22–12:45 UTC · run by thimmaiah@Inspiron

| 22:54 | 2:34 | 79 / 79 | 0 min |
|:-:|:-:|:-:|:-:|
| Recovery time (RTO): command start to verified · promised ~10 min | Database restore (primary + replica together) | Checks passed · 0 warnings · 0 failed | Recovery point (RPO): data lost · restored to 12:30 UTC · promised 30 min |

## In plain words

- The whole production environment was rebuilt from scratch in us-east-2, the disaster-recovery region, from the same backups a real recovery would use.
- Each of the 2 app servers was checked end to end: web, background jobs, database, search and file storage, all through the app.
- The site was also checked the way users reach it: HTTPS through the new load balancer, before any DNS change.
- Every check passed.
- Search is being rebuilt in the background: the site works now, and search results fill in over the next few minutes.
- The database was recovered as it was at 12:30 UTC (the newest backup), 0 minutes before the recovery started. That is the data a real recovery at this moment would have lost.
- This was a drill: the live site was not touched and nothing was switched over, and the rebuilt servers were deleted afterwards.
- It did not meet what we promise clients for the Recovery time (RTO) — see below.

## Recovery point and time vs what we promise clients

| | Objective | Promised to clients | This run |
|:-:|---|---|---|
| ✅ | **Recovery point (RPO)**: How much data a real recovery would lose | 30 minutes, while backup-freshness alerts are green | restored to 24 Dec 12:30 UTC (backup 2026-12-24_123001-incr): 0 min of changes lost |
| ⚠️ | **Recovery time (RTO)**: How long until users are served again | about 10 minutes for a staging-sized dataset, scaling with database size | 22:54 from the recovery command to a verified, serving stack |

The recovery time shown is the rebuild. A customer's full wait also includes noticing the outage, deciding to recover and switching DNS. Promises: Security questionnaire H3/H4 (docs/gtm/prerequisites/E2_security_questionnaire.md).

## Needs attention

1 item

| | Check | Seen on | What it means | What to do |
|:-:|---|---|---|---|
| ⚠️ | Recovery time (RTO) not met | — | Promised: about 10 minutes for a staging-sized dataset, scaling with database size. This run: 22:54 from the recovery command to a verified, serving stack. | See the slowest steps in the timeline below; the restore scales with database size. |

## What the recovery did, step by step

| | # | Step | Start (UTC) | Took |
|:-:|:-:|---|---|---|
| ✅ | 1 | Prepare the infrastructure settings | 12:22:30 | **0:14** |
| ✅ | 2 | Create servers, network and load balancer | 12:22:44 | **3:56** |
| ✅ | 3 | Point the app at the new servers | 12:26:39 | **1:04** |
| ✅ | 4 | Save those settings on a recovery branch | 12:27:44 | **0:02** |
| ✅ | 5 | Install the app on both servers | 12:27:46 | **12:06** |
| ✅ | 6 | Take the site offline | 12:39:52 | **0:17** |
| ✅ | 7 | Restore the database from backups | 12:40:08 | **2:34** |
| ✅ | 8 | Start the search rebuild (background) | 12:42:43 | **0:18** |
| ✅ | 9 | Bring the site back and verify it | 12:43:01 | **2:17** |
| ✅ | 10 | Use the site as a signed-in user | 12:45:24 | **1:29** |

**What each step does**

- **1 · Prepare the infrastructure settings**: Points the DR stack at the newest server images and the DR region. *If it fails:* Run rake aws:dr_readiness — usually a missing server image or setting.
- **2 · Create servers, network and load balancer**: Pulumi creates the app servers, the database primary and replica, the load balancer and its certificate. *If it fails:* The Pulumi error names the resource. "Locked" means another run is in progress.
- **3 · Point the app at the new servers**: Writes the new database, Redis and search addresses into the app's settings and deploy file, waits for the servers to accept SSH, and removes old backup jobs copied from the live box. *If it fails:* A missing address means the Pulumi output is incomplete — re-run; an SSH timeout names the server.
- **4 · Save those settings on a recovery branch**: Commits only those settings to the recovery branch and pushes it, so the servers deploy exactly this code. *If it fails:* Check git access to origin and that the working tree had no conflicting edits.
- **5 · Install the app on both servers**: Installs Ruby, gems and the app on every app server. The longest step after the restore. *If it fails:* The Capistrano error names the server and the task that failed.
- **6 · Take the site offline**: Maintenance page on; web and background workers stopped, so nothing writes while the database is restored. *If it fails:* Check nginx on the named server: sudo nginx -t.
- **7 · Restore the database from backups**: Downloads the newest full backup and its incremental from S3 onto the primary and replica in parallel, then reconnects replication. *If it fails:* Look for the [primary] / [replica] lines in the transcript; the backup bucket and key are named there.
- **8 · Start the search rebuild (background)**: Search is not backed up, so a background job is queued to rebuild every search index the live app maintains from the restored database. The site comes back without waiting; search results fill in as the job runs, and the checks below show its progress. *If it fails:* The transcript's table names the index and why; re-run one with ONLY=<Index> cap recovery:reindex_search.
- **9 · Bring the site back and verify it**: Maintenance page off, then every check below runs on every app server. Any failed check fails the recovery. *If it fails:* The failed checks are listed under Needs attention, each with what to do.
- **10 · Use the site as a signed-in user**: Signs in as the demo user through the new load balancer and opens the main pages, records and tabs. Read-only, and not counted in the recovery time. *If it fails:* The FAIL lines in the transcript name the page; screenshots are in tmp/smoke. The stack is kept: re-run with rake aws:dr_smoke.

## Verification: what was proven

Each check exercises the real thing, not a status file.

### Through the load balancer

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| HTTPS certificate (app.caphive.us) | — | — | ✅ certificate valid for app.caphive.us |
| Request reaches the database | — | — | ✅ HTTP 200 — a request reaches the app and the database |
| App servers healthy in the load balancer | — | — | ✅ 3 of 3 app servers healthy |
| Sign-in page over HTTPS | — | — | ✅ HTTP 200 — the sign-in page loads over HTTPS |

- **HTTPS certificate (app.caphive.us)**: The load balancer's certificate is valid for the address users type, so browsers will open the site without a warning.
- **Request reaches the database**: A request sent the way users send it (HTTPS to the load balancer) reached the app and the database.
- **App servers healthy in the load balancer**: The load balancer considers every app server healthy, so it sends users to all of them.
- **Sign-in page over HTTPS**: The sign-in screen loads over HTTPS through the load balancer, as a user would see it.

### App servers

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Web server (nginx) running | ✅ active | ✅ active | — |
| App processes (puma) | ✅ 5 process(es) | ✅ 5 process(es) | — |
| Background jobs (sidekiq) | ✅ 2 process(es) | ✅ 2 process(es) | — |
| Monitoring exporter | ✅ 1 process(es) | ✅ 1 process(es) | — |
| Drill servers marked | ✅ drill servers marked (us-east-2): tagged mail, no WhatsApp pages | ✅ drill servers marked (us-east-2): tagged mail, no WhatsApp pages | — |
| Drill cannot contact users | ✅ nothing can reach users: mail intercepted, every outside service blocked, no timed jobs (0 held back so far) | ✅ nothing can reach users: mail intercepted, every outside service blocked, no timed jobs (0 held back so far) | — |

- **Web server (nginx) running**: nginx is up and will hand requests to the app.
- **App processes (puma)**: The Rails app server is running and can take requests.
- **Background jobs (sidekiq)**: Sidekiq registered itself in Redis, so emails, documents and reports will be processed.
- **Monitoring exporter**: Metrics will reach Grafana once monitoring is pointed at these servers.
- **Drill servers marked**: The drill's servers carry DR_DRILL_STACK: their error mail is tagged and they never page WhatsApp.
- **Drill cannot contact users**: On this drill copy no email, WhatsApp, SMS or push can reach a user, and no timed job runs; the count shows what was held back.

### Requests through the app

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Database | ✅ HTTP 200 | ✅ HTTP 200 | — |
| Cache | ✅ HTTP 200 | ✅ HTTP 200 | — |
| Search reachable | ✅ HTTP 200 | ✅ HTTP 200 | — |
| Disk space | ✅ HTTP 200 | ✅ HTTP 200 | — |
| XIRR service | ✅ HTTP 200 | ✅ HTTP 200 | — |
| Public website (caphive.us) | ✅ serving public/website | ✅ serving public/website | — |
| Website alias redirect (www.caphive.us) | ✅ redirects to caphive.us | ✅ redirects to caphive.us | — |

- **Database**: A request went nginx → app → MySQL and back.
- **Cache**: The app's cache works. It lives in MySQL (solid_cache), so this does not test Redis; the sidekiq check does.
- **Search reachable**: Elasticsearch answered. It does not prove search has data; "Search index populated" does.
- **Disk space**: The root disk is under 95% full.
- **XIRR service**: The Python XIRR container that fund returns use is running.
- **Public website (caphive.us)**: The public website is served.
- **Website alias redirect (www.caphive.us)**: The www address redirects to the main website.

### What users do

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Document files present | ✅ 30 of 30 files found in S3 (newest and older documents) | ✅ 30 of 30 files found in S3 (newest and older documents) | — |
| Background job ran | ✅ a job queued on 'default' ran in 3.0s | ✅ a job queued on 'default' ran in 3.0s | — |
| Sign-in page | ✅ HTTP 200 with the sign-in form | ✅ HTTP 200 with the sign-in form | — |
| Signed-in request | ✅ GET /funds.json as a signed-in user: HTTP 200 with JSON | ✅ GET /funds.json as a signed-in user: HTTP 200 with JSON | — |
| PDF generation | ✅ a Word file converted to PDF in 46.1s | ✅ a Word file converted to PDF in 45.0s | — |

- **Document files present**: The restored database's documents still have their files in S3 (the 20 newest and 10 older ones were looked up). Files are not part of the database restore.
- **Background job ran**: A job queued now was picked up and finished, so emails, documents and reports will be processed.
- **Sign-in page**: The sign-in screen renders with its form: layout, compiled assets and sessions work, not only the health endpoints.
- **Signed-in request**: A request as a real user (short-lived token, drill only) read their funds: authentication, permissions and JSON all work.
- **PDF generation**: LibreOffice turned a Word file into a PDF the way document generation does, so notices and statements can be generated.

### Data

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Database schema up to date | ✅ ok | ✅ ok | — |
| Restored data age | ✅ data was 0 min old when the recovery started (backup finished 24 Dec 12:30 UTC, newest heartbeat 24 Dec 12:30 UTC; limit 90 min) | ✅ data was 0 min old when the recovery started (backup finished 24 Dec 12:30 UTC, newest heartbeat 24 Dec 12:30 UTC; limit 90 min) | — |
| Search index populated | ✅ search rebuilding in the background since 12:43 UTC — 21 of 29 indexes done; results fill in as it runs | ✅ search rebuilding in the background since 12:43 UTC — 21 of 29 indexes done; results fill in as it runs | — |
| File storage (S3) | ✅ docs.caphive.us.production.us-east-2 | ✅ docs.caphive.us.production.us-east-2 | — |
| Documents in this region | ✅ docs.caphive.us.production.us-east-2 (us-east-2), this server's own region | ✅ docs.caphive.us.production.us-east-2 (us-east-2), this server's own region | — |
| Email from this region | ✅ through us-east-2 | ✅ through us-east-2 | — |
| Document download | ✅ document 7978 downloaded in full, 391603 bytes | ✅ document 7978 downloaded in full, 391603 bytes | — |

- **Database schema up to date**: Every migration newer than the backup was applied.
- **Restored data age**: How old the restored data was when the recovery started, read from inside the backup before the site came back. In production over 90 minutes fails; staging only warns.
- **Search index populated**: Search holds the restored records: either the background rebuild's progress (queued, running, finished) or, with no recent rebuild, every index counted against the database. An incomplete index is a warning: the data is complete, only some search results are missing.
- **File storage (S3)**: The app's own credentials can reach its document bucket.
- **Documents in this region**: Documents are kept in the region these servers run in, so losing the other region does not affect them.
- **Email from this region**: Email is set to leave from the region these servers run in. A drill sends none, so this does not prove delivery.
- **Document download**: A recent document named in the restored database was downloaded in full from file storage, so the two belong together.

### Database servers

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Primary MySQL (10.0.3.232) | ✅ active | ✅ active | — |
| Search engine container | ✅ running | ✅ running | — |
| Redis container | ✅ running | ✅ running | — |
| Replica MySQL (10.0.4.101) | ✅ active | ✅ active | — |
| Replication round trip | — | ✅ Ok | — |
| Automatic security updates | ✅ app server: paused for this recovery; turned back on when it ends | ✅ app server: paused for this recovery; turned back on when it ends | — |

- **Primary MySQL (10.0.3.232)**: MySQL is running on the primary.
- **Search engine container**: The Elasticsearch container is running on the primary.
- **Redis container**: The Redis container (background job queue) is running on the primary.
- **Replica MySQL (10.0.4.101)**: MySQL is running on the replica.
- **Replication round trip**: A value written to the primary was read back from the replica seconds later.
- **Automatic security updates**: Security updates are on, or paused only until this run ends.

### Backups

| Check | ip-10-0-2-224 | ip-10-0-1-167 | load-balancer |
|---|---|---|---|
| Primary not armed (drill) | ✅ drill: deliberately not armed — the live box still owns the backup chain | ✅ drill: deliberately not armed — the live box still owns the backup chain | — |
| Primary backup schedule | ✅ /etc/cron.d/irm-db-backup present, no old backup job | ✅ /etc/cron.d/irm-db-backup present, no old backup job | — |
| Backup checkpoint fresh | ✅ no checkpoint since the restore — the next backup bases on the newest full in S3 | ✅ no checkpoint since the restore — the next backup bases on the newest full in S3 | — |
| Replica not armed | ✅ ok | ✅ ok | — |
| Replica has no backup writer | ✅ no backup job outside the marker-gated schedule | ✅ no backup job outside the marker-gated schedule | — |

- **Primary not armed (drill)**: In a drill the rebuilt database must not write backups: the live box is still writing the same bucket. A real recovery arms it.
- **Primary backup schedule**: The timetable that runs backups exists, and no second, older backup job sits beside it.
- **Backup checkpoint fresh**: The first backup after the restore bases on the restored data, not on a checkpoint copied from the live box — so it can be restored.
- **Replica not armed**: The replica is not allowed to write backups (one writer per chain).
- **Replica has no backup writer**: No old backup job on the replica either — it can never write the backup chain.

## What the rebuild time does and does not include

- **Included:** Creating the servers · Installing the app · Restoring the database · Rebuilding search · Every check above
- **Not included:** Noticing the outage · Deciding to recover · Switching the domain to the new servers (DNS) and the minutes it takes to spread

So the time customers would actually wait is the rebuild time plus those three.

## Proof you can check yourself

| Claim | Evidence | How to check |
|---|---|---|
| Infrastructure provisioned in us-east-2 | Pulumi update #0 — succeeded, 2026-12-24T12:23:00.000Z → 2026-12-24T12:26:33.000Z | `pulumi stack history --stack production-us-east-2` (server-side record, Pulumi console) |
| Database instances launched in us-east-2 | i-00a6e6dd06d624609 (10.0.4.101, launched 2026-12-24T12:24:43Z); i-0edef5721a9d7dedc (10.0.3.232, launched 2026-12-24T12:24:41Z) | CloudTrail `RunInstances` events in us-east-2; `aws ec2 describe-instances --region us-east-2` |
| Recovered stack endpoints | app servers 18.227.161.18, 3.22.119.7; DB primary 10.0.3.232, replica 10.0.4.101 | `pulumi stack output --stack production-us-east-2` |
| Drill servers silent from the start | no copied app, job or scheduler ran before the drill's own version; monitoring cut off from the internet | transcript, phase 3 |
| Application code deployed | commit `d0eda82182d02fe6f2f3beacd16cda72c4f0bfae` on branch `dr_drill_production_us_2026_12_24_1752` (pushed to origin) | `git log -1 d0eda82182`; GitHub branch push timestamp |
| Data restored from real backups | (recovery): 2026-12-24_123001-incr on 2026-12-23_230001-full from the recovery region (us-east-2, docs.caphive.us.production.us-east-2-backup-xtra) | `aws s3 ls s3://docs.caphive.us.production.us-east-2-backup-xtra/` — compare object timestamps against the run window |
| Recovered stack verified serving | `recovery:verify` passed on every app server at 2026-12-24T12:45:18Z (per-check scorecard in the transcript) | re-run `LB=true bundle exec cap production_us recovery:verify` |
| Main pages opened as a signed-in user | smoke test through the new load balancer: 67 passed, 0 failed, 2 skipped | `rake "aws:dr_smoke[us, us-east-2, production.us, production]"` while the stack is up |

## Words used in this report

| | |
|---|---|
| Drill | A rehearsal: the same steps as a real recovery, in a separate copy, with the live site untouched. |
| Rebuild time | From starting the recovery command to every check passing. |
| Recovery point (RPO) | The moment the data was recovered to (the newest backup); the minutes between it and the start of the recovery are the data a real recovery would lose. |
| Recovery time (RTO) | How long until users are served again. The figure here is the rebuild, from the recovery command to a verified stack; noticing the outage, deciding to recover and the DNS switch come on top. |
| Armed | A database allowed to write backups. Exactly one may, and in a drill none. |
| Full transcript | docs/operations/dr/runs/dr_drill_production_us_2026_12_24_1752.log: every command and its output. |

---
<sub>Generated 24 Dec 2026 12:45 UTC by <code>rake aws:dr_drill</code></sub>
