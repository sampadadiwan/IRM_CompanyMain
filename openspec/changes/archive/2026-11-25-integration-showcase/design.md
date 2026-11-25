# Integration Showcase: Design

> **Audience:** Engineers. **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [LLD](lld.md) · [Tasks](tasks.md)
> **Builds on:** integration-connections (D16 simulators, D17 Simulators page), integration-simulated-systems (mocks, console, mock caller), slack-capture.

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
- [2. Real names](#2-real-names)
- [3. Cards](#3-cards)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- A **showcase seed**: sample data in a firm, created through CapHive's own services, plus a
  simulated Slack connection whose simulated users mirror the firm's users.
- A **scenario runner**: scripted, two-sided stories run step by step or all at once on the
  Simulators page, and run as Cucumber tests.
- An **M1 sequence** that re-orders the existing changes so the first four stories work end to end.

### The idea in one picture

```mermaid
flowchart LR
    SEED["① Showcase seed<br/>demo fund, LPs,<br/>simulated Slack + users"]
    CAT["② Scenario catalogue<br/>stories by milestone"]
    RUN["③ Runner<br/>step, run all, reset"]
    CH["④ CapHive actions<br/>normal services"]
    VEN["⑤ Vendor side<br/>simulated systems,<br/>mock caller"]
    UI["⑥ Scenarios tab<br/>two columns"]
    T["⑦ Cucumber<br/>same scenarios"]
    SEED -- "showcase records" --> RUN
    CAT -- "steps" --> RUN
    RUN -- "do" --> CH
    RUN -- "do / observe" --> VEN
    RUN -- "results" --> UI
    CAT -- "every scenario" --> T
```

### Key concepts

| Concept | What it is | Example | Stored in |
|---|---|---|---|
| Showcase | The seeded data set of one firm | Showcase Fund I + 20 LPs + Slack · #simulated | `integration_showcases` (ids of the seeded records) |
| Scenario | A class with an ordered list of steps | `IntegrationShowcase::Scenarios::CallApprovedToSlack` | Code |
| Step | `title`, `side` (caphive / vendor), `perform(ctx)`, `check(ctx)` → result | "Approve the call" | Code |
| Run | One execution of a scenario for a firm | run 12: step 2 of 3 | `integration_showcase_runs` |
| Context | What earlier steps produced, for later steps | `{ "capital_call_id" => 88 }` | `integration_showcase_runs.context` |
| Ready check | A prerequisite with a fix action | showcase prepared → Prepare | Code |

#### Steps

- **What:** a step does one thing and checks its outcome. Checks look at the result, never at
  internal flags: a message in the simulated channel, a note on the investor.
- **Why:** the demo shows real effects, and the test proves them.

| Step kind | Example | Check |
|---|---|---|
| CapHive action | Approve the call with `CapitalCallApproval.call` | call approved |
| Vendor action | Raj (simulated Slack user) sends `/caphive task …` through `SlackMockCaller` | 200 from CapHive's inbound endpoint |
| Vendor observation | Wait for the delivery job, then read the simulated channel | a Message containing the call name |
| CapHive observation | Read the investor's tasks | a task for Raj due Nov 28 |

```mermaid
sequenceDiagram
    actor P as Priya
    participant UI as Scenarios tab
    participant R as Runner
    participant CH as CapHive services
    participant S as Simulated Slack
    P->>UI: Step
    UI->>R: step!(run)
    R->>CH: CapitalCallApproval.call
    R->>S: drain delivery jobs; read channel
    S-->>R: Message found
    R-->>UI: ✓ both columns
```

**Rules**
- Background work a step depends on (event deliveries) runs inline for showcase runs
  (`perform_enqueued_jobs` style drain of the showcase connection's queued runs), so a step's check
  doesn't race a job.
- A failed check stores expected / got and stops the run.

### Walkthrough

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Prepare | the showcase seed (①) runs `CapitalCommitmentCreate` ×20, creates the simulated Slack connection, mirrors 4 users as simulated Slack users | Showcase ✓ |
| 2 | 10:05 | Step on "Call approved → Slack" | the runner (③) creates the call via `CapitalCallCreate` | ✓&nbsp;Create&nbsp;call |
| 3 | 10:05 | Step | the runner (③) approves it; the event fires; the runner drains the delivery; the vendor side (⑤) holds the message | ✓&nbsp;Approve<br>✓&nbsp;Message |
| 4 | 10:10 | Run all "Slack command → task" | the mock caller sends Raj's signed `/caphive task …`; CapHive's real endpoint creates the task | ✓ all |

### Key ideas

| # | Idea | Card |
|---|---|---|
| 1 | Seed through real services, once per firm | [①](#①-showcase-seed) |
| 2 | Scenarios are small classes; the runner is generic | [③](#③-runner) |
| 3 | One definition for demo and test | [⑦](#⑦-cucumber) |
| 4 | Only showcase records are touched | [④](#④-caphive-actions) |

### FAQ

| Question | Answer |
|---|---|
| Why not reuse ops_demo:seed? | It creates a new entity; the showcase goes into an existing firm (any entity id) and also needs the simulated connection and users. It reuses the same services and patterns. |

---

## 2. Real names

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    SEED["① IntegrationShowcase::Seed<br/>integration_showcases"]:::new
    CAT["② IntegrationShowcase::Catalogue<br/>Scenarios::*"]:::new
    RUN["③ IntegrationShowcase::Runner<br/>integration_showcase_runs"]:::new
    CH["④ CapitalCallCreate / CapitalCallApproval /<br/>CapitalRemittancePaymentCreate …"]
    VEN["⑤ SlackMockApi / SlackMockCaller /<br/>IntegrationSimulatedRecord"]
    UI["⑥ IntegrationShowcaseScenariosController<br/>Scenarios tab"]:::new
    T["⑦ features/integrations/showcase.feature"]:::new
    SEED --> RUN
    CAT --> RUN
    RUN --> CH
    RUN --> VEN
    RUN --> UI
    CAT --> T
```

### Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Seed into an existing firm through normal services (`CapitalCommitmentCreate`, …), recording ids in `integration_showcases` | Real data paths; idempotent; scenarios find their records |
| D2 | Scenarios are Ruby classes registered in a fixed catalogue | Steps need code (services, checks); no constantize from data |
| D3 | Runs are persisted (`integration_showcase_runs`), one active per scenario and firm | Step-by-step across requests while presenting |
| D4 | Steps that depend on jobs drain the showcase connection's queued deliveries inline | Deterministic demos and tests |
| D5 | Every scenario creates its own fresh records (a new call each run) inside the showcase fund | Re-runnable without reset; real data never touched |
| D6 | Access: the Simulators rule (`IntegrationSimulatorPolicy#simulate?`) | Same people who can simulate |
| D7 | Scenario availability = its dependencies exist (`available?`), else "Coming in Mx" | The tab grows as features land |

### Changed during the build

| Log # | What changed | Why |
|---|---|---|
| 1 | Flat class names (`IntegrationShowcaseSeed`, `IntegrationShowcaseRunner`, `ShowcaseSlackTestMessage` …) instead of an `IntegrationShowcase::` namespace | Every pack folder is an autoload root here, so nested namespaces collide (the reason `workflow_checks/` is excluded) |
| 2 | Prepare runs as a background job with a status on the showcase row | Seeding 20 commitments through the normal services is too slow for a request; ActiveJob's adapter must not be swapped inside a web process |
| 3 | First built scenario is "Send test message → Slack" (works today) | Proves the runner and the simulated Slack end to end before events and capture land |
| 4 | Portfolio company not seeded yet | Needed only by M3; the portfolio helpers live in lib/tasks/support |
| 5 | Prosopite flags the seed's 20 commitment creations (existing per-record callbacks) | Accepted: a one-off background seed; the runner itself has no N+1 (one lock and load per run) |
| 6 | Readiness checked before the first step only | `access_removed_reconnect` deliberately makes the connection Needs reconnecting at step 2; re-checking every step stopped it |
| 8 | Steps run outside any transaction; a Redis `SET NX` claim (5 min) replaces the row lock | A row lock held the business change uncommitted, so integration events (after_commit) never fired inside a run |
| 9 | Event scenarios create calls by upload and remittances as one insert (`ShowcaseSlackEvents`), then save the approval / Paid status through the model | Generating remittances runs a background job and sends notices; the event under test fires on the model's save either way |
| 10 | The mock caller delivers on its own thread | A vendor request made while CapHive serves another request (console, showcase) had Rails' executor reset the outer request's execution state |
| 11 | Prepare is resumable (reuses the fund, LPs, KYCs and folios an interrupted run made) and single-flight (Redis claim); the job sets `Chewy.strategy(:sidekiq)` | Found on the dev DB: Sidekiq has no index strategy, and a failed first run left a fund that blocked every retry |
| 12 | Event scenarios show the entry Queued, then run `IntegrationDeliveryJob` as their own step | With Sidekiq the delivery is asynchronous; a background copy that starts later finds the entry finished |
| 7 | Simulated Slack users come from `SlackProvider#simulated_dynamic_seed`, not a seed step | Reset would otherwise delete the mirrored users; now create, reset and Prepare all load the firm's current users |

### Lifecycles

```mermaid
stateDiagram-v2
    [*] --> ready
    ready --> running: Step / Run all
    running --> running: step passed
    running --> passed: last step passed
    running --> failed: a check failed
    passed --> ready: Reset run
    failed --> ready: Reset run
```

### What users see

Screen standards: **Scenarios tab**. It copies `funds/_owner_fund_details` pill tabs on the
Simulators page, uses one card per scenario (`card shadow-sm border-0`), and draws the two-column
step table as a standard table. Step / Run all / Reset run are buttons that turbo-stream-replace the
card. Prepare uses the Immediate Actions modal. There are tooltips on milestone badges.

---

## 3. Cards

### ① Showcase seed

- `IntegrationShowcase::Seed.new(entity:, actor:).call` (idempotent).
- **Creates:**
  - **Fund** "Showcase Fund I" (entity currency).
  - **20 LPs** "Showcase LP 01…20", each with an investor entity and an approved KYC as `ops_demo` does.
  - **Commitments** via `CapitalCommitmentCreate`.
  - **Portfolio company** "Showcase Robotics".
  - **A simulated Slack connection** via `IntegrationSimulation#connect`, with events subscribed (M1).
  - **Simulated Slack `User` records** for each active employee of the firm (name, email), so the
    mock's `users.info` resolves to real CapHive users.
- Records `{fund_id, investor_ids, portfolio_company_id, slack_connection_id}` in `integration_showcases`.

### ② Catalogue (M1 scenarios)

| Key | Milestone | Steps (side) | Depends on |
|---|---|---|---|
| `call_approved_to_slack` | M1 | create call (CH) → approve (CH) → message in #simulated (V) | integration-connections phase 3 |
| `lp_pays_to_slack` | M1 | create + approve call (CH) → record a full payment for LP 01 (CH) → "n of 20 paid" message (V) → with investor details on: name + amount (V) | phase 3 + investor-details opt-in |
| `slack_message_to_note` | M1 | post a message in #simulated (V) → Raj uses Save to CapHive on it, picks LP 01 (V, mock caller) → note on LP 01 by Raj (CH) | slack-capture + simulator users/views |
| `slack_command_to_task` | M1 | Raj sends `/caphive task Showcase LP 01: send KYC docs due <date> @Raj` (V) → task for Raj (CH) | slack-capture tasks |
| `slack_command_to_event` | M1 | Raj sends `/caphive event Showcase LP 01: AGM call <date> 15:00-15:30` (V) → event on LP 01 (CH) | slack-capture events |
| `access_removed_reconnect` | M1 | set fault refused (V) → send test message (CH) → Needs reconnecting + 1 alert (CH) → simulated reconnect (CH) → test message delivered (V) | simulated-systems console (faults) |
| `lp_pays_to_crm`, `won_opportunity_to_draft_lp` | M2 | — | Salesforce connector + mock |
| `portco_books_to_kpis`, `fund_expenses_to_ledger` | M3 | — | Xero connector + mock |

### ③ Runner

- `start!(scenario, entity, user)`, `step!(run)`, `run_all!(run)`, `reset!(run)`.
- Each step: `perform(ctx)` → `check(ctx)` → `{ok, caphive:, vendor:, links:, expected:, got:}` appended to `run.step_results`.
- Exceptions inside a step become a failed step with the exception message (and are reported).

### ④ CapHive actions

Only the existing services (`CapitalCallCreate`, `CapitalCallApproval`, `CapitalRemittancePaymentCreate`,
and later the capture services). Every record a step creates belongs to the showcase fund or its LPs.
Steps refuse to run if the ids in context don't belong to the showcase (D5).

### ⑤ Vendor side

Simulated systems only: `SlackMockCaller` to act as Slack users, `IntegrationSimulatedRecord` to
observe, and the fault API to break things.

### ⑥ Scenarios tab

| Verb and path | Action |
|---|---|
| `GET /integration_simulators/scenarios?entity_id=` | catalogue (lazy tab) |
| `POST /integration_simulators/scenarios/prepare` | seed |
| `POST /integration_simulators/scenarios/:key/step` · `/run_all` · `/reset` | runner |

### ⑦ Cucumber

`features/integrations/showcase.feature` prepares Alpha and runs every **available** scenario with
`run_all!`, asserting every step passed. As features land, more scenarios become available and are
tested automatically. The catalogue check fails if a scenario's dependencies exist but it isn't
covered.

---

## 4. Reference

### Data model

```mermaid
erDiagram
    entities ||--o| integration_showcases : "prepared"
    entities ||--o{ integration_showcase_runs : "runs"
    integration_showcases {
        bigint id PK
        bigint entity_id FK "unique"
        json data "fund_id, investor_ids, portfolio_company_id, slack_connection_id"
        bigint prepared_by_id FK
        datetime created_at
    }
    integration_showcase_runs {
        bigint id PK
        bigint entity_id FK
        string scenario_key
        string status "ready running passed failed"
        integer current_step
        json context
        json step_results
        bigint started_by_id FK
        datetime started_at
        datetime finished_at
    }
```

**Indexes:** showcases unique `[entity_id]`; runs `[entity_id, scenario_key, id]`.

### Worked examples

**Shared setup:** Alpha Capital (Integrations on), Meera (company admin), Raj (employee), Beta Partners (Bo).

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Prepare | Alpha not prepared | Meera confirms Prepare | Showcase Fund I, 20 LPs with commitments, portfolio company, simulated Slack with users for Meera and Raj; "Showcase prepared" | SH: Prepare | showcase |
| H2 | Catalogue | Alpha not prepared | Opens Scenarios | M1 cards "Needs the showcase seed"; M2/M3 "Coming in M2/M3" | SH: Catalogue | showcase |
| H3 | Step through | Prepared | Step ×2 on call_approved_to_slack | Step 1 call link; step 2 approval + message | SH: Step through | showcase |
| H4 | Run all | Prepared | Run all on each available scenario | All ✓ | SH: Run all; SH: Suite runs scenarios | showcase |
| H5 | Access removed → reconnect | Prepared | Run all | Refused → Needs reconnecting + 1 alert → reconnect → delivered | SH: Access removed → reconnect | showcase |
| E1 | Prepare again | Prepared | Prepare | Nothing new; "Showcase already prepared (Showcase Fund I)" | SH: Prepare again | showcase |
| E2 | Reset run | A passed run | Reset run, Step | Starts at step 1 | SH: Reset run | showcase |
| E3 | Real data untouched | Alpha has a real fund "Alpha Growth Fund I" with a call | Run all M1 | Real fund's calls, remittances and investor notes unchanged | SH: Real data untouched | showcase |
| X1 | A step fails | A scenario whose check can't pass (simulated delivery blocked by an every-call fault) | Run all | Step ✗ "Expected: … · Got: …"; later steps not run | SH: A step fails | showcase |
| X2 | Not allowed | Raj; Bo | Prepare Alpha | Refused | SH: Not allowed | features/security/integrations_showcase.feature |

### Security

The same 24 items as the parent changes apply. Specific to this change:
- **Item 1/2:** every action authorizes `IntegrationSimulatorPolicy#simulate?` on the entity, and run
  lookups are scoped by entity.
- **Item 6:** drained jobs run as the scenario actor within the entity.
- **Item 16:** Prepare and the runner refuse at the endpoint without the rule.
- **Item 18:** the showcase approves capital calls in a demo fund. It uses
  `CapitalCallApproval` with the actor as approver; sample calls only.
- **Others:** N/A or covered by the parent changes (no uploads, AI, emails or new secrets).

### Testing

Cucumber `features/integrations/showcase.feature` and `features/security/integrations_showcase.feature`.

### Risks

- Seeding through real services is slow (20 commitments): acceptable once per firm. The seed batches and uses `quietly` like ops_demo.
- Scenarios depend on many changes, so availability gates them, and the suite tests what's available.

### Post-deploy steps

None. The showcase is created on demand.
