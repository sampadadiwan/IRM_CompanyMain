# Testing scorecard

**Date:** 2026-12-29 · **Branch:** `spv_phase0` · **Source of the list:** Cindy Sridharan's "testing in production" map, as shown in Lauren Tan's talk *All Code Is Slop (Except Mine)*.

## 1. The answer

- **Overall: 95 / 210 (2.3 out of 5).**
- **Strong:** end-to-end tests (about 12,600 Cucumber scenarios in 1,252 files), smoke tests, monitoring, audit trail.
- **Decided:** tests are run by hand. No automatic runs.
- **Do first:** triage the security scan, run an internal security test with Claude Code, then deploy to one server before the other.

| Stage | Items | Score | Average |
|---|---|---|---|
| Pre-production | 20 | 47 / 100 | 2.4 |
| Deploy | 6 | 13 / 30 | 2.2 |
| Release | 5 | 12 / 25 | 2.4 |
| Post release | 11 | 23 / 55 | 2.1 |

```mermaid
flowchart LR
    C[Code change] --> P["Pre-production<br/>2.4"]
    P -->|run by hand| D["Deploy<br/>2.2"]
    D -. "both servers together" .-> R["Release<br/>2.4"]
    R --> O["Post release<br/>2.1"]
```

## 2. How to read it

| Term | Meaning |
|---|---|
| Score 0 | Not found |
| Score 1 | A trace: a file, a proposal or a one-off |
| Score 2 | Partial, or manual and irregular |
| Score 3 | Works, with clear gaps |
| Score 4 | Solid |
| Score 5 | Solid and a real strength |
| **Do** | Recommended now |
| **Later** | Worth it, after the "Do" items |
| **Keep** | Good enough; no new work |
| **Skip** | Not recommended for this app |
| Effort | Hours of Claude's working time, including test runs. Rough estimates. Your review time and waiting on vendors are extra. |

## 3. Pre-production

| Practice | Score | What exists | What to do | Effort | Verdict |
|---|---|---|---|---|---|
| Unit tests | 1 | `test/` holds 132 test blocks, some files are empty stubs; Cucumber is the real suite | Nothing. Decided: end-to-end Cucumber only | 0 | Skip |
| Functional tests | 5 | Cucumber, mostly through the real screens | Nothing | 0 | Keep |
| Component tests | 2 | Covered only through screens | Test screen components alone | 10 h+ | Skip |
| Fuzz tests | 0 | None found | Feed bad files to imports and template uploads | 4–6 h | Later |
| Property-based tests | 0 | None | Cucumber scenarios that generate random commitments and calls: totals always add up, nothing lost to rounding | 6–10 h | **Do** |
| Formal verification | 1 | A TLA+ proposal, `docs/security/tla_and_policy_verification.md` | Exhaustive policy checks first, TLA+ for notification order | 6–10 h | Later |
| Static analysis | 3 | Brakeman: 98 warnings in app code, 12 high confidence. bundler-audit: clean. Many outdated ignore entries | Triage the 12, baseline the rest | 3–5 h | **Do** |
| Mutation tests | 0 | None | Change code on purpose and see if tests notice | 4 h trial | Skip (too slow with browser tests) |
| Coverage tests | 1 | SimpleCov installed, off unless `COVERAGE` is set; no report found | One full measured run, list untested money and access code | 2–3 h | **Do** |
| Benchmark tests | 2 | One-off profiling | Timings for allocation and document generation, compared over time | 3–4 h | Later |
| Contract tests | 3 | `mcp_ontology.feature` checks MCP tools against the models; API features; rswag | Check the mobile app's API responses against a schema | 4–6 h | Later |
| Lint tests | 3 | RuboCop plus 2 custom rules; 660 offences in 149 files; the pre-commit hook is not installed | Lint changed files by hand | 0 | Keep |
| Acceptance tests | 5 | Scenarios written from worked examples | Nothing | 0 | Keep |
| Regression tests | 4 | Large suite, run by hand | Nothing (no automatic runs, decided) | 0 | Keep |
| Smoke tests | 4 | `smoke:run`, read-only, offered after each deploy; default answer is No | Nothing | 0 | Keep |
| Usability tests | 2 | Feedback from use; no sessions with users | Watch 3–5 fund users do real tasks | your time | Later |
| UI/UX tests | 3 | Screenshot review checklist | Screenshot comparison on key screens | 6–8 h | Skip (noisy while screens change often) |
| Penetration tests | 2 | Internal security reviews; `features/security`; no outside report found in the repo | Internal test with Claude Code (section 8), then an outside firm yearly | 4–6 h + vendor | **Do** |
| Threat modeling | 3 | Security reviews and a security table in designs | Nothing new | 0 | Keep |
| Performance tests | 3 | Prosopite and Bullet for N+1 queries, both opt-in | Query limits on the busiest list screens | 4–6 h | Later |

## 4. Deploy

| Practice | Score | What exists | What to do | Effort | Verdict |
|---|---|---|---|---|---|
| Integration tests | 5 | Cucumber runs the whole app | Nothing | 0 | Keep |
| Tap compare (compare old and new answers) | 2 | Rails against `irm-rs` for lists | Extend as each list moves to Rust | per list, 1 h | Keep |
| Load tests | 3 | k6 journeys, built 2026-12-29; local only, one run each | Run before big releases | 1 h per run | Keep |
| Shadowing (copy live traffic to new code) | 0 | None | Needs a second production-like stack | 20 h+ | Skip |
| Config tests | 2 | Syntax checks for infra files in GitHub Actions; some ops features | Check each environment has every required setting before deploy | 3–4 h | **Do** |
| Soak tests (run for hours) | 1 | A profile in `load_test/profiles.js` | One overnight run to find memory growth | 1 h + overnight | Later |

## 5. Release

| Practice | Score | What exists | What to do | Effort | Verdict |
|---|---|---|---|---|---|
| Canarying (release to a few first) | 0 | IN has two app servers, deployed together | Deploy one, run smoke and watch errors, then the other. Database changes must work with old and new code | 4–6 h | **Do** |
| Monitoring | 4 | Prometheus, 14 alert rules, Grafana, critical errors to WhatsApp | Add alerts on failed business jobs (documents, allocations, emails) | 3 h | Later |
| Traffic shaping | 2 | Rack::Attack limits | Nothing | 0 | Skip |
| Feature flagging | 2 | Settings per firm and environment switches, no common way | A short written convention; no new tool | 1–2 h | Later |
| Exception tracking | 4 | `exception_notification` by email and WhatsApp | Grouping and history in a tracker (adds a data processor) | 3 h | Later |

## 6. Post release

| Practice | Score | What exists | What to do | Effort | Verdict |
|---|---|---|---|---|---|
| Teeing (send requests to two systems) | 0 | None | As shadowing | 20 h+ | Skip |
| Profiling | 3 | rack-mini-profiler, vernier, memory logging | Nothing | 0 | Keep |
| Logs and events | 2 | Request id on log lines; no central log store found | Ship logs to one searchable place | 4–6 h + storage cost | **Do** |
| Chaos testing (break things on purpose) | 3 | DR drills, 78 run files in `docs/operations/dr/runs` | Keep drilling; no random failure injection | 0 | Keep |
| Monitoring (after release) | 4 | Same as section 5 | Same as section 5 | — | Keep |
| A/B tests | 0 | None | — | — | Skip (too few users to measure) |
| Tracing (follow one request across parts) | 1 | Request id and SQL comments | OpenTelemetry across Rails, Sidekiq and `irm-rs` | 8–12 h | Later |
| Dynamic exploration (ask new questions of live data) | 4 | Blazer, Support Console, read-only runners | Nothing | 0 | Keep |
| Real user monitoring | 0 | None found | Page load and browser error reporting, self-hosted | 4–6 h | Later |
| Auditing | 4 | `audited` on records, access reviews | Nothing | 0 | Keep |
| On-call experience | 2 | WhatsApp alerts and incident write-ups; no rota or runbook per alert | One short runbook per alert rule | 3 h | **Do** |

## 7. Priority list: what to do and what you get

**Ground rule:** end-to-end Cucumber is the test suite. No unit tests (decided), and no automatic runs (decided).

```mermaid
flowchart LR
    P1["P1: protect data and money<br/>17–27 h"] --> P2["P2: find problems faster<br/>12–16 h"]
    P2 --> P3["P3: client proof<br/>vendor + 8 h"]
    P3 --> L["Later: when a need shows up"]
```

### P1: start here

| # | Action | Benefit to you | How to approach | Effort |
|---|---|---|---|---|
| 1 | Triage the security scan | Known yes or no on 12 high-confidence warnings; new ones stand out afterwards | Run Brakeman on app code, fix real faults, record a reason for each false alarm | 3–5 h |
| 2 | Internal security test with Claude Code | Finds one firm or investor seeing another's data before a client does | One area per round, starting with investor access and documents (section 8) | 4–6 h per round |
| 3 | Deploy to one server first | A bad release reaches part of the users, not all | Deploy server 1, run smoke and watch errors, then server 2. Database changes must work with old and new code | 4–6 h |
| 4 | Random-data checks on money maths | Catches rounding and total errors that fixed examples miss | Cucumber scenarios for allocations first, then waterfalls; print the seed so a failure can be repeated | 6–10 h |

### P2: next

| # | Action | Benefit to you | How to approach | Effort |
|---|---|---|---|---|
| 5 | Coverage run | A list of money and access code no scenario touches | One measured Cucumber run, then add scenarios only for risky gaps | 2–3 h |
| 6 | Runbook per alert | Anyone can act on a WhatsApp alert at night | One short page for each of the 14 rules | 3 h |
| 7 | Central logs | One search instead of logging in to each server | Start with errors and request logs; set how long to keep them | 4–6 h + storage cost |
| 8 | Settings check before deploy | No release fails on a missing setting | A rake task you run by hand before deploying | 3–4 h |

### P3: when clients ask

| # | Action | Benefit to you | How to approach | Effort |
|---|---|---|---|---|
| 9 | Outside penetration test | A report you can give to client security teams | Do after 1 and 2, so you pay for the harder findings | vendor + 8 h |

### Later, only when the trigger happens

| Action | Trigger |
|---|---|
| Fuzz imports and template uploads | An upload crashes or corrupts data |
| Performance limits and benchmarks | A screen or job gets noticeably slower |
| Overnight soak run | Memory climbs on a server |
| Request tracing | A slow request cannot be explained from logs |
| Real user monitoring | Users report slowness the server does not show |
| Mobile API response checks | The mobile app ships to clients |
| Policy checks, then TLA+ | An access or notification-order fault recurs |

### Not doing

Unit tests, component tests, mutation tests, screenshot comparison, shadowing, teeing, traffic shaping, A/B tests.

## 8. Internal security testing: ARTEX or Claude Code?

**Recommendation:** use Claude Code on its own, with your subscription. Do not install ARTEX or ARTEX-CC.

| Term | Meaning |
|---|---|
| ARTEX | An open-source AI agent that plans and runs penetration tests |
| ARTEX-CC | A third-party project that exposes ARTEX-style tools to Claude Code |

| Point | Finding (checked 2026-12-29) |
|---|---|
| Original ARTEX | Closed by its developer in October 2026 after use in real attacks |
| ARTEX-CC | Third party, AGPL-3.0, partly derived from ARTEX; runs a traffic proxy and web server locally; code not reviewed here |
| Subscription | Signing in to the unmodified Claude Code with your own subscription is allowed. Tools may not collect or pass on your login. Whether ARTEX-CC fits these terms is not settled by the published page |
| Independence | Neither counts as an outside penetration test for a client |

Sources: [ARTEX closure](https://www.technology.org/2026/10/09/artex-ai-agent-closed-source-korea-bank-hacks/), [ARTEX-CC](https://github.com/sresarehumantoo/ARTEX-CC), [Claude Code legal and compliance](https://code.claude.com/docs/en/legal-and-compliance).

```mermaid
flowchart LR
    A["Local copy<br/>demo or scrubbed data"] --> B["Claude Code signs in<br/>as test users"]
    B --> C["Tries to cross firm,<br/>fund and investor boundaries"]
    C --> D["Findings, each reproduced"]
    D --> E["Fix + Cucumber scenario<br/>in features/security"]
```

| Rule for a round | Why |
|---|---|
| Local only, never production or staging | A test can change or damage data |
| Demo or scrubbed data | What Claude reads is sent to Anthropic; the dev database holds production data |
| Email, S3 and WhatsApp blocked, as in the load test setup | Nothing leaves the machine |
| Started by a person | No automatic runs |

Claude may decline some attack steps. An outside firm covers that gap.

## 9. Limits of this scorecard

- It is based on the repository. Practices done outside it (an outside penetration test, user sessions, dashboards set up by hand) would raise a score.
- The Cucumber suite was **not run** for this review, so scores say nothing about the pass rate.
- Production servers were not inspected.
