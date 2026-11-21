# Integration Connections: Design

> **Audience:** Engineers.
> **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md) · [Tasks](tasks.md)

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [Beyond Slack: how the next connectors fit](#beyond-slack-how-the-next-connectors-fit)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Catalogue](#①-catalogue)
  - [② Connect](#②-connect)
  - [③ Connection](#③-connection)
  - [④ Business events](#④-business-events)
  - [⑤ Activity log and passes](#⑤-activity-log-and-passes)
  - [⑥ Connector (Slack)](#⑥-connector-slack)
  - [⑦ Matched records](#⑦-matched-records)
  - [⑧ Screens and alerts](#⑧-screens-and-alerts)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A vendor-neutral **integrations foundation** in a new `integrations` pack: one connection
  record for every external system, a fixed catalogue of connectors behind a small adapter
  contract, a sign-in (OAuth) flow, an activity log, matched records, business events, and
  one alert per health change.
- **Slack** is the first connector, proving the push path end to end.
- It generalises patterns that already exist:
  - `ZohoSignConnection`: encrypted credentials, and the alert-once conditional transition.
  - The `xero-pull-sync` and `granola-notes-sync` designs: health states and the
    single-flight pass claim.
  - [Outbound data feeds](../../../docs/modules/integrations/outbound_data_feeds_architecture.md):
    the application never calls a connector.

### The idea in one picture

```mermaid
flowchart LR
    CAT["① Catalogue<br/>which systems exist,<br/>what each can do"]
    CON["② Connect<br/>sign in on the other<br/>system, come back"]
    C["③ Connection<br/>one firm ↔ one account:<br/>access, health, events"]
    EV["④ Business events<br/>something happened<br/>in CapHive"]
    LOG["⑤ Activity log and passes<br/>every exchange, queued<br/>and run once"]
    K["⑥ Connector<br/>speaks one system's<br/>language (Slack)"]
    M["⑦ Matched records<br/>CapHive record ↔<br/>its twin over there"]
    UI["⑧ Screens and alerts<br/>what admins see"]
    CAT -- "how to sign in" --> CON
    CON -- "granted access" --> C
    EV -- "who subscribed?" --> C
    C -- "one entry per<br/>healthy subscriber" --> LOG
    LOG -- "deliver or<br/>run a pass" --> K
    K -- "worked, refused<br/>or failing" --> C
    K -- "find or<br/>remember twin" --> M
    C -- "health, history" --> UI
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph DEF["Defined by CapHive (code)"]
        P["Connector<br/>Slack, Test fetcher…"]
        EVT["Event type<br/>capital_call.approved…"]
    end
    subgraph FIRM["Per firm (data)"]
        C["Connection<br/>health + access + subscriptions"]
        L["Matched record"]
    end
    subgraph WORK["Every exchange"]
        R["Activity entry<br/>delivery, test or pass"]
    end
    P -->|"instantiated as"| C
    EVT -->|"subscribed by"| C
    C -->|"logs"| R
    C -->|"remembers"| L
```

- The top row is code: what systems and events exist. A firm can't add either.
- The middle row is one firm's data: its connections and what each remembers.
- The bottom row is append-only history of every exchange.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Connector | Code that knows one external system: how to sign in, what it can do, how to talk to it | Slack | `IntegrationProviders` registry (code) |
| Capability | What a connector can do: `push_events` (receive events), `pull` (scheduled fetch passes) | Slack: push_events | Connector class |
| Connection | One entity's authorised link to one account in one system | Alpha → Slack #fund-ops | `integration_connections` |
| Owner | The CapHive record a connection belongs to: the entity, a fund, or a portfolio company | Alpha Capital (entity) | `integration_connections.owner_type/owner_id` |
| Grant | What the other system returns on sign-in: tokens, account id and name | `xoxb-…`, team T0ALPHA, webhook URL | `integration_connections.credentials` (encrypted) |
| State value | One-time, signed, 10-minute value that ties a sign-in return to who started it | `state=eyJ…` | Session nonce + signed message (not a table) |
| Health | Connected, Sync failing, Needs reconnecting, Paused, Disconnected | Connected | `integration_connections.status` |
| Deliverable | Health is Connected or Sync failing; only these get work | | Derived |
| Event type | A business transition CapHive announces | `capital_call.approved` | `IntegrationEvents::CATALOGUE` (code) |
| Subscription | The event types a connection receives | `["capital_call.approved", "capital_remittance.paid"]` | `integration_connections.subscribed_events` |
| Activity entry | One exchange: event delivery, test message or pass | "10:42 Investor payment received · Delivered" | `integration_sync_runs` |
| Pass | One scheduled or manual fetch run of a `pull` connector | Test fetcher pass, read 3 written 3 | `integration_sync_runs` (kind `pass`) |
| Claim | The marker that a pass is running, so a second can't start | `sync_started_at` 10:00 | `integration_connections.sync_started_at` |
| Sweep | The 5-minute job that requeues stuck entries, starts due passes and flags 24h failures | | `IntegrationSweepJob` |
| Matched record | A CapHive record ↔ an external record on one connection, with fingerprint and origin | Rhea Family Trust ↔ Contact C-1 | `integration_record_links` |
| Origin | Who created the external twin: `caphive` (we pushed it) or `external` (found there) | C-9 origin caphive | `integration_record_links.origin` |
| Fingerprint | SHA-256 of the normalised data last exchanged; equal means nothing changed | `9f2c…` | `integration_record_links.fingerprint` |
| Investor details (Slack) | Per-connection opt-in that adds investor name and amount to the payment message | On for #fund-ops, by Meera, 20/11/2026 | `integration_connections.settings` (`include_investor_details`, `investor_details_set_by_id`, `investor_details_set_at`) |
| Simulator | A per-connector stand-in with the same contract and no network calls, used for demos in any environment | `SlackSimulator` | Code; a simulated connection has `settings.simulated = true` |
| Built-in data feed | A market data feed the entity runs (public source, no connection), shown read-only on Integrations with its latest `market_data_runs` row | ECB · FX rates · Healthy | Not stored here: derived from `market_data_settings` + `market_data_runs` |
| Refusal / transient | How a connector classifies a failure: access refused (no retry) vs temporary (retry) | 404 `no_service` = refusal; 503 = transient | Connector `classify` |

#### Health: the connection lifecycle

- **What:** one stored status per connection that decides whether work is sent and whether
  admins are alerted.
- **Why:** a broken connection otherwise looks identical to "nothing happened" (the Xero
  note's silent-failure problem).

| Trigger | Moves to | Example |
|---|---|---|
| Sign-in completes | Connected | Meera allows Slack |
| Connector says access refused | Needs reconnecting (alert) | Webhook 404 `no_service` |
| First transient failure | stays, records `first_failed_at` | Slack 503 |
| No success for 24h since `first_failed_at` | Sync failing (alert) | Slack down a day |
| Any success | Connected, clears `first_failed_at` | Slack recovers |
| Admin pauses / resumes | Paused / Connected | Kill switch |
| Admin disconnects | Disconnected, credentials wiped | |

**What it does NOT cover:** the other system's own status page, or whether data is *correct*.
Health means only "CapHive can talk to it".

```mermaid
sequenceDiagram
    participant J as Delivery job
    participant C as Connection
    actor A as Company admins
    J->>C: refused (404 no_service)
    C->>C: conditional update to needs_reconnect
    C-->>A: one alert (email + bell)
    J->>C: refused again (next event)
    C->>C: already needs_reconnect, no-op
```

**Rules**
- Transitions into Needs reconnecting / Sync failing alert once. The conditional `UPDATE … WHERE
  status IN (…)` returns 1 only for the first caller, as `ZohoSignConnection#mark_needs_reauth!` does.
- Paused and Disconnected are only set by a person, never by a failure.
- Reconnect is allowed from Needs reconnecting and Sync failing. Disconnected is final, so a
  new Connect makes a new row.

#### Business events

- **What:** a named business transition, fired once after commit, carrying a PII-free payload.
- **Why:** connectors need "something happened" without the business code knowing they exist.

| Event type | Fires when | Payload subject | Example |
|---|---|---|---|
| `capital_call.approved` | `CapitalCall#approved` false → true | the call | Q3 2026 Drawdown |
| `capital_remittance.paid` | `CapitalRemittance#status` → "Paid" | the remittance's call (paid / total counts) | 14 of 20 |
| `capital_distribution.approved` | `CapitalDistribution#approved` false → true | the distribution | Q3 2026 Income |

**What it does NOT cover:** edits after the transition, deletions, investor-level detail,
history before go-live (no backfill).

```mermaid
sequenceDiagram
    actor R as Raj
    participant CC as CapitalCall
    participant O as Event observer
    participant P as Publisher
    R->>CC: approve (save)
    CC->>O: after_save: approved changed to true
    O->>O: stash capital_call.approved
    CC->>O: after_commit
    O->>P: publish(capital_call.approved, call)
    P->>P: one Queued entry per healthy subscriber
```

**Rules**
- Stashed on `after_save`, published on `after_commit`, cleared on `after_rollback`. So two saves
  in one transaction still fire once (E25), and a rollback fires nothing (E23).
- Paused subscribers get a Skipped entry (E27). Needs reconnecting and Disconnected get nothing (E28).

#### Matched records

- **What:** per connection, CapHive record ↔ external record, with fingerprint and origin.
- **Why:** later connectors must update rather than duplicate, and must not import their own
  writes back (the Xero Phase II double-count).

| Use | Rule | Example |
|---|---|---|
| Push a record | find by local record → update if fingerprint differs, else skip | Rhea unchanged → skipped |
| Pull a record | find by external id → update local, or create and link with origin `external` | C-1 → Rhea |
| Echo | an external record whose link has origin `caphive` is not imported as new | C-9 skipped |
| Uniqueness | one link per (connection, local, external type), one per (connection, external type, external id) | C-1 can't match Nadia too |

**What it does NOT cover:** field mapping, conflict resolution, deciding which side owns a
field. Those belong to each connector.

```mermaid
sequenceDiagram
    participant K as Test fetcher
    participant L as Matched records
    K->>L: find external Contact C-1
    L-->>K: none
    K->>L: link Rhea and C-1 (origin external, fingerprint F1)
    K->>L: find external C-1 (next pass)
    L-->>K: Rhea, fingerprint F1
    K->>K: new data hashes to F2, so update
    K->>L: touch (fingerprint F2)
```

### Walkthrough: one example, start to finish

Alpha Capital, 20 Nov 2026. Meera is a company admin and Raj is in fund ops. Legend for the
Result column: ✓ done · ● **current: waiting on this, not done yet** · ○ not started.

```mermaid
timeline
    title Alpha Capital and Slack, 20 to 21 Nov 2026
    20 Nov 0955 : Priya switches Integrations on
    20 Nov 0958 : Meera connects Slack to fund-ops : test message
    20 Nov 1015 : Raj approves Q3 2026 Drawdown : posted
    20 Nov 1042 : Rhea pays in full : 14 of 20 posted
    21 Nov 0800 : App removed in Slack : next post refused and alert
    21 Nov 0820 : Meera reconnects
```

**Setup**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 09:55 | Priya ticks Integrations for Alpha | `enable_integrations` set | ✓&nbsp;Feature&nbsp;on<br>○&nbsp;Connect&nbsp;Slack |
| 2 | 09:57 | Meera clicks Connect on Slack | the catalogue (①) says Slack is configured; connect (②) issues a state value and redirects | ✓&nbsp;Feature&nbsp;on<br>**●&nbsp;Connect&nbsp;Slack** |
| 3 | 09:58 | She picks #fund-ops and allows | connect (②) verifies the state, the connector (⑥) exchanges the code; the connection (③) is created Connected; a security event is recorded | ✓&nbsp;Connect&nbsp;Slack<br>○&nbsp;Pick&nbsp;events |
| 4 | 09:59 | Ticks 2 events, sends a test | the connection (③) stores subscriptions; the activity log (⑤) runs a `test_message` entry through the connector (⑥) | ✓&nbsp;Pick&nbsp;events<br>✓&nbsp;Test&nbsp;message |

**Every day**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 5 | 10:15 | Raj approves the call | business events (④) stash, then publish after commit; the activity log (⑤) writes 1 Queued entry and enqueues | **●&nbsp;Post&nbsp;"call&nbsp;approved"** |
| 6 | 10:15 | Job runs | the activity log (⑤) asks the connector (⑥) to post; success marks the connection (③) healthy | ✓&nbsp;Post&nbsp;"call&nbsp;approved" |
| 7 | 10:30 | Raj fixes a typo in the call notes | no transition, no event | Same as row 6 |
| 8 | 10:42 | Rhea's remittance becomes Paid | business events (④) count 14 of 20 into the payload; posted as row 6 | ✓&nbsp;Post&nbsp;"14&nbsp;of&nbsp;20" |

**Something breaks**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 9 | 21 Nov 08:00 | Someone removes the CapHive app in Slack | nothing yet | ✓&nbsp;Connected |
| 10 | 08:05 | A call is approved; Slack answers 404 `no_service` | the connector (⑥) classifies it as a refusal; the connection (③) moves to Needs reconnecting with one conditional update; admins are alerted through screens and alerts (⑧) | **●&nbsp;Reconnect** |
| 11 | 08:10 | Another payment arrives | the connection (③) is not deliverable, so business events (④) create no entry | **●&nbsp;Reconnect** |
| 12 | 08:20 | Meera clicks Reconnect and allows | connect (②) carries the connection id in the state; the grant replaces credentials; Connected; security event | ✓&nbsp;Reconnect<br>✓&nbsp;Connected |

Snapshot at row 10, the key moment:

```
Settings › Integrations › Slack · #fund-ops      ● Needs reconnecting
┌───────────────────────────────────────────────────────────────────┐
│ ⚠ Slack refused CapHive's access on 21/11/2026.                   │
│   Reconnect to resume.                             [ Reconnect ]  │
└───────────────────────────────────────────────────────────────────┘
 ( Events )  ( Activity )
 21/11/2026 08:05  Capital call approved   Failed  Slack refused CapHive's access
 20/11/2026 10:42  Payment received        Delivered  14 of 20 paid
```

**What to notice**
- The approval at row 5 never waited on Slack. Events are published after commit, and work
  runs in a job.
- Row 7: edits don't re-post, because events fire on transitions only.
- Rows 10–11: one alert, and no pile-up of failing entries after the first refusal.
- Row 12: Reconnect reuses the row, so subscriptions and history survive.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One connection table for every system | Vendor detail lives in the connector, not in the schema | [③](#③-connection) |
| 2 | Connectors are a fixed, code-defined catalogue | Firms choose from it; nothing is constantized from data | [①](#①-catalogue) |
| 3 | The app does not know connectors exist | Events attach from the integrations pack and fire after commit | [④](#④-business-events) |
| 4 | Every exchange is an entry, written before it is queued | Nothing is lost silently; the sweep recovers | [⑤](#⑤-activity-log-and-passes) |
| 5 | Refusal vs transient decides everything | Refusal: no retry, reconnect. Transient: retry, then failing after 24h | [⑥](#⑥-connector-slack) |
| 6 | Matched records carry origin and fingerprint | Updates not duplicates; no echo | [⑦](#⑦-matched-records) |

### Beyond Slack: how the next connectors fit

Slack only posts messages. The foundation is built for connectors that **move records both
ways**. This section checks the contract against the systems we will demo next. None of these
connectors is built in this change. Each one gets its own change, and the table shows that
each one needs only connector code plus its own mapping, with no change to the foundation.

| Connector (next change) | Capabilities | Sign-in | Owner | Uses events | Uses passes | Uses matched records | What is specific to it |
|---|---|---|---|---|---|---|---|
| **Salesforce** (`salesforce-connector`) | `push_events`, `pull` | OAuth 2.0 web server flow; refresh token; `instance_url` in `settings` | Entity | call approved, remittance paid, distribution approved → refresh that fund's LP positions | every 60 min: won Opportunities → draft investor + commitment | Investor ↔ Account, CapitalCommitment ↔ custom `Fund_Commitment__c` | Field mapping per org (custom fields); daily API limits; Bulk API for first load |
| **Microsoft Dynamics 365** (`dynamics-connector`) | `push_events`, `pull` | Entra ID OAuth (tenant consent); refresh token; environment URL asked **before** sign-in | Entity | same as Salesforce | won Opportunities from Dataverse | Investor ↔ `account`, commitment ↔ custom table | Environment URL must match `*.dynamics.com`; one Entra app also serves Graph and Business Central |
| **HubSpot** (`hubspot-connector`) | `push_events`, `pull` | OAuth; refresh token (30 min access) | Entity | same | closed-won Deals | Investor ↔ Company, commitment ↔ Deal properties | No custom objects below Enterprise tier, so positions go on Company properties |
| **Xero** (`xero-pull-sync`, re-based) | `pull` | OAuth; refresh token (60-day idle expiry); tenant chosen after sign-in | **Fund** (books) or **portco Investor** (KPIs) | — | nightly: P&L / balance sheet | Xero account ↔ entry type mapping; synced rows keyed for corrections | Account mapping screen; held changes for allocated periods |
| **SharePoint / OneDrive** (`m365-documents`) | `push_events` | Entra ID OAuth (same app as Dynamics) | Entity | `document.generated` (new event) | — | Document ↔ driveItem id | Folder template per fund; large-file upload sessions |

**Worked story for the demo (Salesforce).** This shows how the boxes are reused. It is not built here.

```mermaid
sequenceDiagram
    actor Raj
    participant CR as CapitalRemittance
    participant Pub as IntegrationEventPublisher
    participant Run as IntegrationSyncRun
    participant SF as SalesforceProvider
    participant Map as SalesforceFieldMap
    participant Link as IntegrationRecordLink
    participant API as Salesforce API
    Raj->>CR: record Rhea's full payment (Paid)
    CR->>Pub: capital_remittance.paid (ids only)
    Pub->>Run: queued run for the Salesforce connection
    Run->>SF: deliver_event(connection, payload)
    SF->>SF: load Rhea's commitment for this fund<br/>(entity-scoped, declared fields only)
    SF->>Map: committed, called, paid, unfunded<br/>to org's custom fields
    SF->>Link: find_for_local(commitment)
    Link-->>SF: Fund_Commitment__c a0X…, fingerprint F1
    SF->>API: PATCH a0X… (fingerprint F2 differs)
    SF->>Link: touch_sync!(F2)
```

**Pull story (Dynamics 365):** every 60 minutes a pass (⑤) claims the connection, reads
Opportunities won since the cursor, and asks matched records (⑦) whether each account is
already linked. It then hands **import rows** to the existing import services, with a draft
investor and commitment marked unapproved, rather than writing models directly. New links get
origin `external`. Records CapHive pushed (origin `caphive`) are skipped, so a pushed position
is never imported back.

**What these connectors add that this change deliberately leaves out**

| Need | First connector that needs it | Why not now |
|---|---|---|
| Field mapping per org (their field ↔ our field, which side owns it) | Salesforce | Shape depends on real org metadata; design it with the first CRM |
| Inputs before sign-in (Dynamics environment URL) | Dynamics | One field, host-allowlisted; trivial contract addition (`connect_fields`) |
| Choosing an account after sign-in (Xero tenant) | Xero | Post-callback step specific to multi-tenant grants |
| Pass cursor (high-water mark) | Salesforce / Dynamics pull | Stored in `settings`; no schema change |
| Bulk first load (backfill) | Salesforce | A pass with `trigger: backfill`; rate-limited |
| `document.generated` event | SharePoint | Added to `IntegrationEvents::CATALOGUE` with that change |

**FAQ**

| Question | Answer |
|---|---|
| Why build matched records and passes when Slack uses neither? | Salesforce (push and pull) and Xero (pull) are the next two changes. Both need them, and both existing designs (Xero, Granola) re-invented them. They are tested here with a stand-in connector that lives only in test support. |
| Does approving a call get slower? | One extra indexed query, and only on the approve transition (are there subscribed connections?). Posting is in a job. |
| Why not move Zoho Sign onto this now? | Working code with its own webhook flow; no customer benefit now. It can move later because the shapes match. |
| What happens to `xero-pull-sync`'s `XeroConnection`? | That change, before it is built, should use `IntegrationConnection` with provider `xero` and its own mapping tables. The design notes it as a follow-up. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    CAT["① IntegrationProviders<br/>+ IntegrationProvider base<br/><i>the fixed catalogue and<br/>adapter contract</i>"]:::new
    CON["② IntegrationOauthController<br/>+ IntegrationOauthState<br/><i>starts and finishes sign-in</i>"]:::new
    C["③ IntegrationConnection<br/>+ IntegrationConnectionPolicy<br/><i>access, health, subscriptions</i>"]:::new
    EV["④ IntegrationEvents<br/>+ IntegrationEventObserver<br/>+ IntegrationEventPublisher<br/><i>fires business events<br/>after commit</i>"]:::new
    LOG["⑤ IntegrationSyncRun<br/>+ IntegrationDeliveryJob<br/>+ IntegrationPassJob<br/>+ IntegrationSweepJob<br/><i>logs, queues, retries</i>"]:::new
    K["⑥ SlackProvider<br/>+ SlackClient<br/>+ SlackMessageBuilder<br/><i>talks to Slack</i>"]:::new
    M["⑦ IntegrationRecordLink<br/><i>remembers twins</i>"]:::new
    UI["⑧ IntegrationConnectionsController<br/>+ views + IntegrationConnectionNotifier<br/>+ EntityMailer, SecurityEventCatalogue<br/><i>pages, alerts, audit</i>"]:::mod
    CAT -- "authorize_url,<br/>exchange_code" --> CON
    CON -- "Grant" --> C
    EV -- "deliverable +<br/>subscribed_to?" --> C
    C -- "IntegrationSyncRun<br/>queued" --> LOG
    LOG -- "deliver_event /<br/>sync_pass" --> K
    K -- "Refused /<br/>Transient" --> C
    K -- "link!, find" --> M
    C -- "status, runs" --> UI
    click CAT "#①-catalogue" "Open card ①"
    click CON "#②-connect" "Open card ②"
    click C "#③-connection" "Open card ③"
    click EV "#④-business-events" "Open card ④"
    click LOG "#⑤-activity-log-and-passes" "Open card ⑤"
    click K "#⑥-connector-slack" "Open card ⑥"
    click M "#⑦-matched-records" "Open card ⑦"
    click UI "#⑧-screens-and-alerts" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified (`EntityMailer`, `SecurityEventCatalogue`,
`EntityEnabled`, company menu are existing files gaining entries), **grey** reused unchanged.
Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Catalogue | `IntegrationProviders`, `IntegrationProvider`, coming-soon entries | Lists connectors; exposes each one's contract | Request + jobs | Is a key known? configured in this region? which events, capabilities, owner types? | [card ①](#①-catalogue) |
| ② | Connect | `IntegrationOauthController`, `IntegrationOauthState` | Redirects to the provider; verifies the return; creates or reconnects | Request | Is the return valid, unexpired, this user's? | [card ②](#②-connect) |
| ③ | Connection | `IntegrationConnection`, `IntegrationConnectionPolicy` | Holds encrypted grant, health, subscriptions, claim | Request + jobs | Deliverable? alert now? who may act? | [card ③](#③-connection) |
| ④ | Business events | `IntegrationEvents`, `IntegrationEventObserver`, `IntegrationEventPublisher`, `IntegrationEventPayload` | Fires the 3 events once per transition, builds PII-free payloads | after_save / after_commit | Did the transition happen? which connections receive it? | [card ④](#④-business-events) |
| ⑤ | Activity log and passes | `IntegrationSyncRun`, `IntegrationDeliveryJob`, `IntegrationPassJob`, `IntegrationSweepJob` | Records, queues, retries and finishes every exchange | Jobs, cron every 5 min | Retry or give up? requeue? pass due? | [card ⑤](#⑤-activity-log-and-passes) |
| ⑥ | Connector (Slack) | `SlackProvider`, `SlackClient`, `SlackMessageBuilder` | OAuth with Slack, posts messages, revokes | Inside ② and ⑤ | Is a Slack answer a refusal or transient? | [card ⑥](#⑥-connector-slack) |
| ⑦ | Matched records | `IntegrationRecordLink` | Stores twins with origin and fingerprint | Inside connector passes | Update, skip or create? echo? | [card ⑦](#⑦-matched-records) |
| ⑧ | Screens and alerts | `IntegrationConnectionsController`, views, `IntegrationConnectionNotifier`, `EntityMailer`, `SecurityEventCatalogue`, `_company_menus` | Index, show, events form, activity, actions; alerts; security events | Request + notifier | What to show per health | [card ⑧](#⑧-screens-and-alerts) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Raj
    participant CC as CapitalCall
    participant Obs as IntegrationEventObserver
    participant Pub as IntegrationEventPublisher
    participant Run as IntegrationSyncRun
    participant Job as IntegrationDeliveryJob
    participant Slack as SlackProvider
    participant Conn as IntegrationConnection
    Raj->>CC: approve (approved = true, save)
    CC->>Obs: after_save stashes capital_call.approved
    CC->>Obs: after_commit
    Obs->>Pub: call(capital_call.approved, call)
    Pub->>Conn: entity enabled? deliverable subscribers
    Pub->>Run: create queued (payload)
    Pub->>Job: perform_later(run.id)
    Job->>Run: start! (running)
    Job->>Slack: deliver_event(connection, payload)
    Slack-->>Job: ok
    Job->>Run: succeed! (delivered)
    Job->>Conn: record_success!
```

### Lifecycles

**Connection health** (stored: `integration_connections.status`)

```mermaid
stateDiagram-v2
    [*] --> connected: sign-in completes
    connected --> needs_reconnect: refusal<br/>(alert)
    connected --> sync_failing: 24h no success<br/>(alert)
    sync_failing --> connected: any success
    sync_failing --> needs_reconnect: refusal<br/>(alert)
    needs_reconnect --> connected: reconnect
    sync_failing --> connected: reconnect
    connected --> paused: admin pauses
    sync_failing --> paused: admin pauses
    needs_reconnect --> paused: admin pauses
    paused --> connected: admin resumes
    connected --> disconnected: admin<br/>disconnects
    sync_failing --> disconnected: admin<br/>disconnects
    needs_reconnect --> disconnected: admin<br/>disconnects
    paused --> disconnected: admin<br/>disconnects
    disconnected --> [*]
```

- Deliverable (derived) = `connected` or `sync_failing`.
- Resume goes to `connected` and clears `first_failed_at`. If access is still refused, the next
  exchange moves it to `needs_reconnect` again.
- The claim (`sync_started_at`) is not a status. It is stale after 30 minutes.

**Activity entry** (stored: `integration_sync_runs.status`)

```mermaid
stateDiagram-v2
    [*] --> queued: event or test<br/>or pass requested
    [*] --> skipped: paused or<br/>already running
    queued --> running: job starts
    queued --> queued: sweep requeues<br/>after 10 min
    running --> succeeded: connector ok
    running --> running: transient,<br/>retry with backoff
    running --> failed: refusal, or<br/>retries exhausted
    running --> skipped: connection no<br/>longer deliverable
    succeeded --> [*]
    failed --> [*]
    skipped --> [*]
```

- `succeeded`, `failed` and `skipped` are terminal. The model refuses any update to a terminal
  row (append-only).
- Display label: `succeeded` reads "Delivered" for `event_delivery` / `test_message` and
  "Completed" for `pass`.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Company menu (top-right) | Exchange Rates, Market Data, Audit Trail, Security Events… | + **Integrations** | Company admins, firms with the flag |
| `/integration_connections` | — | Connections table + available systems + **Built-in data feeds** | Same; firms with only market data see the feeds section only |
| `/integration_connections/:id` | — | Header, banner by health, Events / Activity lazy tabs | Same |
| Email + bell | — | "needs to be reconnected", "has been failing since" | Active company admins |
| Security Events | — | Integration connected / reconnected / disconnected | Admins who see Security Events |
| Admin console › Entity | flags | + `enable_integrations` checkbox | CapHive support |

**Main journey: connect Slack and pick events**

```
Integrations                                               ⓘ ①
[ 1 total ] [ 1 connected ] [ 0 need attention ]             ②
┌ System ┬ Connected to ┬ Health      ┬ Last activity ┬───────────┐
│ Slack  │ #fund-ops    │ ● Connected │ 20/11 10:42   │ Actions ▾ │ ③
└────────┴──────────────┴─────────────┴───────────────┴───────────┘
Available systems
[ Slack · Post events to a channel · Connect ]  [ Salesforce · Coming soon ]  ④
```

| Step | The user… | They see |
|---|---|---|
| ① | hovers ⓘ | "Connect CapHive to the other systems your firm uses…" |
| ② | reads the stats | totals equal the table rows by health |
| ③ | opens Actions | Open, Pause/Resume, Reconnect (only when needs reconnect), Disconnect |
| ④ | clicks Connect | Slack's consent page, then back here with the flash |

Other journeys (pause, reconnect, activity) are in [card ⑧](#⑧-screens-and-alerts).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Integrations index | index | `capital_calls/_index` | Settings › Integrations | none | pause/resume/disconnect = turbo_stream replacing the row by `dom_id` + stats refresh | Total, Connected, Need attention | none (≤ 20 rows) | header: none; row: Actions dropdown | ⓘ intro; empty state "No connections yet. Connect a system below to get started."; "Coming soon" cards | mw-100 |
| Connection show | show | `capital_calls/show` + `_show` | Settings › Integrations › Slack · #fund-ops | Events \| Activity (as `funds/_owner_fund_details`) | events save = stream replacing the Events frame + flash; test = flash stream; actions = stream replacing header + banner | none | Activity: none (paged) | header: Send test message (push) / Sync now (pull); Actions dropdown: Pause/Resume, Reconnect, Disconnect | ⓘ intro; tooltip per event; Activity empty "Nothing sent or fetched yet." | mw-100 |
| Events form | form | `FormCard` | (in show) | — | frame | — | — | Save | tooltip per toggle (event description) | — |

- Toggles use the shared `.ios-toggle` component, not `.form-switch`.
- The Disconnect confirmation uses the "Immediate Actions" tinted-card modal (consequential
  action), listing: revoke at Slack, delete stored access, stop posting, keep history.
- Badges: Connected `bg-success-subtle text-success`, Sync failing `bg-warning-subtle text-warning`
  (only warning use, matching the amber health), Needs reconnecting `bg-danger-subtle text-danger`,
  Paused / Disconnected `bg-secondary-subtle text-secondary`.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One `integration_connections` table for every system | Every connector needs the same columns; vendor detail lives in encrypted credentials and `settings` |
| D2 | Connectors are classes in a fixed registry behind a small contract | New system = one class; nothing loaded from data |
| D3 | One entity flag `enable_integrations`, no per-connector flags yet | One switch for demos and pilots; per-connector gating when pricing needs it |
| D4 | OAuth state = signed message plus a single-use session nonce | No table; expiry, user binding and replay protection |
| D5 | Events attached from the integrations pack; stash on save, publish after commit | The app never names a connector; fires once, never on rollback |
| D6 | Write a Queued entry before enqueue; a sweep requeues stragglers | Durable enough without a separate outbox table |
| D7 | One append-only `integration_sync_runs` table for deliveries, tests and passes, with payload | One Activity tab; retries reuse the event-time payload |
| D8 | Health transitions by conditional UPDATE; alert only when it returns 1 | Exactly one alert per transition, race-free |
| D9 | Passes claim with `sync_started_at`, stale after 30 min; deliveries don't claim | Xero/Granola pattern; deliveries are independent |
| D10 | `integration_record_links` with origin and fingerprint | Upserts, skips and echo suppression for every later connector |
| D11 | Slack via OAuth `incoming-webhook`, Block Kit `rich_text`, no investor PII | Smallest scope, literal names, safe in a wide channel |
| D12 | Company admins only; no Connect/Reconnect while impersonated | Credentials outlive the support session (ApiTokenPolicy rule) |
| D13 | Pull and record links tested with a test-support-only "Test fetcher" | Prove the contract without shipping fake code |
| D14 | Slack investor details: per-connection opt-in, looked up by the connector, never in the payload | The firm decides; the shared event stays PII-free |
| D15 | Market data feeds shown read-only on Integrations, derived from their own tables | One place for everything external, without forcing public feeds into connections |
| D16 | Every connector ships a simulator; simulated connections are ordinary rows flagged in `settings`, driven by rake tasks for any entity id | Demos and staging without vendor accounts, in any environment, through the real code paths |
| D17 | One Simulators page for CapHive staff, with a lazy tab per connector that ships a simulator; connectors may contribute their own tab | Staff can set up and break demo connections without a console, for firms they support |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | Alert emails are sent by a new `IntegrationMailer` in the integrations pack, not by new methods on `EntityMailer` | Core must not reference integrations constants (pack direction). The core company menu uses `policy(:integration_connection)` for the same reason |
| 2 | `IntegrationConnection#connector` returns the connector instance; the `provider` column keeps its plain key | A `provider` method returning an object shadowed the column (forms, audits) |
| 3 | `bin/packwerk check` can't verify the pack boundary: every `package.yml` nests its settings under `metadata:` and packwerk crashes on this repo | Kept by hand (no core → integrations constant references); fixing packwerk repo-wide is out of scope |
| 4 | The OAuth callback's `state` is not added to `filter_parameters` | It is signed, single-use and bound to the user. A `state` filter would also hide address "state" fields in every log line |
| 5 | Simulators (D16) were added mid-build at the user's request; `SlackSimulator` reconnects without leaving CapHive | Demos for any entity in any environment |
| 6 | `SlackProvider.test_credentials` (test environment only) supplies app credentials in Cucumber | Credentials files are per region; tests need a configured Slack without them |
| 8 | Company admins may use the Simulators page for their own entity (D17), not only CapHive staff | User decision: a firm should be able to try a connector itself; simulated rows carry no credentials |
| 7 | The OAuth callback wraps its writes in `ActiveRecord::Base.connected_to(role: :writing)` | It is a GET; `DatabaseSelector` (config/initializers/multi_db.rb) runs GETs on the reading role with writes blocked (found by H2/H3/H6/E3/E10) |
| 9 | **Pull passes deferred to M2** (`IntegrationPassJob`, Sync now, due-pass sweep, test fetcher; H8, H9, E13–E18, E20, E21, X8–X10) | Slack only pushes; the first pull connector (Salesforce, M2) builds and tests them against a real use. `claim_pass!`, `IntegrationRecordLink` and the run lifecycle are built now |
| 10 | Retries are explicit (`retry_job` with the 1/2/5/10/15-minute waits or Retry-After, whichever is longer), not `retry_on` | `retry_on`'s wait proc can't see the error, so it can't honour Slack's Retry-After |
| 11 | Event code lives in `app/packs/integrations/business_events/` | The app already has a calendar `events` module |
| 12 | Messages use the ISO code and the app's digit grouping without decimals ("INR 25,00,00,000") | `money_to_currency` prints the symbol and paise; Slack text follows the worked examples |
| 13 | Tenant links: `BASE_URL`, or `<scheme>://<safe_sub_domain>.<BASE_DOMAIN>` when both exist (string-built) | Dev's `BASE_DOMAIN` carries a port, which `URI#host=` rejects |
| 14 | The investor-details refusal for support is a message (X17), not a policy denial; the switch is disabled for support | The rule's wording is shown to the person; support may still switch it off |
| 17 | Stream answers (pause, resume, events, capture, test message …) show their message in the layout's alert area via `IntegrationStreamAlerts` | Found in salesforce-connector's UI review: `flash.now` never shows on a Turbo-stream answer |
| 16 | D5 now publishes through `ActiveRecord.after_all_transactions_commit` scheduled in `after_save` (not `after_commit`); rollback still skips it | counter_culture's deferred totals run on that hook; connectors that read figures (Salesforce) saw stale totals (salesforce-connector H9) |
| 15 | Kinds `capture` and trigger `inbound` added to `IntegrationSyncRun` now | slack-capture uses them; one migration-free allowlist change |

#### D1. One connection table for every system

- **Problem:** Zoho Sign has `zoho_sign_connections`; Xero and Granola each designed another.
  Salesforce would add a fourth. Each copy re-implements status, alerts and encryption.
- **Decision:** `integration_connections` with `provider`, polymorphic `owner`, encrypted
  `credentials` (JSON), `settings` (JSON, non-secret provider config), `subscribed_events`.
- **Why:**
  - Health, alerts, screens and jobs are written once.
  - A vendor's token shape (Slack webhook URL, Xero tenant id, Salesforce instance URL) is
    data for that connector only.
  - Polymorphic owner covers entity-level (Slack), fund-level (Xero fund books) and
    portco-level (Xero KPIs) without new tables.
- **Not chosen:** a table per vendor, which leads to N copies. Also STI subclasses of
  `IntegrationConnection`: per-vendor model logic belongs in the connector class, not the
  record.
- **Where:** `IntegrationConnection`, `integration_connections`.

#### D2. A fixed registry of connector classes

- **Problem:** the app must find "the Slack code" from a URL segment or a stored `provider`
  string safely.
- **Decision:** `IntegrationProviders::REGISTRY = { "slack" => SlackProvider }` plus
  coming-soon entries (Salesforce, Dynamics 365, HubSpot, Xero: label + description only). Lookup uses
  `fetch(key)` on the frozen hash; unknown keys raise `IntegrationProviders::Unknown`, which
  maps to 404. Each connector subclasses `IntegrationProvider` and implements the contract in
  [card ①](#①-catalogue).
- **Why:**
  - It meets the security rule of no `constantize` on data.
  - A new connector is one class and one registry line.
  - The catalogue screen and the policy read the same list.
- **Not chosen:** a database `integration_providers` table, which doesn't help because the
  behaviour is code anyway. Also autoload by naming convention, which would be `constantize`
  from a string.
- **Where:** `IntegrationProviders`, `IntegrationProvider`, `SlackProvider`.

#### D3. One entity flag

- **Problem:** turning connectors on for demo and pilot firms only.
- **Decision:** append `enable_integrations` to `EntityEnabled` `permissions`, last. A
  connector is offered when the flag is on **and** `provider.configured?` (region credentials
  present).
- **Why:** the product decision is "integrations yes or no" today. Region configuration
  already gates each connector.
- **Not chosen:** a flag per connector (`enable_xero` as the Xero design has). It burns flag
  bits per vendor; add it later as data if pricing differs per connector.
- **Where:** `EntityEnabled`, `IntegrationConnectionPolicy`, `IntegrationProvider#configured?`.

#### D4. OAuth state value

- **Problem:** the callback must prove that *this* user started *this* sign-in recently, once.
- **Decision:** `IntegrationOauthState.issue` signs `{nonce, user_id, entity_id, provider,
  connection_id?}` with `Rails.application.message_verifier(:integration_oauth)`, expiring in 10
  minutes. It stores the nonce in `session[:integration_oauth_nonce]`. `consume` verifies the
  signature and expiry, checks user and entity against `current_user`, and compares and deletes
  the session nonce. Replay fails because the nonce is gone.
- **Why:** no table or cleanup job; covers E2, E3 and E4; the same pattern as Rails CSRF.
- **Not chosen:** an `integration_oauth_states` table, which is more moving parts for a
  10-minute value. Also an unsigned random state, which can't carry the reconnect target.
- **Where:** `IntegrationOauthState`, `IntegrationOauthController`.

#### D5. Events attached from outside, fired after commit

- **Problem:** `CapitalCall` must not call integrations code, and an event must fire exactly
  once, only for committed transitions.
- **Decision:** `config.to_prepare` in the integrations pack calls
  `IntegrationEventObserver.attach!`, which adds `after_save` (stash the event key when the
  catalogue's transition test is true), `after_commit` (publish stashed keys, then clear) and
  `after_rollback` (clear) to the three models.
- **Why:**
  - `git grep -i integration app/packs/funds` stays empty.
  - Stashing on save survives a later save in the same transaction, which would otherwise
    overwrite `saved_changes` (E25).
  - Rollback never fires (E23).
- **Not chosen:**
  - Call sites in business code: they reverse the dependency and rot.
  - `after_commit` with `saved_change_to_approved?` alone: misses multi-save transactions.
  - `audited` rows: they cover only some models, store diffs, and live in a flagged-large table.
- **Where:** `IntegrationEventObserver`, `IntegrationEvents::CATALOGUE`.

#### D6. Queued entry before enqueue, plus a sweep

- **Problem:** `perform_later` after commit can fail (Redis down) or the process can die, and
  the event would vanish.
- **Decision:** `IntegrationEventPublisher` creates `IntegrationSyncRun(status: queued,
  queued_at: now, payload:)` first. Then it calls `perform_later`, rescuing enqueue errors (log
  and leave Queued). `IntegrationSweepJob` (every 5 min) requeues runs Queued more than 10
  minutes. The delivery job transitions `queued → running` with a conditional update, so a
  double enqueue delivers once (E19).
- **Why:** this is the outbox property at the scale we need, with no new infrastructure. The
  business action never fails because of integrations (X12).
- **Not chosen:**
  - A separate outbox table and relay: duplicates `integration_sync_runs`.
  - Enqueue only: loses events on Redis hiccups.
- **Where:** `IntegrationEventPublisher`, `IntegrationSyncRun`, `IntegrationSweepJob`, `IntegrationDeliveryJob`.

#### D7. One append-only activity table with stored payload

- **Problem:** admins need one history; retries must send what was true at event time.
- **Decision:** `integration_sync_runs` with `kind` (`event_delivery`, `test_message`, `pass`),
  `trigger`, `event_name`, `subject` (polymorphic, allowlisted), `payload` (JSON), counts,
  `error_message` (plain words), `error_detail` (technical, admin-hidden), `attempts`. Terminal
  rows are read-only.
- **Why:** one Activity tab and one retry machine. The "14 of 20" doesn't drift between
  attempts.
- **Not chosen:** separate deliveries and passes tables, which give two UIs and two retry
  paths. Also recomputing the payload on retry, which can change the message.
- **Where:** `IntegrationSyncRun`.

#### D8. Conditional transitions, alert once

- **Problem:** two jobs failing at once must not send two alerts.
- **Decision:** `mark_needs_reconnect!` / `mark_sync_failing!` run `where(id:, status:
  from_states).update_all(...)`. Only when it returns 1 does it call
  `IntegrationConnectionNotifier.with(record:, kind:).deliver(entity.employees.active.company_admins)`.
- **Why:** it is proven in `ZohoSignConnection#mark_needs_reauth!` and race-free without locks.
- **Not chosen:** `with_lock` and a check. That is equivalent but holds a row lock across a
  notifier call.
- **Where:** `IntegrationConnection`, `IntegrationConnectionNotifier`.

#### D9. Pass claim

- **Problem:** cron and Sync now must not run the same pull pass twice.
- **Decision:** `claim_pass!` = `where(id:).where("sync_started_at IS NULL OR sync_started_at < ?",
  30.minutes.ago).update_all(sync_started_at: now) == 1`, released in `ensure`. Losing the
  claim records a Skipped "Already running" entry (E15). Deliveries don't claim, so Slack posts
  for two events can run in parallel.
- **Why:** this is the Xero/Granola pattern. The 30-minute staleness covers a killed worker (E16).
- **Not chosen:** Sidekiq uniqueness, because the gem isn't present and it doesn't survive
  restarts the same way.
- **Where:** `IntegrationConnection#claim_pass!`, `IntegrationPassJob`.

#### D10. Matched records

- **Problem:** a pushed or pulled record must find its twin. CapHive's own writes must not
  come back as new.
- **Decision:** `integration_record_links` with `local` (polymorphic), `external_type`,
  `external_id`, `origin` (`caphive` / `external`), `fingerprint`, `last_synced_at`. There are
  two unique indexes, described in the Data model section. The model API is `find_for_local`,
  `find_for_external`, `link!`, `changed?(fingerprint)` and `ours?`.
- **Why:** it is the one place every connector needs, and it is cheap to build now.
- **Not chosen:** an `external_identifier` column per model, which allows one system only and
  needs a migration per model per system (`account_entries` is huge).
- **Where:** `IntegrationRecordLink`.

#### D11. Slack: incoming-webhook scope, rich_text, no PII

- **Problem:** the smallest Slack permission that posts to a chosen channel, with fund names
  that may contain `*`, `<`, `&`.
- **Decision:** OAuth v2 with scope `incoming-webhook`. Slack's consent page includes the
  channel picker and returns `incoming_webhook.url`, channel and team. Messages are Block Kit
  `rich_text` with `text` elements (bold style for names) and a `link` element. The top-level
  fallback `text` is escaped (`&`, `<`, `>`). Disconnect calls `auth.revoke`.
- **Why:**
  - No bot user, no channel listing, no read scopes.
  - `rich_text` text elements are not mrkdwn-parsed, so names are literal (E31).
  - The payload carries no investor data ([card ④](#④-business-events)).
- **Not chosen:**
  - `chat:write` bot plus a channel picker in CapHive: needs a broader scope and channel listing.
  - mrkdwn `section` blocks: would need fragile escaping of `*_~`.
- **Where:** `SlackProvider`, `SlackClient`, `SlackMessageBuilder`.

#### D12. Who may act

- **Problem:** connections hold long-lived third-party credentials for the whole firm.
- **Decision:** every action requires `enable_integrations` and `company_admin` in the
  record's entity. `connect?` / `reconnect?` additionally require `user.support_user_id.blank?`.
- **Why:** this is the ApiTokenPolicy M6 rule. A grant made during "Login as" outlives the
  support access and carries no impersonation trail.
- **Not chosen:** a new extended permission. That adds role admin work for little gain while
  the feature is demo-only.
- **Where:** `IntegrationConnectionPolicy`.

#### D13. A test-only fetcher

- **Problem:** passes and matched records have no production caller in this change.
- **Decision:** `features/support/integrations/test_fetcher_provider.rb` defines
  `TestFetcherProvider < IntegrationProvider` (capability `pull`) and registers it in a
  `Before('@integrations_test_fetcher')` hook through
  `IntegrationProviders.register_for_test!` (raises outside `Rails.env.test?`).
- **Why:** the contract is exercised as Salesforce and Xero will use it. Nothing fake ships.
- **Not chosen:** shipping a "Demo" connector in app code, which is dead code in production.
- **Where:** test support, `IntegrationProviders.register_for_test!`.

#### D17. One Simulators page, a tab per connector

- **Problem:** the rake tasks (D16) need a console in each region. Staff preparing a demo or
  reproducing a problem for a firm need the same controls in the app, and each new connector should
  appear there without new screens.
- **Decision:**
  - `/integration_simulators` (Profile menu › Simulators) has an **Entity id** field.
  - It shows one lazy pill tab per connector that has a `simulator_class` (`IntegrationSimulators.tabs`; Slack now).
  - Each tab lists only that entity's *simulated* connections for the connector, with:
    - **Create simulated … connection**
    - per row: **Refusal**, **Temporary failure**, **Recover**, and **Remove** (Immediate Actions modal).
  - Every action calls `IntegrationSimulation` with `execute: true` and `actor: current_user`.
  - The tab pane is redrawn by a Turbo stream, with the simulation's message as the flash.
  - A connector can supply its own tab at `app/packs/integrations/<key>/views/integration_simulators/_<key>_tab.html.erb`.
    Slack does, adding a note above the common controls. Otherwise the generic tab is used.
  - **Access (`IntegrationSimulatorPolicy`):**
    - A **company admin** of a firm with Integrations on may use it for **their own entity only**.
      The page fixes the entity (no id field) and the Integrations page header has a **Simulators**
      button. Simulated connections hold no credentials and never leave CapHive, so this also holds
      while CapHive support is signed in as that admin (changed during the build, log 8).
    - **CapHive staff acting as themselves** choose the entity: a super user any entity; a support
      user only entities with an enabled `support_client_mappings` row for them, the same rule
      `BaseScope#resolve_admin` uses.
  - Real connections are never listed, and a crafted request naming one is refused (`IntegrationSimulation` refuses non-simulated rows, and the controller also checks entity and connector).
  - GET pages only read. Every change is a POST (see the read-only GET rule, build log 7).
- **Why:**
  - It is the same service as the rake tasks, so behaviour can't diverge.
  - It reuses the support-mapping rule rather than adding a new grant.
  - Adding a connector means adding its simulator, and its tab appears automatically.
- **Not chosen:**
  - Staff only: firm admins asked to test connectors for their own firm before connecting the real system.
  - A dry-run toggle in the UI: the page only acts on simulated rows, so the rake task's dry run isn't needed.
- **Where:** `IntegrationSimulatorsController`, `IntegrationSimulatorPolicy`, `IntegrationSimulators`,
  `integration_simulators/*` views, the Slack tab partial, and the profile-menu link (policy by symbol).

#### D16. Every connector ships a simulator

- **Problem:** demos and staging need connectors working for a specific firm without a Slack,
  Salesforce or Xero account, in any environment including production demo firms. The health,
  alert and Activity paths should be exercised by real code, not mocks.
- **Decision:**
  - The contract gains `simulator_class`. Every connectable registry entry names one
    (`SlackProvider` → `SlackSimulator`). A Cucumber check fails if any is missing.
  - A simulator subclasses its connector and overrides only the members that touch the network.
    `exchange_code` returns a canned grant, `revoke` is a no-op, and `deliver_event` and
    `test_message` render the real message and store it on the run as `payload["simulated_output"]`
    instead of sending it. Later pull connectors return canned records from
    `app/packs/integrations/<connector>/simulator/*.yml`.
  - A simulated connection is an ordinary `integration_connections` row with
    `settings["simulated"] = true` and " (simulated)" in its name.
    `IntegrationConnection#connector` returns the simulator for such rows, so every other path is unchanged.
  - Rake tasks (`lib/tasks/integrations_simulate.rake`) run in any environment and are dry-run by
    default, acting only with `EXECUTE=1`:
    - `integrations:simulate:connect[provider,entity_id]`
    - `integrations:simulate:fail[connection_id,refused|transient]`
    - `integrations:simulate:recover[connection_id]`
    - `integrations:simulate:remove[connection_id]`
    - phase 3 adds `integrations:simulate:event[connection_id,event_key]`
  - Creating one records `integration.connected` with detail `"simulated" => "yes"`. The UI shows a
    grey "Simulated" badge, and Reconnect re-runs the simulator grant without leaving CapHive.
- **Why:**
  - Same code paths, so a demo proves the product.
  - No vendor credentials, so it works per region and per firm.
  - Dry-run by default matches the repo's rake conventions.
- **Not chosen:**
  - A global "demo mode" flag: hides behaviour differences, and affects every connection.
  - Stubbing HTTP (WebMock) outside tests: not available in production.
- **Where:** `IntegrationProvider#simulator_class`, `SlackSimulator`, `IntegrationConnection#connector`,
  `IntegrationSimulation` (service behind the rake tasks), `lib/tasks/integrations_simulate.rake`.

#### D15. Market data feeds are listed, not remodelled

- **Problem:** the market data feeds (ECB, NSE, BSE, AMFI, NSE F&O, corporate actions) are
  outside sources too, and admins expect to see them with the other integrations. But they have
  no account, consent or credentials, and their runs are keyed per entity × kind × provider ×
  date, which is what makes a re-run of a date idempotent.
- **Decision:**
  - `IntegrationBuiltInFeeds.for(entity)` derives the rows from `MarketDataSetting` (entity row)
    and the entity's market data flags, using the same rules as `FxFeedJob` / `PriceFeedJob`.
  - Each row gets its latest `MarketDataRun` (two queries for all rows).
  - Rendered in a **Built-in data feeds** section on the index, with a link to the existing Market
    Data settings page.
  - The index policy allows the page for `enable_integrations` **or** any market data flag.
    Connection parts still require `enable_integrations`.
- **Why:**
  - One place for admins and for the demo.
  - Zero change to the market data pack, its jobs, settings or `MarketDataOpsNotifier`.
  - The integrations pack already depends on `funds`, so reading its models doesn't reverse any dependency.
- **Not chosen:**
  - Remodel feeds as `IntegrationConnection` rows: fake credentials and health, and it loses the
    per-date run key.
  - Merge `market_data_runs` into `integration_sync_runs`: different keys and alert semantics. Revisit when the first paid data vendor arrives.
- **Paid vendors:** Bloomberg, LSEG/Refinitiv, Morningstar and API-keyed FX sources *are* real
  connections (licence, credentials, lapse). Each would be a `pull` connector whose pass writes
  market rows through the same store `MarketDataFeedRunner` uses, and would then appear under
  Connections.
- **Where:** `IntegrationBuiltInFeeds` (new, ⑧), `_built_in_feeds` partial, `IntegrationConnectionPolicy#index?`.

#### D14. Slack investor details are an opt-in looked up by the connector

- **Problem:** fund ops want "Rhea Family Trust paid INR 1,25,00,000" in their private channel.
  A wider channel must not get it by accident.
- **Decision:**
  - `settings["include_investor_details"]` per connection, default false.
  - It is changed only through `PATCH /integration_connections/:id/investor_details` (policy
    `configure_investor_details?` = company admin, not impersonated), after a confirmation modal.
  - When on, `SlackProvider#deliver_event` for `capital_remittance.paid` loads the remittance by
    the payload's `trigger` id through `connection.entity`, reading only the investor name,
    collected amount and currency, then builds the detailed sentence.
  - Each change records `integration.investor_details_on` / `_off` security events.
- **Why:**
  - The shared payload stays PII-free, so E30 and every other subscriber are unaffected.
  - The data is read at delivery time with the connector's own declared fields, the same path
    CRM connectors use.
  - The choice is per channel, so a private channel and a wide one can differ.
- **Not chosen:**
  - Putting names in the payload behind a flag: every subscriber would then hold PII in
    `integration_sync_runs.payload`.
  - An entity-wide switch: too coarse, since channels differ.
- **Where:** `IntegrationConnectionsController#investor_details`, `IntegrationConnectionPolicy`,
  `SlackProvider`, `SlackMessageBuilder`, `SecurityEventCatalogue`.

**FAQ**

| Question | Answer |
|---|---|
| Why JSON for `subscribed_events`, not a join table? | ≤ 3 events and ≤ 20 connections per entity. Filtering in Ruby after one indexed query is simpler, and the test DB (sqlite) and MySQL agree on it. |
| Why not Rails `ActiveSupport::Notifications` for events? | They are synchronous and in-process with no durability. We still need D6's queued entry. |
| Why is Slack "Needs reconnecting" on 404 `no_service` rather than transient? | Slack returns it when the app or webhook is removed. Retrying never helps. |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Catalogue

The fixed list of connectors, and the contract each implements.

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationProviders::REGISTRY`, coming-soon entries, `IntegrationProvider` contract | region credentials (`Rails.application.credentials.integrations`) | provider instances, `available_for(entity)` |

**The adapter contract** (each connector implements what its capabilities need):

| Member | Needed for | Returns | Slack |
|---|---|---|---|
| `key`, `label`, `description` | all | strings | `"slack"`, "Slack", "Post events to a channel" |
| `capabilities` | all | subset of `[:push_events, :pull]` | `[:push_events]` |
| `supported_events` | push_events | event keys | all 3 |
| `owner_types` | all | `["Entity"]`, `["Fund"]`, `["Investor"]` | `["Entity"]` |
| `configured?` | all | client id/secret present for region | from credentials |
| `authorize_url(state:, redirect_uri:)` | oauth2 | URL | `slack.com/oauth/v2/authorize?scope=incoming-webhook…` |
| `exchange_code(code:, redirect_uri:)` | oauth2 | `IntegrationProvider::Grant` | `oauth.v2.access` |
| `refresh(connection)` | expiring tokens | `Grant` | not needed (Slack tokens don't expire without rotation) |
| `revoke(connection)` | all | true / raises | `auth.revoke` |
| `deliver_event(connection, payload)` | push_events | true / raises | POST webhook |
| `test_message(connection)` | push_events | true / raises | POST webhook |
| `sync_pass(connection, run)` | pull | `{read:, written:, skipped:, failed:}` | n/a |
| `pass_interval` | pull | duration | n/a |
| errors | all | raise `IntegrationProvider::Refused(message)` or `Transient(message, retry_after:)` | mapping in [card ⑥](#⑥-connector-slack) |

`Grant` = `{credentials: Hash, expires_at:, external_account_id:, external_account_name:, name:, settings: Hash}`. `settings` always carries `granted_scopes` (the scopes the provider actually granted), so later changes can tell whether a connection has the permissions they need (slack-capture relies on this).

```mermaid
flowchart TD
    K["provider key from URL<br/>or stored row"] --> F{"in REGISTRY?"}
    F -- "no" --> N["Unknown, so 404"]
    F -- "yes" --> CS{"coming soon?"}
    CS -- "yes" --> CSN["card only,<br/>no Connect"]
    CS -- "no" --> CFG{"configured?<br/>(region creds)"}
    CFG -- "no" --> CSN
    CFG -- "yes" --> OK["offer Connect"]
```

**Worked examples:** H1, E9, X7 ([business-rules § 1–2](business-rules.md#1-connections-and-health--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Where does an API-key connector (Affinity) fit? | Add `auth_kind` `:api_key` and a `verify(credentials)` member when the first one is built. The connection model already stores any credentials hash. |
| Why are coming-soon entries in the registry at all? | The demo shows the roadmap. They are label-only and can't be connected. |

### ② Connect

Starts sign-in and finishes it, for new connections and reconnects.

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationOauthController#start`, `#callback`; `IntegrationOauthState` | provider from ①; `code`, `state`, `error` from the provider | a new or reconnected `IntegrationConnection`; security event |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `POST /integrations/:provider/connect` (`connection_id` optional) | `start` | authorize `connect?` / `reconnect?`; issue state; redirect to `authorize_url` | 303 to provider (`allow_other_host`, provider host only) |
| `GET /integrations/oauth/:provider/callback` | `callback` | consume state; on `error` show cancelled; exchange code; create or reconnect | redirect to the index or connection with a flash |

```mermaid
sequenceDiagram
    actor M as Meera
    participant OC as IntegrationOauthController
    participant ST as IntegrationOauthState
    participant P as SlackProvider
    participant S as Slack
    participant C as IntegrationConnection
    M->>OC: POST connect (slack)
    OC->>ST: issue(user, entity, slack)
    ST-->>OC: signed state, nonce in session
    OC-->>M: redirect to authorize_url
    M->>S: allow, pick the fund-ops channel
    S-->>M: redirect to callback?code&state
    M->>OC: GET callback
    OC->>ST: consume(state, current_user)
    alt invalid, expired, replayed or foreign
        OC-->>M: "That connection link has expired…"
    else valid
        OC->>P: exchange_code(code)
        P->>S: oauth.v2.access
        S-->>P: token, webhook, team, channel
        P-->>OC: Grant
        OC->>C: create (or reconnect! when connection_id)
        OC-->>M: Slack connected to fund-ops
    end
```

- The `redirect_uri` is built from the request's configured host (`Entity#safe_sub_domain` plus
  the region's app host), never from the `Host` header. It must equal the URI registered with
  Slack.
- `error=access_denied` → "Connection cancelled. Nothing was saved." (E1). This is checked
  *after* the state is consumed.
- `Refused` from `exchange_code` → "Slack didn't accept the sign-in. Please click Connect again." (X1).

**Worked examples:** H2, H3, H6, E1–E4, E10, X1, X6 ([business-rules § 1–2](business-rules.md#1-connections-and-health--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why a session nonce when the state is already signed? | The signature proves we made it; the nonce makes it single-use and bound to the browser session. |
| Can the callback be hit by another firm's user? | They fail `user_id` and `entity_id` in the state (E4). The callback also requires sign-in. |

### ③ Connection

The record at the centre: who owns it, what access it holds, its health, what it subscribes to.

| Owns | Reads / receives | Produces |
|---|---|---|
| `integration_connections`; status transitions; claim; `access_token!`; `IntegrationConnectionPolicy` | `Grant` from ②; `Refused` / `Transient` / success from ⑤ | deliverable connections; alerts via ⑧ |

**Component responsibilities**

| Method | Transaction / lock | Idempotent? | Notes |
|---|---|---|---|
| `create_from_grant!(entity, owner, provider, grant, user)` | single insert | n/a | records `connection.connected` security event |
| `reconnect!(grant, user)` | `with_lock` | yes | replaces credentials, status `connected`, clears failures |
| `pause!(user)` / `resume!(user)` | conditional update | yes | |
| `disconnect!(user)` | revoke **before**, outside any transaction; then one update wiping `credentials` | yes | revoke errors logged, not raised (E5) |
| `mark_needs_reconnect!(reason)` | conditional update → alert if 1 | yes | |
| `record_failure!(reason)` | sets `first_failed_at` if nil; `mark_sync_failing!` if older than 24h | yes | |
| `record_success!` | `update_columns(last_success_at:, first_failed_at: nil, last_error: nil)`; `sync_failing → connected` conditional | yes | silent (E8) |
| `access_token!` | when `token_expires_at` < 5 min ahead: `with_lock`, re-check, `provider.refresh` | yes | prevents two refreshes rotating the token |
| `claim_pass!` / `release_pass!` | conditional update | yes | D9 |

**Policy** (entity scoping: `Scope` resolves `where(entity_id: user.entity_id)`; records always
loaded through `policy_scope`)

| Role | index / show / events / test / sync now / pause / resume / disconnect | connect / reconnect / investor details on-off |
|---|---|---|
| Company admin, entity has `enable_integrations` | ✓ | ✓ |
| Same, while support is signed in as them | ✓ | ✗ (X6, X17) |
| Employee without company_admin | ✗ (X4) | ✗ |
| Any user, entity without the flag | ✗ (X3) | ✗ |
| Other entity's admin | ✗ (X5, not found via scope) | ✗ |

```mermaid
flowchart TD
    U["user, record"] --> F{"user.entity has<br/>enable_integrations?"}
    F -- "no" --> D["refuse"]
    F -- "yes" --> A{"company_admin?"}
    A -- "no" --> D
    A -- "yes" --> E{"record.entity_id ==<br/>user.entity_id?"}
    E -- "no" --> D
    E -- "yes" --> Q{"connect or<br/>reconnect?"}
    Q -- "no" --> OK["allow"]
    Q -- "yes, or investor<br/>details" --> S{"support_user_id<br/>blank?"}
    S -- "no" --> D
    S -- "yes" --> OK
```

**Worked examples:** H4–H6, E5–E8, E10, E11, X2–X6.

**FAQ**

| Question | Answer |
|---|---|
| Why keep Disconnected rows? | The Activity history references them, and audit asks "what was connected when". Credentials are wiped. |
| Group companies? | `ApplicationPolicy#belongs_to_entity?` allows parents to see children elsewhere. Here we require an exact `entity_id` match. Firm credentials are not shared across a group. |

### ④ Business events

Fires the three events once per committed transition, and builds the payload.

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationEvents::CATALOGUE`, `IntegrationEventObserver`, `IntegrationEventPublisher`, `IntegrationEventPayload` | model callbacks on `CapitalCall`, `CapitalRemittance`, `CapitalDistribution` | queued or skipped `IntegrationSyncRun`s, and jobs |

**Catalogue** (code)

| Key | Model | Transition test (in `after_save`) | Payload builder |
|---|---|---|---|
| `capital_call.approved` | `CapitalCall` | `saved_change_to_approved?(from: false, to: true)` | call name, fund name + currency, `call_amount`, `due_date`, URL |
| `capital_remittance.paid` | `CapitalRemittance` | `saved_change_to_status?` and `status == "Paid"` | call name, fund, `paid_count`, `total_count`, URL to the call |
| `capital_distribution.approved` | `CapitalDistribution` | `saved_change_to_approved?(from: false, to: true)` | `title`, fund, `gross_amount`, URL |

```mermaid
flowchart TD
    P["publish(key, record)"] --> F{"record.entity has<br/>enable_integrations?"}
    F -- "no" --> X["return (E12, E28)"]
    F -- "yes" --> L["connections of entity,<br/>status in connected,<br/>sync_failing, paused<br/>(one query)"]
    L --> S{"any subscribed_to?(key)<br/>and provider supports?"}
    S -- "no" --> X2["return, nothing written (E26)"]
    S -- "yes" --> B["build payload once"]
    B --> E{"each subscriber:<br/>paused?"}
    E -- "yes" --> SK["run skipped 'Paused' (E27)"]
    E -- "no" --> Q["run queued, then perform_later<br/>(rescue enqueue error: X12)"]
```

- **Payload** (stored on each run): `{event, occurred_at, entity_id, fund: {id, name, currency},
  subject: {type, id, name}, trigger: {type, id}, figures: {...}, url}`. `trigger` is the record
  that changed (for `capital_remittance.paid`, the remittance), as ids only. There are no investor fields at all. The
  remittance event names the *call*, not the remittance's investor (E30).
- **Record-syncing connectors** (Salesforce, Dynamics, HubSpot) need investor-level data. They
  get it by loading the subject record themselves inside `deliver_event`, through the
  connection's entity and their own declared field list. The shared payload never carries it,
  so a Slack channel can never receive investor data by accident.
- `paid_count` / `total_count` come from two `count` queries on `capital_remittances` for the
  call (`capital_call_id` index), run once per event, not per subscriber.
- URLs are built with the entity's `safe_sub_domain` and route helpers.
- The observer's `after_commit` work is wrapped: any error is logged and reported, and never
  re-raised into the business action.

**Worked examples:** H10–H13, E12, E22–E30, X12, X13 ([business-rules § 4](business-rules.md#4-business-events--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why does remittance "Paid" count include remittances that are Overpaid? | It doesn't: `status == "Paid"` only. That matches the existing status column. |
| What about bulk approvals via import? | They save each record, so each fires. Bulk imports that use `update_all` skip callbacks and fire nothing, which is acceptable for this demo scope and listed as a risk. |

### ⑤ Activity log and passes

Records and runs every exchange; retries transient failures; requeues stragglers; starts due passes.

| Owns | Reads / receives | Produces |
|---|---|---|
| `integration_sync_runs`; `IntegrationDeliveryJob`, `IntegrationPassJob`, `IntegrationSweepJob` | queued runs from ④ and ⑧; connectors from ① | terminal runs; success/failure calls on ③ |

**Jobs**

| Job | Queue | Trigger | Retry | Idempotency |
|---|---|---|---|---|
| `IntegrationDeliveryJob(run_id)` | `:low` | publisher, test button, sweep | `Transient` → `retry_on` waits 1, 2, 5, 10, 15 min (≈33 min), honouring `retry_after`; then `fail!("<Label> was unavailable")` + `record_failure!` | `queued→running` conditional update; terminal runs are no-ops |
| `IntegrationPassJob(connection_id, trigger, user_id)` | `:low` | sweep (due), Sync now | as above | `claim_pass!`; lost claim → skipped run |
| `IntegrationSweepJob` | `:low` | sidekiq-cron every 5 min | none | requeue Queued > 10 min; enqueue due passes; `mark_sync_failing!` where `first_failed_at` < 24h ago |

```mermaid
sequenceDiagram
    participant J as IntegrationDeliveryJob
    participant R as IntegrationSyncRun
    participant C as IntegrationConnection
    participant P as Provider
    J->>R: start! (queued to running, conditional)
    alt not deliverable now
        J->>R: skip!("Paused" / "Not connected")
    else deliverable
        J->>P: deliver_event(connection, payload)
        alt ok
            J->>R: succeed!
            J->>C: record_success!
        else Refused
            J->>R: fail!(message)
            J->>C: mark_needs_reconnect!
        else Transient, attempts left
            J->>R: attempts += 1, stays running
            J-->>J: retry_on with wait
        else Transient, exhausted
            J->>R: fail!("Slack was unavailable")
            J->>C: record_failure!
        end
    end
```

- On retry the job finds the run already `running` (its own claim) and continues. The
  conditional start accepts `queued`, or `running` with the same job id (`provider_job_id`).
- A pass run is created `running` directly by `IntegrationPassJob` after it wins the claim.
- Due test (pull connectors only): `last_pass_started_at` is nil or older than `provider.pass_interval`.

**Worked examples:** H7–H9, E13–E20, X8–X11 ([business-rules § 3](business-rules.md#3-activity-passes-and-matched-records--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why does the sweep set Sync failing instead of the job? | A connection with no new events would otherwise never cross 24h. The sweep is the clock. |
| Will the table grow forever? | Slack volume is events × channels: small. A retention job is listed as a risk for pull connectors. |

### ⑥ Connector (Slack)

The first concrete connector.

| Owns | Reads / receives | Produces |
|---|---|---|
| `SlackProvider`, `SlackClient` (Faraday, 5 s open / 10 s read), `SlackMessageBuilder` | payloads from ⑤; credentials from ③ | HTTP calls to Slack; `Refused` / `Transient` |

**Slack answer → classification**

| Slack answer | Class | User-facing message |
|---|---|---|
| 200 `ok` | success | — |
| 403 `invalid_token`, `action_prohibited`; 404 `no_service`, `channel_not_found`; 410 `channel_is_archived`; OAuth `invalid_code`, `invalid_auth`, `token_revoked` | Refused | "Slack refused CapHive's access" |
| 429 (`Retry-After`) | Transient (retry_after) | — (retried) |
| 5xx, timeout, connection error | Transient | after exhaustion: "Slack was unavailable" |
| other 4xx (`invalid_payload`) | Refused-not-auth → run failed, connection **unchanged** | "Slack rejected the message" (logged as error: a bug on our side) |

**Investor details opt-in** (D14): for `capital_remittance.paid` only, when
`settings["include_investor_details"]` is true, the provider loads
`connection.entity.capital_remittances.includes(:investor).find(payload.trigger.id)`. It reads
the investor's name and the remittance's collected amount, and the builder emits "**<investor>**
paid <currency> <amount> in full on **<call>** (<fund>): n of m investors paid." If the
remittance is gone (deleted since), the fund-level message is sent instead. Settings changes go
through `#investor_details` (route in card ⑧) and are audited.

**Message** (from `SlackMessageBuilder`): one `rich_text` block: text elements, with call and
fund names `style: {bold: true}`, then a `link` element "Open in CapHive". The fallback `text` is
the same sentence with `&`, `<`, `>` escaped. Dates use `I18n.l(date, format: :email, locale:
:en)`. Amounts use `CurrencyHelper#money_to_currency` with the fund currency.

**Worked examples:** H14–H18, E31–E33, E36–E38, X14–X17 ([business-rules § 5](business-rules.md#5-slack-messages--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why not use the `xoxb` token to post? | The `incoming-webhook` scope's token can't call `chat.postMessage` to arbitrary channels. The webhook URL is the posting credential, and the token is kept only for `auth.revoke`. |
| Why is `invalid_payload` not "Needs reconnecting"? | It is our bug, not lost access. Reconnecting wouldn't help. |

### ⑦ Matched records

| Owns | Reads / receives | Produces |
|---|---|---|
| `integration_record_links` and its API | calls from connectors inside passes or pushes | link rows; skip / update / create decisions |

| Call | Behaviour |
|---|---|
| `find_for_local(connection, record, external_type)` | scoped by `integration_connection_id` (so by entity) |
| `find_for_external(connection, external_type, external_id)` | same scope (E21) |
| `link!(connection, record, external_type:, external_id:, origin:, fingerprint:)` | insert; unique violation → `IntegrationRecordLink::Conflict` → connector counts failed with the conflict message (X10) |
| `#changed?(fingerprint)` | `self.fingerprint != fingerprint` (E17) |
| `#ours?` | `origin == "caphive"` (E18) |
| `#touch_sync!(fingerprint)` | update fingerprint + `last_synced_at` |
| `.fingerprint(hash)` | SHA-256 of canonical JSON (sorted keys) |

**Worked examples:** H9, E17, E18, E21, X10.

**FAQ**

| Question | Answer |
|---|---|
| What when the CapHive record is deleted (paranoid)? | The link stays and points to a soft-deleted record. Connectors decide what to do. Nothing in this change deletes links except a hard-deleted connection. |

### ⑧ Screens and alerts

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationConnectionsController` (index, show, update, pause, resume, destroy, test_message, sync_now, activity); views; `IntegrationConnectionNotifier`; `EntityMailer#integration_needs_reconnect`, `#integration_sync_failing`; 3 `SecurityEventCatalogue` kinds; company-menu link | connections, runs | pages, turbo streams, alerts |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `GET /integration_connections` | index | table + catalogue cards + stats | HTML |
| `GET /integration_connections/:id` | show | header, banner, lazy tabs | HTML |
| `GET /integration_connections/:id/activity` | activity | runs paged 25 | turbo frame |
| `PATCH /integration_connections/:id` | update | `subscribed_events` ∩ provider-supported | stream (Events frame + flash) |
| `POST /integration_connections/:id/pause` / `resume` | pause / resume | | stream (row or header + banner) |
| `DELETE /integration_connections/:id` | destroy | `disconnect!` | stream / redirect |
| `PATCH /integration_connections/:id/investor_details` | investor_details | `configure_investor_details?`; sets `include_investor_details` + who/when in `settings`; security event | stream (Events frame + flash) |
| `POST /integration_connections/:id/test_message` | test_message | creates a `test_message` run and runs it **inline** (one HTTP call, 10 s cap) so the flash reports the result | stream (flash) |
| `POST /integration_connections/:id/sync_now` | sync_now | pull only; enqueue pass | stream (flash "Sync started") |

**Secondary journey: reconnect from the alert**

| Step | The user… | They see |
|---|---|---|
| 1 | clicks the alert email link | the connection page with the red banner |
| 2 | clicks Reconnect | Slack consent |
| 3 | allows | back on the page: green badge, flash "Slack connected to #fund-ops" |

**Built-in data feeds** (D15)

| Feed row | Shown when | Status from latest `market_data_runs` row |
|---|---|---|
| `<FX provider> · FX rates` (ECB) | `enable_market_rates`, setting `fx_feed_enabled`, provider in `fx_providers` | kind `fx` |
| `<NSE/BSE/AMFI> · Prices` | `enable_market_prices`, `price_feed_enabled`, provider in `price_providers` | kind `prices` |
| `NSE · F&O` | `nse_fo` in `price_providers` and `enable_derivatives` | kind `fno` |
| `NSE · Corporate actions` | `nse` in `price_providers` | kind `corp_actions` |

| Run status | Badge | Detail |
|---|---|---|
| none | Not run yet (grey outline) | — |
| `running` | Running (grey) | — |
| `ok` | Healthy (green) | "<loaded> loaded" |
| `partial` | Partial (amber) | "<n> missing" |
| `empty` | No data (amber) | "nothing loaded" |
| `failed` | Failed (red) | "provider unavailable" (never the raw `error_message`, which can hold URLs) |

- Schedule text comes from a constant per kind: "Weekdays, after ECB publishes (~16:00 CET)" or
  "Weekdays, after exchange close (~19:00 IST)".
- The only action is **Settings**, linking to `market_data_settings_path` and shown when
  `MarketDataSettingPolicy#show?`.

**Worked examples:** H1, H4, H5, H7, H13, H17, X2, E6, E7, H19, E39–E43, X18.

**FAQ**

| Question | Answer |
|---|---|
| Why run the test message inline? | The admin is waiting for "did it work?". It's one small call with a 10 s timeout, and it is still logged as a run. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Catalogue {
        class IntegrationProviders {
            <<Service>>
            +all()$
            +fetch(key)$
            +available_for(entity)$
            +register_for_test!(key, klass)$
        }
        class IntegrationProvider {
            <<Service>>
            +key()
            +capabilities()
            +supported_events()
            +owner_types()
            +configured?()
            +authorize_url(state, redirect_uri)
            +exchange_code(code, redirect_uri) Grant
            +refresh(connection) Grant
            +revoke(connection)
            +deliver_event(connection, payload)
            +test_message(connection)
            +sync_pass(connection, run) Hash
            +pass_interval()
        }
    }
    namespace Connect {
        class IntegrationOauthController {
            <<Controller>>
            +start()
            +callback()
        }
        class IntegrationOauthState {
            <<Service>>
            +issue(session, user, entity, provider, connection)$
            +consume(session, token, user)$ Hash
        }
    }
    namespace Connections {
        class IntegrationConnection {
            <<Model>>
            +create_from_grant!(entity, owner, provider, grant, user)$
            +reconnect!(grant, user)
            +pause!(user)
            +resume!(user)
            +disconnect!(user)
            +mark_needs_reconnect!(reason) bool
            +mark_sync_failing!() bool
            +record_success!()
            +record_failure!(reason)
            +access_token!()
            +claim_pass!() bool
            +release_pass!()
            +deliverable?()
            +subscribed_to?(key)
            +provider()
        }
        class IntegrationConnectionPolicy {
            <<Policy>>
            +index?()
            +show?()
            +update?()
            +pause?()
            +resume?()
            +destroy?()
            +test_message?()
            +sync_now?()
            +connect?()
            +reconnect?()
        }
        class IntegrationConnectionsController {
            <<Controller>>
            +index()
            +show()
            +activity()
            +update()
            +pause()
            +resume()
            +destroy()
            +test_message()
            +sync_now()
        }
        class IntegrationConnectionNotifier {
            <<Notifier>>
        }
    }
    namespace Events {
        class IntegrationEvents {
            <<Service>>
            +CATALOGUE$
            +fetch(key)$
        }
        class IntegrationEventObserver {
            <<Service>>
            +attach!()$
        }
        class IntegrationEventPublisher {
            <<Service>>
            +call(key, record)$
        }
        class IntegrationEventPayload {
            <<Service>>
            +call(key, record)$ Hash
        }
    }
    namespace Activity {
        class IntegrationSyncRun {
            <<Model>>
            +start!(job_id) bool
            +succeed!(counts)
            +fail!(message, detail)
            +skip!(reason)
            +display_status()
        }
        class IntegrationDeliveryJob {
            <<Job>>
            +perform(run_id)
        }
        class IntegrationPassJob {
            <<Job>>
            +perform(connection_id, trigger, user_id)
        }
        class IntegrationSweepJob {
            <<Job>>
            +perform()
        }
        class IntegrationRecordLink {
            <<Model>>
            +find_for_local(connection, record, type)$
            +find_for_external(connection, type, id)$
            +link!(connection, record, attrs)$
            +fingerprint(hash)$
            +changed?(fp)
            +ours?()
            +touch_sync!(fp)
        }
    }
    namespace Slack {
        class SlackProvider {
            <<Service>>
        }
        class SlackClient {
            <<Service>>
            +oauth_access(code, redirect_uri)
            +revoke(token)
            +post_webhook(url, body)
        }
        class SlackMessageBuilder {
            <<Service>>
            +call(payload)$ Hash
            +test_message()$ Hash
        }
    }
    IntegrationProvider <|-- SlackProvider
    SlackProvider --> SlackClient
    SlackProvider --> SlackMessageBuilder
    IntegrationOauthController --> IntegrationOauthState
    IntegrationOauthController --> IntegrationProviders
    IntegrationOauthController --> IntegrationConnection
    IntegrationEventObserver --> IntegrationEventPublisher
    IntegrationEventPublisher --> IntegrationEventPayload
    IntegrationEventPublisher --> IntegrationSyncRun
    IntegrationDeliveryJob --> IntegrationSyncRun
    IntegrationDeliveryJob --> IntegrationConnection
    IntegrationPassJob --> IntegrationConnection
    IntegrationConnection --> IntegrationConnectionNotifier
    IntegrationConnection --> IntegrationProviders
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ integration_connections : "has"
    users ||--o{ integration_connections : "connected_by"
    integration_connections ||--o{ integration_sync_runs : "logs"
    integration_connections ||--o{ integration_record_links : "remembers"
    entities {
        bigint id PK
        bigint permissions "NEW bit enable_integrations"
    }
    integration_connections {
        bigint id PK
        bigint entity_id FK
        string owner_type
        bigint owner_id
        string provider
        string name
        string external_account_id
        string external_account_name
        string status
        text credentials "encrypted JSON"
        datetime token_expires_at
        json settings
        json subscribed_events
        bigint connected_by_id FK
        datetime connected_at
        bigint paused_by_id FK
        datetime paused_at
        bigint disconnected_by_id FK
        datetime disconnected_at
        datetime last_success_at
        datetime first_failed_at
        string last_error
        datetime sync_started_at
        datetime last_pass_started_at
    }
    integration_sync_runs {
        bigint id PK
        bigint entity_id FK
        bigint integration_connection_id FK
        string kind
        string trigger
        string event_name
        string subject_type
        bigint subject_id
        string status
        json payload
        integer attempts
        integer read_count
        integer written_count
        integer skipped_count
        integer failed_count
        string error_message
        text error_detail
        string job_id
        bigint created_by_id FK
        datetime queued_at
        datetime started_at
        datetime finished_at
    }
    integration_record_links {
        bigint id PK
        bigint entity_id FK
        bigint integration_connection_id FK
        string local_type
        bigint local_id
        string external_type
        string external_id
        string origin
        string fingerprint
        datetime last_synced_at
    }
```

**Indexes:** `integration_connections [entity_id, status]`, `[status, provider]`,
`[owner_type, owner_id]`, FK indexes on the three user columns.
`integration_sync_runs [integration_connection_id, id]`, `[status, queued_at]`, `[entity_id]`,
`[subject_type, subject_id]`. `integration_record_links` unique `[integration_connection_id,
local_type, local_id, external_type]`, unique `[integration_connection_id, external_type,
external_id]`, `[entity_id]`.

**Schema changes**

**`integration_connections`** (new): one row per firm ↔ external account, for every connector.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, FK, not null | Tenant scope for every query |
| `owner_type`, `owner_id` | Added, polymorphic | Entity-level now; Fund / portco Investor for Xero |
| `provider` | Added, string | Registry key; selects the connector |
| `name` | Added | "Slack · #fund-ops", shown everywhere |
| `external_account_id`, `external_account_name` | Added | Slack team+channel id / workspace name; Xero tenant later |
| `status` | Added, default `connected` | Health lifecycle |
| `credentials` | Added, encrypted text (JSON) | Tokens, webhook URL. Secret |
| `token_expires_at` | Added | Drives `access_token!` refresh for expiring tokens |
| `settings` | Added, JSON | Non-secret connector config (channel id, instance URL) |
| `subscribed_events` | Added, JSON array, default `[]` | Subscriptions |
| `connected_by_id`, `connected_at` | Added | Who/when, shown on the page and audited |
| `paused_by_id`, `paused_at` | Added | Banner "Paused by … on …" |
| `disconnected_by_id`, `disconnected_at` | Added | History after Disconnect |
| `last_success_at`, `first_failed_at`, `last_error` | Added | Health and the 24h rule; "Last activity" |
| `sync_started_at` | Added | Pass claim (D9) |
| `last_pass_started_at` | Added | Due test for pull connectors |
| `[entity_id, status]` | New index | Publisher's one query; index page |
| `[status, provider]` | New index | Sweep: due pull connections, 24h failing |
| `[owner_type, owner_id]` | New index | Fund/portco owner lookups (Xero) |

**`integration_sync_runs`** (new): the activity log.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, FK | Tenant scope |
| `integration_connection_id` | Added, FK | Owning connection |
| `kind` | Added | `event_delivery` / `test_message` / `pass` |
| `trigger` | Added | `event` / `manual` / `schedule` |
| `event_name` | Added, nullable | Event key for deliveries |
| `subject_type`, `subject_id` | Added, nullable | The call / distribution the event was about (link in Detail) |
| `status` | Added | Run lifecycle |
| `payload` | Added, JSON | Event-time payload reused by retries (D7) |
| `attempts` | Added, default 0 | Shown on retries; E20/E32 |
| `read_count`, `written_count`, `skipped_count`, `failed_count` | Added, default 0 | Pass results |
| `error_message` | Added | Plain-words reason shown to admins |
| `error_detail` | Added, text | Technical detail for support (filtered, no secrets) |
| `job_id` | Added | Lets the retrying job re-enter its own `running` row |
| `created_by_id` | Added, FK nullable | Who clicked Test / Sync now |
| `queued_at`, `started_at`, `finished_at` | Added | Sweep and display |
| `[integration_connection_id, id]` | New index | Activity tab, newest first |
| `[status, queued_at]` | New index | Sweep requeue |
| `[subject_type, subject_id]` | New index | "What was sent about this call" (support) |

**`integration_record_links`** (new): matched records.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, FK | Tenant scope |
| `integration_connection_id` | Added, FK | Links are per connection |
| `local_type`, `local_id` | Added | The CapHive record |
| `external_type`, `external_id` | Added | The twin |
| `origin` | Added | `caphive` / `external`, for echo suppression |
| `fingerprint` | Added, 64 chars | Change detection |
| `last_synced_at` | Added | Display and debugging |
| unique `[connection, local_type, local_id, external_type]` | New | One twin per local record per kind |
| unique `[connection, external_type, external_id]` | New | One local record per twin |

**Changes to existing models:**
- `EntityEnabled`: `enable_integrations` appended as the **last** `permissions` flag, after
  `enable_fund_ledger`. **Flagged for approval** (shared bitfield).
- `CapitalCall`, `CapitalRemittance`, `CapitalDistribution`: **no source change**. Callbacks
  are attached by `IntegrationEventObserver.attach!` from the integrations pack.
- `SecurityEventCatalogue`: three kinds added.
- `EntityMailer`: two methods added.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `provider.authorize_url(state:, redirect_uri:)`, `exchange_code(code:, redirect_uri:)` → `Grant` | ② calls ①; ① never touches the session |
| ② → ③ | `IntegrationConnection.create_from_grant!` / `#reconnect!(grant, user)` | ② only after `IntegrationOauthState.consume` succeeds |
| ④ → ③ | one query: entity's connections in `connected/sync_failing/paused`; `subscribed_to?(key)` | ④ reads ③, never writes it |
| ③ → ⑤ | `IntegrationSyncRun` row `queued` with payload, then `IntegrationDeliveryJob.perform_later(run.id)` | row always before the job |
| ⑤ → ⑥ | `deliver_event(connection, payload)` / `test_message` / `sync_pass(connection, run)` | ⑥ raises `Refused` / `Transient`; never touches ③ status |
| ⑥ → ③ | via ⑤: `record_success!`, `mark_needs_reconnect!`, `record_failure!` | only ⑤ changes health |
| ⑥ → ⑦ | `IntegrationRecordLink` class API | scoped by the connection passed in |
| ③ → ⑧ | `status`, timestamps, runs | ⑧ reads; actions go through policy then ③ methods |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "{Entity}'s {System} connection needs to be reconnected" | `mark_needs_reconnect!` returns 1 | `entity.employees.active.company_admins` | email (`EntityMailer#integration_needs_reconnect`) + bell | No (internal alert) | On, whenever the flag is on | Yes: conditional transition (D8) |
| "{Entity}'s {System} connection has been failing since {date}" | `mark_sync_failing!` returns 1 (sweep) | same | email (`#integration_sync_failing`) + bell | No | On | Yes: conditional transition |
| Slack messages | subscribed events | the chosen Slack channel (not CapHive users) | Slack | Investor names and amounts in the payment message: per-connection opt-in (D14); text otherwise fixed | Off until events are ticked; investor details off | Yes: one run per event per connection; `queued→running` conditional |
| Investors | — | — | — | — | — | **None.** This change sends nothing to investors or advisors. Slack messages are internal-channel only and carry no investor data. |

- Dates in the two emails render through `EmailDateLocalization` (`Nov 21, 2026`); the bell
  text uses `I18n.l(date, format: :email, locale: :en)`.
- Recovery (back to Connected), pause, resume and disconnect send no notification. Disconnect
  and connect appear on Security Events.

### Cross-cutting concerns

#### Transactions and queries

- Connect: one insert. Revoke at Disconnect happens before the update and outside any
  transaction. No HTTP call ever runs inside a transaction.
- Publisher: runs in `after_commit`, so it is outside the business transaction. It makes one
  query for connections, at most 2 counts for the remittance event, and one insert per
  subscriber.
- Delivery job: conditional update (start), HTTP, conditional update (finish). There is no
  long transaction.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Refused | company admins | `IntegrationConnectionNotifier` (once) | run failed with a plain message |
| Transient > 24h | company admins | notifier (once, from the sweep) | |
| `invalid_payload` / unexpected 4xx | engineering | `ExceptionNotifier` / error log with run id | run failed; connection unchanged |
| Observer/publisher error | engineering | error log + exception notification | business action unaffected |
| Enqueue failed | nobody (self-healing) | warn log | sweep requeues |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New domain pack `app/packs/integrations` (`package.yml` depends on `core`, `funds`); `connections/` and `slack/` sub-folders; nothing in `funds`/`core` depends on it | `packs-rails` `enforce_dependencies` | all boxes |
| 2 | Thin controllers, skinny models | Controllers authorize and call model/service methods; publisher, payload, state and Slack are `.call` services | `ZohoSignConnectionsController` | ②⑧ |
| 3 | Single responsibility, deep modules | Connector contract is the one seam; each box has one job | `ZohoSignClient` | ①⑥ |
| 4 | Reuse before you add | Conditional transition + notifier (`ZohoSignConnection`), `BaseNotifier`, `EntityMailer`, `SecurityEvents.record`, `ApiTokenPolicy` M6 rule, `money_to_currency`, `EmailDateLocalization`, `.ios-toggle`, "Immediate Actions" modal. **Flag:** `EntityEnabled` gains a bit | listed | ③④⑥⑧ |
| 5 | Configuration as data | Subscriptions and connections are data; the catalogue is deliberately code (security) | — | ③ |
| 6 | Explicit state machines | Two stateDiagrams; transitions only through named methods with conditional updates; `audited` on connections (except credentials) | `ZohoSignConnection` | ③⑤ |
| 7 | Append-only audit records | Terminal runs read-only; Disconnected rows kept | — | ⑤ |
| 8 | Background work | Delivery/pass/sweep jobs on `:low`, idempotent, sidekiq-cron sweep every 5 min | `XeroSyncAllJob` design | ⑤ |
| 9 | Notifications | `IntegrationConnectionNotifier < BaseNotifier`, recipients decided in one place | `ZohoSignConnectionNotifier` | ③⑧ |
| 10 | UI | Turbo streams per row/action, lazy pill tabs, Stimulus only for the modal, no new CSS | `capital_calls/_index`, `funds/_owner_fund_details` | ⑧ |
| 11 | Queries and data | Grouped counts; no per-row queries; no large tables touched | — | ④⑧ |
| 12 | AI | Not needed: no AI calls | — | — |
| 13 | Rollout | `enable_integrations` per entity; phased (1 connections, 2 activity, 3 events + Slack) | `enable_fund_ledger` | all |
| 14 | YAGNI / DRY | API-key auth, field mapping, public webhooks deferred. Passes/links kept because the next two changes are committed callers, and tested via the test fetcher | — | ⑤⑦ |

#### Performance

- Volume: connections ≤ 20 per entity; runs ≈ events × subscribed connections (tens per day per firm).
- The publisher runs only on the three transitions. On every other save the observer's
  `after_save` test is two in-memory attribute checks.
- No large tables are touched (`account_entries` etc. are untouched).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Built-in feeds section | ≤ 6 feeds | ≤ 3 | settings row (1), `group(:kind, :provider).maximum(:id)` (1), `where(id: ids)` (1) | no per-feed latest-run query |
| Integrations index (excluding the feeds section) | ≤ 20 connections + catalogue | ≤ 8 | `includes(:connected_by)`; stats from the loaded rows | policy per row → one `index?` + entity memo; provider label from registry (no query) |
| Connection show (header) | 1 | ≤ 6 | `includes(:connected_by, :paused_by)` | — |
| Events frame | 1 | ≤ 4 | — | — |
| Activity frame | 25 runs | ≤ 5 | runs only (subject name read from `payload`) | no `subject` association load |
| `IntegrationEventPublisher` | ≤ 20 connections | ≤ 4 + 1 insert per subscriber | one connections query; 2 counts (remittance event only) | `subscribed_to?` in Ruby |
| `IntegrationDeliveryJob` | 1 run | ≤ 6 | run + connection + entity | — |
| `IntegrationSweepJob` | all stuck/due/failing | ≤ 6 + 1 enqueue per item | three `find_each` scopes on indexed columns | — |
| Test message action | 1 | ≤ 6 | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every action `authorize`s; `index?` allows `enable_integrations` or a market data flag, every connection action still requires `enable_integrations`; records via `policy_scope(IntegrationConnection)`; OAuth start/callback authorize `connect?`/`reconnect?` on a new/scoped record | `IntegrationConnectionPolicy`, both controllers | X3, X4, X5, X6 |
| 2 | Tenant isolation | `entity_id` on all 3 tables, `attr_readonly`; scope `where(entity_id: user.entity_id)`; owner validated same-entity; publisher filters by `record.entity_id`; links scoped by connection | ③④⑦ | X5, X13, E21 |
| 3 | Mass assignment | Only `subscribed_events: []` permitted (then ∩ supported events); everything else set by code | `IntegrationConnectionsController#update` | E29 |
| 4 | No code from data | Provider lookup is `REGISTRY.fetch(key)`; event lookup `CATALOGUE.fetch`; subject types allowlisted; no `constantize`/`send` | ①④ | X7, E29 |
| 5 | Injection | ActiveRecord only; no interpolated SQL; no Ransack on these models (no grids); Slack names sent as `rich_text` text elements, fallback escaped | ⑥ | E31 |
| 6 | Background jobs | Jobs take ids, reload through the run → connection → entity, re-check `enable_integrations` and deliverable; idempotent via conditional updates | ⑤ | E12, E19, E28 |
| 7 | Files and documents | N/A: no uploads or documents | — | — |
| 8 | AI / LLM | N/A: no AI calls | — | — |
| 9 | Webhooks, tokens, links | OAuth state signed, 10-min expiry, single-use, user-bound; redirect only to the provider's authorize host; no inbound webhooks in this change | ② | E2, E3, E4 |
| 10 | Rate limiting and cost | Connect/test actions behind existing rack-attack authenticated throttles; test message is one call with a 10 s timeout; Slack 429 honoured | ②⑥⑧ | E32 |
| 11 | Audit and logging | `audited except: [:credentials]` on connections (covers the investor-details setting in `settings`); security events for connect/reconnect/disconnect and investor details on/off; `credentials`, `code`, `state` filtered from logs; error_detail never includes tokens or webhook URLs | ③⑧ | H2, H5, H6 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/integrations_access.feature` (other firm refused, owner allowed, direct request refused) | — | X3–X7, E11, E21, X13 |
| 13 | Stored paths and merge fields | N/A: no user-saved paths or merge fields | — | — |
| 14 | File names from data | N/A: no files | — | — |
| 15 | Hosts and URLs | `redirect_uri` and "Open in CapHive" links from configured host + `Entity#safe_sub_domain`; never the request Host; outbound HTTP only to `slack.com` and `hooks.slack.com` (webhook URL host validated on save) | ②④⑥ | H2, H14 |
| 16 | Enforce at the endpoint, not the button | Hidden buttons (Connect when coming-soon/unconfigured, Test when paused, Reconnect when not refused) are refused by the same policy/state checks at the action | ⑧ | E9, E33, X6 |
| 17 | Impersonation | `connect?`/`reconnect?`/`configure_investor_details?` false while `support_user_id` present; other actions allowed and audited with the support user | `IntegrationConnectionPolicy` | X6, E11, X17 |
| 18 | Second person on money | N/A: no money figures prepared or approved here; events only report approvals made elsewhere | — | — |
| 19 | Verification flags | N/A: no verified/approved fields are writable here | — | — |
| 20 | Security events | `integration.connected` (alert), `integration.reconnected`, `integration.disconnected` (alert), `integration.investor_details_on` (alert, category `data`), `integration.investor_details_off` in `SecurityEventCatalogue` with normal/act advice; recording never fails the action | ②③⑧ | H2, H5, H6, E36, E37 |
| 21 | PII and secrets | `credentials` `encrypts`, never rendered; `filter_parameters` += `/credentials/i, /webhook_url/i, /\bcode\b/` (callback), `/state/` on the callback; `DevPiiScrubber` blanks `integration_connections.credentials`; payload has no investor PII; investor name/amount reach Slack only with the opt-in and are never stored in `payload` or `error_detail` | ③④⑥ | E30, H18 |
| 22 | Emails that carry access | Alert emails link to the connection page, which needs sign-in; no tokens in links; no attachments | ⑧ | X2 |
| 23 | Front end | All names via ERB escaping; no `innerHTML`; no new CDN scripts | ⑧ | H1 (name with HTML in QA C11) |
| 24 | Inbound and switch-on | No inbound webhooks. The feature is behind `enable_integrations` (off by default); post-deploy steps switch on per region only for demo firms | — | X3 |

### Worked examples

Every H/E/X row (shared setup, happy path, edge and error cases, with their spec scenario and
feature) lives in [business-rules.md](business-rules.md):
- H1–H23
- E1–E49
- X1–X24

The cards above cite the IDs, and the QA checklist and tasks reuse them.

### Testing

- Cucumber only. WebMock stubs for every Slack endpoint (a `SlackStubs` support module), and
  `@integrations_test_fetcher` registers the test-only pull connector (D13).
- New steps live in `features/step_definitions/integrations_steps.rb`. Shared steps for "signed
  in as", "support signed in as" and query budgets are reused.
- Traceability: each scenario has a `# <ID> — <path>` comment. Each code branch names its IDs.

### Risks and open questions

- Bulk paths that bypass callbacks (`update_all`, `insert_all`) fire no event → listed in
  What This Feature Does NOT Cover and the FAQ; revisit if a demo flow uses them.
- `integration_sync_runs` growth for pull connectors → add a retention job (keep 180 days)
  with the first pull connector.
- A Slack app must be registered per region and Slack may review distribution → post-deploy
  step; until Slack approves distribution the app installs only into workspaces we add as
  collaborators, which is enough for demos.
- Shared bitfield (`EntityEnabled`) coordination across branches → append last and check
  `main` before merging.
- `xero-pull-sync` and `granola-notes-sync` designs still define their own connection
  tables → update those proposals to use `IntegrationConnection` before they are built.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Per-connector entitlement (pricing) | One flag now; per-connector data table when pricing differs | Deferred |
| 2 | Should Paused connections receive a backlog when resumed? | No (spec): Skipped entries only | Resolved |
| 3 | A shared **Simulators** page (one tab per connector) for staff, alongside or instead of the `integrations:simulate:*` rake tasks | Built alongside the rake tasks: see D17. A wider design discussion is still planned with the user | Resolved (D17) |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| slack-app-staging-in | staging_in | Create the "CapHive (staging IN)" Slack app at api.slack.com: OAuth redirect `https://<staging_in app host>/integrations/oauth/slack/callback`, scope `incoming-webhook`; add `integrations.slack.client_id` / `client_secret` to the region's credentials; deploy/restart | Slack shows "Coming soon" until configured | Integrations page on a demo firm shows Slack **Connect** |
| slack-app-production-in | production_in | Same as above for the production IN host (separate app) | IN and US never share apps or secrets | Same, on production IN |
| slack-app-production-us | production_us | Same for the production US host (separate app) | | Same, on production US |
| enable-demo-firms | production | In Admin › Entities, tick **Integrations** only for the demo firm(s) agreed with sales | Off by default | Flag set on the listed firms only |
| qa-checklist | staging_in | Run `openspec/changes/integration-connections/qa-checklist.md` on staging IN | Manual sign-off | Sign-off row filled |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D1, D5 and D6, then card ⑤'s retry sequence. Those are the decisions most likely to be contested. |
| What does the next connector (Salesforce) add? | A `SalesforceProvider` (OAuth, `pull` + `push_events`), its field mapping tables, and a proposal. No change here. |
