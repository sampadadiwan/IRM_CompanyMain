---
name: dr-drill
description: "Drive a disaster-recovery drill end to end: readiness, the drill, diagnosis if it fails, proof, teardown, record. Use when asked to run or rehearse a DR drill, continue or diagnose a failed one, or tear down a leftover drill stack. For a real outage, follow docs/operations/dr/dr_guide.md §1 instead."
---

# DR drill

A drill rebuilds an environment in its DR region from real backups, proves it serves, and destroys it.
`aws:dr_drill` does the rebuild; you do the judgement around it: is it safe to start, why did it stop,
what does the result prove, is everything gone afterwards.

| Drill | `<args>` for `aws:dr_drill` and `aws:dr_drill_teardown` | `<args>` for `aws:dr_readiness` |
|---|---|---|
| Staging IN (default) | `in, ap-south-2, staging.in, staging` | `staging, in, ap-south-2, staging.in` |
| Production IN | `in, ap-south-2, production.in, production` | `production, in, ap-south-2, production.in` |
| Production US | `us, us-east-2, production.us, production` | `production, us, us-east-2, production.us` |

- **US has no staging**, so every US drill is a production drill. It last passed on 24 Dec 2026.
- **IN and US are independent.** A pass, a yes or a fact about one says nothing about the other. Never probe live US servers over SSH.

## Approval

- **A drill creates about 46 AWS resources, pushes a branch and restores real data.** Start one only when the
  user's own words ask for that drill. "Review", "plan" or "is it ready" is a request for steps 1–2 only.
- **Production is a separate yes**, given after they have seen the step 2 summary, for one run. A yes to staging
  does not carry over, and a re-run after a failure needs a new one. Only then set `CONFIRM_PRODUCTION=true`.
- **Outside every drill:** `aws:dns_cutover`, `aws:setup_infra`, `pulumi cancel`, and any change on a live server.
  If one looks necessary, stop, explain and ask.
- **Fixing code between runs:** make the fix in the working tree, show it, and let the user commit. See "committed code" below.

## 1. Preflight

Run from `~/work/IRM`, on the branch to be drilled.

- **Committed code.** The servers deploy the pushed `HEAD`; rake on this machine runs the working tree. With
  uncommitted changes the drill tests a mixture. `git status --short` must be empty; note the branch and SHA.
- **Nothing else running.** No other drill, and no Cucumber run in this checkout: the drill switches branches.
- **Smoke login:** `SMOKE_EMAIL_*` and `SMOKE_PASSWORD_*` for the site are in `.env.secrets` (check the names, never print values).
- **Tooling:** `../IRM-Infra/venv/bin/python --version` works; `pulumi version` works.
- **Readiness:** `bundle exec rake "aws:dr_readiness[<args>]"`. Every ❌ is a blocker.
- **Leftovers:** `bundle exec rake "aws:dr_drill_teardown[<args>]"` (dry run). If it lists resources, an earlier drill is
  still up. Reusing it is faster but proves less, so ask: destroy it first, or reuse it?

Done when each line has a result and every ❌ is fixed or reported as the reason to stop.

## 2. Tell the user

One short table: environment and region, branch and SHA, readiness result with each warning, newest backup's age,
days since the last pass, and what it does (about 10–15 min to rebuild, then a few minutes to destroy). For
production, ask for the separate yes here.

## 3. Run

Start it in the background:

```bash
TEARDOWN=true bundle exec rake "aws:dr_drill[<args>]"
```

- The transcript is `docs/operations/dr/runs/<branch>.log` (about 2 MB). Search it; never read it whole.
- **Follow it with the watcher** and keep the user posted: see "Updates in the session" below. Tell them when a phase
  takes far longer than its usual time.
- Leave the checkout alone until it ends: the drill edits and commits config files on its own branch.
- **Never kill it in phase 2 or during teardown**: that leaves a stale Pulumi lock and half-built resources.

| Phase | Staging | Production (29 Aug 2026) |
|---|---|---|
| 2 · servers and network | 2–3 min | — |
| 5 · install the app | 4–6 min | — |
| 7 · restore the database | about 2 min | about 6 min |
| Whole rebuild | 8–13 min | about 10 min |
| Smoke test (after the rebuild, not counted in RTO) | 1–2 min | — |

Done when the command has exited, not when `PASSED` appears: teardown runs after it.

## Updates in the session

The user follows the drill through your messages, so each one says **what just finished, what is happening now, and how
long it usually takes**. Start the watcher as soon as the drill starts, under the Monitor tool, for 30 minutes:

```bash
ruby .claude/skills/dr-drill/tools/watch.rb <drill output file>
```

It prints about 20 lines a drill, each with its icon, and stops when the drill ends. `--replay` prints what a finished
drill gave.

**First message**, once "Drill started" appears:

> 🚀 **Staging drill started** · Mumbai → Hyderabad · about 10 min, then smoke tests and teardown
> 📄 `tail -f docs/operations/dr/runs/<branch>.log`
> ✋ Please leave this checkout alone until it finishes.

**Each phase:** one or two lines, starting with the watcher's line. Add a sentence only when it tells them something new.

> 💾 ▰▰▰▰▰▰▰▱▱ **7/9 · Restoring the database** · ⏱️ 6:42 · usually ~2 min
> 📦 App installed on both servers in 3:27.

**Something wrong:** say it at once, then what you are doing about it.

> ❌ **Stopped at 5/9 · Installing the app** · ⏱️ 7:53
> 🔍 One server reset the connection. Live staging is fine. I'm finding out why before removing the servers.

**Final message:** a scorecard.

> | | Result | Target |
> |---|---|---|
> | 🟢 Drill | Passed | |
> | ⏱️ Rebuild (RTO) | 10:22 | ~10 min ⚠️ |
> | 🕒 Data age (RPO) | 18 min | 30 min ✅ |
> | 🩺 Server checks | 69 of 71, 0 failed | ✅ |
> | 🧪 Smoke test | 70 passed, 0 failed | ✅ |
> | 🧹 Teardown | 47 removed, nothing left | ✅ |
>
> Then: what each ⚠️ means, what this did not prove, and both report files by full path: the `.html` first, then the `.md`.

| Icon | Means | Icon | Means |
|---|---|---|---|
| 🚀 | Started | ✅ ⚠️ ❌ | Passed, needs a look, failed |
| ▰▱ | Progress through the 9 phases | 🔍 | Investigating |
| ⏱️ | Time since the start | 🟢 🔴 | The whole drill passed, failed |
| 🕒 | Age of the restored data | ✋ | You need something from the user |

- **Icons lead a line; they never replace the words.**
- **Stay quiet on noise.** A notification that changes nothing gets a few words at most. The nginx `proxy_headers_hash`
  warning and the `🛑 DRILL STACK … contact suppressed` line are both normal.
- **The smoke test shows the live address** (`https://dev.altconnects.com`) because it uses the live name on the drill's
  load balancer. Say so when it starts, with the drill's address, so nobody thinks it is testing live.
- **Report only what the output shows.** "Passed" waits for `DRILL PASSED`; "clean" waits for `AWS confirms nothing is left`.

## 4. If it failed

The stack is kept so you can look. Its app and database servers power off 3 hours after the start; `sudo shutdown -c` on
a server cancels that. Find the **first** real error; later ones are usually echoes.

```bash
grep -anE '▶ Phase|aborted!|❌|Error' docs/operations/dr/runs/<branch>.log | tail -40
```

These lines are harmless: `http request failed: SSL peer certificate or SSH remote key was not OK` (retried; it
appears in drills that passed).

| Seen before | Cause | Do |
|---|---|---|
| Refused: "locked by …" / "stale lock" | Another run, or a killed one | Wait. Stale: show the user the printed `pulumi cancel` command and ask |
| Refused: "users are being sent to this stack" / "live region" | The guard is right | Stop and check the arguments. There is no override |
| `venv/bin/python: no such file` | IRM-Infra virtualenv missing | Recreate it from `requirements.txt` |
| `Net::SSH::ConnectionTimeout` | Server still booting, or this machine's network | Check the server is up, then re-run |
| `Connection reset by peer` mid-deploy | An automatic update restarted SSH (24 Dec 2026). Updates are now paused during a run | Check the transcript says "automatic updates paused" for each server; `journalctl -u apt-daily-upgrade` on the named one |
| `sidekiq did not come up within 300s` | The app fails to boot | Read `shared/log/sidekiq.log` on that server |
| `The restore exited with status` | Backup, disk or lock | Read the `[primary]` / `[replica]` lines above it |
| `No complete backup can be read` | Nothing was deleted | The message says why for each region. `rake "aws:dr_backup_source[<env>]"` shows the choice without a drill |
| `dr:verify FAILED` | One named check | The report's "Needs attention" says what to do |
| Smoke test failed | One page did not load for a signed-in user | Read the `FAIL` lines and `tmp/smoke` screenshots. Run `smoke:run[<env>]` on the live site: the same failure there is not the drill's. Re-check with `aws:dr_smoke[<args>]` |
| Load-balancer checks failed | Certificate or target health | Re-check with `aws:dr_verify_edge` |

- **Getting to a server:** app servers are the IPs in the transcript, user `ubuntu`, key `~/.ssh/<KEYNAME>.pem` from
  `.env.<env>`. The database servers accept SSH only from an app server. Prove an IP is the drill's before
  connecting: it must be in this run's "Recovered stack endpoints", not in `config/deploy/*.rb` on `main`.
- **Look, don't repair.** A drill fixed by hand proves nothing. Fix the code, tear down, run again.
- **To re-check without a rebuild**, on the drill's branch:
  `DR_DRILL=true LB=true bundle exec cap <stage> recovery:verify` (`staging_in` / `production_in` / `production_us`). Without
  `DR_DRILL=true` it reports a correct drill as broken. Return to the original branch afterwards.

Done when you can name the cause with its transcript line, or say plainly what you ruled out. After two failures
with the same cause, stop and discuss.

## 5. Prove it

Read `docs/operations/dr/runs/<branch>.md`; do not infer a pass from the exit code.

- Every check, with each ⚠️ explained, and the smoke test's "N passed, 0 failed".
- **RPO:** restored-to time against the start, promised 30 min. **RTO:** rebuild time, promised about 10 min.
- **Restored data age** is read from inside the backup. Production fails above 90 minutes; staging only warns.
- **What it did not prove, every time:** detection, the decision, the DNS switch, and **losing the primary region**. A
  production drill reads its backups, documents and Pulumi records from the recovery region, but the primary is healthy meanwhile.

## 6. Tear down

`TEARDOWN=true` does this after a pass. Otherwise (failed, kept, or "destroy FAILED"), once diagnosis is finished:

```bash
bundle exec rake "aws:dr_drill_teardown[<args>]"             # shows what would go
EXECUTE=1 bundle exec rake "aws:dr_drill_teardown[<args>]"   # production: also CONFIRM_PRODUCTION=true
```

- The approved drill includes destroying its own stack. Destroying one that this session did not create needs a yes.
- The certificate validation record is shared with the live stack and must stay: the destroy shows it as `[retain]`.

Pulumi sees only what it tracks, so the teardown then asks AWS itself and prints "AWS confirms nothing is left" or a list. An empty `IRM-<region>-<stack>` VPC from an old drill was found this way on 24 Dec 2026.
Server images, their snapshots and the `packer-build-*` network belong there. Look inside anything else and ask before
deleting it.

Done when the dry run lists **no resources** and AWS shows no leftovers. A drill copy holds real client data and costs money, so check this
even after a clean pass.

## 7. Record

- The run's row in `docs/operations/dr/dr_drills.md` is right. After a manual teardown, add "· N resources destroyed" to it.
- You are back on the original branch, with only the drill log and this run's report changed.
- Add any new failure to the table in step 4 of this file.
- Leave the commit to the user. The `dr_drill_*` branch stays.

Report with the final scorecard from "Updates in the session".
