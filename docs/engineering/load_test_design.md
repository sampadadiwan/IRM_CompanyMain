# Local load test: design

Status: **phase 1 built** (2026-12-29). Runs are local only for now. Rails against `irm-rs` comes last.

## 1. The picture

```mermaid
flowchart LR
    R["rake load_test:run"] --> K["k6<br/>virtual users<br/>2 cores"]
    K -->|HTTP :3002| P["Puma, LOAD_TEST=1<br/>4 workers<br/>8 cores"]
    P --> DB[("MySQL<br/>IRM_loadtest<br/>(a copy)")]
    P --> RD[("Redis db 5")]
    P --> ES[("Elasticsearch<br/>read only")]
    P -. blocked .-> X["S3, email, WhatsApp,<br/>AI models"]
    K --> REP["tmp/load_test/&lt;time&gt;/<br/>report"]
    K --> PR["Prometheus :9090"]
    PR --> G["Grafana :3030"]
    P -->|exporter :9395| PR
    P --> REP
    DB --> REP
```

The dev server on :3001 and `IRM_development` are not touched.

## 2. Key concepts

| Term | Meaning |
|---|---|
| Virtual user (VU) | One simulated person, signed in, clicking through screens |
| Journey | The ordered requests one kind of user makes |
| Think time | Pause between clicks, 3 to 10 seconds |
| p95 | 95 of 100 requests were faster than this |
| Profile | How many VUs, and for how long |
| Baseline | A saved run that later runs are compared with |

## 3. What a local run can and cannot tell you

| It can | It cannot |
|---|---|
| Rank the slowest screens under concurrency | Say how many users production can carry |
| Show before/after for a change | Include Nginx, TLS or network delay |
| Find N+1 queries, memory growth, pool exhaustion | Reproduce production disk and CPU speed |

## 4. The old JMeter plan: rewrite

`test/LoadTest.jmx`, last changed in December 2022.

| Problem | Effect |
|---|---|
| Sign-in posts email and password with no CSRF token | Rails should reject it, so later requests run signed out |
| Points at `dev.altconnects.com` | Not the local box |
| Covers holdings, option pools, deals, notes | None of funds, commitments, calls, distributions, ledger or KYC |
| 61 KB of XML | Hard to review or change |

Kept from it: the list, then list JSON, then one record pattern, and random pauses.

| Tool | Verdict |
|---|---|
| **k6** | **Chosen.** One binary, short JavaScript files, cookies and pass/fail limits built in |
| JMeter | Not chosen: not installed, XML, heavy on the same box |
| Locust | Not chosen: adds a Python environment |
| A Ruby script | Not chosen: we would write our own percentiles and ramping |

## 5. The server under test

Development mode reloads code, loads classes on demand and logs every query. Its timings are not usable. `LOAD_TEST=1` changes only these:

| Setting | Dev today | With `LOAD_TEST=1` | Why |
|---|---|---|---|
| Code loading | reload, lazy | eager, no reload | As production |
| Log level | debug, query source lines | info | Logging cost distorts timings |
| Cache | off | Solid Cache | As production |
| Puma | 1 process | 4 workers, 16 threads | Matches `config/deploy.rb` |
| Database | `IRM_development` | `IRM_loadtest` | Sign-ins and audits write rows |
| Redis | db 0 | db 5 | Queued jobs never reach your Sidekiq |
| ActiveStorage | real S3 (`:amazon`) | local disk | No cloud writes (documents are already on local disk) |
| Search indices | no prefix | `loadtest_` | The copy reuses dev's record IDs |
| Metrics exporter | :9394 | :9395 | Keeps your dev server's numbers out |
| Email | opens in browser | discarded | Errors would otherwise open many tabs |
| Profilers | on | off | They add time to every request |

A flag in `development.rb` was chosen over a new `loadtest` environment, which would need its own credentials and gem groups.

**Two things to check in the first run**

- `database.yml` has a pool of 15, while Puma allows 16 threads. The stress profile should show whether this causes waits.
- Local MySQL has a 128 MB buffer pool for about 1.4 GB of data. Production sizing differs, so results would mostly measure disk reads. The run sets it to 2 GB, then restores it.

## 6. Users, data and journeys

**Data.** `rake load_test:prepare` copies the dev database, then `irm:seed_demo_entity` adds **Load Test Capital**: closed-ended, open-ended and debt funds, a portfolio with KPIs, deals, side letters and tasks. Its figures tie, unlike random rows. It uses a dummy AI key.

| Journey | Weight | Screens |
|---|---|---|
| Investor (LP) | 27 | dashboard, own commitments, remittances, documents, funds, payments, KYC |
| Fund team browsing | 20 | dashboard, funds, one fund and its lists |
| Search, filter, sort, page | 20 | 10 heavy lists |
| Fund operations | 15 | commitments, calls, remittances, distributions, payments, one record of each |
| Accounting | 10 | account entries, formulas, ratios, exchange rates, ledger journals, financial statements |
| Portfolio | 10 | investments, aggregates, KPIs, instruments, valuations, scenarios |
| Investor relations | 7 | investors, KYCs, documents, folders, notices, side letters |
| Admin | 5 | tasks, users, approvals, reports, imports, forms, workflows |
| Excel exports | 5 | the same 10 lists |
| Writes | 5 | create a task and a note |
| Deals and secondaries | 4 | deals, secondary sales, opportunities, offers, interests |
| Background jobs | 3 | fund ratios, allocation run, remittances, investor statement |
| Compliance | 2 | home, duties, register, requests |
| Document generation | 2 | contribution agreement, every statement template, drawdown notices (remittance and whole call) |

A journey's users are its weight's part of the profile's total, at least one each.

**Documents.** Uses the Word templates `irm:seed_demo_entity` attaches. `jobs.md` reports run times per job and the documents created. There is no seeded distribution notice template, so that type is not covered.

**Who signs in.** The demo firm admins walk every module, since other firms lack some and are refused. Fund operations and accounting use admins of the firms with the most commitments, for data volume. Investors come from both.

**How a screen is requested.** The page, then its lazy `turbo-frame[src]` panels, then each grid's `data-source` JSON. That is what the browser does, and it needs no database access, so the same scripts can run against staging.

- Record IDs come from links on the pages. Metric names never contain an ID.
- A check fails any response that is the sign-in page or "Access Denied".
- Rate limits do not apply locally: `127.0.0.1` is safelisted in `rack_attack.rb`.

## 7. Profiles

| Profile | VUs | Duration | Answers |
|---|---|---|---|
| `smoke` | 1 | every journey once | Do all journeys still work? |
| `baseline` | 13 | 10 min | How fast is each screen with little contention? |
| `load` | 50 | 10 min | Do we meet the limits at normal peak? |
| `stress` | 10 rising to 150 | 20 min | Where does it break, and what breaks first? |
| `soak` | 20 | 60 min | Does memory keep growing? |

The VU counts are assumptions. Replace them with real peak figures from production.

## 8. Limits and report

Starting limits for `load`, to be adjusted after the first baseline:

| Measure | Limit |
|---|---|
| p95, HTML screens | under 1.5 s |
| p95, JSON | under 1.0 s |
| Failed requests | under 1% |
| Puma memory, each worker | no steady rise in `soak` |

Each run writes to `tmp/load_test/<time>-<target>-<profile>/`:

- `summary.md` and `summary.json`: totals from k6
- `puma.log`, `exporter.log`
- `slow_queries.log`: queries over 200 ms, literal values blanked

**Grafana** at http://127.0.0.1:3030 (view without signing in):

| Folder | Content |
|---|---|
| Load test | virtual users, requests per second, p95 per screen, failures, Puma threads, memory |
| App | the India dashboards from `config/initializers/observability/graphana/in` |

Prometheus collects from the server's exporter, k6, and exporters for the machine, MySQL, Redis and Elasticsearch. Sidekiq panels stay empty because no worker runs.

## 9. Commands

```sh
rake load_test:prepare             # copy the DB, seed, index search, create users
rake load_test:seed                # the last three only
rake "load_test:run[smoke]"        # start monitoring and server, run, stop the server
rake "load_test:run[baseline]"
rake load_test:monitoring:down     # stop Prometheus and Grafana
rake load_test:clean               # drop IRM_loadtest
```

**Rails against `irm-rs`.** Build once (`cargo build --release` in `../irm-rs`), then run the same profile twice and compare. `TARGET=rust` puts `irm-rs` on :8002 in front of the same server and database.

```sh
rake "load_test:run[load]"
TARGET=rust rake "load_test:run[load]"
rake "load_test:compare[<rails run folder>,<rust run folder>]"
```

Each local run records CPU and memory of Puma, Sidekiq, MySQL and `irm-rs` in `server.csv`, and per-screen timings in `screens.csv`.

One limit: in development `irm-rs` searches the unprefixed dev indices, while Rails uses `loadtest_`. Compare search screens with care.

**Logs:** Rails in `log/load_test.log`; Puma output in the run folder.

**Staging (built, not yet used).** `TARGET=staging rake "load_test:run[smoke]"` needs `tmp/load_test/users.staging.json`:

```json
{ "users": [ { "email": "…", "password": "…", "persona": "fund_team" },
             { "email": "…", "password": "…", "persona": "large_firm" },
             { "email": "…", "password": "…", "persona": "investor" } ] }
```

The accounts need two-factor off. Since 2026-12-25 staging is served by `irm-rs`, so it measures that. Server panels stay empty for staging.

## 10. Files

| File | Purpose |
|---|---|
| `load_test/main.js`, `profiles.js`, `lib/`, `journeys/` | The k6 test |
| `load_test/seed_users.rb` | Test users in the copy |
| `load_test/monitoring/` | Docker Compose stack, Grafana provisioning |
| `lib/tasks/load_test.rake` | The commands above |
| `config/load_test_server.rb`, `config/environments/development.rb` | The `LOAD_TEST` settings |
| `test/LoadTest.jmx` | Deleted |

## 11. Security

| Risk | Control |
|---|---|
| Run pointed at a real server | Only `127.0.0.1:3002` and staging India are accepted. Production is not listed |
| Production data in the local copy | Stays on this machine; reports hold paths and timings, no names |
| Known passwords | Set only in `IRM_loadtest`, generated per run, never committed |
| Two-factor | Off only for load test users in the copy |
| Messages reaching real people | Email discarded, no Sidekiq worker, WhatsApp is production only |

## 12. Patterns

| Pattern | Use here |
|---|---|
| Isolation | Separate database, port and Redis db |
| Configuration by flag | `LOAD_TEST=1`, default behaviour unchanged |
| Repeatability | Fixed profiles and recorded run conditions |
| Fail closed | Refuse to start if the DB copy is missing or the target is not listed |
| Observability | Timings, server usage and slow queries in one folder |

Notifications: none. The feature sends nothing.

## 13. Phases

| Phase | Content | Done when |
|---|---|---|
| 1 | Server flag, data, read journeys, monitoring, `smoke`, `baseline` | A clean smoke run and a saved baseline |
| 2 | Same journeys with `irm-rs` in front, against Rails alone | CPU, memory and timings compared |
| 3, later | `load`, `stress`, `soak`, staging, writes, background jobs | Designed separately |

## 14. FAQ

**Why are writes left out at first?** They queue jobs, documents and emails, which need a worker and more safeguards.

**Why are AI screens left out?** Each request costs money, and the time measured is mostly the model's.

**Are CSS and JavaScript files requested?** No. Nginx serves them in production.
