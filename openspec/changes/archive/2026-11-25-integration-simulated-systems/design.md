# Simulated Systems: Design

> **Audience:** Engineers.
> **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md) · [Tasks](tasks.md)
> **Builds on:** [`integration-connections` design](../integration-connections/design.md): D1 (one connection table), D2 (registry), D16 (simulators), D17 (Simulators page). Not re-explained here.

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [How the Salesforce mock will look](#how-the-salesforce-mock-will-look)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Real connector and client](#①-real-connector-and-client)
  - [② Transport switch](#②-transport-switch)
  - [③ Mock API](#③-mock-api)
  - [④ Simulated consent page](#④-simulated-consent-page)
  - [⑤ Record rules and starting data](#⑤-record-rules-and-starting-data)
  - [⑥ Simulated record store](#⑥-simulated-record-store)
  - [⑦ API call log and faults](#⑦-api-call-log-and-faults)
  - [⑧ Console](#⑧-console)
  - [⑨ Contract checks](#⑨-contract-checks)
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

> **The rule: CapHive's code and APIs are always real; only the vendor's API is mocked.** Nothing
> on CapHive's side is replaced or stubbed for a simulated connection: the connector, our HTTP
> clients, the sign-in callback, health and alerts, and our own endpoints all run as they do in
> production. The only thing simulated is the other company's API, in both directions:
> - **Outbound:** CapHive calls the vendor, and a **mock API** answers.
> - **Inbound:** the vendor calls CapHive, and a **mock caller** sends the vendor's signed request
>   to CapHive's real endpoint (D10).

- **API-level simulation.** For a simulated connection, CapHive's real connector *and* its real HTTP
  client run unchanged: same URLs, headers, JSON bodies and error mapping. Only the transport
  differs. A Faraday adapter hands each request to an **in-process mock of the vendor's API**
  instead of the network.
- Each **mock API** implements the vendor endpoints CapHive uses, with the vendor's request
  validation, response bodies, status codes, error payloads, rate-limit headers and pagination. It
  keeps state in a **simulated record store** (the fake workspace or org).
- **Sign-in is simulated too:** a simulated connection signs in through a CapHive-hosted copy of
  the vendor's consent page, then exchanges the code at the mock's token endpoint.
- Every request and response is kept in an **API call log**, viewable in a console next to the
  fake product's records. **Faults** make the mock answer with the vendor's own error responses.
- **Contract checks** send the same HTTP requests to the mock and, when credentials exist, to the
  vendor's sandbox, and compare the response shapes.
- **Slack is first:** `chat` webhooks, `oauth.v2.access`, `auth.revoke`, and the consent page with
  its channel picker.

### The idea in one picture

```mermaid
flowchart LR
    CONN["① Real connector + client<br/>SlackProvider, SlackClient<br/>(unchanged code paths)"]
    SW["② Transport switch<br/>network, or the mock,<br/>per connection"]
    MOCK["③ Mock API<br/>the vendor's endpoints,<br/>formats and errors"]
    CONSENT["④ Simulated consent page<br/>the vendor's sign-in,<br/>hosted by CapHive"]
    RULES["⑤ Record rules +<br/>starting data"]
    STORE["⑥ Simulated record store<br/>the fake workspace / org"]
    LOG["⑦ API call log + faults<br/>every request kept;<br/>errors on demand"]
    UI["⑧ Console<br/>records, API log,<br/>faults, reset"]
    CHK["⑨ Contract checks<br/>same requests vs<br/>mock and sandbox"]
    CONN -- "HTTP request" --> SW
    SW -- "simulated<br/>connection" --> MOCK
    CONSENT -- "code" --> CONN
    RULES -- "validate" --> MOCK
    MOCK -- "read / write" --> STORE
    MOCK -- "record call,<br/>apply fault" --> LOG
    UI -- "inspect, edit" --> STORE
    CHK -- "requests" --> SW
```

### Key concepts

```mermaid
flowchart TB
    subgraph VENDOR["Per connector (code + data)"]
        EP["Mock endpoints<br/>vendor paths, formats, errors"]
        RT["Record rules<br/>schema.yml"]
        SEED["Starting data<br/>seed.yml"]
        CT["Contract checks<br/>contracts.yml"]
    end
    subgraph SIM["Per simulated connection"]
        SYS["Simulated system"]
        REC["Simulated records"]
        LOGC["API call log"]
        FLT["Active fault"]
    end
    EP --> SYS
    RT --> REC
    SEED --> REC
    SYS --> REC
    SYS --> LOGC
    SYS --> FLT
    CT --> EP
```

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Mock API | An in-process Rack app answering the vendor's HTTP endpoints | `SlackMockApi` handles `POST https://hooks.slack.com/services/…` | Code |
| Transport switch | A Faraday adapter that sends a simulated connection's requests to its mock | `IntegrationMockTransport` | Code |
| Simulated system | All simulated state of one simulated connection | records + log + fault of connection 7 | Rows keyed by `integration_connection_id` |
| Record type | A kind of record in the fake product | `Message` (Slack); `Account`, `Opportunity` (Salesforce) | `simulator/schema.yml` |
| Record rules | Per field: type, required, max length, allowed values; id format | Slack text ≤ 40,000 characters | schema.yml |
| Simulated record | One record of the fake product | Message `1732086300.000001` | `integration_simulated_records` |
| Simulated consent page | CapHive's copy of the vendor's OAuth consent screen, for simulated sign-in | "CapHive is requesting permission to post to a channel: [#simulated ▾] Allow" | Code |
| API call log | Each request/response the mock handled, redacted | `POST /services/TSIM/BSIM/… 200 "ok" 3 ms` | `integration_simulated_api_calls` |
| Fault | A stored instruction making the mock return the vendor's error | refused → 404 `no_service` | `integration_connections.settings["simulator_fault"]` |
| Mock caller | The vendor's side of calls *into* CapHive: builds the vendor's request, signs it the vendor's way, and sends it through CapHive's full Rack stack to our real endpoint | Slack's signed slash-command POST to `/integrations/inbound/slack` (slack-capture) | Code |
| Contract check | A request + expected response shape, run against mock and sandbox | webhook POST valid text → 200 `ok` | `simulator/contracts.yml` |

#### Fidelity: what "behaves like the vendor" means here

| Layer | Matches the vendor? | How |
|---|---|---|
| URLs, methods, headers, auth scheme | Yes | Real client code builds them; the mock checks them (missing or wrong token gives the vendor's error) |
| Request validation | Yes, for fields CapHive sends | Record rules plus per-endpoint checks (e.g. Slack `invalid_payload`) |
| Response bodies and status codes | Yes | Mock builds vendor-shaped JSON/text; contract checks compare with the sandbox |
| Errors, rate limits, paging | Yes | Faults and limits answer with the vendor's codes and headers (`Retry-After`, `nextRecordsUrl`) |
| Query languages (SOQL, OData) | The subset CapHive emits | A small parser; anything else gets the vendor's "malformed query" error |
| Everything CapHive doesn't call | No | Unimplemented endpoints answer the vendor's 404 / "unknown method" |

**What it does NOT cover:** vendor UI beyond the consent screen, latency profiles, and behaviour of
endpoints CapHive never calls.

```mermaid
sequenceDiagram
    participant C as SlackClient (real code)
    participant T as IntegrationMockTransport
    participant M as SlackMockApi
    participant S as Simulated store
    participant L as API call log
    C->>T: POST https://hooks.slack.com/services/TSIM/BSIM/k1 {text, blocks}
    T->>M: Rack env (same method, URL, headers, body)
    M->>M: fault? auth ok? payload valid?
    M->>S: create Message
    M-->>T: 200 "ok"
    T->>L: record request + response (redacted)
    T-->>C: Faraday response 200 "ok"
```

### Walkthrough: one example, start to finish

Alpha Capital, Nov 20, 2026. Legend: ✓ done · ● **current: waiting on this, not done yet** · ○ not started.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Meera clicks Create simulated Slack connection | the simulated consent page (④) is shown in CapHive with Slack's channel picker | **●&nbsp;Pick&nbsp;channel** |
| 2 | 10:01 | Picks #simulated, Allow | the callback runs the real `SlackProvider#exchange_code` → `SlackClient#oauth_access` → the transport switch (②) → the mock API (③) `POST /api/oauth.v2.access` returns Slack's real response shape with a mock webhook URL; the store (⑥) gets the starting data | ✓&nbsp;Connected |
| 3 | 10:05 | Send test message | the real `SlackClient#post_webhook` → mock webhook endpoint validates the payload, stores a Message, answers `ok`; the API call log (⑦) records it | ✓&nbsp;Test&nbsp;message |
| 4 | 10:06 | Opens console | the console (⑧) shows the Messages tab with the message rendered like Slack, and the API log with request and response | ✓ |
| 5 | 10:10 | Sets fault "refused" | the next webhook POST gets `404 no_service` from the mock; the real `SlackClient` maps it to `Refused`; the real health code marks Needs reconnecting | **●&nbsp;Reconnect** |
| 6 | 10:12 | Reconnect | the consent page (④) again, then exchange | ✓ |
| 7 | 10:20 | Sends a 41,000-character message | mock answers `400 invalid_payload` (Slack's real answer for oversized text) → `Rejected` → run failed, connection unchanged | Same as row 6 |

**What to notice**
- Rows 2, 3, 5 and 7 exercise `SlackClient`'s own request building and error mapping. In D16 they were skipped.
- Row 4: the API log shows exactly what CapHive sent, which is what support needs when reproducing a client's problem.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Simulate the vendor's API, not our code | Connector and client both run | [②](#②-transport-switch) [③](#③-mock-api) |
| 2 | Same URLs, routed in-process | The Faraday adapter chooses the mock per connection; no DNS, no network | [②](#②-transport-switch) |
| 3 | Vendor shapes and errors | Mocks answer like the vendor, including faults and limits | [③](#③-mock-api) [⑦](#⑦-api-call-log-and-faults) |
| 4 | Sign-in simulated end to end | CapHive-hosted consent page + mock token endpoint | [④](#④-simulated-consent-page) |
| 5 | Every call logged | API call log per simulated connection | [⑦](#⑦-api-call-log-and-faults) |
| 6 | Contract checks keep mocks honest | Same requests against mock and sandbox | [⑨](#⑨-contract-checks) |

### How the Salesforce mock will look

Not built here; this checks that the framework fits.

| Endpoint (Salesforce REST, version pinned) | Mock behaviour |
|---|---|
| `POST /services/oauth2/token` | grant / refresh: returns `access_token`, `instance_url` (mock host), `issued_at`, `signature` |
| `GET /services/data/v61.0/sobjects/{Type}/describe` | from schema.yml (fields, lengths, picklists) |
| `GET /services/data/v61.0/sobjects/{Type}/{Id}` | record JSON with `attributes{type,url}` |
| `POST /services/data/v61.0/sobjects/{Type}` | validate, then 201 `{id, success, errors: []}`; 400 `[{errorCode: "REQUIRED_FIELD_MISSING", fields: [...]}]` |
| `PATCH /services/data/v61.0/sobjects/{Type}/{ExtField}/{value}` | upsert by external id: 201 or 204 |
| `GET /services/data/v61.0/query?q=` | SOQL subset: `SELECT <fields> FROM <Type> [WHERE SystemModstamp > <datetime> [AND …]] [ORDER BY SystemModstamp] [LIMIT n]`; paging with `nextRecordsUrl` after 2,000; else 400 `MALFORMED_QUERY` |
| any call over the daily allowance | 403 `REQUEST_LIMIT_EXCEEDED` |
| expired or bad token | 401 `INVALID_SESSION_ID` |

**FAQ**

| Question | Answer |
|---|---|
| Why not a separate mock server (WireMock, a container)? | In-process needs no infrastructure per region, keeps state in the tenant-scoped DB, and works in Cucumber unchanged. The mock is still reachable over HTTP if needed (open question 1). |
| Why not record/replay real responses? | Replays can't hold state ("the Opportunity I just edited") or simulate faults. Recorded sandbox responses are used as contract fixtures instead. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    CONN["① SlackProvider + SlackClient<br/><i>real code; client takes<br/>an injected Faraday connection</i>"]:::mod
    SW["② IntegrationMockTransport<br/>(Faraday adapter)<br/><i>routes to the mock</i>"]:::new
    MOCK["③ IntegrationMockApis<br/>+ SlackMockApi (Rack)<br/><i>vendor endpoints</i>"]:::new
    CONSENT["④ IntegrationSimulatedConsentController<br/><i>vendor-style consent page</i>"]:::new
    RULES["⑤ IntegrationSimulatorSchema<br/>schema.yml · seed.yml<br/><i>rules, ids, starting data</i>"]:::new
    STORE["⑥ IntegrationSimulatedRecord<br/><i>fake workspace / org</i>"]:::new
    LOG["⑦ IntegrationSimulatedApiCall<br/>+ IntegrationSimulatorFault<br/><i>log and faults</i>"]:::new
    UI["⑧ IntegrationSimulatorConsoleController<br/><i>records, API log, faults, reset</i>"]:::new
    CHK["⑨ IntegrationContractChecks<br/>contracts.yml<br/><i>mock vs sandbox</i>"]:::new
    CONN -- "Faraday request" --> SW
    SW -- "Rack env" --> MOCK
    CONSENT -- "redirect with code" --> CONN
    RULES -- "validate!" --> MOCK
    MOCK -- "AR writes" --> STORE
    MOCK -- "record / consume!" --> LOG
    UI -- "CRUD" --> STORE
    CHK -- "requests" --> SW
```

Colour: **green** new, **amber** modified. Files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Real connector + client | `SlackProvider`, `SlackClient(http:)` | Builds real requests and maps real responses | every exchange | — | [card ①](#①-real-connector-and-client) |
| ② | Transport switch | `IntegrationProvider#http_for(connection)`, `IntegrationMockTransport` | Chooses network or mock per connection | every request | real or mock | [card ②](#②-transport-switch) |
| ③ | Mock API | `IntegrationMockApis` (registry), `SlackMockApi` | Vendor endpoints, validation, bodies, errors, limits | every simulated request | response | [card ③](#③-mock-api) |
| ④ | Consent page | `IntegrationSimulatedConsentController` | Vendor-style consent screen; issues a mock code | simulated sign-in | channel / account picked | [card ④](#④-simulated-consent-page) |
| ⑤ | Rules + starting data | `IntegrationSimulatorSchema`, YAML | Field rules, id formats, seed | each write; create/reset | valid? | [card ⑤](#⑤-record-rules-and-starting-data) |
| ⑥ | Store | `IntegrationSimulatedRecord` | Fake product's records | mock + console | — | [card ⑥](#⑥-simulated-record-store) |
| ⑦ | Log + faults | `IntegrationSimulatedApiCall`, `IntegrationSimulatorFault` | Keeps every call; applies faults | every simulated request | fail now? | [card ⑦](#⑦-api-call-log-and-faults) |
| ⑧ | Console | `IntegrationSimulatorConsoleController` | Records, API log, faults, reset | request | — | [card ⑧](#⑧-console) |
| ⑨ | Contract checks | `IntegrationContractChecks`, contracts.yml | Same requests vs mock and sandbox | test suite | drift? | [card ⑨](#⑨-contract-checks) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant IC as IntegrationConnectionsController
    participant P as SlackProvider
    participant C as SlackClient
    participant T as IntegrationMockTransport
    participant A as SlackMockApi
    participant R as IntegrationSimulatedRecord
    participant L as IntegrationSimulatedApiCall
    M->>IC: POST test_message (simulated connection 7)
    IC->>P: test_message(connection)
    P->>C: post_webhook(url, body) with http_for(connection)
    C->>T: POST hooks.slack.com/services/TSIM/BSIM/k1
    T->>A: call(env)
    A->>R: create Message
    A-->>T: 200 "ok"
    T->>L: create (redacted)
    T-->>C: 200 "ok"
    C-->>P: true
    P-->>IC: true
    IC-->>M: "Test message sent"
```

### Lifecycles

**Fault** (stored: `settings["simulator_fault"]`): none → next / every (set); next → none (first
request consumes it); every → none (Clear, Reset).

```mermaid
stateDiagram-v2
    [*] --> none
    none --> next: set, next call
    none --> every: set, every call
    next --> none: first request<br/>consumes it
    every --> none: Clear fault
    next --> none: Clear or Reset
    every --> none: Reset
```

**Simulated sign-in:** consent page shown → Allow (code issued, single-use, 10 minutes) → mock token
endpoint redeems it → connection created/reconnected. Cancel redirects with `error=access_denied`,
exactly like Slack.

### What users see

| Where | Today | After | Who |
|---|---|---|---|
| Simulators › Slack › Create simulated connection | instant, no sign-in | the simulated Slack consent page with a channel picker, then back | Simulators users (D17) |
| Simulators row | Refusal / Temporary failure / Recover / Remove | + **Open console** | same |
| Console | — | tabs: record types (Messages), **API log**, **Faults**; Reset | same |
| Connection page (simulated) | — | **Send test message** | company admins |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Simulated consent page | form | `FormCard` styled with the vendor's name and a "Simulated" ribbon | none (stand-alone, like the vendor's page) | — | full page (it is a redirect target) | — | — | Allow · Cancel | "This is a CapHive simulation of Slack's sign-in page" | centred card |
| Console | show | `capital_calls/show` header + `funds/_owner_fund_details` tabs | Integrations › Simulators › Console | per record type, API log, Faults | grid frames; record actions stream-replace their grid | Records, API calls, Fault | API log: method, status | header: Reset (Immediate Actions); grid: Add record | ⓘ; field tooltips from schema `help` | mw-100 |
| API call detail | modal | existing modal pattern | — | — | frame | — | — | — | headers shown redacted | — |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Simulate at the vendor's HTTP API with an in-process mock; connector and client unchanged | Highest fidelity CapHive can test: request building, parsing and error mapping all run |
| D2 | Transport switch is a Faraday adapter injected per connection; real URLs kept | No URL rewriting; no network; no DNS |
| D3 | Mocks implement only endpoints CapHive calls, with vendor shapes; query languages as a declared subset | Bounded size, honest failures for anything else |
| D4 | Simulated sign-in via a CapHive-hosted consent page and mock token endpoint | OAuth code paths run too |
| D5 | One generic records table plus an API call log table | All connectors, two migrations |
| D6 | Record rules, starting data and contract checks are YAML per connector | Reviewable against vendor docs |
| D7 | Faults answer with the vendor's own error responses | Real client mapping and health code handle them |
| D8 | Contract checks run against the mock always and the sandbox with credentials | Drift caught; CI never depends on vendors |
| D9 | `SlackSimulator` retired: simulated Slack uses `SlackProvider` + mock | One code path |
| D10 | A mock caller plays the vendor for inbound calls, against CapHive's real endpoints | Our signature checks, parsing and permissions run for real |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | Consent codes are signed, self-contained messages (10 minutes) with single use enforced by a Redis `SET NX`, not entries in `Rails.cache` | `Rails.cache` is a null store in test and optional in development, so codes would vanish |
| 2 | The mock transport runs the mock and writes the API log inside `connected_to(role: :writing)` | The sign-in callback is a GET (read-only under DatabaseSelector); the mock stands in for an outside system |
| 3 | Masking uses ASCII `***` (webhook secret segment, bodies) | Ruby's URI rejects non-ASCII path characters |
| 4 | Send test message works for real and simulated connections alike (the same `SlackProvider#test_message`) | One code path; real Slack's test message (integration-connections H17) comes for free |
| 5 | Simulators › Create: a firm's own admin goes through the simulated consent page; staff acting for another firm complete the same exchange headlessly | Staff can't hold a sign-in state for another firm's entity |
| 6 | Faults live in the connection's `settings["simulator_fault"]`, consumed under a row lock (no separate table) | One value per connection; the lock stops two calls sharing a "next call" fault |
| 7 | A missing / refused console record shows the app's standard Access Denied page, not a 404 | `WithAuthentication` maps `RecordNotFound` to deny_access app-wide |
| 8 | Connectors can add firm-dependent starting data (`simulated_dynamic_seed`); Slack adds the firm's active users. Starting data is checked by the record rules, then inserted in one statement | Reset keeps users mappable; one insert avoids a count and lookup per row |
| 10 | Console labels from field names ("AccountId" → "Account Id"; `…__c` kept), no wrapping in short columns, boolean → Yes/No select, date → the app's date input; stream answers show messages (`IntegrationStreamAlerts`) | Found in salesforce-connector's UI review of the Salesforce console |
| 9 | API call detail opens inline (`<details>`) instead of a modal | Modals inside theme cards clip; inline keeps the grid simple |

#### D1. Simulate the vendor's API

- **Problem:** a placeholder or client-level fake skips the client's own request building, response
  parsing and error mapping. Those are where integrations break.
- **Decision:** for a simulated connection, every HTTP call the real client makes is answered by
  `<Vendor>MockApi`, a Rack app implementing the vendor endpoints CapHive uses.
- **Why:**
  - The whole stack runs: connector, client, Faraday, JSON.
  - Behaviour is checked against real sandboxes by contract checks (D8).
- **Not chosen:**
  - Client-level operations fake (first draft of this design): misses the client.
  - External mock server or container: an infrastructure burden per region, and harder to keep tenant-scoped.
  - Record/replay: stateless.
- **Where:** ③.

#### D2. Faraday adapter per connection

- **Problem:** the same client must hit the network for real connections and the mock for simulated ones.
- **Decision:** clients receive a Faraday connection from `IntegrationProvider#http_for(connection)`.
  For simulated connections it uses `IntegrationMockTransport`, an adapter that builds a Rack env
  from the request (method, full URL, headers, body), calls the connector's mock, logs, and returns a
  Faraday response. Unknown hosts raise `IntegrationMockTransport::NoMock`, never the network.
- **Why:** the URLs in credentials (Slack webhook) and code stay real, so there is nothing to rewrite.
- **Where:** ②, `SlackClient#initialize(http:)`.

#### D3. Endpoint coverage and query subsets

- **Decision:** each mock routes exact vendor paths. An unimplemented path answers the vendor's
  not-found or unknown-method error. Query endpoints parse a declared subset (Salesforce later) and
  answer the vendor's malformed-query error otherwise. Each mock lists its endpoints in
  `contracts.yml`, and the catalogue check fails if a client calls an endpoint the mock doesn't list.
- **Why:** bounded, explicit, and it fails loudly.

#### D4. Simulated consent page

- **Decision:** a simulated connector's `authorize_url` points to
  `/integration_simulators/consent/:provider?state=…` (CapHive host). The page mimics the vendor's
  consent (Slack: workspace "Simulated workspace", channel picker of the fake workspace's channels,
  Allow / Cancel). Allow issues a single-use code stored in Rails cache for 10 minutes and redirects
  to the normal callback. `exchange_code` then calls the real `oauth.v2.access` through the mock.
- **Why:** the real OAuth callback, state checks and exchange run unchanged.
- **Where:** ④, `IntegrationOauthController` (unchanged), `SlackProvider#authorize_url` (simulated variant).

#### D5. Two tables

- **Decision:**
  - `integration_simulated_records`: record type, external id, JSON fields, origin, who/when, soft delete.
  - `integration_simulated_api_calls`: method, url (query string redacted), request headers and
    body (redacted), status, response headers and body (truncated 16 KB), duration_ms, fault applied.
  - Log retention: last 1,000 calls per connection, pruned on insert.
- **Why:** generic across vendors, and the log is bounded.

#### D6. YAML per connector

- `app/packs/integrations/<key>/simulator/{schema,seed,contracts}.yml`, validated at load.

#### D7. Faults as vendor errors

| Kind | Slack mock answers | Salesforce mock (later) |
|---|---|---|
| refused | 404 `no_service` (webhook) / `{"ok":false,"error":"invalid_auth"}` (API) | 401 `INVALID_SESSION_ID` |
| rate_limited | 429, `Retry-After: 30` | 403 `REQUEST_LIMIT_EXCEEDED` |
| unavailable | 503 | 503 |
| field_rejected(field) | 400 `invalid_payload` | 400 `FIELD_INTEGRITY_EXCEPTION` on field |

- `next` faults are consumed atomically (conditional update on the exact JSON value).

#### D8. Contract checks

- `contracts.yml`: `{name, request: {method, url, headers, body}, expect: {status, body_shape}}`.
- Always run against the mock (Cucumber).
- Run against the sandbox only with `integrations.<key>.sandbox` credentials, with scenarios tagged
  `@contract_live` and reported as skipped otherwise.
- `body_shape` compares keys and types, not values.

#### D9. Retire SlackSimulator

- **Decision:** simulated Slack = real `SlackProvider` (simulated `authorize_url`) + `SlackMockApi`.
  `IntegrationProvider#simulator_class` becomes `mock_api_class`. D16's rake tasks and D17's page
  keep working through `IntegrationSimulation`, which now drives the consent flow headlessly
  (issues a code and calls the callback logic) for rake and page "create".
- **Why:** one path for real and simulated.
- **Not chosen:** keeping both, which means two behaviours to keep in sync.

#### D10. Mock caller for inbound calls

- **Problem:** some vendors call CapHive: Slack's slash commands, shortcuts and form submissions
  (slack-capture), and later CRM webhooks. A simulation must exercise CapHive's real inbound endpoint,
  including its signature check, rather than bypassing it.
- **Decision:**
  - `IntegrationMockCaller.for(key, connection)` builds the vendor's request: URL, content type,
    form or JSON body, and vendor headers.
  - It signs the request the vendor's way. For Slack that is `X-Slack-Request-Timestamp` plus
    `X-Slack-Signature = v0=` HMAC-SHA256 of `v0:<ts>:<body>`, using the simulated app's signing
    secret, which the mock holds for simulated connections.
  - It sends the request to `Rails.application` in process, through the full middleware stack
    (`Rack::MockRequest`), so routing, Rack::Attack, CSRF exemptions and filters all run.
  - It records the request and CapHive's response in the same API call log, with direction `inbound`.
  - The console and the Simulators page use it to say, for example, "post this message as a Slack
    user", once slack-capture exists.
- **Why:** this is the vendor half of the same rule. CapHive's endpoint is real; only Slack is played.
- **Not chosen:** calling the controller or service directly, which would skip routing, middleware
  and the signature check.
- **Where:** `IntegrationMockCaller`, `SlackMockCaller`; the API log gains a `direction` column.
- **In this change:** the caller, Slack's signing, and its contract check (Slack's documented example
  signature). Its first real use, with an inbound endpoint, is slack-capture.

**FAQ**

| Question | Answer |
|---|---|
| Does any simulated request reach the internet? | No. The adapter never opens a socket, and Cucumber runs with WebMock blocking all requests. |
| How fast is it? | One Rack call plus 2–3 queries per request. |

---

## 3. One card per box

### ① Real connector and client

| Owns | Reads / receives | Produces |
|---|---|---|
| `SlackClient#initialize(http:)` | Faraday connection | real requests |

- Change: `SlackClient` stops building its own Faraday. It takes `http:` from `provider.http_for(connection)`.
  For sign-in, before a connection exists, it takes `http_for_simulated_signin(provider)`.

**Worked examples:** H1, H2.

### ② Transport switch

| Owns | Reads / receives | Produces |
|---|---|---|
| `http_for`, `IntegrationMockTransport` | connection | Faraday connection |

- Real: the default adapter, timeouts as before.
- Simulated: the `IntegrationMockTransport` adapter, bound to `(connection, mock_api)`. Hosts not
  owned by the mock raise `NoMock`, which is logged and raised as `Rejected`.

**Worked examples:** H2, E8, X1.

### ③ Mock API

| Owns | Reads / receives | Produces |
|---|---|---|
| `SlackMockApi` routes | Rack env | vendor responses |

| Slack endpoint | Mock behaviour |
|---|---|
| `POST https://slack.com/api/oauth.v2.access` (Basic client auth, `code`, `redirect_uri`) | code valid and unused: Slack's JSON (`ok`, `access_token` `xoxb-sim-…`, `scope`, `team{id,name}`, `incoming_webhook{channel,channel_id,url}`); else `{"ok":false,"error":"invalid_code"}`; wrong redirect_uri: `bad_redirect_uri` |
| `POST https://hooks.slack.com/services/T…/B…/…` (JSON) | URL must be one issued to this connection (else 404 `no_service`); `text` or `blocks` required (else 400 `no_text`); text over 40,000 characters or bad block JSON gives 400 `invalid_payload`; else store Message, 200 `ok` |
| `POST https://slack.com/api/auth.revoke` (Bearer) | valid token: `{"ok":true,"revoked":true}` and the token is invalidated; else `invalid_auth` |
| anything else on slack.com | `{"ok":false,"error":"unknown_method"}` |

**Worked examples:** H1–H3, E1–E5, X2–X5.

### ④ Simulated consent page

| Owns | Reads / receives | Produces |
|---|---|---|
| consent routes and view | `state`, the fake workspace's channels | redirect with `code` or `error=access_denied` |

- Access: the signed-in user who started the sign-in (the `state` is theirs, checked by the existing callback).
- The page is clearly marked "Simulated" and never asks for a password.

**Worked examples:** H1, E9.

### ⑤ Record rules and starting data

| Owns | Reads / receives | Produces |
|---|---|---|
| YAML loading, validation, id formats | schema/seed | errors, ids |

- Messages: "<Field> is required." · "<Field> is too long (at most <n> characters)." · "<Field> must be one of: <values>."
- Slack: `Channel` (name, id `C…`) and `Message` (text ≤ 40,000, blocks JSON, ts `\d{10}\.\d{6}`).
  The seed has one channel `#simulated`.

**Worked examples:** E1–E4, H6.

### ⑥ Simulated record store

| Owns | Reads / receives | Produces |
|---|---|---|
| `integration_simulated_records` | mock and console writes | rows |

- Limits: 5,000 records per connection, 16 KB per record.
- Reset hard-deletes the records and log, reseeds and clears the fault in one transaction.

**Worked examples:** H5, E5–E7.

### ⑦ API call log and faults

| Owns | Reads / receives | Produces |
|---|---|---|
| `integration_simulated_api_calls`, `settings.simulator_fault` | each request / response | log rows; fault responses |

- Redaction: `Authorization` → `Bearer …last4`, Basic → `[client credentials]`, the webhook URL's
  secret segment → `…/k•••`, and `code`, `client_secret` and `access_token` values masked.

**Worked examples:** H4, E9–E11, X7.

### ⑧ Console

| Owns | Reads / receives | Produces |
|---|---|---|
| `/integration_simulators/connections/:id/console` and sub-routes | simulated connection | pages, forms, resets |

| Verb and path | Action |
|---|---|
| `GET …/console` | show (tabs) |
| `GET …/console/records?record_type=` · `…/new` · `…/:id/edit` | grids and forms |
| `POST/PATCH/DELETE …/console/records(/:id)` | change records (rules apply, origin `console`) |
| `GET …/console/api_calls` · `…/:id` | API log, detail modal |
| `POST/DELETE …/console/fault` | set / clear fault |
| `POST …/console/reset` | reset |
| `GET /integration_simulators/consent/:provider` · `POST …/consent/:provider` | consent page, Allow / Cancel |

**Worked examples:** H3, H5, H6, E10, X8–X10.

### Mock caller (D10)

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationMockCaller`, `SlackMockCaller` | a vendor event description (e.g. slash command text, user id) | a signed vendor request through CapHive's Rack stack; a logged inbound call |

- **Signing check:** with Slack's documented example signing secret, timestamp and body, the caller
  produces Slack's documented signature (H8).
- **Only CapHive:** the caller sends only to `Rails.application` in process; it has no network
  transport (X12).

**Worked examples:** H8, X12.

### ⑨ Contract checks

| Owns | Reads / receives | Produces |
|---|---|---|
| contracts.yml, runner, features | client + transport | pass/fail per contract |

- **Slack contracts:**
  - webhook valid text → 200 `ok`
  - webhook empty → 400 `no_text`
  - webhook oversized → 400 `invalid_payload`
  - `oauth.v2.access` bad code → `invalid_code`
  - `auth.revoke` bad token → `invalid_auth`
- The live run needs a test workspace's webhook URL and app credentials.

**Worked examples:** H7, E12, X11.

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    class IntegrationProvider {
        <<Service>>
        +http_for(connection)
        +mock_api_class()
    }
    class IntegrationMockTransport {
        <<FaradayAdapter>>
        +call(env)
    }
    class IntegrationMockApis {
        <<Service>>
        +for(key)$
    }
    class SlackMockApi {
        <<RackApp>>
        +call(env)
    }
    class IntegrationSimulatedConsentController {
        <<Controller>>
        +show()
        +create()
    }
    class IntegrationSimulatorSchema {
        <<Service>>
        +for(key)$
        +validate!(type, fields)
        +new_external_id(type, connection)
        +seed()
    }
    class IntegrationSimulatedRecord {
        <<Model>>
        +reset!(connection)$
        +seed!(connection)$
    }
    class IntegrationSimulatedApiCall {
        <<Model>>
        +record!(connection, request, response, fault)$
    }
    class IntegrationSimulatorFault {
        <<Service>>
        +set!(connection, kind, scope, field)$
        +clear!(connection)$
        +consume!(connection)$
    }
    class IntegrationSimulatorConsoleController {
        <<Controller>>
        +show()
        +records()
        +api_calls()
        +set_fault()
        +clear_fault()
        +reset()
    }
    class IntegrationMockCaller {
        <<Service>>
        +for(key, connection)$
        +deliver(event)
    }
    class IntegrationContractChecks {
        <<Service>>
        +run(key, http)$
    }
    IntegrationProvider --> IntegrationMockTransport
    IntegrationMockTransport --> IntegrationMockApis
    IntegrationMockApis --> SlackMockApi
    IntegrationMockTransport --> IntegrationSimulatedApiCall
    SlackMockApi --> IntegrationSimulatorFault
    SlackMockApi --> IntegrationSimulatorSchema
    SlackMockApi --> IntegrationSimulatedRecord
    IntegrationSimulatorConsoleController --> IntegrationSimulatedRecord
    IntegrationContractChecks --> IntegrationMockTransport
```

### Data model and schema changes

```mermaid
erDiagram
    integration_connections ||--o{ integration_simulated_records : "fake product"
    integration_connections ||--o{ integration_simulated_api_calls : "API log"
    integration_simulated_records {
        bigint id PK
        bigint entity_id FK
        bigint integration_connection_id FK
        string record_type
        string external_id
        json fields
        string origin
        bigint created_by_id FK
        bigint updated_by_id FK
        datetime deleted_at
    }
    integration_simulated_api_calls {
        bigint id PK
        bigint entity_id FK
        bigint integration_connection_id FK
        string http_method
        string url
        json request_headers
        text request_body
        integer status
        json response_headers
        text response_body
        integer duration_ms
        string fault_applied
        string direction "outbound or inbound"
        datetime created_at
    }
```

**Indexes:** records unique `[integration_connection_id, record_type, external_id]`, `[integration_connection_id, record_type, updated_at]`; calls `[integration_connection_id, id]`.

**Schema changes**

**`integration_simulated_records`** (new): the fake product's records.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `integration_connection_id` | Added, FKs | tenant scope; one fake product per connection |
| `record_type` (60), `external_id` (64) | Added | vendor type and id |
| `fields` | Added, JSON | record data |
| `origin` (10) | Added | seed / mock (written via the API) / console |
| `created_by_id`, `updated_by_id` | Added | console attribution |
| `deleted_at` | Added | soft delete, as vendors keep deleted records briefly |
| unique and `updated_at` indexes | New | ids unique; "changed since" queries |

**`integration_simulated_api_calls`** (new): the API call log.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `http_method` (10), `url` (2048, query masked) | Added | what was called |
| `request_headers`, `response_headers` | Added, JSON, redacted | auth and rate-limit evidence |
| `request_body`, `response_body` | Added, text, truncated 16 KB, secrets masked | what was sent and answered |
| `status`, `duration_ms` | Added | outcome, timing |
| `fault_applied` (20) | Added | which fault, if any, produced the answer |
| `direction` (10) | Added, default `outbound` | `inbound` rows are the mock caller's requests to CapHive (D10) |
| `[integration_connection_id, id]` | New | newest-first paging; pruning |

**Changes to existing models:** `IntegrationConnection` has two `has_many … dependent: :delete_all`
and `simulator_fault`. `SlackClient(http:)`. `IntegrationProvider#http_for`, `#mock_api_class`.
`SlackSimulator` is removed, and `IntegrationSimulation` uses the consent flow headlessly.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | Faraday request | clients never open sockets themselves |
| ② → ③ | Rack env; response triple | only for simulated connections; unknown host raises `NoMock` |
| ③ → ⑤⑥ | `validate!`, AR writes | scoped by connection |
| ② → ⑦ | `IntegrationSimulatedApiCall.record!` | always, after the response |
| ④ → ① | redirect to the existing callback with `code` | the callback is unchanged |
| ⑧ → ⑥⑦ | console CRUD, the same validation | never bypasses rules |
| ⑨ → ② | requests through the transport | live mode uses the real adapter |
| Mock caller → CapHive | `Rack::MockRequest` against `Rails.application` | in process only; never a network call |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| (existing) needs reconnecting / sync failing | faults reaching the real health code | company admins | email + bell | No | On | Yes (existing transitions) |
| Investors | — | — | — | — | — | **None.** Nothing reaches investors or advisors |

### Cross-cutting concerns

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `app/packs/integrations`; mocks in `<connector>/simulator/` | D17 | all |
| 2 | Thin controllers | Console and consent controllers delegate | `IntegrationSimulatorsController` | ④⑧ |
| 3 | Deep modules | The transport hides routing, logging and faults | — | ② |
| 4 | Reuse before you add | Real clients, OAuth callback, health code, Simulators policy, FormCard, Immediate Actions modal. **Flag:** `SlackClient` constructor change | listed | ① |
| 5 | Configuration as data | schema, seed and contracts YAML | — | ⑤⑨ |
| 6 | Explicit state machines | Fault, simulated sign-in | — | ④⑦ |
| 7 | Append-only audit | The API log is append-only (pruned by count); `audited` on records | — | ⑦ |
| 8 | Background work | None needed | — | — |
| 9 | Notifications | Existing only | — | — |
| 10 | UI | Turbo, lazy tabs, no new CSS | D17 | ⑧ |
| 11 | Queries and data | Indexed, paged, bounded | — | ⑥⑦ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Only simulated connections affected | — | — |
| 14 | YAGNI / DRY | Only Slack's endpoints now | — | ③ |

#### Performance

**Query budget**

| Page / frame / job | Rows | Queries (budget) | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| Simulated request (transport + mock) | 1 | ≤ 6 | — | — |
| Console show | 1 | ≤ 6 | — | — |
| Records frame | 25 | ≤ 5 | `includes(:created_by, :updated_by)` | — |
| API log frame | 25 | ≤ 3 | — | — |
| Consent page | channels ≤ 50 | ≤ 4 | — | — |
| Reset | n | ≤ 5 + `insert_all` | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Console: `IntegrationSimulatorPolicy#simulate?` on the connection's entity, and the connection must be simulated. Consent page: the signed-in user; state validated by the existing callback | ④⑧ | X8, X9 |
| 2 | Tenant isolation | Records and calls carry `entity_id`; everything scoped by connection | ⑥⑦ | X9 |
| 3 | Mass assignment | Console fields limited to the schema's declared keys | ⑧ | E4 |
| 4 | No code from data | Mock routing is a fixed table; record types come from the schema; no `send` on input | ③⑤ | X6 |
| 5 | Injection | The SOQL subset parser (later) builds AR conditions from a parsed AST, never interpolates | ③ | — |
| 6 | Background jobs | N/A | — | — |
| 7 | Files and documents | N/A | — | — |
| 8 | AI / LLM | N/A | — | — |
| 9 | Webhooks, tokens, links | Mock tokens and codes single-use and scoped to the connection; consent codes 10-minute single-use | ③④ | E9 |
| 10 | Rate limiting and cost | Record and log limits; the mock can emulate vendor limits | ⑥⑦ | E5 |
| 11 | Audit and logging | The API log redacts secrets; console changes attributed | ⑦ | H4 |
| 12 | Verification | Brakeman; `features/security/integrations_simulated_systems.feature` | — | X8–X10 |
| 13 | Stored paths and merge fields | N/A | — | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | The transport never resolves hosts; it only maps known vendor hosts to mocks (`NoMock` otherwise) | ② | X1 |
| 16 | Enforce at the endpoint | Console and consent refuse real connections and other firms at the controller | ④⑧ | X8 |
| 17 | Impersonation | As D17 | ⑧ | X10 |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | Existing `integration.connected` (simulated: yes) | ④ | H1 |
| 21 | PII and secrets | Logs redacted; `DevPiiScrubber` blanks simulated fields and bodies; the console warns "use sample data" | ⑥⑦ | — |
| 22 | Emails that carry access | N/A | — | — |
| 23 | Front end | Records and bodies rendered escaped; Slack preview as text | ⑧ | E13 |
| 24 | Inbound and switch-on | Mock endpoints are not routable from outside (in-process only). The mock caller signs exactly like the vendor, so CapHive's real signature check runs; it cannot reach anything but the in-process app | ③, D10 | X1, H8, X12 |

### Worked examples

Every H/E/X row lives in [business-rules.md](business-rules.md): H1–H8, E1–E15, X1–X12.

### Testing

- Cucumber only. WebMock blocks all requests, so a simulated request that tried the network would fail.
- `@contract_live` scenarios are skipped without sandbox credentials.

### Risks and open questions

- Mock drift → contract checks; schema limits cite vendor docs in YAML comments.
- The SOQL subset growing into a full parser → only shapes the connector emits; anything else is `MALFORMED_QUERY` by design.
- Simulated sign-in feeling like a real vendor page → a "Simulated" ribbon, and no password field.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Expose mocks over real HTTP (e.g. `/integration_mocks/slack/...`) for external tools and Postman | Not now; in-process is enough for CapHive. Add a token-guarded route if needed | Deferred |
| 2 | Where live contract credentials live | A scheduled job only, not per PR | Deferred |

### Post-deploy steps

None. The tables stay empty until simulated connections are used, and real connections are unaffected.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D1–D4, then card ③ (Slack endpoints) and card ⑦ (redaction). |
