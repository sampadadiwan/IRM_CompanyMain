# Automating the Parts of a Real Outage That a Drill Does Not Cover

**Status:** plan, 25 Dec 2026. Branch `dr-automation`. Steps 0 to 4 are written, and the check of step 5. None has run in a real recovery yet; the buckets of step 1 are not created.
**Read first:** [dr_guide.md](dr_guide.md) §1, the ten steps of a real outage. This replaces the open parts of
`openspec/changes/dr-one-command-recovery`, and reuses its decisions.

## The goal

**One command runs the whole recovery. People make two decisions: declare the outage, and let users in.**

```mermaid
flowchart LR
  F["Facts<br/>is it really down?"] --> D{{"👤 Declare<br/>type the site name"}}
  D --> R["Rebuild<br/>the same code as a drill"] --> C["Check as a user"] --> B["First full<br/>backup"]
  B --> G{{"👤 Let users in<br/>type yes"}}
  G --> N["Switch DNS"] --> C2["Check again<br/>real address"] --> P["Report and<br/>pull request"]
  P -.->|"later, by a person"| S["Stop the<br/>old servers"]
  style R fill:#d1e7dd
  style D fill:#fff3cd
  style G fill:#fff3cd
```

Green is what drills prove today. Yellow is a person.

## Key concepts

| Concept | In one line | Example (India) |
|---|---|---|
| Live region | Where users are served | Mumbai, `ap-south-1` |
| Recovery region | Where the site is rebuilt | Hyderabad, `ap-south-2` |
| Locked copy | S3's copy of the backups; nothing in it can be deleted for 30 days | `docs.caphive.com.production-backup-xtra-ap-south2` |
| Full / incremental | The nightly complete backup / the changes since it, every 30 min | an incremental is useless without its full |
| Region swap | Telling the settings which region is live now | `config/regions.yml`, `.env.production.in` |

## Rules for all of it

1. **Prepare before the outage.** Anything created or first tried during one is likely to fail.
2. **Don't repeat code.** The drill and the recovery call the same functions, so each drill tests the recovery.
3. **The drill keeps its shape:** same phases, same safety checks, same teardown. Shared code may improve underneath it,
   and is then proven by another drill.
4. **People decide, the machine does.** Nothing declares an outage or lets users in by itself.
5. **Run it again to continue.** Every step first checks whether it is already done.

## What each step has today, and what it gets

| Guide step | Today | After | Built in |
|---|---|---|---|
| 1 Decide | A person, with no facts in front of them | Facts screen, then a typed name | **Step 4, written** |
| 2 to 4 Rebuild, report, smoke test | ✅ Proven by drills | Unchanged | — |
| 5 Switch DNS | By hand | One command with a way back | **Step 0, written** |
| 6 Check as a user | By hand | Extra checks in the same smoke test | **Step 2, written** |
| 7 New backups | They go to the lost region | They go to the recovery region | **Step 1, written** |
| 8 Merge the branch | By hand | A pull request; a person merges it | **Step 4, written** |
| 9 Protect the new region | A list of things to do | A command that lists what is left | Step 5, **check written** |
| 10 Stop the old servers | By hand | A separate command, run by a person | **Step 3, written** |

---

## Step 0 · Switch DNS

**Problem.** The old command added an `A` record for `app.`. Route 53 refuses that for India, where `app.` is a `CNAME`.
For US it left the bare domain and `*` on the dead region.

**Now.** Find the load balancer the app uses, then move **every** record that points at it, in one change.

| Site | Records that move |
|---|---|
| India | `app`, `www`, `*`, `caphive.com` |
| US | `*`, `caphive.us` |

- The old records are saved to `tmp/dns_undo_*.json` before anything changes, and the command to go back is printed.
- **A related fix:** the check that stops a drill on a live site looked only for `app.`. US has no such record, so after a
  real US recovery that check would have missed the live site. Both now use one lookup (`Dr::DnsSwitch`).

**Proven:** the planned changes match today's real records for both sites, and answering anything but `yes` changes nothing.
**Not proven:** Route 53 accepting the change. Test: one switch and one undo on a spare test name.

## Step 1 · Backups in the recovery region

```mermaid
flowchart LR
  subgraph H["Hyderabad"]
    L["Locked copy of<br/>Mumbai's backups"] -->|"restore"| DB["Recovered database"]
    DB -->|"full at once,<br/>then every 30 min"| N["NEW bucket for<br/>its own backups"]
  end
  M["Mumbai's backups"] -.->|"copied until the outage"| L
```

| # | Do | Why |
|---|---|---|
| 1 | Create one permanent, empty bucket per recovery region, with 180-day cleanup | Nothing to create during an outage. The locked copies stay a clean history of the old site |
| 2 | Point the recovery region's stored setting (`/irm/production/db_backup/bucket`) at it, for good | No switch during an outage. A restore names its bucket itself, and a drill never starts backups |
| 3 | **Take a full backup right after the restore** | The new bucket starts empty. Until it holds a full, a 30-minute backup has nothing to build on and could not be restored |
| 4 | Make the freshness alert and the choice of backup look there after the region swap | Otherwise a second recovery would restore old data |

**Watch out:**
- The obvious name, `docs.caphive.com.production.ap-south-2-backup-xtra`, **is taken**: Mumbai copies its backups to
  two locked Hyderabad buckets, both up to date on 25 Dec 2026. The new bucket has `recovery` in its name. Only one of
  the two copies is used by a restore; whether to keep paying for both is a separate question.
- `xtrabackup:seed_ssm_params` follows the same rule, so running it cannot put the old bucket back.

**What was built**

| Part | How |
|---|---|
| One rule for the bucket's name | `Dr::BackupBucket`, from `backups` in `config/regions.yml` |
| Create the bucket and point the setting at it | `xtrabackup:provision_recovery_bucket[production.in]`: a dry run unless `EXECUTE=1`. It stores, reads back and removes a test file first |
| First full backup | Started in the background at the very end of a recovery, because a running backup makes database changes wait. Never in a drill |
| Restoring again after users moved | The new site's own backups are compared too, so older data cannot replace newer |
| Restoring one server by hand | A complete backup is chosen **before** the database is deleted |
| Alert | On a recovered server it watches the new bucket. Before, it would have watched the lost region's |
| Readiness | Warns until the bucket and the setting are in place |

**Order matters:** merge this code to `main` first, then create the buckets. Older code restoring one server by hand would
look in the new, empty bucket, after deleting the database.

**Still open:** the new bucket has no copy in another region until step 5.

**Test:** the bucket task proves store and read from this computer. Not proven yet: a real full backup from a recovered server.

## Step 2 · Check as a user

The smoke test (`smoke/smoke_runner.rb`) has one more check, off unless asked for:

| Check | Drill | Before DNS | After DNS |
|---|---|---|---|
| Open the main pages (today's test) | ✅ | ✅ | ✅ |
| Upload a document in the demo firm, open it again and compare | — | ✅ | ✅ |
| That file is in the recovery region's bucket | — | ✅ | ✅ |
| Send one email to the support inbox, and see Amazon accept it | Blocked, as now | ✅ | — |

- The drill stays as it is, so it does not upload.
- Test files stay for 30 days, because the bucket is locked. They are one line long and named "Recovery check <time>".
- India's email check really tests Mumbai's email until Amazon approves Hyderabad.
- Alone: `UPLOAD=true rake "aws:dr_smoke[...]"` and `cap production_in recovery:test_email`.

**Proven** on a development copy: the upload passes, and fails when the file goes to another bucket.

## Step 3 · Stop the old servers, later

**The recovery sets up new servers and sends users to them. It does not touch the old ones.** Stopping them is a clean-up
job for a person, once the lost region is back.

**Why do it at all?** The old servers don't know they were replaced. When their region returns they would send emails and
run timed jobs from old data, beside the new site. If they never come back, there is nothing to do.

```bash
bundle exec rake "aws:dr_stop_old_site[production.in, ap-south-1]"              # only lists them
EXECUTE=1 bundle exec rake "aws:dr_stop_old_site[production.in, ap-south-1]"
```

| Case | What happens |
|---|---|
| Users have moved | Stops the app servers, then the database servers, and waits for each |
| The region does not answer | Says so. Run it again later |
| Users are still sent to that region, or it cannot tell | Refuses, unless told `STOP_LIVE=<site>` |

- **Stop, never delete.** The disks keep the last minutes of data that no backup caught.
- **Starting them again does not restore the site as it was:** the app servers get new public addresses, on both live sites.
- **Left running, and listed:** monitoring, the support console, and the CKYC servers, one of them a client's. The recovery
  region has no copy of the CKYC servers: a gap.

**Proven:** it refuses to stop today's live India servers. **Not proven:** stopping a real server. Not tested on staging on
purpose: staging would lose its address, and its Redis does not restart by itself. If it fails, use the AWS console.

## Step 4 · One command

```bash
DRY_RUN=1 bundle exec rake "aws:dr_recover[production.in]"   # the facts only
bundle exec rake "aws:dr_recover[production.in]"             # or production.us
```

| Moment | What it shows or does |
|---|---|
| Facts | Does the site answer? Does AWS answer in that region? How old is the newest backup? Are documents and email ready? Which code? |
| 👤 Declare | Type `production.in`. Anything else stops here, with nothing changed |
| Rebuild | Calls `setup_infra`, the function the drill calls |
| 👤 Let users in | Shows the result of the user checks, then asks for `yes` |
| Move users | Switches DNS, waits for the address to lead to the new site, checks again there |
| Old servers | Not touched. The summary says whether any are running, and gives the command to stop them |
| Region swap | On the recovery branch: the live and recovery regions change places in `.env.<site>` and `config/regions.yml` |
| Pull request | Opened for a person to merge. Drill branches still never reach `main` |

- **Stopped halfway? Run it again.** Finished steps are kept in `tmp/dr_recovery/<site>.json` and skipped, so the restore,
  which deletes the database, never runs twice. After 24 hours it asks for `RESTART=1` instead.
- **It refuses** while the site still answers, unless told `SITE_IS_UP=<site>`.
- **No teardown code in it at all.**
- **Which code is deployed?** The commit users were on. Each deploy now records it on GitHub as the tag
  `live/production.in`. Until the first deploy after this is merged, a recovery uses the checkout it is run from, and says so.

**Proven** in a throwaway copy, with AWS and the servers replaced by stand-ins: wrong name, failed rebuild, "no", failed
DNS change, continuing after each, a dead region, and the exact settings changed. The facts screen ran for real on both
sites. **Not proven:** a whole run with real servers.

## Step 5 · Protect the new region, and going back

```mermaid
flowchart LR
  A["Users on Hyderabad"] --> B["Mumbai returns<br/>stop its old servers"] --> C["Copy new documents<br/>and backups to Mumbai"] --> D["Mumbai is<br/>the standby"]
  D -->|"later, if wanted"| E["Planned move back:<br/>the same command,<br/>other direction"]
```

`rake "aws:dr_protect[production.in]"` reads what is in place and lists what is left. Today it is all ✅ for both sites.

| Part | Change | State |
|---|---|---|
| Settings, old servers, copies of documents and backups | Checked | ✅ Written |
| Documents: copy the other way | **After** late files from the old region have arrived, then compare both sides | ⬜ Question below |
| Backups: copy the other way | From the new backup bucket to the other region | ⬜ |
| Monitoring and alerts | Watch the new servers | ⬜ |
| Weekly server images | Copied to the other region | Follows the region swap, once merged and deployed. Not tested |
| Email domains | Clients' domains verified in both regions | ✅ Copied today; a new domain must be copied by hand |

**To settle before writing the copy.** Hyderabad's bucket is locked. Amazon may only copy from a locked bucket to another
locked one, and a lock on Mumbai's documents could never be removed. To be tested with two empty buckets first.

---

## Worked example: Mumbai is lost at 10:10 UTC

| Time | What happens |
|---|---|
| 10:20 | The facts screen: site down, Mumbai not answering, newest backup 10:00. **You type `production.in`** |
| 10:43 | Rebuilt and checked in Hyderabad. The first full backup starts |
| 10:46 | The report: 10 minutes of changes lost, nothing failed. **You type `yes`** |
| 10:47 | DNS switched |
| 10:52 | Users are in. The checks pass on the real address. Pull request opened |
| 14:30 | Mumbai returns. **You run the command that stops its old servers** |

Times are estimates, from the 20-minute rebuild of 24 Dec 2026.

| What if | Then |
|---|---|
| The rebuild stops halfway | Run the command again: it continues |
| The smoke test fails | You see what failed before the question. Users move only if you type `yes` |
| The old site half works and damages data | A person stops it first: the same command with `STOP_LIVE=<site>` |
| The new site is bad after the switch | Undo the DNS change; only useful while the old site still works |

## Security

| Risk | How it is met |
|---|---|
| Recovery started by mistake | A typed site name, and a refusal while the live site is healthy unless you insist |
| Wrong stack changed | The same "is it live?" check as the drill |
| Data lost | Old servers are stopped, never deleted. Backups stay locked for 30 days |
| Old servers wake up and act on old data | The closing summary and `aws:dr_protect` both say if any are running. **Until a person stops them, they can send emails and run timed jobs** |
| Client data in logs | Counts and domains only, never addresses |

## Notifications

- **During a recovery:** normal error alerts are on. A message to the team at declare, DNS switch and the end is not built.
- **Clients:** nothing is sent automatically. The wording and who sends it still need an owner.

## Proving it

| After | Proof |
|---|---|
| Steps 0 to 2 | One India and one US production drill, each with its own yes |
| Step 4 | A drill whose servers are **blocked from the live region**, so a forgotten dependency fails the drill, not a recovery |
| Step 4 | Staging switched over for real, once, if you agree |

## Decisions needed

| # | Question | Recommended |
|---|---|---|
| 1 | May staging be switched over for real once? | Yes: nothing else rehearses moving users |
| 2 | Who else may declare an outage, from which computer? | One more person, with the keys and both repositories set up. Today only one laptop can do it |

**Order:** 0, 1, 2, 3, 4, 5. Steps 0 and 1 close the two gaps that would hurt most today.
