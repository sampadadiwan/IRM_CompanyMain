# 🟢 Production recovered in us-east-2 and verified: 22:38

**Passed** · DR drill · production (us) → us-east-2 · 24 Dec 2026, 07:04–07:27 UTC · run by thimmaiah@Inspiron

| 22:38 | 2:32 | 75 / 79 | 5 min |
|:-:|:-:|:-:|:-:|
| Recovery time (RTO): command start to verified · promised ~10 min | Database restore (primary + replica together) | Checks passed · 4 warnings · 0 failed | Recovery point (RPO): data lost · restored to 07:00 UTC · promised 30 min |

## In plain words

- The whole production environment was rebuilt from scratch in us-east-2, the disaster-recovery region, from the same backups a real recovery would use.
- Each of the 2 app servers was checked end to end: web, background jobs, database, search and file storage, all through the app.
- The site was also checked the way users reach it: HTTPS through the new load balancer, before any DNS change.
- 2 checks need attention — see below.
- Search is being rebuilt in the background: the site works now, and search results fill in over the next few minutes.
- The database was recovered as it was at 07:00 UTC (the newest backup), 5 minutes before the recovery started. That is the data a real recovery at this moment would have lost.
- This was a drill: the live site was not touched and nothing was switched over, and the rebuilt servers were deleted afterwards.
- It did not meet what we promise clients for the Recovery time (RTO) — see below.

## Findings

> Written by Claude after the run, from the transcripts of both US drills today and the staging drill (`dr_drill_in_2026_12_24_1150`). Everything else in this report is generated automatically.

**Production US can be rebuilt in us-east-2 from its own backups. If us-east-1 were really lost, documents would not open and email would not send, because both still depend on us-east-1.**

```mermaid
flowchart LR
  B[("Backups<br/>us-east-2")] --> S["Recovered US site<br/>us-east-2"]
  S --> OK["✅ Sign-in, funds, database,<br/>background jobs"]
  S -. "still depends on" .-> D["🔴 Documents<br/>us-east-1"]
  S -. "still depends on" .-> E["🔴 Email<br/>us-east-1"]
```

| | Finding | Detail | What to do |
|:-:|---|---|---|
| 🔴 | **Documents depend on us-east-1** | Both servers used the us-east-1 bucket. The drill's document check passed only because us-east-1 is up. | Create the us-east-2 upload bucket, check the copy is complete, then switch the region on in `config/regions.yml`. |
| 🔴 | **Email depends on us-east-1** | Email is still set to leave through us-east-1. Amazon has not approved real email from us-east-2. | Request production access for us-east-2 in Amazon SES, then create the email stack. |
| 🟠 | **Slower than promised** | 22:38, against "approximately 10 minutes for a staging-sized dataset" in the security questionnaire (H4). Staging took 11:53 today. | Shorten the install (next row), then review the wording clients are given. |
| 🟠 | **The install is the slow part** | 12:03, against 4:55 in staging. Chrome took about 3 min (already in staging's image); Ruby libraries took about 1½ min longer. Other steps were slower too, probably because a new server's disk is slow the first time files are read. | Put Chrome and up-to-date Ruby libraries in the US server image. |
| 🟠 | **Chrome is missing from the US server image** | The image was copied 2 days ago. If live US has no Chrome either, PDFs made from pages, such as fund dashboards, fail there. Not checked on live. | Download a fund dashboard PDF on the live US site. |
| 🟢 | **The first attempt found a real blocker, now fixed** | The 12:14 run stopped at step 5: Chrome could not be installed with the package list of another region. A real recovery would have stopped there too. | The fix, `d6a18ac978`, is now on `main`. |

**Where the time went**

| Step | US | Staging |
|---|---|---|
| Create servers, network and load balancer | 3:48 | 2:49 |
| Point the app at the new servers | 1:00 | 0:22 |
| Install the app | 12:03 | 4:55 |
| Restore the database | 2:32 | 1:51 |
| Bring the site back and verify it | 2:18 | 1:25 |

**What this drill does not prove**

- A recovery with us-east-1 really down: this drill could still reach it.
- Email delivery: a drill sends none.
- Switching the domain to the new servers.
- A complete search index: 24 of 29 indexes on one server's check and 22 of 29 on the other's were done when checked.

## Recovery point and time vs what we promise clients

| | Objective | Promised to clients | This run |
|:-:|---|---|---|
| ✅ | **Recovery point (RPO)**: How much data a real recovery would lose | 30 minutes, while backup-freshness alerts are green | restored to 24 Dec 07:00 UTC (backup 2026-12-24_070001-incr): 5 min of changes lost |
| ⚠️ | **Recovery time (RTO)**: How long until users are served again | about 10 minutes for a staging-sized dataset, scaling with database size | 22:38 from the recovery command to a verified, serving stack |

The recovery time shown is the rebuild. A customer's full wait also includes noticing the outage, deciding to recover and switching DNS. Promises: Security questionnaire H3/H4 (docs/gtm/prerequisites/E2_security_questionnaire.md).

## Needs attention

3 items

| | Check | Seen on | What it means | What to do |
|:-:|---|---|---|---|
| ⚠️ | Recovery time (RTO) not met | — | Promised: about 10 minutes for a staging-sized dataset, scaling with database size. This run: 22:38 from the recovery command to a verified, serving stack. | See the slowest steps in the timeline below; the restore scales with database size. |
| ⚠️ | Documents in this region | ip-10-0-2-198, ip-10-0-1-242 | Should be: Documents are kept in the region these servers run in, so losing the other region does not affect them. Found: this server is in us-east-2 but uses docs.caphive.us.production.us-east-1 (us-east-1): documents stop opening if that region is lost. Set up this region's buckets, then set ready: true in config/regions.yml | Set up this region's buckets, then set ready: true for it in config/regions.yml. |
| ⚠️ | Email from this region | ip-10-0-2-198, ip-10-0-1-242 | Should be: Email is set to leave from the region these servers run in. A drill sends none, so this does not prove delivery. Found: this server is in us-east-2 but sends through us-east-1: email stops if that region is lost. Set up this region's email, then set its ready: true in config/regions.yml | Set up this region's email (IRM-Infra email stack, Amazon's approval), then set its ready: true in config/regions.yml. |

## What the recovery did, step by step

| | # | Step | Start (UTC) | Took |
|:-:|:-:|---|---|---|
| ✅ | 1 | Prepare the infrastructure settings | 07:04:58 | **0:13** |
| ✅ | 2 | Create servers, network and load balancer | 07:05:11 | **3:48** |
| ✅ | 3 | Point the app at the new servers | 07:08:59 | **1:00** |
| ✅ | 4 | Save those settings on a recovery branch | 07:09:59 | **0:02** |
| ✅ | 5 | Install the app on both servers | 07:10:01 | **12:03** |
| ✅ | 6 | Take the site offline | 07:22:04 | **0:17** |
| ✅ | 7 | Restore the database from backups | 07:22:22 | **2:32** |
| ✅ | 8 | Start the search rebuild (background) | 07:24:54 | **0:18** |
| ✅ | 9 | Bring the site back and verify it | 07:25:12 | **2:18** |
| ✅ | 10 | Use the site as a signed-in user | 07:27:36 | **1:23** |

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

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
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

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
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

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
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

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
|---|---|---|---|
| Document files present | ✅ 30 of 30 files found in S3 (newest and older documents) | ✅ 30 of 30 files found in S3 (newest and older documents) | — |
| Background job ran | ✅ a job queued on 'default' ran in 3.0s | ✅ a job queued on 'default' ran in 3.0s | — |
| Sign-in page | ✅ HTTP 200 with the sign-in form | ✅ HTTP 200 with the sign-in form | — |
| Signed-in request | ✅ GET /funds.json as a signed-in user: HTTP 200 with JSON | ✅ GET /funds.json as a signed-in user: HTTP 200 with JSON | — |
| PDF generation | ✅ a Word file converted to PDF in 46.8s | ✅ a Word file converted to PDF in 48.3s | — |

- **Document files present**: The restored database's documents still have their files in S3 (the 20 newest and 10 older ones were looked up). Files are not part of the database restore.
- **Background job ran**: A job queued now was picked up and finished, so emails, documents and reports will be processed.
- **Sign-in page**: The sign-in screen renders with its form: layout, compiled assets and sessions work, not only the health endpoints.
- **Signed-in request**: A request as a real user (short-lived token, drill only) read their funds: authentication, permissions and JSON all work.
- **PDF generation**: LibreOffice turned a Word file into a PDF the way document generation does, so notices and statements can be generated.

### Data

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
|---|---|---|---|
| Database schema up to date | ✅ ok | ✅ ok | — |
| Restored data age | ✅ data was 4 min old when the recovery started (backup finished 24 Dec 07:00 UTC, newest heartbeat 24 Dec 07:00 UTC; limit 90 min) | ✅ data was 4 min old when the recovery started (backup finished 24 Dec 07:00 UTC, newest heartbeat 24 Dec 07:00 UTC; limit 90 min) | — |
| Search index populated | ✅ search rebuilding in the background since 07:25 UTC — 24 of 29 indexes done; results fill in as it runs | ✅ search rebuilding in the background since 07:25 UTC — 22 of 29 indexes done; results fill in as it runs | — |
| File storage (S3) | ✅ docs.caphive.us.production.us-east-1 | ✅ docs.caphive.us.production.us-east-1 | — |
| Documents in this region | ⚠️ this server is in us-east-2 but uses docs.caphive.us.production.us-east-1 (us-east-1): documents stop opening if that region is lost. Set up this region's buckets, then set ready: true in config/regions.yml | ⚠️ this server is in us-east-2 but uses docs.caphive.us.production.us-east-1 (us-east-1): documents stop opening if that region is lost. Set up this region's buckets, then set ready: true in config/regions.yml | — |
| Email from this region | ⚠️ this server is in us-east-2 but sends through us-east-1: email stops if that region is lost. Set up this region's email, then set its ready: true in config/regions.yml | ⚠️ this server is in us-east-2 but sends through us-east-1: email stops if that region is lost. Set up this region's email, then set its ready: true in config/regions.yml | — |
| Document download | ✅ document 7977 downloaded in full, 161296 bytes | ✅ document 7977 downloaded in full, 161296 bytes | — |

- **Database schema up to date**: Every migration newer than the backup was applied.
- **Restored data age**: How old the restored data was when the recovery started, read from inside the backup before the site came back. In production over 90 minutes fails; staging only warns.
- **Search index populated**: Search holds the restored records: either the background rebuild's progress (queued, running, finished) or, with no recent rebuild, every index counted against the database. An incomplete index is a warning: the data is complete, only some search results are missing.
- **File storage (S3)**: The app's own credentials can reach its document bucket.
- **Documents in this region**: Documents are kept in the region these servers run in, so losing the other region does not affect them.
- **Email from this region**: Email is set to leave from the region these servers run in. A drill sends none, so this does not prove delivery.
- **Document download**: A recent document named in the restored database was downloaded in full from file storage, so the two belong together.

### Database servers

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
|---|---|---|---|
| Primary MySQL (10.0.3.28) | ✅ active | ✅ active | — |
| Search engine container | ✅ running | ✅ running | — |
| Redis container | ✅ running | ✅ running | — |
| Replica MySQL (10.0.4.179) | ✅ active | ✅ active | — |
| Replication round trip | — | ✅ Ok | — |
| Automatic security updates | ✅ app server: paused for this recovery; turned back on when it ends | ✅ app server: paused for this recovery; turned back on when it ends | — |

- **Primary MySQL (10.0.3.28)**: MySQL is running on the primary.
- **Search engine container**: The Elasticsearch container is running on the primary.
- **Redis container**: The Redis container (background job queue) is running on the primary.
- **Replica MySQL (10.0.4.179)**: MySQL is running on the replica.
- **Replication round trip**: A value written to the primary was read back from the replica seconds later.
- **Automatic security updates**: Security updates are on, or paused only until this run ends.

### Backups

| Check | ip-10-0-2-198 | ip-10-0-1-242 | load-balancer |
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
| Infrastructure provisioned in us-east-2 | Pulumi update #0 — succeeded, 2026-12-24T07:05:27.000Z → 2026-12-24T07:08:54.000Z | `pulumi stack history --stack production-us-east-2` (server-side record, Pulumi console) |
| Database instances launched in us-east-2 | i-076ed10cec3391bb3 (10.0.4.179, launched 2026-12-24T07:07:04Z); i-00c9277fd02d013fc (10.0.3.28, launched 2026-12-24T07:07:02Z) | CloudTrail `RunInstances` events in us-east-2; `aws ec2 describe-instances --region us-east-2` |
| Recovered stack endpoints | app servers 18.217.102.25, 3.150.133.15; DB primary 10.0.3.28, replica 10.0.4.179 | `pulumi stack output --stack production-us-east-2` |
| Drill servers silent from the start | no copied app, job or scheduler ran before the drill's own version; monitoring cut off from the internet | transcript, phase 3 |
| Application code deployed | commit `2efa71fd5c5f001abd22df9f57b0af226402126e` on branch `dr_drill_production_us_2026_12_24_1234` (pushed to origin) | `git log -1 2efa71fd5c`; GitHub branch push timestamp |
| Data restored from real backups | (recovery): 2026-12-24_070001-incr on 2026-12-23_230001-full from the recovery region (us-east-2, docs.caphive.us.production.us-east-2-backup-xtra) | `aws s3 ls s3://docs.caphive.us.production.us-east-2-backup-xtra/` — compare object timestamps against the run window |
| Recovered stack verified serving | `recovery:verify` passed on every app server at 2026-12-24T07:27:29Z (per-check scorecard in the transcript) | re-run `LB=true bundle exec cap production_us recovery:verify` |
| Main pages opened as a signed-in user | smoke test through the new load balancer: 67 passed, 0 failed, 2 skipped | `rake "aws:dr_smoke[us, us-east-2, production.us, production]"` while the stack is up |

## Words used in this report

| | |
|---|---|
| Drill | A rehearsal: the same steps as a real recovery, in a separate copy, with the live site untouched. |
| Rebuild time | From starting the recovery command to every check passing. |
| Recovery point (RPO) | The moment the data was recovered to (the newest backup); the minutes between it and the start of the recovery are the data a real recovery would lose. |
| Recovery time (RTO) | How long until users are served again. The figure here is the rebuild, from the recovery command to a verified stack; noticing the outage, deciding to recover and the DNS switch come on top. |
| Armed | A database allowed to write backups. Exactly one may, and in a drill none. |
| Full transcript | docs/operations/dr/runs/dr_drill_production_us_2026_12_24_1234.log: every command and its output. |

---
<sub>Generated 24 Dec 2026 07:27 UTC by <code>rake aws:dr_drill</code></sub>
