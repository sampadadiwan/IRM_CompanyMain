# Cucumber Test Performance

Notes on what's been tried to speed up the Cucumber suite, what worked, what didn't,
and how to use what's currently in place. See also `CLAUDE.md` (large-table query
hygiene applies to app code exercised by tests too) and `features/features.md` (writing
new tests).

## Current setup

- 377 feature files, 3944 scenarios with outlines expanded (3539 outside `features/ai` and
  `features/customer_support_agent`).
- Test DB is SQLite, stored in `/dev/shm` (RAM-backed tmpfs), one file per
  `TEST_ENV_NUMBER` — see `config/database.yml`.
- `parallel_tests` is wired up (`config/cucumber.yml`'s `parallel` profile, `bin/pcuc`
  (watch a run with `bin/pcuc-status -w`), and `cucumber_dashboard/`). The dashboard defaults to 3 workers on an
  8-core machine — capped low because each worker that drives Playwright also boots a
  full headless Chromium, and more than ~3 concurrent instances risks OOM (see the
  `CHROMIUM_LOW_MEMORY_ARGS` comment in `features/support/env.rb`).

## Applied

### Log noise (`config/environments/test.rb`)

- `Bullet.enable` now requires `BULLET=1`. N+1 instrumentation ran on every request in
  every scenario; opt in only when actively hunting N+1s.
- `PROSOPITE=1` turns on Prosopite (`config/initializers/prosopite.rb`), which finds N+1s by
  repeated SQL fingerprint and so catches ones Bullet misses (`exists?`/`pluck`/`count` in a
  loop, custom finders). It wraps each controller action, so it covers JS scenarios too.
  Findings go to `log/prosopite.log`. Bullet stays for unused eager loading.
- `config.log_level` defaults to `:warn` (was `:debug`), and
  `verbose_query_logs` only turns on when `LOG_LEVEL=debug` is set. The old defaults
  logged every SQL statement with its call site across all 1561 scenarios.
- `LOGS=<level>` (`debug`/`info`/`warn`/`error`/`fatal`) overrides the level for one run, e.g.
  `LOGS=info TEST_ENV_NUMBER=<n> bundle exec cucumber` for a faster full-suite run. Note that
  without `LOGS`, the per-worker logger built in `features/support/env.rb` (when
  `TEST_ENV_NUMBER` is set) starts at DEBUG and ignores the `:warn` default above. `LOGS`
  is applied after that swap, so it takes effect.
- To get the old verbose behavior back for a debugging session:
  `LOG_LEVEL=debug BULLET=1 TEST_ENV_NUMBER=<n> bundle exec cucumber ...`, then
  `tail -f log/test_<n>.log` (each worker logs to its own `log/test_<TEST_ENV_NUMBER>.log`;
  an unset `TEST_ENV_NUMBER` goes to `log/test.log`).

## Applied: `@rack_test` for scenarios that pass without a browser

`Capybara.default_driver` is `:playwright`, so every scenario used to boot a headless
Chromium and drive a real Puma thread - even ones that never touch JavaScript. A browser page
load is dominated by compiling and running ~240 importmap modules (measured on the sign-in
page: ~5 s with the modules cached vs ~0.9 s with JavaScript off, on a loaded machine).

`capybara/cucumber` switches driver per scenario by tag name, so a feature or scenario tagged
`@rack_test` runs in-process with no browser. Being untagged does **not** mean a scenario needs
no JavaScript - every Uppy upload, Stimulus action and AG Grid needs it - so the tags were set
from a measured run, not by guessing:

```mermaid
flowchart LR
  A[All non-@javascript features] -->|CAPYBARA_DRIVER=rack_test CAPYBARA_WAIT=2| B[One run, no browser]
  B --> C{Scenario passed?}
  C -->|no| D[Stays on Playwright]
  C -->|yes| E{Every check after the first Then is negative?}
  E -->|yes| D
  E -->|no| F["@rack_test (whole Feature when every scenario qualifies)"]
```

- 2026-10-09: of 3324 non-AI, non-`@javascript` scenarios, 2576 passed without a browser;
  87 files were tagged at the Feature level and scenarios in 153 more individually, 2165
  scenarios in all (61% of the non-AI suite).
- **Hollow-pass guard.** A scenario whose checks are all negative ("should not see X") passes
  without a browser simply because the JavaScript that would show X never runs. Those 222 were
  left on Playwright even though they passed.
- The earlier pilot failed because `lib/middleware/website.rb` served the marketing site for
  `localhost`; that middleware is now opt-in via `WEBSITE_HOSTS` (unset in tests), so emailed
  links resolve to the app under `rack_test` too.
- **Adding a scenario:** leave it untagged (Playwright). If it needs no browser, run it with
  `CAPYBARA_DRIVER=rack_test` and tag it `@rack_test` once it passes. A `@rack_test` scenario
  that starts needing JavaScript fails loudly (`Capybara::NotSupportedByDriverError` on
  `execute_script`, or a missing element) - drop the tag then.
- `CAPYBARA_DRIVER` and `CAPYBARA_WAIT` (`features/support/env.rb`) only change the defaults
  for one run; with neither set nothing differs from before. Under `rack_test` a page is
  complete the moment it is returned, so a short wait only makes failures quicker.

## Applied: waiting for uploads instead of sleeping

Steps used to `sleep(8)`/`sleep(10)` after `attach_file('files[]', ...)` to let Uppy's direct
upload finish - the full window on every run, though a local upload takes well under a second
(~25 minutes per full suite). `wait_for_upload(file)` (`features/support/upload_helpers.rb`)
returns as soon as the hidden field Uppy fills on success mentions the file, and fails naming
the file after 30 s. Other fixed sleeps in front of an `expect` that already waits were removed,
and polling checks use `eventually { ... }`.

## Applied (2026-12-11): lazy landing + one browser context per worker

**Where the time went.** `PROFILE_PAGES=1` (`features/support/page_load_profiler.rb`, opt-in) records
every step/hook duration, every request the in-process server answers, and the browser's own timing
for each page, to `tmp/page_profile/<TEST_ENV_NUMBER>.jsonl`. On
`capital_call_requires_commitments.feature`, run in one process:

- The login step was **41%** of a scenario (~1.45 s): `visit "/"` → the dashboard render (~0.28 s)
  → the browser fetching and running **121 resources, ~13 MB**, mostly the blocking `<script>` tags in
  `layouts/modernize/_vendor_head.html.erb` (PDFTron, AG Grid, SheetJS, Uppy, ...) → a `networkidle`
  wait of at least 500 ms.
- Only 26% of those resources came from the browser cache, for two reasons. The gem closes every
  browser context after each scenario, and `cdn_asset_cache.rb`'s `context.route` disables the HTTP
  cache of the context it is on, since Playwright turns caching off once routing is on.
- 7 of the 11 scenarios never touched the browser again after logging in: they drive operations and
  check the database. They paid for a browser context and the dashboard only to log in.

```mermaid
flowchart LR
  subgraph Before
    A1[log_in] --> B1["visit / : dashboard + 13 MB JS"] --> C1[networkidle ≥ 500 ms] --> D1[scenario steps]
  end
  subgraph After
    A2[log_in] --> B2["context.request GET /features<br/>(Warden sets the cookie, no page)"] --> D2{next browser call}
    D2 -->|visit X| E2[load X only]
    D2 -->|find / click / current_path ...| F2["visit / + settle, as before"]
  end
```

**Lazy landing** (`features/support/lazy_landing.rb` + `lazy_log_in` in `shared/login.rb`, on by
default, `LAZY_LANDING=0` to turn off):

1. `log_in` still queues Warden's `login_as`, then sends one request to `/features` through the
   session's own HTTP client:
   - under Playwright, `context.request`, which shares the browser context's cookie jar;
   - under `rack_test`, the Rack::Test session.

   `/features` is a bare redirect route, so the router answers it after Warden has run, with no
   controller and no page. The session cookie lands where later visits send it.
2. The Capybara session is marked "landing pending".
3. **Worked example A:** `Im logged in as …` → `When I visit the fund page`. The visit clears the mark,
   so the dashboard is never loaded.
4. **Worked example B:** `Im logged in as …` → `Then I should see "Welcome"`. `has_content?` reaches
   `Session#driver` first, which visits `/` and settles exactly as the old `log_in` did, so the
   scenario sees the same page.
5. If `/features` ever stops answering 302, `log_in` re-queues the login and falls back to the old
   `visit "/"`.

Gotcha found in the first full run: `Capybara::Session#reset!` resets the driver **only if the
session is marked `@touched`**, and only visit-like calls set that mark. A login that never visited
left the session untouched, so `Capybara.reset_sessions!` kept the user signed in, and
`/users/sign_in` redirected to the dashboard. `lazy_landing_pending!` now marks the session touched.

Second gotcha: `Capybara::Session#document` is **memoized**, and it holds the driver object itself.
`find`, `has_content?`, `within` and `all` reach the driver through it, without going through
`Session#driver`. A hook on `#driver` alone therefore lands only in a worker's first scenario.
- Symptom: 12 `audit_trail_client_scope.feature` scenarios failed with "Unable to find
  `a[href='/audits?filter=true']`".
- Cause: the `find` ran on the unrendered response of the login request.
- Fix: the hook is on `#document` too, which `current_scope` calls on every lookup.

**One browser context per worker** (`features/support/playwright_context_reuse.rb`, on by default,
`PW_REUSE_CONTEXT=0` to turn off):

- Each Capybara driver keeps its context. Between scenarios it is scrubbed rather than closed:
  - the app origin's localStorage, IndexedDB, service workers and cache storage (CDP
    `Storage.clearDataForOrigin`);
  - every page, which takes sessionStorage, page routes and exposed functions with it;
  - cookies, permissions and extra HTTP headers.
- What survives is the HTTP cache, and with it V8's compiled-code cache. Any scrub error falls back to
  closing the context.
- Separate Capybara sessions (`using_session`, magic-link sessions) have their own driver, so they
  still have their own context and cookies.
- `Session#reset!` counts a session whose driver holds a browser as touched, so a kept context is
  always scrubbed, however the step reached it.
- `cdn_asset_cache.rb` installs no route while this is on, because a route would turn the kept cache
  off. `CDN_CACHE=1` forces the route back on.

**Measured** (`features/funds/capital_calls`, 247 scenarios, `pcuc -n 4`):

| Run | Wall-clock |
|---|---|
| Before | 582 s |
| Context reuse only | 504 s (−13%) |
| Context reuse + lazy landing | 440 s (−24%) |

| Whole suite, `pcuc -n 4`, 10,481 scenarios | Wall-clock |
|---|---|
| Before | ~4 h |
| After | **2 h 30 min (8,997 s, −37%)**; per-scenario time −33% |

The 4 workers finished within 8 minutes of each other (135–142 min). Load average was ~7 on 12 cores,
against ~19 when 5–8 workers ran under the old setup.

Single file, one process: 49.6 s → 32.8 s. Resources served from cache on a scenario's first page:
26% → 93%. Asset requests the Ruby server answers: 131 → 10 per scenario.

**Also:** `factory :entity` names now come from `Faker::Company.unique.name`, and the unique pool is
cleared before every scenario (`features/support/faker_unique_reset.rb`). Two entities in one scenario
used to draw the same name now and then. The investor named after the second one then failed the
unique stakeholder-name check: a random failure in `capital_call_journey_review.feature`.

## Snapshot-restore DB strategy (default)

`features/support/sqlite_snapshot_database_strategy.rb`. This is now the only DB
cleanup strategy — it always runs, no env var needed.

**Problem:** the default `DatabaseCleaner` strategy (set in `features/support/env.rb`)
is `:truncation` for every scenario, deleting rows from ~160 of the schema's 201
tables (41 are excluded, per env.rb's own comment, "simply to make truncation
faster" — not for correctness). That's a lot of SQL round trips per scenario, times
1561 scenarios.

**Approach:** instead of deleting rows table-by-table, restore the whole SQLite file
from a pristine per-worker snapshot before each scenario, using SQLite's own **Backup
API** (`SQLite3::Backup`) rather than `cp`-ing the file:

- A raw file copy would leave any *other* open connection to the same file (e.g. the
  Playwright server thread's separately-pooled connection) holding a stale file
  handle or cached pages.
- The test DB files were confirmed to have `-wal`/`-shm` companion files during
  validation (WAL mode is active for at least some connections) — a raw `cp` of just
  the main file would silently miss uncheckpointed WAL data. `SQLite3::Backup`
  operates through the live connection API and handles this correctly.
- Because it resets the whole file rather than relying on a shared transaction, it's
  correct for both `rack_test` (single connection) and Playwright (separate
  server-thread connection) scenarios alike — no need for the `@javascript`/
  `rack_test` split that `TruncationStrategy` requires.

**Wiring:** `Cucumber::Rails::Database.javascript_strategy` is replaced with this
class. Note that env.rb's `DatabaseCleaner[:active_record].strategy = :truncation`
runs on its *own*, independent `Before`/`After` hooks (from `database_cleaner-core`)
— replacing just `javascript_strategy` would leave the old per-table truncation
running *in addition to* the restore. So `DatabaseCleaner[:active_record].strategy`
is also unconditionally swapped to `DatabaseCleaner::NullStrategy.new` so the restore
is the only cleanup that happens. (The 41-table exclusion list on the old truncation
config in `env.rb` is now dead code — harmless to leave, since `NullStrategy` means
that config is never consulted, but nothing reads it anymore either.)

**Reset happens in `after`, not `before`.** The first version of this restored the
db in `before_js`/`before_non_js` and left `after` a no-op, reasoning that the next
scenario's `before` hook would reset things anyway. That's true *within* one process,
but the last scenario of any given run then leaves the live db dirty. Since separate
`cucumber`/`parallel_cucumber` invocations reuse the same `/dev/shm/test_<N>.sqlite3`
file across runs (nothing deletes it between invocations), the next run's first
scenario would silently inherit that leftover data — and worse, `ensure_template!`
(which only builds its snapshot once, on the first hook call in a process) would
snapshot that dirty state as if it were pristine, baking the pollution in for every
scenario in the new run. Caught this via a real failure: two @javascript scenarios in
`turbo_session_expiry.feature` ran fine standalone, but adding a third file to the
same invocation produced one failure — root cause was a `TEST_ENV_NUMBER` reused
across several earlier manual runs, one of which left a stale `.template` file and
dirty live data on disk.

Fixed two things:
1. `ensure_template!` no longer checks `File.exist?(path)` before building — it's
   memoized purely in-process (`@template_ready`), so a fresh process always
   (re)builds its own template rather than trusting a leftover file that might
   reflect a different schema or leftover data from a previous invocation.
2. The primary reset moved to `after`, so every scenario — including the last
   one in a process — leaves the db back at the clean baseline for whatever
   runs next, in this process or a future one.

A code review of this file then flagged a follow-up gap: with the reset only in
`after`, a scenario reached via a path where the *previous* scenario's `after`
never ran (a hook exception aborting before `after`, or the process getting
killed mid-scenario — this exact test DB setup has a history of stale-state
issues from interrupted runs, see `project_stale_dev_shm_test_db` in the repo's
AI memory) would have no restore-before guard to catch it. Fixed by keeping a
restore in `before_js`/`before_non_js` too, in addition to `after` — belt and
suspenders. The extra restore is cheap (a page-level copy of a RAM-backed
file), so paying it on both ends of a scenario is worth the robustness.

Verified the fix directly: deleted a test DB file to force a fresh schema load, ran
`turbo_session_expiry.feature` (process A, 3 scenarios, all created id=1 records),
then ran `password_reset.feature` + `user_registration_edit.feature` as a **separate
invocation** against the same `TEST_ENV_NUMBER`. Process B's records also came back
as `id: 1` — proving process A's `after` hook left the file clean for process B to
inherit, rather than continuing A's sequence. All 5 scenarios across both processes
passed.

**Schema changes:** handled by Rails itself, not by this code. `maintain_test_schema!`
runs at process boot (before any Cucumber hook fires) and reloads the live db file if
its recorded schema version doesn't match `db/schema_test.rb`. By the time
`ensure_template!` runs, the live db already reflects the current schema — and since
fix (1) above means the template is always rebuilt fresh per process rather than
reused from disk, there's no path left where a stale-schema template could be served.

**Logging:** two `Rails.logger.info` lines, gated at `:info` so they don't spam the
default `:warn`-level output — visible with `LOG_LEVEL=debug`:
```
[SqliteSnapshotStrategy] snapshot taken -> /dev/shm/test_<n>.sqlite3.template
[SqliteSnapshotStrategy] restored from snapshot <- /dev/shm/test_<n>.sqlite3.template
```
"snapshot taken" logs once per worker process. "restored from snapshot" logs twice per
scenario (once in `before_js`/`before_non_js`, once in `after`).

**Timing** (Playwright driver in both cases; `@rack_test` is not involved):

| Scenario(s) | Strategy | Time |
|---|---|---|
| password_reset + user_registration_edit (2 scenarios) | truncation | 36.2s |
| same | snapshot | 19.6s (~46% faster) |
| turbo_session_expiry, all `@javascript` (3 scenarios, real Puma thread) | truncation | 48.8s |
| same | snapshot | 23.2s (~52% faster) |

The `@javascript` run confirms the restore is visible correctly across the separate
server-thread connection, not just within a single-threaded scenario.

**Isolated DB-operation benchmark.** The timings above are whole-scenario wall-clock,
which include Playwright page loads/HTTP — a real signal since that part is identical
between the two runs, but not a clean measurement of the DB operation alone. Isolated
it directly with a `rails runner` script (`DatabaseCleaner.start`/`.clean` vs.
`SqliteSnapshotStrategy`'s restore, no Capybara/browser/HTTP involved), covering two
cases:

| Case | Truncation | Restore | Advantage |
|---|---|---|---|
| Small scenario (entity+fund+3 rows, avg of 30 cycles) | 245ms/cycle | 121ms/cycle | ~2x |
| Bulk scenario (20,000 `account_entries` rows via `insert_all`) | 110ms | 10ms | ~11x |

Why the advantage *grows* with data volume rather than shrinking: truncation's cost is
dominated by fixed per-table overhead — it issues a DELETE against all ~160
non-excluded tables every time, regardless of whether they hold 0 rows or 20,000
(confirmed by the bulk case's single truncation run being *faster* than the small
case's per-cycle average — the 20,000-row table didn't meaningfully add to a cost
already dominated by ~160 fixed round trips). Restore's cost is instead bounded by the
*template's* size, which is captured right after migration (near-empty, since
`db/seeds.rb` is 8 lines) — restoring a 20,000-row-bloated live file back down to that
small template is cheap because the Backup API copies template-sized data across and
lets the destination's excess pages get deallocated, rather than deleting rows table
by table. That matters here specifically because CLAUDE.md flags exactly this kind of
bulk-import scenario (`account_entries` and friends) as the highest-risk case for this
app.

Caveat: this assumes the template itself stays small. If a future change made the
baseline schema load ship with a large seed/fixture set, restore cost would grow with
*that* — worth re-running this benchmark if `db/seeds.rb` ever stops being trivial.

**Not yet done:**
- Full-suite run (only a handful of files have been exercised so far).
- Removing the now-dead 41-table `DatabaseCleaner` truncation exclusion list in
  `features/support/env.rb` (inert, not currently cleaned up).
- Re-attempting `@rack_test` tagging on more files, one at a time, verified — not in
  bulk (see above — it's unrelated to and unaffected by this strategy).
