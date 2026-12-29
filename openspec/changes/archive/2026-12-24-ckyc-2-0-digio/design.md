# CKYC 2.0 (via Digio) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [Business rules](business-rules.md) · [LLD](lld.md)

> **Built:** phases 2–9 are implemented and tested (190 Cucumber scenarios). Task 1.1, the trial against Digio's UAT, is still open. Where this document and the code differ, the code wins, and the [feature README](README.md) lists the open items.

> **Zoom one picture.** Part 1 draws the design in plain words. Part 2 redraws the SAME picture with real
> names. Part 3 has one card per box. Part 4 is reference material. ①②③ mean the same box everywhere.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds) · [The idea in one picture](#the-idea-in-one-picture) · [Key concepts](#key-concepts) · [Walkthrough](#walkthrough-one-example-start-to-finish) · [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture) · [What each box does](#what-each-box-does) · [One run, end to end](#one-run-end-to-end) · [Lifecycles](#lifecycles) · [What users see](#what-users-see) · [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Connection](#-connection) · [② Hosted service](#-hosted-service) · [③ Registry client](#-registry-client) · [④ CKYC identity](#-ckyc-identity) · [⑤ Lookup](#-lookup) · [⑥ Consent fallbacks](#-consent-fallbacks) · [⑦ Registration details](#-registration-details) · [⑧ Submission engine](#-submission-engine) · [⑨ Screens and alerts](#-screens-and-alerts)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model and schema changes](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Cross-cutting concerns](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Assumptions](#assumptions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Replaces CapHive's CKYC 1.0 lookup (`KycVerify` → Digio `/v3/.../ckyc/*`) with Digio's CKYC 2.0 service (`/digio-ckyc/v4/...`), **hosted by CapHive, one container per fund**.
- Adds registration and update of individual investors, tracked to a CKYC number.
- Follows the existing CKYC/KRA lookup pattern (`CkycKraService` + `KycData` call log + Compare / pre-fill) and the existing Digio e-sign and Sidekiq job patterns; the new parts sit in the `investor_kycs` pack.

### The idea in one picture

```mermaid
flowchart LR
    C["① Connection<br/>which hosted service a fund uses"]
    S["② Hosted service<br/>Digio's CKYC 2.0, one per fund"]
    R["③ Registry client<br/>one HTTP door to ②"]
    I["④ CKYC identity<br/>one registry person per fund + PAN"]
    L["⑤ Lookup<br/>search, consent, download, pre-fill"]
    F["⑥ Consent fallbacks<br/>live photo or signed form"]
    D["⑦ Registration details<br/>what the registry needs"]
    E["⑧ Submission engine<br/>register / update, track status"]
    U["⑨ Screens and alerts<br/>KYC panel, list, notifications"]
    C -- "address + login" --> R
    R -- "HTTPS" --> S
    L -- "search, download" --> R
    F -- "photo / signed form" --> L
    L -- "CKYC number,<br/>consent" --> I
    D -- "checked details" --> E
    E -- "register, status" --> R
    E -- "CKYC number,<br/>status" --> I
    I -- "status" --> U
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SETUP["Per fund (once)"]
        RE["Reporting entity<br/>(the fund manager)"] --> CONN["CKYC connection"]
        CONN --> HS["Hosted service"]
    end
    subgraph PERSON["Per person in a fund"]
        KYC1["Investor KYC"] --> ID["CKYC identity<br/>(entity + PAN)"]
        KYC2["Another KYC,<br/>same PAN"] --> ID
        ID --> CONS["Consent on file"]
        ID --> SUB["Submission<br/>(registration / update)"]
    end
    HS --> REG[("CKYC registry")]
    ID -. "customer id" .-> HS
```

- The top box is set up once per fund and is all infrastructure.
- The middle box is per person: KYCs point at an identity; the identity owns consent, the CKYC number and the submissions.
- Digio's service knows each identity by a stable **customer id** CapHive gives it.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Reporting entity (RE) | The fund manager registered with CERSAI | Acme Capital, FI code `IN13819` | `entities`, `entity_settings.fi_code` |
| CKYC connection | A fund's link to its hosted service: address, API login, environment, test result | Acme · UAT · Connected | `ckyc_connections` |
| Hosted service | Digio's CKYC 2.0 container for one fund, on CapHive's CKYC host | `ckyc-acme` on port 1431 | CKYC host (not in CapHive DB) |
| Environment | UAT (CERSAI testbed) or Live | `uat` | `ckyc_connections.environment` |
| CKYC identity | One registry person per entity + PAN, shared by KYCs with that PAN | PAN `MICPK8406Q` → identity #41 | `ckyc_identities` |
| Customer id | The id CapHive gives Digio for an identity | `CH-12-41` | `ckyc_identities.customer_ref` |
| CKYC number | 14-digit registry number | `61695549804457` | `ckyc_identities.ckyc_number` |
| Consent on file | Investor consented to this fund; later downloads need no OTP | since 3 Dec 2026 | `ckyc_identities.consent_on_file_at` |
| Lookup | Search + consent + download, logged as a `KycData` row | KycData #900 (ckyc, v2) | `kyc_datas` |
| Search key | Proof of a search before registration; 15-day validity | `IOV2611…` | inside `kyc_datas.response_data` |
| Registration details | Structured fields the registry needs that the KYC lacks | district code `996` | `investor_kycs.ckyc_details` (JSON) |
| Submission | One registration or update attempt for an identity | #7 · registration · Awaiting registry | `ckyc_submissions` |
| Possible duplicate | Registry pauses a registration until the fund decides | 2 matches, decide by 18 Dec | `ckyc_submissions.matches` |
| Undertaking | The fund's standard CERSAI statement attached to every submission | CERSAI template | left to the hosted service, which attaches CERSAI's template; 60 KB of the 500 KB cap is kept for it (A36, A37) |
| Consent declaration | The investor's signed CKYC consent (upload, update, retrieve) | signed PDF, optional | KYC `documents`, owner tag `CKYC Declaration` (sent with the registration only when uploaded). Consent forms: `CKYC Consent Form` (generated), `CKYC Download Consent` (uploaded) |

#### CKYC identity — one registry person per fund and PAN

- **What:** a row per (entity, PAN). Every KYC of that entity with that PAN points at it.
- **Why:** consent, CKYC number and registration belong to the person, not the KYC; two KYCs must not register the same person twice, and Digio's service allows one journey at a time per customer id.

| Kind | What it does | Example |
|---|---|---|
| Individual | Lookup, registration, update | Sourav's own KYC + his joint KYC (first holder) |
| Legal entity | Lookup only in this release | Sourav's SPV |

**What it does NOT cover:** the second holder of a joint KYC (no structured PAN today); related persons of a legal entity.

```mermaid
sequenceDiagram
    actor A as Arjun (fund user)
    participant K1 as KYC 1 (own)
    participant K2 as KYC 2 (joint)
    participant ID as Identity #41
    A->>K1: Look up PAN MICPK8406Q
    K1->>ID: find_or_create (entity 12, PAN)
    ID-->>K1: consent recorded, CKYC 6169…4457
    A->>K2: Look up same PAN
    K2->>ID: same identity
    ID-->>K2: consent on file → download, no OTP
```

**Rules**
- PAN is normalised (upper case, no spaces) before lookup; a PAN change re-points the KYC on save.
- Identities are never deleted while a submission or consent exists; a KYC deletion leaves the identity.
- Customer id `CH-<entity_id>-<identity_id>` is fixed at creation and never reused.

#### Submission — one registration or update

- **What:** an append-only record of one attempt: what was sent, Digio's reference, the registry's answer, the decision.
- **Why:** registration is asynchronous (minutes to hours) and can pause for a decision; each attempt must be auditable.

| Kind | Trigger | Example |
|---|---|---|
| Registration | "Register with CKYC" on a verified individual KYC with no CKYC number | #7 → Registered `10042416186717` |
| Update | "Update CKYC record" on a KYC whose identity has a CKYC number | #9 → Updated |
| Resubmission | "Fix and resubmit" after Rejected/Failed | #8 (new row) |

**What it does NOT cover:** lookups (those stay `KycData`); bulk CSV.

**Rules**
- One in-progress submission per identity (lock on the identity row).
- A rejected or failed submission is never edited; resubmitting creates a new row.
- Possible-duplicate decisions are recorded on the submission with who and when.

### Walkthrough: one example, start to finish

Setup: Acme (entity 12) has a Live connection. Sourav has KYC 1 (own, PAN `MICPK8406Q`) and KYC 2 (joint, first holder Sourav). Priya is a new investor with no registry record.

Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Mon 10:00 | Arjun looks up KYC 1 | the lookup (⑤) asks the identity (④) for `CH-12-41`, calls the registry client (③) → hosted service (②) search | Search&nbsp;✓<br>**Consent&nbsp;●**<br>Download&nbsp;○ |
| 2 | 10:01 | OTP sent to `84••••39` / `so••••ar@digio.in` | ③ `download/initiate` → `mode: OTP` | Same as row 1 |
| 3 | 10:02 | Arjun types a wrong OTP | ③ `download` → error; screen stays | Same as row 1 |
| 4 | 10:03 | Correct OTP | ③ `download` → record; ④ stores CKYC number + consent | Search&nbsp;✓<br>Consent&nbsp;✓<br>**Download&nbsp;✓** |
| 5 | 10:05 | Arjun looks up KYC 2 | ④ same identity; `initiate` → `consent_check: true`; ③ `download` with no OTP | Download&nbsp;✓ (no OTP) |
| 6 | Tue 11:00 | Priya not found; KYC verified; Arjun fills registration details | the details form (⑦) pre-fills from KRA, validates pincode/district | Details&nbsp;✓<br>**Submit&nbsp;○** |
| 7 | 11:05 | Register with CKYC | the engine (⑧) locks identity, builds payload + files, `CkycSubmitJob` posts `/register` | Submit&nbsp;✓<br>**Awaiting&nbsp;registry&nbsp;●** |
| 8 | 11:10 | Registry rejects: wrong district | `CkycStatusPollJob` (⑧) reads `/customer/CH-12-57` → REJECTED | **Rejected&nbsp;●** (reason shown) |
| 9 | 11:20 | Arjun fixes district, resubmits | ⑧ new submission row | **Awaiting&nbsp;registry&nbsp;●** |
| 10 | 13:00 | Possible duplicate reported | poll sees AWAITING_DECISION_REQUEST; ⑧ fetches matches | **Possible&nbsp;duplicate&nbsp;●** |
| 11 | 13:10 | Arjun: "None of these" | ⑧ posts decision NM | **Awaiting&nbsp;registry&nbsp;●** |
| 12 | 15:00 | Registered | poll sees SUCCESS + `ckyc_no`; ④ stores number; ⑨ notifies Arjun | **Registered&nbsp;✓** `10042416186717` |

```
┌ KYC · Priya Shah ───────────────────────────────── CKYC registry ┐
│ Status  ● Possible duplicate — decide by 18 Dec 2026             │
│ 1 PRIYA SHAH · d/o Mahesh Shah · 34y · F        88%  [This one]  │
│ 2 PRIYA SHAH · w/o Rohit Shah · 51y · F         64%  [This one]  │
│ [ None of these — register as new ]                              │
└──────────────────────────────────────────────────────────────────┘
```

**What to notice**
- Consent lives on the identity, so KYC 2 needed no OTP (row 5).
- Status is read by a poll job, never in a request (rows 8, 10, 12).
- A rejection doesn't edit the old row; the fix creates a new submission (row 9).

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One hosted service per fund | CapHive stores only address + API login; CERSAI secrets stay on the host | [①](#-connection) [②](#-hosted-service) |
| 2 | One identity per fund + PAN | KYCs share consent, CKYC number, submissions | [④](#-ckyc-identity) |
| 3 | Reuse the lookup | Same controller, OTP limits, Compare, pre-fill; only client and readers change | [⑤](#-lookup) |
| 4 | Submissions are append-only and polled | Jobs send and poll; screens read stored status | [⑧](#-submission-engine) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users while the registry works? | No. Submits and polls run in Sidekiq; lookups are interactive but time out at 30 s as today. |
| Why not call CERSAI directly? | mTLS + JWE/JWS + per-fund keys; Digio's service already does it and is what the fund licenses. |
| What if Digio's service is multi-tenant after all? | ① just points every fund at the same address with different logins; nothing else changes. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    C["① CkycConnection + Admin::CkycConnectionsController<br/><i>fund's service address, login, test</i>"]:::new
    S["② digio-ckyc container per fund<br/><i>on the CKYC host, IRM-Infra</i>"]:::reuse
    R["③ Ckyc::Client<br/><i>v4 HTTP calls, errors mapped</i>"]:::new
    I["④ CkycIdentity<br/><i>entity + PAN, consent, number</i>"]:::new
    L["⑤ Ckyc::Lookup + CkycKraService + KycDatasController + KycData<br/><i>search, initiate, download, pre-fill</i>"]:::mod
    F["⑥ Ckyc::ConsentDocuments + face capture<br/><i>photo / e-signed form</i>"]:::new
    D["⑦ Ckyc::RegistrationDetails + CkycDistrict<br/><i>validated structured fields</i>"]:::new
    E["⑧ CkycSubmission + Ckyc::RegistrationPayload + jobs<br/><i>send, poll, decide</i>"]:::new
    U["⑨ _ckyc_panel, KYC list column, CkycSubmissionNotifier<br/><i>what people see</i>"]:::new
    C -- "CkycConnection#client" --> R
    R -- "Basic auth, JSON / multipart" --> S
    L -- "search / initiate / download" --> R
    F -- "b64_photo / base64_file" --> L
    L -- "record_download!" --> I
    D -- "RegistrationPayload" --> E
    E -- "register / customer_status / decide" --> R
    E -- "registered!(ckyc_no)" --> I
    I -- "ckyc_status" --> U
    click C "#-connection"
    click S "#-hosted-service"
    click R "#-registry-client"
    click I "#-ckyc-identity"
    click L "#-lookup"
    click F "#-consent-fallbacks"
    click D "#-registration-details"
    click E "#-submission-engine"
    click U "#-screens-and-alerts"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Connection | `CkycConnection`, `Admin::CkycConnectionsController`, `CkycConnectionDashboard`, `Ckyc::ConnectionTest` | Holds address/login/env, tests, gates `enable_ckyc` | Admin request; nightly expiry check | Whether CKYC is usable for an entity | [①](#-connection) |
| ② | Hosted service | `digiotech/digio-ckyc` container, Postgres, S3 prefix, SQS queue, Elastic IP | Talks to CERSAI with the fund's keys | Always on | — (Digio's logic) | [②](#-hosted-service) |
| ③ | Registry client | `Ckyc::Client`, `Ckyc::Client::Error` | One method per v4 endpoint; timeouts; error mapping; call log hook | Inside requests and jobs | Which errors are "registry down" vs a "no" | [③](#-registry-client) |
| ④ | CKYC identity | `CkycIdentity`, `InvestorKyc#ckyc_identity` | Shares consent, number and status across same-PAN KYCs | On KYC save; on lookup/submission events | Which identity a KYC uses | [④](#-ckyc-identity) |
| ⑤ | Lookup | `Ckyc::Lookup`, `CkycKraService`, `KycDatasController`, `KycData`, `Ckyc::Record` | Search, initiate, OTP, download, read v2 record | Interactive | Next consent step | [⑤](#-lookup) |
| ⑥ | Consent fallbacks | `Ckyc::ConsentDocuments`, `ckyc-face-capture` Stimulus, `CkycConsentDownloadJob` | Photo capture; consent form generation + e-sign; download on signature | Interactive; e-sign callback | Which fallback is offered | [⑥](#-consent-fallbacks) |
| ⑦ | Registration details | `Ckyc::RegistrationDetails`, `CkycDistrict`, `investor_kycs/ckyc_details` form | Collect, pre-fill, validate structured fields | KYC edit | Whether a KYC can be submitted | [⑦](#-registration-details) |
| ⑧ | Submission engine | `CkycSubmission`, `Ckyc::Submit`, `Ckyc::RegistrationPayload`, `CkycSubmitJob`, `CkycStatusPollJob`, `Ckyc::DecideMatch` | Send, poll, map statuses, decisions | Jobs (every 5 min poll) | Submission state | [⑧](#-submission-engine) |
| ⑨ | Screens and alerts | `investor_kycs/_ckyc_panel`, `ckyc_submissions/matches.html.erb`, list column + ransack scope, `CkycSubmissionNotifier` | Show status/actions; notify | Page views; on transitions | Which actions show | [⑨](#-screens-and-alerts) |

### One run, end to end

Deployment diagram and sequence diagrams for lookup, consent form and registration, with the method names as
built: [`docs/modules/investors/ckyc_2_0_architecture.md`](../../../docs/modules/investors/ckyc_2_0_architecture.md).

### Lifecycles

**Connection status** (stored, `ckyc_connections.status`)

```mermaid
stateDiagram-v2
    [*] --> not_tested: created
    not_tested --> connected: test passes
    not_tested --> failed: test fails
    connected --> failed: test fails
    failed --> connected: test passes
    connected --> not_tested: address, login or<br/>environment changed
    failed --> not_tested: address, login or<br/>environment changed
```

**Submission status** (stored, `ckyc_submissions.status`)

```mermaid
stateDiagram-v2
    [*] --> waiting_to_send: Register / Update
    waiting_to_send --> submitted: /register accepted
    waiting_to_send --> failed: retries exhausted
    waiting_to_send --> rejected: 400 validation
    submitted --> awaiting_decision: AWAITING_DECISION
    submitted --> registered: SUCCESS (create)
    submitted --> updated: SUCCESS (update)
    submitted --> rejected: REJECTED /<br/>VALIDATION_ERROR
    submitted --> failed: FAILED
    awaiting_decision --> submitted: decision sent
    awaiting_decision --> failed: deadline passed
    registered --> [*]
    updated --> [*]
    rejected --> [*]
    failed --> [*]
```

- `ckyc_identities.ckyc_status` is **derived and stored** (denormalised for the list page): `not_registered` · `waiting_to_send` · `in_progress` · `awaiting_decision` · `registered` · `rejected` · `failed`, written on every submission transition and on download.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| KYC › Look up CKYC | 1.0 flow, asks for mobile | 2.0 flow, no mobile; consent on file skips OTP | Fund users with KYC create rights; investor on own link |
| OTP screen | One phone | Masked mobile + email, channel choice, fallback link | Same |
| KYC page | — | CKYC panel: status, number, actions | Fund users; investor sees status only |
| KYC list | — | CKYC column + "CKYC: Not registered" filter | Fund users |
| Admin › CKYC connections | — | New page per entity | CapHive super users |

**Main everyday journey — registering from the KYC page**

```
┌ KYC · Priya Shah ────────────────────────────────────────────────┐
│ ... existing tabs ...                                            │
│ ┌ CKYC registry ①────────────────────────────────────────────┐   │
│ │ Status ● Not registered ②                                   │   │
│ │ Missing: district for permanent address ③                   │   │
│ │ [Edit CKYC details] [Register with CKYC ④]                  │   │
│ └─────────────────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens a verified KYC | the CKYC panel under the KYC details |
| ② | — | status from the identity |
| ③ | — | every blocking item listed, linked to the field |
| ④ | clicks Register | back on the card: "Sending to CKYC", then "Submitted · Awaiting registry" (redirect, A41) |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| CKYC panel on KYC | show section | `investor_kycs/_bank_verification` card | — (inside KYC) | — | `#ckyc_panel` card; register/update/decide redirect back to it (A41) | — | — | inline buttons | ⓘ tooltip on title; "What's next" line per status | inherits |
| Registration details form | form | FormCard | KYCs › Priya › CKYC details | — | full page | — | — | Save | field tooltips | no |
| Possible duplicates | show | `kyc_datas/choose_ckyc_record` | KYCs › Priya › Possible duplicates | — | decide = redirect to KYC | — | — | per-row "This one", "None of these" | intro tooltip, deadline badge | mw-100 |
| OTP screen | form | `kyc_datas/enter_ckyc_otp` (modified) | unchanged | — | unchanged | — | — | Fetch, Resend, fallback link | unchanged | unchanged |
| KYC list CKYC column | index column | `investor_kycs/_index` | unchanged | — | unchanged | — | new filter option | — | badge tooltip | unchanged |
| Admin › CKYC connections | Administrate index/show/form | `Admin::EntitySettingsController` | Administrate | — | full page; Test = POST + redirect | — | Administrate search | Test connection | field hints | Administrate |

- Badges: `bg-success-subtle text-success` Registered; `bg-info-subtle text-info` Awaiting; `bg-danger-subtle text-danger` Rejected/Failed; `bg-secondary-subtle text-secondary` Not registered.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One hosted Digio container per fund on a shared CKYC host per India region | Digio's service holds one FI code and key set |
| D2 | CapHive stores only the service address + API login; CERSAI secrets/keys stay on the host | Smallest secret surface in the app DB |
| D3 | New `ckyc_identities` keyed by entity + PAN | Same-PAN KYCs share consent, number, submissions |
| D4 | Keep `KycData` as the lookup log; new `Ckyc::Client`, `Ckyc::Record` reader | Reuse Compare/pre-fill; contain the 1.0→2.0 swap |
| D5 | Poll Digio's `/customer/{id}` from a job; don't consume SQS yet | No new infra dependency in the app; Digio polls CERSAI anyway |
| D6 | Registration details in one JSON column with a form object | Avoid ~30 sparse columns; one validator |
| D7 | `ckyc_submissions` append-only, one in progress per identity | Audit + no double registration |
| D8 | Consent form generated as a PDF and signed through existing e-sign | No second signing path |
| D9 | Face check only in the investor's own session | The registry needs a live photo of the person |
| D10 | `enable_ckyc` requires a Live, Connected connection (UAT allowed on staging, A53) | CKYC can't be switched on half-built |
| D11 | Remove 1.0 code; keep old rows readable | Broken, unused; history stays |
| D12 | India region only | CERSAI is Indian; US servers can't be whitelisted usefully |

#### D1. One hosted container per fund

- **Problem:** Digio's service config (`ckyc-properties.yml`) has one `fi-code`, one RE ID, one consumer key/secret and one set of private keys. Acme and Beta can't share one.
- **Decision:** a dedicated EC2 "CKYC host" per India environment (staging_in, production_in) runs one `digio-ckyc` container per fund (`ckyc-<entity_code>`, port 1431+n), one shared Postgres server with a database per fund, one S3 bucket with a prefix per fund, one SQS queue per fund, and an Elastic IP every fund whitelists.
- **Why:** one IP to whitelist; per-fund isolation of keys and data; adding a fund is a provisioning script, not new infra.
- **Not chosen:** a host per fund (cost, N IPs); Digio's hosted SaaS (user chose CapHive hosting).
- **Where:** IRM-Infra `ckyc_host.py`, `ckyc/provision_fund.sh`; `ckyc_connections.service_url`.

#### D2. Secrets stay on the host

- **Problem:** the container needs CERSAI's consumer secret and three private keys; CapHive's app only needs to call the container.
- **Decision:** CERSAI credentials live in AWS SSM (`/ckyc/<stack>/<code>/*`) and on the host; the private keys are generated on the host and exist nowhere else. `ckyc_connections` stores `service_url`, `api_client_id`, `api_client_secret` (encrypted) and the three public certificates (PEM text).
- **Why:** an app DB leak or a support impersonation can't reach CERSAI credentials.
- **Not chosen:** storing them encrypted in `entity_settings` (larger blast radius, no need).
- **Where:** `CkycConnection` (`encrypts :api_client_secret`), SSM.

#### D3. `ckyc_identities` keyed by entity + PAN

- **Problem:** Sourav's own KYC and joint KYC share a PAN; registering from both would double-register; consent given on one should cover the other.
- **Decision:** `CkycIdentity(entity_id, pan, customer_type, customer_ref, ckyc_number, consent_on_file_at, ckyc_status, otp counters)`; `investor_kycs.ckyc_identity_id` set in a `before_save` when PAN or kyc_type changes.
- **Why:** one place for per-person state; matches Digio's one-journey-per-customer rule.
- **Not chosen:** keying everything on `investor_kyc_id` (duplicates); a join table for holders now (YAGNI — added when joint holders arrive).
- **Where:** `CkycIdentity`, `InvestorKyc#assign_ckyc_identity`.

#### D4. Keep `KycData`; new client and reader

- **Problem:** Compare, pre-fill, call log and OTP limits all work off `KycData` and its readers (`full_name`, `perm_address`, …) which dig 1.0 shapes.
- **Decision:** `KycData` gains `api_version`; readers delegate to `Ckyc::Record.new(response, version)` which knows v1 and v2 shapes. `Ckyc::Client` replaces `KycVerify`'s CKYC methods. OTP counters move to the identity.
- **Why:** screens untouched; old rows still readable.
- **Not chosen:** a new lookup model (duplicates Compare/pre-fill).
- **Where:** `KycData`, `Ckyc::Record`, `CkycKraService`.

#### D5. Poll, don't consume SQS

- **Problem:** registration outcomes arrive later; Digio pushes them to an SQS queue per deployment and also exposes `/customer/{customer_id}`.
- **Decision:** `CkycStatusPollJob` every 5 minutes reads in-progress submissions (`find_each`) and calls `/customer/{id}`; backoff per submission (`next_poll_at`).
- **Why:** reuses Sidekiq-cron (`config/initializers/sidekiq.rb`); no AWS SQS consumer in the app; Digio itself polls CERSAI on a 2 → 30 minute backoff.
- **What the SQS queue and S3 bucket are:** the queue is Digio's notification channel (outcomes, and unsolicited notices when a record changes at the registry); the bucket is Digio's file storage. The app reads neither. The cost of polling: those unsolicited notices are not seen.
- **Not chosen:** an SQS consumer (later, together with unsolicited update notifications).
- **Where:** `CkycStatusPollJob`, `ckyc_submissions.next_poll_at`.

#### D6. Registration details as JSON + form object

- **Problem:** ~30 registry-only fields (address codes, verification flags, officer) that most KYCs never need.
- **Decision:** `investor_kycs.ckyc_details` JSON, read and validated through `Ckyc::RegistrationDetails` (ActiveModel), with masters in `ckyc_districts` (state, district code, pincode).
- **Why:** no schema churn per registry field; one validator gives the one-pass error list.
- **Not chosen:** columns on `investor_kycs` (sparse, wide table); custom form fields (per-fund names, unvalidated).
- **Where:** `Ckyc::RegistrationDetails`, `CkycDistrict`.

#### D7. Append-only submissions, one at a time

- **Problem:** double clicks, two KYCs with one PAN, and resubmits after rejection.
- **Decision:** `Ckyc::Submit` locks the identity row (`with_lock`), refuses when `current_submission` is in progress, creates the row and enqueues `CkycSubmitJob`. Rows are never edited after a terminal state.
- **Why:** MySQL has no partial unique index; the lock is simple and sufficient.
- **Not chosen:** a unique index on a generated "in progress" column (harder to read, same effect).
- **Where:** `Ckyc::Submit`, `ckyc_identities.current_submission_id`.

#### D8. Consent documents through existing e-sign

- **Problem:** a download without an OTP needs an investor-signed consent form (a registration can also carry a signed declaration, optional, A36).
- **Decision:** `Ckyc::ConsentDocuments` generates a `Document` on the KYC from CERSAI's layout, generated as a PDF with HexaPDF (A25) (not the shipped .docx templates first planned; there is no per-entity override), sends it with `Document#send_for_esign`; a hook on `signature_completed` enqueues `CkycConsentDownloadJob` for download forms.
- **Why:** one signing path, already audited.
- **Not chosen:** uploading a scanned form only (allowed as a manual fallback: upload a document with the owner tag).
- **Where:** `Ckyc::ConsentDocuments`, `WithESignatures#signature_completed`.

#### D9. Face check only for the investor

- **Problem:** FACEAUTH needs a live photo; a fund user can't take the investor's selfie.
- **Decision:** the "Take a live photo" option renders only when the current user is the KYC's investor user; the `ckyc_face_auth` action re-checks it.
- **Why:** policy enforced at the endpoint, not the button.
- **Not chosen:** letting fund users upload a photo (would be a spoof path).
- **Where:** `KycDataPolicy#ckyc_face_auth?`, `ckyc-face-capture` controller.

#### D10. Permission gated by connection

- **Problem:** today `enable_ckyc` only needs an FI code.
- **Decision:** `EntityEnabled` validation: `enable_ckyc` needs `ckyc_connection&.usable?` (Live + Connected; on staging a Connected UAT connection with `CKYC_ALLOW_UAT=1`, A53); every CKYC action checks `usable?` too.
- **Why:** no half-configured funds.
- **Where:** `EntityEnabled`, `CkycConnection#usable?`.

#### D11. Remove 1.0, keep history

- **Decision:** delete `KycVerify#search_ckyc/send_otp/download_ckyc_response` and the phone requirement; `KycData.api_version = 1` rows render through `Ckyc::Record` v1 with "Fetched from CKYC 1.0".
- **Where:** `KycVerify`, `KycData`, `Ckyc::Record`.

#### D12. India only

- **Decision:** `CkycConnection` and `enable_ckyc` refuse unless `ENV["AWS_REGION"]` starts with `ap-south` (unset = not India, the same test the Sidekiq schedule uses).
- **Where:** `CkycConnection` validation, `EntityEnabled`.

**FAQ**

| Question | Answer |
|---|---|
| Why a JSON column when the repo prefers columns? | The fields are registry-only and sparse; the form object keeps them validated and typed. |
| Why not store the search key on the identity? | It belongs to a search response; the payload builder reads the latest one within 15 days from `kyc_datas`, else lets Digio search. |
| Can two funds share one container later? | Yes if Digio confirms multi-tenancy; only `service_url`/logins change. |

---

## 3. One card per box

### ① Connection

A fund's link to its hosted service, managed by CapHive admins in Administrate.

| Owns | Reads / receives | Produces |
|---|---|---|
| `ckyc_connections` row, 3 public certs | entity, `entity_settings.fi_code`, admin input | `usable?`, `CkycConnection#client`, test result |

```mermaid
flowchart TD
    A["Admin clicks Test connection"] --> B["Ckyc::ConnectionTest.call(connection)"]
    B --> C["client.search(CERSAI test PAN)"]
    C --> D{"answer"}
    D -- "results / not found" --> E["status connected"]
    D -- "495 / TLS" --> F["failed: waiting for mTLS approval"]
    D -- "timeout / refused" --> G["failed: service not responding"]
    D -- "401" --> H["failed: API login rejected"]
```

- Routes: `resources :ckyc_connections` under `namespace :admin` + `member { post :test_connection }`.
- Nightly `CkycCertificateExpiryJob` alerts once per cert at 30 days (`expiry_alerts` JSON).
- Changing `service_url`, `api_client_id` or `api_client_secret` resets status to `not_tested`.

**Worked examples:** H1–H3, E1–E6, X1–X5 ([business-rules § 1](business-rules.md#1-connection--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why Administrate? | It is where CapHive admins edit entity settings today; super-user only. |
| Can a fund admin see it? | No; `Admin::ApplicationController` requires a CapHive admin. |

### ② Hosted service

Digio's `digiotech/digio-ckyc` image per fund, provisioned by a script from SSM values; not CapHive code.

| Owns | Reads / receives | Produces |
|---|---|---|
| Fund keys, CERSAI login, its own Postgres DB | HTTP from CapHive app servers (private IP) | Registry calls; customer status |

- Host: EC2 in a public subnet with an Elastic IP; security group opens 1431–1499 only to the app/Sidekiq security group; Digio's UI is bound to localhost on port+2800 (ops use an SSH tunnel).
- Per fund: `docker compose -p ckyc-<code>` with `ckyc-properties.yml` written by Digio's setup script from the SSM values `provision_fund.sh` prints; DB `ckyc_<code>`; S3 prefix `ckyc/<code>/`; SQS `ckyc-<env>-<code>`.
- API client id/secret are created in the container's Cred Management and copied into ①.

**Worked examples:** covered by post-deploy steps and QA (no Cucumber — external).

**FAQ**

| Question | Answer |
|---|---|
| What if the host is down? | ③ raises `Unavailable`; lookups show "registry not responding"; submissions retry. |
| Upgrading Digio's image? | Per-fund `docker compose pull && up -d`, one fund at a time ([runbook](../../../docs/operations/ckyc_host_runbook.md)). |

### ③ Registry client

One class with one method per v4 endpoint; returns parsed hashes or raises typed errors.

| Owns | Reads / receives | Produces |
|---|---|---|
| HTTP, timeouts, auth header, error mapping | `CkycConnection` | `Hash` bodies; `Ckyc::Client::Unavailable`, `Ckyc::Client::Refused` |

| Method | Endpoint | Used by |
|---|---|---|
| `search(customer_ref:, customer_type:, pan:)` | `POST /digio-ckyc/v4/client/kyc/ckyc/search` | ⑤, ① |
| `initiate(customer_ref:, ckyc_id:, customer_type:, consent_type:, auth_values:)` | `POST …/download/initiate` | ⑤ ⑥ |
| `download(customer_ref:, request_id:, otp:, otp_channel:, b64_photo:, base64_file:)` | `POST …/download` | ⑤ ⑥ |
| `register(customer_ref:, payload:, files:)` | `POST …/register` (multipart) | ⑧ |
| `customer_status(customer_ref)` | `POST …/customer/{id}` | ⑧ |
| `probable_matches(customer_ref)` / `decide(customer_ref:, response:, ckyc_number:, remarks:)` | `…/ckyc/ckyc_upload/probable_match/…` | ⑧ |

- Timeouts 10 s open / 30 s read (as `KycVerify` today); `register` 60 s read.
- 5xx, network errors, non-JSON → `Unavailable`; other 4xx with JSON → returned for the caller to explain; 401/403 → `Refused`.
- `client.last_status` keeps the HTTP status of the last call, and `client.refused_answer?(answer)` treats any 4xx as a refusal whatever the body says (X34, X35).
- Every call is recorded in `client.calls` with PAN, OTP, photos and files redacted; callers save them (`KycData#log_registry_event`, `CkycSubmission#log_calls!`).

**Worked examples:** E20, X10–X12.

**FAQ**

| Question | Answer |
|---|---|
| Why not HTTParty mixins in models? | One door makes stubbing (WebMock) and redaction one place. |

### ④ CKYC identity

| Owns | Reads / receives | Produces |
|---|---|---|
| `ckyc_identities` row | KYC PAN + kyc_type; download and submission events | `ckyc_status`, CKYC number, consent, OTP limits |

```mermaid
flowchart TD
    S["InvestorKyc before_save"] --> P{"PAN present?"}
    P -- "no" --> N["ckyc_identity_id = nil"]
    P -- "yes" --> F["CkycIdentity.find_or_create_by!(entity, normalised PAN)"]
    F --> T["customer_type from kyc_type"]
```

- `record_download!(ckyc_number:, reference_id:)` sets number (if blank) and `consent_on_file_at`.
- Only Indian-shaped PANs get an identity (A56). Pages read `InvestorKyc#ckyc_identity_found` (never creates); `Ckyc::Submit` calls `#ckyc_identity!` to link one for a KYC saved before this release.
- OTP counters (`otp_send_count`, `otp_sent_at`) move here from `KycData` (same limits: 3 / 30 min, 90 s apart).
- `ckyc_status` written by ⑧ on each transition.

**Worked examples:** H10–H12, E10–E14.

**FAQ**

| Question | Answer |
|---|---|
| Two KYCs with same PAN but one individual, one non-individual? | Different `customer_type` is a data error; the identity keeps the first type. No warning is shown yet (gap). |

### ⑤ Lookup

Existing actions on `KycDatasController`, new internals.

| Owns | Reads / receives | Produces |
|---|---|---|
| `KycData` (source ckyc, api_version 2) | KYC, identity, client answers | Compare screen data, identity updates |

```mermaid
flowchart TD
    A["send_ckyc_otp"] --> B["search (skip if identity has reference + fresh)"]
    B --> C{"results"}
    C -- "0" --> NF["Not found"]
    C -- ">1" --> CH["choose_ckyc_record"]
    C -- "1" --> I["initiate"]
    CH --> I
    I --> D{"consent_check"}
    D -- "true" --> DL["download (no OTP)"]
    D -- "false, mode OTP" --> O["OTP screen"]
    D -- "false, no contacts" --> FB["fallback choice (⑥)"]
    O --> DL
```

- Actions kept: `send_ckyc_otp` (GET re-shows pending), `download_ckyc_with_otp` (+ `otp_channel`), `choose_ckyc_record`, `select_ckyc_record`, `refresh`.
- `kyc_data_params` drops `phone`; `KycData` phone validation removed.
- Legal entity: `customer_type: LEGAL_ENTITY`, `initiate` sends the OTP; no consent type.

**Worked examples:** H4–H9, E7–E9, E15–E19, X6–X9 ([business-rules § 2](business-rules.md#2-lookup--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Is the registry searched again on every lookup? | Only when the identity has no reference id or the last search is older than 15 days (search key validity). |

### ⑥ Consent fallbacks

| Owns | Reads / receives | Produces |
|---|---|---|
| Consent form documents, face capture UI | KYC, identity, e-sign callbacks | `download` calls with photo or file |

```mermaid
sequenceDiagram
    actor A as Arjun
    participant APP as CapHive
    participant DS as Digio e-sign
    actor P as Priya
    A->>APP: Send consent form
    APP->>APP: initiate(PHYSICAL, DOB)
    APP->>DS: Document#send_for_esign
    DS-->>P: signing email
    P->>DS: signs
    DS-->>APP: signature_completed
    APP->>APP: CkycConsentDownloadJob → download(base64_file)
    APP-->>A: notification "CKYC record downloaded"
```

- Face check: `ckyc-face-capture` Stimulus (getUserMedia → JPEG ≤ 500 KB) posts to `ckyc_face_auth`; policy requires investor user.
- If Digio's request id has expired by signing time, the job re-runs `initiate` before `download`.

**Worked examples:** H13–H15, E21–E23, X13–X14 ([business-rules § 3](business-rules.md#3-consent-fallbacks--phase-4)).

**FAQ**

| Question | Answer |
|---|---|
| Can the fund upload a wet-signed form instead? | Yes: upload a document with owner tag `CKYC Download Consent` and click "Use uploaded form". |

### ⑦ Registration details

| Owns | Reads / receives | Produces |
|---|---|---|
| `investor_kycs.ckyc_details` | KYC fields, KRA/CKYC `KycData`, `ckyc_districts` | `problems` (one list), `ready?` |

- Sections: names (first/middle/last, father/spouse flag + name, mother), gender, permanent + current address (lines, city, state code, district code, pincode, POA type), identity documents (type, number, how verified), KYC mode, verifying officer (name, designation, emp code, CKYC number), declaration date/place, document picks (photo, PAN image, POI/POA images).
- Pre-fill order: saved value → KRA structured address → CKYC download → KYC fields.
- Verifying officers: the fund's active employees tagged `CkycOfficer`; their designation, employee code and CKYC number in `users.json_fields` (`ckyc_officer_*`), set by a company admin only (A5, A31; changed 2026-12-03 from a list on `entity_settings`).

**Worked examples:** H16–H18, E24–E31 ([business-rules § 4](business-rules.md#4-registration-details--phase-5)).

**FAQ**

| Question | Answer |
|---|---|
| Why our own district table when Digio validates? | One-pass errors before a paid, slow submission. |

### ⑧ Submission engine

| Owns | Reads / receives | Produces |
|---|---|---|
| `ckyc_submissions`, jobs | identity, KYC, details, documents | registry calls, status, notifications |

| Component | Queue / schedule | Retries | Idempotency | Transaction |
|---|---|---|---|---|
| `Ckyc::Submit` | request | — | identity lock + in-progress check | create row + set current |
| `CkycSubmitJob` | `default` | re-sent by the poll tick, 5 attempts (5 → 10 → 20 → 40 min) then `failed`; any error counts (A35, X30) | skips unless `waiting_to_send` | status update per attempt |
| `CkycStatusPollJob` | every 5 min (sidekiq-cron, India only) | next tick | only rows with `next_poll_at <= now` | per row |
| `Ckyc::DecideMatch` | request | — | refuses unless `awaiting_decision` | row update |
| `CkycDecisionExpiryJob` | daily 03:15 IST | — | only `awaiting_decision` past deadline | per row |

**Digio status → submission status**

| Digio | Ours |
|---|---|
| INIT, PROCESSING, UPLOAD_PENDING, AWAITING_RESPONSE, EXCEPTION | `submitted` (unchanged) |
| VALIDATION_ERROR, REJECTED | `rejected` (+ `remarks`) |
| AWAITING_DECISION_REQUEST | `awaiting_decision` (+ fetch matches) |
| APPROVED + CONFIRM_MATCH | `submitted` (note "Matched existing record") |
| SUCCESS | `registered` / `updated` (+ `ckyc_no`). A registration SUCCESS without `ckyc_no` stays `submitted` and is polled again (E54, A52) |
| FAILURE, FAILED | `failed` |

- Payload: `Ckyc::RegistrationPayload` maps KYC + details to `register_ckyc_request`; files `fileNN.<ext>` from picked documents, plus the declaration when one tagged "CKYC Declaration" was uploaded; the service attaches the undertaking (A36).
- Update: `is_update_operation: true`, `ckyc_no`; the source is the verified KYC changed most recently (A45); differing fields across same-PAN KYCs computed by `Ckyc::KycDiff` for the confirmation.

**Worked examples:** H19–H26, E32–E44, X15–X22 ([business-rules § 5–6](business-rules.md#5-register-and-track--phase-6)).

**FAQ**

| Question | Answer |
|---|---|
| What if a submit succeeds at Digio but our job crashes before saving? | Next attempt gets "already in processing" (400) → treated as `submitted`; poll continues. |
| How is "No changes to send" detected? | Digio completes SUCCESS without a CERSAI call; its status remarks say so — mapped to `updated` with note (to confirm in UAT, A46). |

### ⑨ Screens and alerts

| Owns | Reads / receives | Produces |
|---|---|---|
| CKYC panel, matches page, list column, notifier | identity, current submission, policy | HTML, Noticed notifications |

| Route | Action | Does | Responds with |
|---|---|---|---|
| `POST /investor_kycs/:id/ckyc_register` | `InvestorKycsController#ckyc_register` | `Ckyc::Submit` (registration) | redirect to the CKYC card |
| `POST /investor_kycs/:id/ckyc_update` | `#ckyc_update` | `Ckyc::Submit` (update) | same |
| `GET /ckyc_submissions/:id/matches` | `CkycSubmissionsController#matches` | show matches | HTML |
| `POST /ckyc_submissions/:id/decide` | `#decide` | `Ckyc::DecideMatch` | redirect to KYC |
| `GET/PATCH /investor_kycs/:id/ckyc_details` | `#ckyc_details` / `#update_ckyc_details` | form | HTML / redirect |
| `POST /kyc_datas/:id/ckyc_face_auth` | `KycDatasController#ckyc_face_auth` | download with photo | redirect to compare |
| `POST /kyc_datas/:id/send_ckyc_consent_form` | `#send_ckyc_consent_form` | ⑥ | redirect with notice |

| Role | Look up | Register / update / decide | See status |
|---|---|---|---|
| Fund user with KYC create (`KycDataPolicy#update?` = create on the KYC) | yes | only with approve right (`#kyc_approver?`) | yes |
| Investor on own KYC | yes (+ face check) | no | status only |
| Other entity's user | no | no | no |
| CapHive support signed in as the user | as the user, but no face check | as the user | yes |

**Worked examples:** H27–H29, E45–E48, X23–X28 ([business-rules § 7](business-rules.md#7-screens-access-and-notifications--phases-3-6)).

**FAQ**

| Question | Answer |
|---|---|
| Does the panel query per KYC on the list? | No; the list reads `ckyc_identities.ckyc_status` via one `includes`. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Connection {
        class CkycConnection {
            <<Model>>
            +usable?()
            +client()
        }
        class ConnectionTest {
            <<Service>>
            +call(connection)
        }
    }
    namespace Registry {
        class Client {
            <<Service>>
            +search()
            +initiate()
            +download()
            +register()
            +customer_status()
            +probable_matches()
            +decide()
        }
        class Record {
            <<Service>>
            +full_name()
            +perm_address()
            +ckyc_number()
            +images()
        }
    }
    namespace Person {
        class CkycIdentity {
            <<Model>>
            +for(investor_kyc)
            +record_download!()
            +otp_block_reason()
            +current_submission()
        }
    }
    namespace Registration {
        class RegistrationDetails {
            <<FormObject>>
            +ready?()
            +problems()
        }
        class CkycSubmission {
            <<Model>>
            +apply_digio_status!()
        }
        class Submit {
            <<Service>>
            +call()
        }
        class RegistrationPayload {
            <<Service>>
            +payload()
            +with_files()
        }
        class CkycSubmitJob {
            <<Job>>
        }
        class CkycStatusPollJob {
            <<Job>>
        }
    }
    CkycConnection --> Client
    Client --> Record
    CkycIdentity --> CkycSubmission
    Submit --> CkycSubmission
    Submit --> RegistrationPayload
    RegistrationPayload --> RegistrationDetails
    CkycSubmitJob --> Client
    CkycStatusPollJob --> Client
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| ckyc_connections : "has one"
    entities ||--o{ ckyc_identities : "has"
    ckyc_identities ||--o{ investor_kycs : "used by"
    ckyc_identities ||--o{ ckyc_submissions : "has"
    investor_kycs ||--o{ ckyc_submissions : "source of"
    ckyc_connections {
        bigint id PK
        bigint entity_id FK "unique"
        string environment "uat | live"
        string re_id
        string branch_code
        string region_code
        string service_url
        string api_client_id
        text api_client_secret "encrypted"
        string status "not_tested | connected | failed"
        datetime last_tested_at
        string last_test_message
        date encryption_cert_expires_on
        date signing_cert_expires_on
        date mtls_cert_expires_on
        json expiry_alerts
    }
    ckyc_identities {
        bigint id PK
        bigint entity_id FK
        string pan "normalised"
        string customer_type "individual | legal_entity"
        string customer_ref "CH-entity-id, unique"
        string ckyc_number
        string ckyc_reference_id
        datetime consent_on_file_at
        string ckyc_status
        bigint current_submission_id FK
        integer otp_send_count
        datetime otp_sent_at
    }
    ckyc_submissions {
        bigint id PK
        bigint entity_id FK
        bigint ckyc_identity_id FK
        bigint investor_kyc_id FK
        string kind "registration | update"
        string status
        string digio_reference_id
        string digio_status
        text remarks
        string result_ckyc_number
        json request_snapshot
        json response_log
        json matches
        date decision_deadline_on
        string decision "CM | NM"
        bigint decided_by_id FK
        datetime decided_at
        integer attempts
        datetime next_poll_at
        bigint submitted_by_id FK
        datetime submitted_at
        datetime finished_at
    }
    investor_kycs {
        bigint ckyc_identity_id FK "NEW"
        json ckyc_details "NEW"
    }
    kyc_datas {
        integer api_version "NEW, default 1"
    }
    ckyc_districts {
        bigint id PK
        string state_code
        string state_name
        integer district_code
        string district_name
        string pincode
    }
```

**Indexes:** `ckyc_connections(entity_id)` unique · `ckyc_identities(entity_id, pan)` unique · `ckyc_identities(customer_ref)` unique · `ckyc_identities(entity_id, ckyc_status)` · `ckyc_submissions(ckyc_identity_id, created_at)` · `ckyc_submissions(status, next_poll_at)` · `investor_kycs(ckyc_identity_id)` · `ckyc_districts(pincode)` · `ckyc_districts(state_code, district_code)`.

**Schema changes**

**`ckyc_connections`** (new): one row per entity describing its hosted service.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` + unique index | Added | One connection per fund |
| `environment` | Added, string `uat`/`live` | Gate `enable_ckyc` on Live |
| `re_id`, `branch_code`, `region_code` | Added | Shown to ops; needed for support with Digio/CERSAI |
| `service_url` | Added | Where ③ calls |
| `api_client_id`, `api_client_secret` (encrypted) | Added | Basic auth to the container |
| `status`, `last_tested_at`, `last_test_message` | Added | Test outcome, gating |
| `*_cert_expires_on` | Added, dates | Expiry alerts |
| `expiry_alerts` | Added, JSON | Alert each cert once |
| `encryption_cert_pem`, `signing_cert_pem`, `mtls_cert_pem` | PEM text columns (A16) | Public certs for download and expiry |

**`ckyc_identities`** (new): one registry person per entity + PAN.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `pan` + unique index | Added | Identity key |
| `customer_type` | Added | INDIVIDUAL / LEGAL_ENTITY for Digio |
| `customer_ref` + unique index | Added | Digio's `customer_id` |
| `ckyc_number`, `ckyc_reference_id` | Added | Registry ids |
| `consent_on_file_at` | Added | Lifetime consent |
| `ckyc_status` + index | Added | List column/filter without per-row queries |
| `current_submission_id` | Added | One-in-progress lock target |
| `otp_send_count`, `otp_sent_at` | Added | OTP limits per identity |

**`ckyc_submissions`** (new): append-only attempts.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `ckyc_identity_id`, `investor_kyc_id` | Added | Scope, identity, source KYC |
| `kind`, `status` | Added | Lifecycle |
| `digio_reference_id`, `digio_status` | Added | Support and status mapping |
| `remarks`, `result_ckyc_number` | Added | Outcome shown to users |
| `request_snapshot`, `response_log` | Added, JSON (redacted) | Audit |
| `matches`, `decision_deadline_on`, `decision`, `decided_by_id`, `decided_at` | Added | Possible duplicates |
| `attempts`, `next_poll_at` + index with status | Added | Retry and poll scheduling |
| `submitted_by_id`, `submitted_at`, `finished_at` | Added | Audit, notifications |

**`ckyc_districts`** (new): registry masters from Digio's sheet (20,449 rows, 831 districts). Columns as in the diagram; indexes for pincode and state+district lookups.

**Changes to existing models:**
- `investor_kycs`: `ckyc_identity_id` (FK, index), `ckyc_details` (JSON). Flag for approval: `InvestorKyc` gains a `before_save` and `belongs_to :ckyc_identity, optional: true`.
- `kyc_datas`: `api_version` integer default 1; OTP columns stay (old rows) but are no longer written.
- `users.json_fields`: `ckyc_officer_designation`, `ckyc_officer_emp_code`, `ckyc_officer_ckyc_id` for users tagged `CkycOfficer` (no new column; `entity_settings.ckyc_officers` removed by `20261203100000`).
- `EntityEnabled`: `enable_ckyc` validation changes (D10).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `CkycConnection#client` → `Ckyc::Client.new(base_url:, client_id:, client_secret:)`; raises `Ckyc::NotUsable` unless `usable?` (test path bypasses) | ③ never reads entity settings |
| ③ → ② | HTTPS/HTTP over private IP, Basic auth, JSON or multipart; 10/30 s timeouts | ② never calls CapHive |
| ⑤ → ③ | `search/initiate/download` with `customer_ref` from ④ | ⑤ never builds URLs |
| ⑥ → ⑤ | `Ckyc::Lookup#download_with_form` / face-check download | ⑥ never calls ③ directly |
| ⑤ → ④ | `CkycIdentity#record_download!(ckyc_number:, reference_id:)` | ④ never calls ③ |
| ⑦ → ⑧ | `RegistrationDetails#ready?`, `Ckyc::RegistrationPayload` | ⑦ has no side effects |
| ⑧ → ③ | `register`, `customer_status`, `probable_matches`, `decide` | only from jobs/services |
| ⑧ → ④ | `ckyc_status=`, `ckyc_number=`, `current_submission=` via `CkycSubmission#apply_digio_status!` | single writer of status |
| ④ → ⑨ | `ckyc_status`, `ckyc_number`, `current_submission` | ⑨ read-only |

### Cross-cutting concerns

#### Transactions and queries

- `Ckyc::Submit`: `identity.with_lock { refuse if in progress; create submission; identity.update!(current_submission:, ckyc_status: "waiting_to_send") }`, then enqueue after commit.
- `CkycSubmission#apply_digio_status!`: one transaction updating submission + identity.
- KYC list: `includes(:ckyc_identity)`; filter via `joins(:ckyc_identity).where(ckyc_identities: { ckyc_status: … })`.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Hosted service unreachable (lookup) | the user | flash + `UserAlert` | "registry isn't responding" |
| Submit retries exhausted | submitter | `CkycSubmissionNotifier` (bell + email) | status Failed with reason |
| Poll errors 10× in a row for a connection | CapHive ops | **Not built:** the poll only logs a warning (open item) | connection + count |
| Cert expiring in 30 days | CapHive ops | email to support address | entity, cert, date |
| Unexpected exception | dev | Sentry, call log entry | as `CkycKraService#unexpected_failure` today |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All app code in `app/packs/core/investor_kycs` (+ `ckyc/` subfolders); admin controller in `core/base` admin | existing pack | ①–⑨ |
| 2 | Thin controllers | Controllers authorize + call `Ckyc::Submit`, `Ckyc::DecideMatch`, `CkycKraService` | `KycDatasController` → `CkycKraService` | ⑤ ⑧ ⑨ |
| 3 | Single responsibility | Client = HTTP; Record = reading; Payload = mapping; Submit = state | `KycVerify` split | ③ ⑤ ⑧ |
| 4 | Reuse before you add | `KycData` call log, OTP screen, Compare/pre-fill, `Document#send_for_esign`, `UserAlert`, `BaseNotifier`, `EncryptedSecretField` | named | ⑤ ⑥ ⑨ ① |
| 5 | Configuration as data | Officers are tagged users (`CkycOfficer`) | users | ⑦ ⑥ |
| 6 | Explicit state machines | Connection + submission statuses with transitions in one method each | `submission_status` on KYC | ① ⑧ |
| 7 | Append-only audit | Submissions never edited after terminal; `audited` on connection + identity | `audited` | ⑧ ① ④ |
| 8 | Background work | Submit, poll, expiry, consent-download in Sidekiq; poll in sidekiq-cron (`config/initializers/sidekiq.rb`) | `KycReminderJob` | ⑧ ⑥ |
| 9 | Notifications | `CkycSubmissionNotifier < BaseNotifier` | `InvestorKycNotifier` | ⑨ |
| 10 | UI | Card panel (redirects, A41), Stimulus face capture, existing card styles | `_bank_verification` | ⑨ ⑥ |
| 11 | Queries and data | Denormalised `ckyc_status`; ransack scope allowlisted | `ransackable_scopes` | ⑨ |
| 12 | AI | not needed — no AI | — | — |
| 13 | Rollout | Per-entity connection + `enable_ckyc`; phases shippable alone | `enable_embedded_esign` | all |
| 14 | YAGNI / DRY | No holder join table, no SQS consumer, PAN-only search | — | ④ ⑧ |

#### Performance

- Volumes: lookups and submissions are per investor (tens to hundreds per fund per month); polls bounded by in-progress submissions.
- Nothing slow in requests except interactive lookups (bounded by 30 s timeout, as today).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| KYC list with CKYC column | 25–500 KYCs | ≤ current + 1 | `includes(:ckyc_identity)` | identity status per row |
| CKYC panel (KYC show) | 1 KYC | ≤ 6 | identity + current submission + source KYC name in one `includes` | — |
| Possible duplicates page | ≤ 10 matches | ≤ 5 | matches stored as JSON on the submission | no registry call on view |
| Admin › CKYC connections index | ≤ 100 | ≤ 4 | `includes(:entity)` | — |
| `CkycStatusPollJob` | N in-progress | 1 + 2 per row | `find_each` on `(status, next_poll_at)` | identity loaded with submission |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Every new action calls `authorize`; records loaded via `policy_scope`; `CkycSubmissionPolicy` delegates to `InvestorKycPolicy`; admin via Administrate super-user | `KycDataPolicy`, `CkycSubmissionPolicy`, `InvestorKycPolicy#ckyc_register?` | X23–X26 |
| 2 | Tenant isolation | Connection/identity/submission carry `entity_id` (`attr_readonly`; submission also its identity, KYC and kind); identity found by KYC's entity; submission entity = KYC entity validated | models | X24 |
| 3 | Mass assignment | `ckyc_details` permitted keys are `RegistrationDetails.permitted` (its attributes); no status/ids permitted | controllers | E31 |
| 4 | No code from data | Digio status mapped through frozen lists; no `send`/`constantize` | `CkycSubmission::DIGIO_*` | E40 |
| 5 | Injection | ActiveRecord only; ransack scope allowlisted | `InvestorKyc.ransackable_scopes` | E47 |
| 6 | Background jobs | Jobs take ids, reload through entity; skip if state moved on | jobs | E36 |
| 7 | Files and documents | Upload sizes checked; files read from Active Storage of the KYC's own documents only; photo ≤ 500 KB | `RegistrationPayload`, `ckyc_face_auth` | X16, X14 |
| 8 | AI / LLM | N/A — no AI calls | — | — |
| 9 | Webhooks, tokens, links | No inbound webhook (polling); e-sign callback is the existing verified one | — | — |
| 10 | Rate limiting and cost | OTP limits per identity; every paid CKYC call (lookup, OTP, download, consent, face check, register, update, decide) behind rack-attack `ckyc_calls/ip` (30/min per IP; a fund's office may share one address) | `config/initializers/rack_attack.rb` | E17 |
| 11 | Audit and logging | `audited` on connection (not secret/certificates) and identity (number, status, consent, current submission); submissions append-only; PAN/OTP/photos redacted in logs and call logs | `Ckyc::Client#redact` | E20 |
| 12 | Verification | Brakeman + bundler-audit clean on this change; `features/security/ckyc_access.feature` | — | X23–X29 |
| 13 | Stored paths and merge fields | The consent PDF is drawn from fixed fields in code; no templates or dotted paths | `Ckyc::ConsentDocuments` | — |
| 14 | File names from data | Multipart part names generated (`file01.jpg`), never from user input | `RegistrationPayload` | E38 |
| 15 | Hosts and URLs | `service_url` admin-set; validated to private IP/host allowlist (`CKYC_ALLOWED_HOSTS`) | `CkycConnection` validation | X3 |
| 16 | Enforce at the endpoint | Register/decide/ckyc_face_auth re-check policy at the action; buttons only mirror it | controllers | X25, X26 |
| 17 | Impersonation | Support impersonation cannot use face check (live photo must be the investor) | `KycDataPolicy#ckyc_face_auth?` | X27 |
| 18 | Second person on money | N/A — no money figures | — | — |
| 19 | Verification flags | `ckyc_status`, `ckyc_number` never permitted from params | strong params | E31 |
| 20 | Security events | Connection create/secret replace/enable_ckyc change → `SecurityEvents.record` (`ckyc_connection.changed`) | `CkycConnection` callbacks | H3 |
| 21 | PII and secrets | `api_client_secret` encrypted + `EncryptedSecretField`; `pan`, `ckyc_details`, `otp`, `photo`, `b64_photo`, `base64_file`, `poa_number`, `request_snapshot` in `filter_parameters`; `DevPiiScrubber` covers `ckyc_identities.pan`, `investor_kycs.ckyc_details`, submissions' snapshot/log/matches, the connection secret | models, initializer | E5 |
| 22 | Emails that carry access | Notifications link to the KYC page (sign-in required); no attachments | `CkycSubmissionNotifier` | — |
| 23 | Front end | Face capture and the district picker use no innerHTML (options built as elements); status texts rendered by ERB escaping; `back_to` return addresses kept only when they are paths on this site | Stimulus, `KycDatasController#safe_back_to` | X29 |
| 24 | Inbound and switch-on | No inbound; per-entity switch-on in post-deploy | — | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature — lives in [business-rules.md](business-rules.md) (H1–H29, E1–E54, X1–X31). The cards above cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only; Digio's service is faked by `CkycFake` (`features/support/ckyc_fake.rb`), a stateful WebMock fake modelled on Digio's guide and Postman (A14). It has never been compared with the real service.
- Step files `features/step_definitions/ckyc_*_steps.rb`.
- Traceability: every scenario has `# H4 — …` above it; code comments name the IDs they implement.

### Risks and open questions

- Digio's service is single-tenant → CKYC host carries one container per fund; mitigation: provisioning script + per-fund health check in Admin.
- Probable-match API may need a dashboard JWT (per Postman); built with the normal API login (A18) → confirm in UAT; fallback: log in to the container's dashboard API with a service user and cache the JWT.
- OTP channel semantics differ in Digio's guide → spike; UI supports both.
- "No changes to send" is recognised from Digio's remarks by a guess at the wording (A46) → confirm in UAT; until then such an update shows "Updated".
- Undertaking signature requirement unknown → left to the service's template, unsigned (A36); add DSC/e-sign later if CERSAI rejects.
- Consent form request expiry unknown → job re-initiates when expired.
- Unsolicited registry notices (a record changed by another institution) arrive on the SQS queue, which the app doesn't read → registry-side changes are invisible to the fund; add an SQS consumer later (D5).
- Repeated poll failures only log a warning; no ops alert yet (see Exception handling).
- Disaster recovery: the CKYC host exists only in ap-south-1 and CERSAI approves only its Elastic IP; a failover to ap-south-2 breaks CKYC until a host is built and approved there.
- One PAN on an individual KYC and a non-individual KYC: the identity keeps the first type and nothing warns the user.
- A submission whose status never ends (E54 without a number, X31 with the connection down) is polled every 2 hours indefinitely; no cap or alert yet.
- Still to confirm in UAT: SUCCESS carries `ckyc_no` (A52), the "no changes" wording (A46), sizes after Digio's compression (A37), the API login for possible duplicates (A18), the "no record" wording the connection test relies on (E51).
- Not yet done: `pulumi preview` for the CKYC host (task 8.1), live photo on a real device (task 8.8).

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Multi-tenant Digio deployment? | Plan per fund | Ask Digio (spike) |
| 2 | Digio billing key per fund or CapHive? | Per fund | Business, deferred |
| 3 | CapHive pricing for CKYC | — | Business, deferred |

### Assumptions

Made while the product owner was away; each is listed for confirmation. The same list, in business terms, is in [`docs/modules/investors/ckyc_2_0_how_it_works.md`](../../../docs/modules/investors/ckyc_2_0_how_it_works.md#decisions-made-while-building-please-confirm).

| # | Assumption | Where it shows in the design |
|---|---|---|
| A1 | Digio's service is single-tenant: one container per fund | D1, ② |
| A2 | Status by polling `/customer/{id}` every 5 min; no SQS consumer | D5, ⑧ |
| A3 | Only CapHive admins (Administrate, `super_user?`) manage connections | ① |
| A4 | Register / update / decide require `InvestorKycPolicy#kyc_approver?` (KYC approve permission); lookup requires `KycDataPolicy#update?` (KYC create permission); editing CKYC details requires `InvestorKycPolicy#update?` | ⑨ |
| A5 | Verifying officers are the fund's users tagged `CkycOfficer`, details in `users.json_fields` (was `entity_settings.ckyc_officers` until 2026-12-03). Why: one record per person, so names can't drift and deactivating a user removes them; it follows the app's existing tag pattern (Compliance, FundOps) | ⑦ |
| A6 | The undertaking goes unsigned (now the service's own template, A36) | ⑧ |
| A7 | Superseded by A36: the declaration is not generated or e-signed; an uploaded copy tagged "CKYC Declaration" is sent | D8 |
| A8 | No migration of 1.0 `kyc_datas`; `api_version` defaults to 1 | D11 |
| A9 | CapHive pays Digio for each fund's copy (confirmed by the user 2026-12-03) and gets the fund's Digio auth key; any CERSAI charges are the fund's | — |
| A10 | Face check only when `current_user` is the KYC's investor user and not impersonated | D9 |
| A11 | Districts/pincodes imported from Digio's master sheet into `ckyc_districts` | D6 |
| A12 | Re-search only when no reference id or last search > 15 days | ⑤ |
| A13 | Digio's `customer_id` is `CH-<entity_id>-<identity_id>` | ④ |
| A14 | Until the spike, Digio responses are modelled on the guide + Postman examples (WebMock fixtures) | Testing |
| A15 | The connection test searches PAN `CKYC_TEST_PAN` (default `ABCDE1234F`); found or not found both count as Connected | ① |
| A16 | Certificates are stored as PEM text columns (not file attachments); expiry is read from the PEM | ① |
| A17 | Only CapHive **super** users (not support) manage CKYC connections | ① |
| A18 | Probable-match APIs use the same Basic API login as the rest (Postman shows a dashboard JWT) | ⑧ |
| A19 | A search answer carries a registry reference id per record, not the CKYC number; the number is known only after a download, so the lookup shows name + KYC date (H4) | ⑤ |
| A20 | An initiate answered with mode `OTP` counts as one OTP sent, for individuals and legal entities alike; the limits (3 per 30 min, 90 s apart) are per identity, across the person's KYCs | ⑤ |
| A21 | Looking up again on a row CKYC 1.0 filled turns it into a 2.0 row, only once the fund has a usable 2.0 connection (A51); the 1.0 answer is then kept in its call log | ⑤ |
| A22 | A 401/403 from the service during a lookup marks the connection Failed and emails ops (CKYC pauses for the fund until it is re-tested) | ①⑤ |
| A23 | The KYC keeps its PAN as typed (inner spaces too); the identity compares PANs without spaces or case | ④ |
| A24 | A record with neither mobile nor email can't be fetched until phase 4's consent form / face check; until then the user is told so | ⑤⑥ |
| A25 | CapHive generates the consent form itself (HexaPDF) following CERSAI's "Consent to Access and Download My CKYC Record" template, addressed to the fund (name + FI code); it is signed through the fund's configured e-sign provider by the KYC's first e-sign email, else the investor's primary email | ⑥ |
| A26 | The auth factor sent with PHYSICAL and FACEAUTH is the KYC's date of birth (`DOB`, dd-mm-yyyy); legal entities get no fallback in this release (their records always take an OTP) | ⑥ |
| A27 | Generated forms carry owner tag `CKYC Consent Form`; a wet-signed form the fund uploads carries `CKYC Download Consent`, and "Use uploaded form" sends the newest one | ⑥ |
| A28 | "No OTP possible" is read from initiate's answer: mode `""` with `consent_check: false` (guide §5.8, "when OTP not available") | ⑤⑥ |
| A29 | The face check is offered only to an investor user on their own KYC, never while support is signed in as them; the photo must be under 500 KB | ⑥ |
| A30 | If the journey has expired when the form is signed, the job opens a new PHYSICAL journey once and retries the download | ⑥ |
| A31 | A fund's company admin tags its verifying officers (`CkycOfficer`) and sets their designation, employee code and 14-digit CKYC number on the user page. Only a company admin may change the tag or those fields; an employee's own profile edit keeps them as they were, and a custom-fields (`properties`) save never drops them (X47, X48) | ⑦ |
| A32 | CERSAI's district master comes from Digio's files: district names from the "CKYC Upload Request Payload" workbook, pincodes from its `pincode_master_2_0` script, saved as `db/data/ckyc/*.csv` and loaded with `EXECUTE=1 rake ckyc:import_districts` (re-run when Digio sends new lists) | ⑦ |
| A33 | KRA's state is KRA's own numeric code, so the form takes state and district from the pincode when CERSAI's master has only one | ⑦ |
| A34 | The CKYC details form saves even when incomplete and lists what is missing; the photo, PAN and proof-of-address images are picked from documents already on the KYC | ⑦ |
| A35 | Sending retries run from `CkycStatusPollJob`'s 5-minute tick (`next_poll_at` backs off 5 → 10 → 20 → 40 min; failed after 5 attempts), not Sidekiq's own retry, so the schedule survives restarts and is visible on the row | ⑧ |
| A36 | The undertaking is left to the service, which attaches CERSAI's template when the client sends none (Digio payload workbook: `KYC_UNDERTAKING` default "Server template"); the investor's declaration (optional there) is sent only when the fund uploaded one tagged "CKYC Declaration" | ⑧ |
| A37 | The size check counts our files against 440 KB: the 500 KB cap less the 60 KB the service keeps for the undertaking. Digio's own compression is not counted until the UAT spike shows it | ⑧ |
| A38 | A KYC that sent a CKYC submission can't be deleted: submissions are the record of what went to the registry | ⑧ |
| A39 | A registration first searches the PAN again when the person's last search is older than 15 days, since the service sends the search key from our own search (workbook: `search_key` "Key stamped by our search") | ⑧ |
| A40 | Payload values the KYC doesn't hold: account type NORMAL, RESIDENT, nationality IN, no disability, permanent address an exact match with the OVD, ID as a certified copy checked against the original, KYC verification date = declaration date; an Aadhaar proof sends its last 4 digits only | ⑧ |
| A41 | Register / Update answer with a redirect back to the KYC's CKYC card rather than a Turbo Stream replace | ⑨ |
| A42 | The KYC list's CKYC column shows the status as text: the shared list grid prints plain values, not badges | ⑨ |
| A43 | Registration outcomes notify only the user who clicked Register (bell + email, `CkycSubmissionNotifier`) | ⑨ |
| A44 | A registry-confirmed match (`APPROVED` + `record_status: CONFIRM_MATCH`) keeps the submission polling with the note "Matched to an existing registry record"; it ends Registered at the later `SUCCESS` (guide 6.8), not at the match itself | ⑧ |
| A45 | "Most recently verified KYC" for an update is the verified KYC changed most recently (`updated_at`): KYCs keep no verification time | ⑧ |
| A46 | "No changes to send" is shown when an update ends `SUCCESS` with remarks saying there was nothing to change (/no changes?/difference/modification/); the exact wording is confirmed in the UAT spike | ⑧ |
| A47 | Possible duplicates are stored on the submission for the matches page; the other people's photographs are dropped once the decision is sent | ⑧ |
| A48 | The decision deadline is the service's `expiring_in` days from when CapHive saw the request (15 when absent); the daily sweep fails it the day after | ⑧ |
| A49 | The CKYC paid-call throttle is per IP at 30 a minute, not per user at 10. Why: Rack::Attack runs before the app knows the user; a fund's office often shares one address | Key on the signed-in user once Rack::Attack can read it cheaply |
| A50 | A `back_to` return address is kept only when it is a path on this site; anything else falls back to the KYC's CKYC comparison. Why: Stops `javascript:` links and off-site redirects (X29) | — |
| A51 | A CKYC 1.0 download stays as it is while the fund has no usable 2.0 connection; when a lookup does switch the row to 2.0, the 1.0 record is copied into the call log first. Why: A lookup started before the fund is connected would otherwise erase a record it can't replace (E52, code review) | — |
| A52 | Digio's SUCCESS status carries the CKYC number (`ckyc_no`); a SUCCESS without one keeps the submission "Awaiting registry" and polls again. Why: A registration with no number would look unregistered and offer Register again (E54). Confirm in the UAT run | UAT run |
| A53 | Staging uses Digio's UAT service: `CKYC_ALLOW_UAT=1` (ignored in production) lets a Connected UAT connection be used and Enable CKYC be switched on. Why: D10 allows only Live connections, which staging can't have (E49) | — |
| A54 | Each fund's UAT round runs on the staging stack (staging CKYC host, the fund's UAT credentials); production holds only the fund's Live copy. Why: `CKYC_ALLOW_UAT` is ignored in production, so a UAT connection there can pass Test connection but never serve lookups; the same fund code on two stacks never collides | runbook § 2 |
| A55 | A kept search reference the registry refuses *as a reference* (invalid, expired, not found) is dropped, so the next lookup searches again; other refusals (limits, throttling) keep it. The search before a registration keeps its reference only when it found exactly one record, and a refused search changes nothing. Why: a stale reference would otherwise be reused for up to 15 days (E59, E62, X37) | ④ ⑤ |
| A56 | Only an Indian-shaped PAN (5 letters, 4 digits, 1 letter) gets a CKYC identity; KYCs saved before this release are linked by `ckyc:link_identities` after deploy, and Register links one on demand. Why: the PAN field also holds foreign tax ids (up to 15 characters), and old KYCs had no identity (X32, E55) | ④, post-deploy |
| A57 | Pre-fill fills every blank CKYC detail except those the user emptied on purpose (showing a value, saved blank; kept in `ckyc_details["_cleared"]`). Why: a cleared middle name must stay cleared (E57), but details saved before the lookup must still fill from it (E61) | ⑦ |
| A58 | Each fund's private keys, JWT keys and Digio's `ckyc-properties.yml` are backed up into the IRM repo as `config/ckyc_keys/<env>/<fund>.yml.enc`, encrypted with that environment's credentials key, like the credentials files (the user's choice over AWS Secrets Manager, 2026-12-03). Why: they existed only on the CKYC host's data disk; losing it meant new keys and a fresh CERSAI approval for every fund. The key files stay out of git, so the repo alone can't open the backups. Public certificates are kept unencrypted in IRM-Infra `ckyc/certificates/` | ⑦ |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| ckyc-host | staging_in, production_in | `cd IRM-Infra && pulumi config set manage_ckyc_host true`, set `ckyc_host_ami`, `pulumi preview` (CKYC resources only), then `pulumi up` | Hosted services need a host + Elastic IP | Host reachable from app SG; EIP noted |
| ckyc-link-identities | staging_in, production_in | `bin/rails ckyc:link_identities` then `EXECUTE=1 bin/rails ckyc:link_identities` | KYCs saved before this release get their CKYC identity, so the list's CKYC column and filter see them (A56) | dry-run count matches; "Linked N KYCs" |
| ckyc-districts | staging_in, production_in | `bin/rails ckyc:import_districts` then `EXECUTE=1 bin/rails ckyc:import_districts` | Registration validation masters | 20,449 rows (831 districts); dry run counts match |
| ckyc-allowed-hosts | staging_in, production_in | set `CKYC_ALLOWED_HOSTS=<host private IP>` in env; on staging only also `CKYC_ALLOW_UAT=1`; restart app and Sidekiq | `service_url` allowlist; staging uses Digio's UAT (A53) | env set |
| ckyc-poll-schedule | staging_in, production_in | none: Sidekiq cron registers `CkycStatusPollJob` (5 min), `CkycCertificateExpiryJob` and `CkycDecisionExpiryJob` (daily) at boot | Status polling, decision deadlines | all three on the Sidekiq cron page |
| ckyc-uat-fund | staging_in | One test fund end to end against Digio's UAT: [staging test plan](../../../docs/operations/ckyc_staging_test_plan.md) | Prove it before any fund goes live | Test plan signed off |
| ckyc-per-fund | production_in | Per fund: `IRM-Infra/ckyc/provision_fund.sh <code> live <port>`, add connection in Admin, Test, enable CKYC ([runbook](../../../docs/operations/ckyc_host_runbook.md) § 2) | Go live per fund | Connection Live + Connected |
| ckyc-none-us | production_us | None — CKYC is India only | — | — |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Part 1 picture, then D1–D4, then cards ④ and ⑧. |
| What ships first? | Phase 2 (connections) and phase 3 (lookup) together restore CKYC lookup. |
