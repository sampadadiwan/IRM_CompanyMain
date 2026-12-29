# Restore CKYC 1.0 — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/ckyc-1-0-lookup/spec.md) ·
> [Business rules](business-rules.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Mermaid diagrams and tables; real names inside them.

> **Zoom one picture.** Part 1 draws it in plain words, Part 2 with real names, Part 3 has one card per box,
> Part 4 is reference. ①–⑦ mean the same box everywhere.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Version switch](#-version-switch)
  - [② Lookup form and KRA step](#-lookup-form-and-kra-step)
  - [③ CKYC 1.0 lookup](#-ckyc-10-lookup)
  - [④ CKYC data row](#-ckyc-data-row)
  - [⑤ OTP and choose-record screens](#-otp-and-choose-record-screens)
  - [⑥ Digio v1.3](#-digio-v13)
  - [⑦ CKYC 2.0 gates](#-ckyc-20-gates)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Notifications](#notifications)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

Three phases, one PR:

- **Phase 1, restore.** Brings back CKYC 1.0 (Digio v1.3: search, get_otp, download) **exactly as it was** just
  before #1980 (commit `e430d8ae01^`). The 1.0 lookup code goes back into `KycVerify` and `CkycKraService`, and the
  1.0 screen parts go back into the same views. Adds one server switch: every CKYC screen and job asks the same
  helper which version runs, the same way `ENV.fetch("SMS_OTP_ENABLED")` switches SMS OTPs. CKYC 2.0 goes dark.
- **Phase 2, align to the document.** The restored code predates Digio's v1.3 document
  (`docs/operations/ckyc_1_3_digio/digio_digickyc_guide.md`). The calls move to its paths and sample requests, the replies are read in its
  one shape, and its errors get messages. Download only: no register or update call exists in 1.0.
- **Phase 3, robustness.** Hardens the 1.0 screens with what KRA lookup phase 1 already built: `submit-once`, the
  lookup token, and the mobile kept on the row rather than in the URL.

### The idea in one picture

```mermaid
flowchart LR
    V["① Version switch<br/>which CKYC runs"]
    F["② Lookup form<br/>PAN + mobile"]
    L["③ CKYC 1.0 lookup<br/>search, OTP, download"]
    R["④ CKYC data row<br/>mobile, OTP state, record"]
    S["⑤ OTP screens<br/>enter OTP, choose record"]
    D["⑥ Digio v1.3<br/>the registry"]
    G["⑦ CKYC 2.0 gates<br/>2.0 kept dark"]
    V -- "1.0 or 2.0" --> L
    V -- "is 2.0 on?" --> G
    F -- "PAN + mobile" --> R
    F -- "start lookup" --> L
    L -- "search, OTP,<br/>download" --> D
    L -- "OTP state,<br/>record" --> R
    R -- "pending OTP,<br/>masked mobile" --> S
    S -- "OTP or<br/>chosen record" --> L
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SERVER["Per server"]
        CV["CKYC version<br/>unset = 1.0"]
    end
    subgraph ENT["Per fund"]
        EC["Enable CKYC<br/>+ FI code"]
    end
    subgraph KYC["Per KYC"]
        KD["CKYC data row<br/>api_version 1"]
        OTP["OTP allowance<br/>3 per 30 min"]
        LOG["Call log"]
    end
    CV --> KD
    EC --> KD
    KD --> OTP
    KD --> LOG
```

- The server picks the version. The fund only switches CKYC on.
- Each KYC has one CKYC data row per PAN. The mobile, the OTP state, the call log and the downloaded record all
  live on it.
- 2.0 objects (connection, identity, submission) are not part of 1.0. They stay in the database, unused.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| CKYC 1.0 | Digio's v1.3 CKYC API: search by PAN, OTP to a typed mobile, download. Download only. | `POST /digio-ckyc/v4/client/kyc/ckyc/search` (phase 2) | Not stored |
| CKYC 2.0 | Per-fund hosted Digio service from #1980, parked | `Ckyc::Lookup` | `ckyc_connections`, `ckyc_identities` |
| CKYC version | Server setting; `2` → 2.0, anything else → 1.0 | unset on production | `CKYC_VERSION` env var |
| CKYC data row | A KYC's saved CKYC lookup for one PAN | Ravi's row, PAN ABCDE1234F | `kyc_data` (source `ckyc`) |
| api_version | Which CKYC version prepared the row | `1` | `kyc_data.api_version` |
| Registered mobile | The mobile on the registry record; the OTP goes there | `9820012345` | `kyc_data.phone` |
| CKYC reference id | The record's id for the OTP request; the CKYC number itself comes back masked | `INHELN17011111` | `kyc_data.external_identifier` (phase 2) |
| Pending OTP | An OTP sent in the last 10 minutes, not used yet | request `req-1` | `kyc_data.response_data` (call log) |
| OTP allowance | 3 OTPs per 30 minutes, 90 s apart | "2 more OTPs…" | `kyc_data.otp_sent_at`, `otp_resend_count` |
| Call log | Every registry request and answer, by time | search, send_otp, download | `kyc_data.response_data` |
| Multiple found | Status while the user must choose a record | "Multiple Found" | `kyc_data.status` |
| Lookup token | One-time token so Back + Next reuses the KYC | `lt_8f3a…` | session `kyc_lookup_tokens` |
| submit-once | Stimulus guard that disables a form's buttons after one submit | Next busy | `submit_once_controller.js` |
| Dark | Not shown, refused at the endpoint, no background effect | Register with CKYC | — |

#### CKYC version

- **What:** one env var read by one helper, `Ckyc.v2?`.
- **Why:** both versions live in the code. Exactly one runs on a server.

| Value | Runs | Example |
|---|---|---|
| not set | 1.0 | production, staging |
| `2` | 2.0 | a test server |
| `v2`, `true`, `1`, `" 2 "`? | 1.0, except `" 2 "` (stripped → 2.0) | typo guard |

**What it does NOT cover:** per-fund choice, or changing version without a restart. ENV is read per call, so a
restart is the only way it changes.

```mermaid
sequenceDiagram
    actor A as Arjun (support)
    participant Env as Server env
    participant App as CapHive
    A->>Env: leaves CKYC_VERSION unset
    App->>Env: Ckyc.v2? reads CKYC_VERSION
    Env-->>App: nil
    App-->>App: run 1.0, hide 2.0
```

**Rules**
- Read per call (no memo), so a test can flip it inside a scenario.
- Nothing else reads `CKYC_VERSION`.

#### CKYC data row lifecycle under 1.0

- **What:** the `kyc_data` row that carries one lookup.
- **Why:** the OTP limits, the pending OTP, the call log and the record all hang off it.

| Trigger | Row change | Example |
|---|---|---|
| Next / Fetch CKYC Data | created or reused; mobile set | phone `9820012345` |
| Search: several records | status `Multiple Found` | 2 records |
| Search: one record | `external_identifier` set to the reference id; OTP sent | `INHELN17011111` |
| OTP sent or resent | `otp_sent_at`, `otp_resend_count`, status `OTP Sent` | 1 of 3 |
| OTP cancelled by CKYC (3 wrong OTPs, resends used up) | `otp_cancelled` log entry; allowance kept | 1 left |
| Download OK | status `Success`, `response` set, OTP state cleared | 3 left |
| PAN or mobile changed | record and CKYC number forgotten | — |
| Row has `api_version 2` | moved to 1 at the next lookup | V9.3.18 leftover |

**What it does NOT cover:** CKYC identities. 1.0 never creates or reads them.

```mermaid
sequenceDiagram
    participant F as Form
    participant Row as kyc_data
    participant D as Digio
    F->>Row: PAN + phone
    Row->>D: search (PAN, fi_code)
    D-->>Row: search_response, ckyc_reference_id
    Row->>D: get_otp (ckyc_id, MOBILE_NO phone)
    D-->>Row: request_id
    Row->>D: download (otp, request_id, validate Y)
    D-->>Row: personal_details, image_details
```

**Rules**
- One CKYC row per KYC + PAN (uniqueness already in `KycData`).
- A row that fails validation is never sent (`CkycKraService#fetchable?`).

### Walkthrough: one example, start to finish

Meera (Acme Capital, CKYC + KRA on, FI code `FI123456`) creates a KYC for Ravi Kumar (PAN `ABCDE1234F`, registered
mobile `9820012345`). Production has `CKYC_VERSION` unset.

Legend: ✓ done · **●** we are here (waiting on this, not done yet) · ○ not started.

```mermaid
timeline
    title Ravi's CKYC lookup
    Next : KYC saved : mobile kept on row
    KRA step : Continue to CKYC
    Search : 1 record
    OTP : wrong mobile, fixed : sent to 2345
    Download : wrong OTP, retried : record saved
```

**Part 1 — form and search**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Meera enters PAN, DOB, mobile `99000 11111`, Next | the lookup form (②) saves the KYC and keeps the mobile on the CKYC data row (④) | ✓&nbsp;Details<br>**●&nbsp;KRA**<br>○&nbsp;CKYC&nbsp;OTP<br>○&nbsp;Review |
| 2 | 10:00 | KRA answers Validated; Continue to CKYC | the version switch (①) says 1.0, so the CKYC 1.0 lookup (③) searches Digio (⑥) | ✓&nbsp;Details<br>✓&nbsp;KRA<br>**●&nbsp;CKYC&nbsp;OTP**<br>○&nbsp;Review |
| 3 | 10:00 | One record found | the lookup (③) stores the reference id `INHELN17011111` on the row (④) and asks for an OTP | Same as row 2 |

**Part 2 — mistake and fix**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 4 | 10:00 | Digio refuses: mobile mismatch | the lookup (③) shows "••••••1111 isn't the mobile registered with CKYC…" | Same as row 2 |
| 5 | 10:01 | Meera clicks Change it, enters `98200 12345`, Save | the row (④) forgets nothing yet (no record); the lookup (③) sends an OTP | Same as row 2 |
| 6 | 10:01 | OTP screen: "••••••2345" | the OTP screen (⑤) reads the pending OTP from the row (④) | Same as row 2 |

**Part 3 — stall and finish**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 7 | 10:02 | Meera types `111111` (wrong) | the lookup (③) downloads; Digio (⑥) says "Invalid OTP entered. Remaining attempts:2"; the OTP screen (⑤) stays: "(2 attempts left)" | Same as row 2 |
| 8 | 10:02 | Meera refreshes the page | the OTP screen (⑤) sees the pending OTP on the row (④); no new OTP | Same as row 2 |
| 9 | 10:03 | Ravi reads `482913`; Submit | the lookup (③) downloads; the row (④) stores the record, status Success, OTP state cleared | ✓&nbsp;Details<br>✓&nbsp;KRA<br>✓&nbsp;CKYC&nbsp;OTP<br>**●&nbsp;Review** |

Snapshot at row 6:

```
┌──────────────────────────────────────────────────────┐
│ Details ✓ ── KRA ✓ ── ● CKYC OTP ── Review           │
│ An OTP has been sent by CKYC to the investor's       │
│ registered mobile ••••••2345.                        │
│ OTP [            ]  [Submit]  (busy after one click) │
│ [Resend OTP] available in 1:28 · 2 more OTPs         │
│ Wrong mobile number? Change it · Skip for now        │
└──────────────────────────────────────────────────────┘
```

**What to notice**
- One helper (①) decides the version; the screens don't each work it out.
- The mobile lives on the row (④), so the KRA step and a refresh never lose it.
- Every paid call is behind the OTP limits and `submit-once`.
- No 2.0 object was touched: no identity, no connection, no job.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One switch | `Ckyc.v2?` is the only place that reads the version | [①](#-version-switch) |
| 2 | Restore verbatim | 1.0 code comes back from `e430d8ae01^`, KRA phase 1 changes kept | [③](#-ckyc-10-lookup) |
| 3 | Same screens, small branches | One view per screen; wording and fields differ by version | [⑤](#-otp-and-choose-record-screens) |
| 4 | Dark means refused | 2.0 is refused in policies, not only hidden | [⑦](#-ckyc-20-gates) |
| 5 | Row holds the mobile | No mobile in URLs; survives retries | [④](#-ckyc-data-row) |
| 6 | The document decides | Paths, sample requests and the one reply shape come from Digio's v1.3 document | [⑥](#-digio-v13) |
| 7 | Read only | 1.0 searches, requests OTPs and downloads; it never registers or updates | [⑥](#-digio-v13) |

**FAQ**

| Question | Answer |
|---|---|
| Why not revert #1980? | KRA phase 1 (#1975) changed the same files after it. A revert would undo KRA work. |
| Why keep 2.0 at all? | It will be needed when 2.0 goes live. The user asked for both side by side. |
| Does anything block users today? | Yes: every CKYC lookup fails in V9.3.18. This change fixes that. |
| Is 2.0 data touched? | No. Rows in `ckyc_*` tables stay. Only `kyc_data` rows a 2.0 lookup prepared move back to 1.0 at their next lookup. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    V["① Ckyc.v2?<br/>ENV CKYC_VERSION<br/><i>says which CKYC runs</i>"]:::new
    F["② investor_kycs/_initial_form<br/>InvestorKycsController#compare_kyc_datas<br/>fetch_kra_data, kyc_datas/_form<br/><i>collects PAN + mobile</i>"]:::mod
    L["③ CkycKraService *_v1<br/>KycVerify search_ckyc / send_otp /<br/>download_ckyc_response<br/><i>runs the 1.0 calls</i>"]:::mod
    R["④ KycData<br/>phone, otp_*, response_data<br/>switch_to_ckyc_v1<br/><i>holds one lookup</i>"]:::mod
    S["⑤ KycDatasController<br/>enter_ckyc_otp, choose_ckyc_record<br/><i>OTP and record choice</i>"]:::mod
    D["⑥ fund's DigiCKYC /digio-ckyc/v4/client/kyc/ckyc<br/>CkycConnection<br/><i>the registry</i>"]:::reuse
    G["⑦ Policies + view guards<br/>EntityEnabled, InvestorKyc,<br/>WithESignatures, Ckyc*Job<br/><i>keep 2.0 dark</i>"]:::mod
    V -- "Ckyc.v2? false" --> L
    V -- "Ckyc.v2?" --> G
    F -- "phone on<br/>kyc_data" --> R
    F -- "fetch_ckyc_data" --> L
    L -- "HTTParty POST<br/>JSON" --> D
    L -- "record_otp_sent!,<br/>response" --> R
    R -- "pending_otp_request_id,<br/>masked_phone" --> S
    S -- "otp, reference id" --> L
    click V "#-version-switch" "Open card ①"
    click F "#-lookup-form-and-kra-step" "Open card ②"
    click L "#-ckyc-10-lookup" "Open card ③"
    click R "#-ckyc-data-row" "Open card ④"
    click S "#-otp-and-choose-record-screens" "Open card ⑤"
    click D "#-digio-v13" "Open card ⑥"
    click G "#-ckyc-20-gates" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Version switch | `Ckyc.v2?` (`services/ckyc.rb`), `CKYC_VERSION` | Answers "is 2.0 on?" | Every CKYC request, view, job | 1.0 vs 2.0 | [card ① →](#-version-switch) |
| ② | Lookup form | `_initial_form`, `compare_kyc_datas`, `fetch_kra_data`, `kyc_datas/_form` | Mobile field, validation, hand-off to CKYC | Request | Whether CKYC can start | [card ② →](#-lookup-form-and-kra-step) |
| ③ | 1.0 lookup | `CkycKraService` (`*_v1`), `KycVerify` | Search, OTP, download, choose, messages | Request | Which message, which status | [card ③ →](#-ckyc-10-lookup) |
| ④ | Data row | `KycData` | Mobile, OTP limits, pending OTP, call log, record | Request | Whether an OTP may be sent | [card ④ →](#-ckyc-data-row) |
| ⑤ | OTP screens | `KycDatasController`, `enter_ckyc_otp`, `choose_ckyc_record` | Enter OTP, resend, choose record | Request | Stay or move on | [card ⑤ →](#-otp-and-choose-record-screens) |
| ⑥ | Digio v1.3 | `KycVerify#ckyc_service`, `api_*` | HTTP to the fund's service (`CkycConnection`) | Request | — | [card ⑥ →](#-digio-v13) |
| ⑦ | 2.0 gates | Policies, views, `EntityEnabled`, `InvestorKyc`, `WithESignatures`, jobs, Sidekiq init | Hide and refuse 2.0 | Request, boot, job | Allowed only with 2.0 | [card ⑦ →](#-ckyc-20-gates) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant IK as InvestorKycsController
    participant SVC as CkycKraService
    participant V as Ckyc
    participant KD as KycData
    participant KV as KycVerify
    participant DG as Digio v1.3
    participant KDC as KycDatasController
    M->>IK: POST compare_kyc_datas (PAN, DOB, phone)
    IK->>SVC: fetch_ckyc_data(kyc, phone:, create: true)
    SVC->>KD: save row (api_version 1, phone)
    IK-->>M: redirect download_kra_data (no phone in URL)
    M->>IK: GET fetch_ckyc_data
    IK->>SVC: search_ckyc_data_and_send_otp(row)
    SVC->>V: v2?
    V-->>SVC: false
    SVC->>KV: search_ckyc(row)
    KV->>DG: POST /digio-ckyc/v4/client/kyc/ckyc/search
    DG-->>KV: search_response (ckyc_reference_id)
    SVC->>KV: send_otp(row)
    KV->>DG: POST /digio-ckyc/v4/client/kyc/ckyc/get_otp
    DG-->>KV: request_id req-1
    SVC->>KD: record_otp_sent!
    IK-->>M: enter_ckyc_otp (••••••2345)
    M->>KDC: PUT download_ckyc_with_otp (otp)
    KDC->>SVC: get_ckyc_data(otp, row, req-1)
    SVC->>KV: download_ckyc_response
    KV->>DG: POST /digio-ckyc/v4/client/kyc/ckyc/download
    DG-->>KV: personal_details (no success key)
    SVC->>KD: status Success, response, clear_otp_state!
    KDC-->>M: redirect compare_ckyc_kra
```

### Lifecycles

`kyc_data.status` for a CKYC 1.0 row (stored; "OTP pending" is derived from the call log + `otp_sent_at`):

```mermaid
stateDiagram-v2
    [*] --> Prepared: Next / Fetch<br/>CKYC Data
    Prepared --> MultipleFound: search finds<br/>2+ records
    MultipleFound --> OtpPending: record chosen,<br/>OTP sent
    Prepared --> OtpPending: 1 record,<br/>OTP sent
    Prepared --> NotFound: search finds<br/>nothing
    Prepared --> SendOtpFailed: get_otp refused
    OtpPending --> Failed: download refused
    Failed --> Success: right OTP
    OtpPending --> Success: right OTP
    Failed --> OtpPending: Resend OTP
    Failed --> Prepared: OTP cancelled,<br/>Re-fetch
    SendOtpFailed --> OtpPending: mobile changed,<br/>OTP sent
    Success --> Prepared: PAN or mobile<br/>changed
    NotFound --> Prepared: Re-fetch
```

- Stored values: `nil` (Prepared), `Multiple Found`, `Not Found`, `OTP Sent`, `Send OTP Failed`, `Failed`,
  `Unavailable`, `Success`.
- `OtpPending` is derived (`KycData#pending_otp_request_id`: an OTP sent in the last 10 minutes and not cancelled).

`kyc_data.api_version` (stored):

```mermaid
stateDiagram-v2
    [*] --> V1: created<br/>(default 1)
    V1 --> V2: lookup with<br/>Ckyc.v2? true
    V2 --> V1: lookup with<br/>Ckyc.v2? false
```

### What users see

**At a glance**

| Where in CapHive | Today (V9.3.18) | After this change | Who sees it |
|---|---|---|---|
| New KYC form (CKYC on) | No mobile field | Mobile number field | Fund users, investors |
| KRA step › Continue to CKYC | "not available" error | Search + OTP | Fund users, investors |
| OTP screen | "registered contacts" list | "registered mobile ••••••2345", Change it | Fund users, investors |
| Choose record | "Use this record" | "Send OTP to this record"; each record shows the last 4 digits of its mobile | Fund users, investors |
| KYC data form (CKYC) | No mobile field | Mobile number field | Fund users |
| KYC page | CKYC panel | No panel | Fund users |
| KYC list | CKYC column + filter | Neither | Fund users |
| Admin menu / user form | CKYC connections / officer fields | Neither | Support / company admin |

Main journey: see the [proposal's Workflow Journey](proposal.md#workflow-journey). This design adds no new screen.

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| New KYC lookup form | form | itself before #1980 (FormCard) | unchanged | none | `turbo: false` full page (as today) | none | none | Continue without / Next | mobile ⓘ tooltip, existing intro box | no |
| CKYC OTP screen | form | itself before #1980 | unchanged | none | `turbo: false`, 422 re-render on error | none | none | Submit, Resend OTP, Change it, Skip | existing alert + tooltip; attempts left on a wrong OTP | no |
| Choose CKYC record | form | itself before #1980 | unchanged | none | `turbo: false` | none | none | Send OTP to this record, Skip | existing alert | no |
| CKYC data form | form | itself before #1980 | unchanged | none | unchanged | none | none | Save | mobile ⓘ tooltip | no |

- No new screen, partial or CSS. Every change is a field or wording restored, or a guard.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | `CKYC_VERSION` env var, read by `Ckyc.v2?` | Same on every server, sits beside the other CKYC env vars |
| D2 | 1.0 lookup restored inside `CkycKraService` and `KycVerify` | Verbatim restore; shares KRA's helpers |
| D3 | Restore from `e430d8ae01^`, keep KRA phase 1 | KRA work after #1980 must survive |
| D4 | One view per screen, small version branches | No duplicate screens |
| D5 | Dark = policy refusal + view guard + hook/job guard | Hidden buttons alone aren't safe |
| D6 | 2.0-prepared rows move back to 1.0 at the next lookup; any 2.0 answer stays | V9.3.18 leftovers must not get stuck |
| D7 | Mobile kept on the CKYC data row, not in URLs (phase 3) | PII out of logs; survives retries |
| D8 | KRA phase 1's guards extended to CKYC-on screens (phase 3) | Double-click and Back safety for 1.0 |
| D9 | 2.0 tests tagged `@ckyc-v2` and commented out | User decision; restored later |
| D10 | Digio's v1.3 document, its sample requests, one reply shape (phase 2) | Never used live; the document is all we have |
| D11 | No migration | Every 1.0 column still exists |
| D12 | The three calls aligned to the document (phase 2) | The restored calls use old paths and fields |
| D13 | `Ckyc::Record` reads one download shape (phase 2) | The document's download is the shape 2.0 already reads |
| D14 | Resend = empty-OTP download on the pending request (phase 2) | The document's resend; keeps one request id |
| D15 | A cancelled OTP is forgotten without refilling the allowance (phase 2) | Cost control stays honest |
| D16 | Download only, individuals only (phase 2) | User decision; OTP exists only for individuals |
| D17 | 1.0 calls go to the fund's own DigiCKYC service through its `CkycConnection` (phase 2) | The document's API is client-hosted Docker, not Digio's cloud (user decision, 7 Dec 2026) |
| D18 | Certificate-expiry email under both versions; 1.0's `.cer` in the connection's signing certificate | An expired key stops every lookup for the fund (user decision, 7 Dec 2026) |
| D19 | `ckyc:keys:backup` keeps 1.0's binary keystore | The fund's key exists only on the CKYC host's disk |

#### D1. CKYC_VERSION env var, read by Ckyc.v2?

- **Problem:** both versions are in the code. Something must pick one, the same way everywhere. For example,
  production must run 1.0 while a test server runs 2.0.
- **Decision:** env var `CKYC_VERSION`. `Ckyc.v2?` returns true only when its stripped value is `"2"`. It is a
  module method in `app/packs/core/investor_kycs/services/ckyc.rb`, the explicit namespace file for the existing
  `ckyc/` folder.
- **Why:**
  - The other CKYC settings (`CKYC_ALLOWED_HOSTS`, `CKYC_ALLOW_UAT`) are already env vars in `.env.*.in`.
  - Unset means 1.0, so production and staging need no deploy step.
  - It is read per call, so a Cucumber `Around` hook can set it for `@ckyc-v2`.
- **Not chosen:** Rails credentials (a re-encrypt per change); an entity permission (2.0 must not be switchable by
  a fund); a memoised constant (tests couldn't flip it).
- **Where:** `Ckyc.v2?`; called by ③, ⑤, ⑦ and `config/initializers/sidekiq.rb`.

#### D2. 1.0 lookup restored inside CkycKraService and KycVerify

- **Problem:** the four public methods (`search_ckyc_data_and_send_otp`, `send_ckyc_otp`, `get_ckyc_data`,
  `choose_ckyc_record_and_send_otp`) now call `Ckyc::Lookup`. The controllers call them.
- **Decision:** each public method branches once: `Ckyc.v2?` → the existing 2.0 body, else the 1.0 body restored
  as a private `*_v1` method. `ckyc_failure_message` and `log_ckyc_failure` come back as private methods.
  `KycVerify#search_ckyc`, `#send_otp`, `#download_ckyc_response` and their `api_*` methods come back under their
  old names.
- **Why:**
  - Controllers keep one call site.
  - The 1.0 bodies use `not_fetchable_reason`, `unexpected_failure` and `registry_detail`, which KRA shares.
    Keeping them in the same class avoids extracting those.
  - The restored text can be diffed against `e430d8ae01^` line by line.
- **Not chosen:** a separate `Ckyc::LookupV1` class. It would need the KRA-shared helpers moved first, so more code
  would change.
- **Where:** `CkycKraService`, `KycVerify`.

#### D3. Restore from e430d8ae01^, keep KRA phase 1

- **Problem:** the same views and steps were changed three times: 1.0 → 2.0 (#1980) → KRA phase 1 (#1975).
- **Decision:** for every file in the [LLD restore map](lld.md#restore-map), take the 1.0 hunks #1980 removed and
  re-apply them onto today's file, leaving every KRA phase 1 hunk in place.
- **Why:** a `git revert` of #1980 conflicts and undoes KRA work. Applying hunk by hand is reviewable.
- **Not chosen:** `git checkout e430d8ae01^ -- <file>`, which loses KRA phase 1.
- **Where:** files listed in the LLD.

#### D4. One view per screen, small version branches

- **Problem:** the OTP, choose-record and lookup screens differ between versions only in wording and one field.
- **Decision:** keep one template each, with `ckyc_v1?` / `Ckyc.v2?` conditions:
  - the mobile field;
  - the "registered mobile" vs "contacts" wording;
  - the "Send OTP to this record" vs "Use this record" button.
- **Why:** the 2.0 branches already exist in these templates (`enter_ckyc_otp` reads `ckyc_v2?`). This adds the
  missing 1.0 side.
- **Not chosen:** `enter_ckyc_otp_v1.html.erb` and friends. That means two copies of the limits, resend and Back
  logic.
- **Where:** `_initial_form`, `kyc_datas/_form`, `enter_ckyc_otp`, `choose_ckyc_record`, `fetch_kra_data`.

#### D5. Dark = policy refusal + view guard + hook/job guard

- **Problem:** hiding buttons leaves the addresses open. Some 2.0 code also runs with no button at all:
  `InvestorKyc#assign_ckyc_identity` on save, the consent-form e-sign hook, cron jobs, and
  `EntityEnabled#validate_ckyc_connection`.
- **Decision:**
  - Every 2.0 policy predicate starts with `Ckyc.v2?`.
  - Views hide 2.0 parts with the same predicate.
  - Hooks and jobs return early unless `Ckyc.v2?`.
  - The Sidekiq initializer creates the three 2.0 cron jobs only when `Ckyc.v2?`, and destroys them otherwise.
    Production already has them registered in Redis from V9.3.17.
- **Why:** checklist item 16, "enforce at the endpoint, not the button". `Pundit::NotAuthorizedError` already
  renders the standard refusal.
- **Not chosen:** removing routes. That makes 2.0 harder to bring back, and a missing route can 500 from old links.
- **Where:** card ⑦.

#### D6. 2.0-prepared rows move back to 1.0 at the next lookup; any 2.0 answer stays

- **Problem:** in V9.3.17/18 every CKYC lookup attempt and every "New CKYC Data" set `api_version 2` on its
  `kyc_data` row (`switch_to_ckyc_v2`, `KycDatasController#new/#create`). Under 1.0 such a row skips the phone
  validation, and `get_ckyc_data` answers `V1_PENDING_MESSAGE`.
- **Decision:** `CkycKraService#switch_to_ckyc_v1` mirrors `switch_to_ckyc_v2`. When a 1.0 lookup starts on a v2
  row, it sets `api_version 1` and clears `external_identifier` (a 2.0 reference is not a 1.0 search result). It
  keeps `response` and `status`: a 2.0 download has the same shape as a 1.0 download under the document (D13), so
  it stays readable until a 1.0 download replaces it. `KycDatasController#new/#create` set `api_version 2` only when
  `Ckyc.v2?`.
- **Why:** no 2.0 download ever succeeded on production or staging (there were no connections), so in practice the
  row only needs its version back. Nothing is thrown away if one did.
- **Not chosen:** a data-fix script (needs a prod write and a run step); moving the 2.0 answer into the call log
  (planned before the document showed the shapes match).
- **Where:** `CkycKraService#find_or_prepare`, `#upgrade_to_ckyc_v1`; `KycDatasController`.

#### D7. Mobile kept on the CKYC data row, not in URLs

- **Problem:** 1.0 passed the mobile as `?phone=` through three requests:
  `compare_kyc_datas` → `download_kra_data` → `fetch_ckyc_data`. The investor's mobile lands in access logs and
  browser history (`phone` is not in `filter_parameters`). KRA phase 1's retry form doesn't carry it, so after a
  KRA retry "Continue to CKYC" has no mobile.
- **Decision (phase 3):**
  - `compare_kyc_datas` prepares the CKYC row with the phone at Next: `CkycKraService#fetch_ckyc_data(create: true,
    phone:)`, which already exists.
  - `fetch_ckyc_data` reads `ckyc_data.phone`.
  - With no valid phone on the row, it redirects to the row's edit form ("A 10-digit mobile number is needed to send
    the CKYC OTP.").
  - No `phone` param is passed in any redirect, link or hidden field.
- **Why:** reuses the existing row and validation. One source of truth.
- **Not chosen:** the session (lost across devices; another place to clear); keeping the URL and adding `:phone` to
  `filter_parameters` (it would still be in browser history and not survive a retry).
- **Where:** `InvestorKycsController#compare_kyc_datas`, `#fetch_ckyc_data`; `fetch_kra_data.html.erb`.

#### D8. KRA phase 1's guards extended to CKYC-on screens

- **Problem:** KRA phase 1 applied `submit-once` and the lookup token only `unless ckyc_enabled` ("CKYC 2.0 owns
  that flow"). With CKYC on, a double-click on Next can create two KYCs and make two paid searches.
- **Decision (phase 3):**
  - Drop the `ckyc_enabled` exclusion in `_initial_form` and `compare_ckyc_kra`.
  - Add `data-controller="submit-once"` to the OTP Submit form, the choose-record form, the Continue to CKYC button
    form and the CKYC data form.
  - The Resend form keeps `resend-otp`, which already disables its button.
- **Why:** these are existing, tested guards; this only widens where they apply.
- **Not chosen:** new server-side request de-duplication (the OTP limits already cap the cost).
- **Where:** `_initial_form`, `compare_ckyc_kra`, `fetch_kra_data`, `enter_ckyc_otp`, `choose_ckyc_record`,
  `kyc_datas/_form`.

#### D9. 2.0 tests tagged @ckyc-v2 and commented out

- **Problem:** 2.0 features can't pass under 1.0, and the user wants them kept but not run.
- **Decision:**
  - The 2.0-only feature files get `@ckyc-v2` on their first line, then every line is commented.
  - In `ckyc_kra*.feature`, the #1980 versions of rewritten scenarios are kept, tagged and commented, next to the
    restored 1.0 scenario.
  - The #1980 bodies of step definitions that 1.0 restores (same step text) move to
    `features/step_definitions/kyc/ckyc_2_shared_steps.rb`, fully commented, because duplicates would be ambiguous.
  - A `features/support/ckyc_version.rb` `Around('@ckyc-v2')` hook sets `CKYC_VERSION=2`, ready for when they come
    back.
- **Why:** this is the user's decision, and nothing of 2.0's tests is lost.
- **Not chosen:** `--tags "not @ckyc-v2"` in `cucumber.yml` (the user asked for commenting).
- **Where:** `features/kyc/ckyc_*.feature`, `features/security/ckyc_access.feature`.

#### D10. Digio's v1.3 document, its sample requests, one reply shape

- **Problem:** 1.0 has never been used live, so there are no real replies. The only source is Digio's v1.3
  document (`docs/operations/ckyc_1_3_digio/digio_digickyc_guide.md`, "DigiCKYC v4"). The restored code predates it.
- **Decision:**
  - Requests are built exactly as the document's **sample requests**. Where the sample and the field table differ,
    the sample wins (get_otp sends `ckyc_id`; the table says `ckyc_no`).
  - Replies are read in the document's one shape. No fallback for another shape.
  - Phase 2 replaces the restored `sample_*` fixtures with the document's examples.
  - The call log keeps raw requests and replies, so a difference seen in the staging live check is fixed then.
- **Why:** user decisions ("use sample format"; "handling both complicates things"). Tolerant parsing adds branches
  nobody can test.
- **Not chosen:** accepting both the old and the documented shapes; following the field table over the sample.
- **Where:** `KycVerify` (bodies, paths), `CkycKraService` (reading replies), `Ckyc::Record`, fixtures.

#### D11. No migration

- **Problem:** does 1.0 need anything back in the schema?
- **Decision:** no. `kyc_data.phone`, `otp_sent_at`, `otp_resend_count`, `external_identifier`, `response`,
  `response_data` and `api_version` (default 1) all exist. The 2.0 tables stay.
- **Why:** checked in `db/schema.rb`.
- **Not chosen:** dropping 2.0 tables (they're needed later).
- **Where:** —

#### D12. The three calls aligned to the document

- **Problem:** the restored calls don't match the document.
- **Decision:** `KycVerify` keeps its three public methods and builds the document's sample requests. Base URL and
  Base URL and Basic login come from the fund's `CkycConnection` (D17).

| Call | Restored (pre-#1980) | Phase 2 (document) |
|---|---|---|
| Search | `POST /v3/client/kyc/ckyc/search` `{id_type, id_no, fi_code, unique_request_id}` | `POST /digio-ckyc/v4/client/kyc/ckyc/search` `{customer_id, fi_code, id_values: [{id_no: PAN, id_type: "PAN"}]}` |
| Search reply, one match | `search_results[0].ckyc_number` | `search_response.ckyc_reference_id` (`ckyc_number` is masked) |
| Search reply, several | `search_results` | `search_results` (each with `ckyc_reference_id`, `mobile_number` masked) |
| Get OTP | `POST /v3/…/get_otp` `{ckyc_number, fi_code, unique_request_id, auth_factor_type, auth_factor_value}` | `POST /digio-ckyc/v4/…/get_otp` `{customer_id, fi_code, ckyc_id: reference id, customer_type: "INDIVIDUAL", auth_values: [{auth_factor_type: "MOBILE_NO", auth_factor_value: 10 digits}]}` |
| Download | `POST /v3/…/download` `{otp, dateTime, validate: true, fi_code, request_id}` | `POST /digio-ckyc/v4/…/download` `{customer_id, fi_code, otp, request_id, validate: "Y"}` |
| Download success | `success: true` + `download_response` | no `success` key; `personal_details` present |

- `customer_id` is `"KYC-<investor_kyc_id>"`: stable per investor KYC, no PII.
- `fi_code` (the entity's) goes on all three calls. The field tables mark it optional on each; the samples send it
  only on search. Each fund's service is set up under its FI code, and sending it on every call keeps the OTP
  request and download under the same code as the search (user decision, 7 Dec 2026).
- Success of search and get_otp is `success == true`. Success of download is `personal_details` present.
- Failure texts are matched on the document's wording (case-insensitive substrings), mapped in ③.
- **Why:** the document is the contract with Digio. Keeping the method names keeps the controllers and the fake
  (`fake_registry`) unchanged.
- **Not chosen:** reusing `Ckyc::Client` (2.0's client): its request bodies and answers are 2.0's. 1.0 reuses only
  the connection it reads (D17).
- **Where:** `KycVerify#search_ckyc`, `#send_otp`, `#download_ckyc_response`, `api_*`.

#### D13. Ckyc::Record reads one download shape

- **Problem:** `Ckyc::Record` has a 1.0 reader (`download_response.personal_details`, `corr_address_*`, `images`) and
  a 2.0 reader (`personal_details`, `curr_address_*`, `image_details`), chosen by `api_version`. Under the document
  the 1.0 download is the 2.0 shape.
- **Decision:** phase 2 makes `Ckyc::Record` read every download with today's 2.0 reader and removes the
  `download_response` reader. Phase 1 keeps both, so the restored scenarios pass on their old fixtures first.
- **Why:** no 1.0 download was ever stored anywhere, so nothing reads the old shape. One shape, as decided.
- **Not chosen:** choosing the reader by shape (keeps a reader nothing feeds).
- **Where:** `Ckyc::Record`; its callers on `KycData` (`ckyc_record`), checked in the LLD.

#### D14. Resend = empty-OTP download on the pending request

- **Problem:** the document resends an OTP by calling download with an empty `otp` on the same `request_id`. It
  answers `success: false` with "OTP re-sent successfully …". The restored code resent by calling get_otp again.
- **Decision:** `send_ckyc_otp` for a v1 row:
  - with a pending OTP (`pending_otp_request_id`): download with `otp: ""` on that request; the "OTP re-sent
    successfully" text counts as success and `record_otp_sent!` runs;
  - with none (expired after 10 minutes, or cancelled): search is not repeated; get_otp is called again for the
    stored reference id.
  - Every resend still passes `otp_block_reason` first (3 per 30 minutes, 90 s apart). Digio's own "after 90s" reply
    maps to our wait message.
- **Why:** the document's resend keeps the same request id, so the OTP the investor already has stays the one to
  enter.
- **Not chosen:** always calling get_otp again (a new request, unlike the document).
- **Where:** `CkycKraService#send_ckyc_otp_v1`, `KycVerify#resend_ckyc_otp`.

#### D15. A cancelled OTP is forgotten without refilling the allowance

- **Problem:** after 3 wrong OTPs ("Download failed as OTP validation was unsuccessful") or used-up resends
  ("Number of attempts to resend OTP exceeded"), the request is dead. `clear_otp_state!` would forget it but also
  reset the allowance to 3, which lets a user buy more OTPs.
- **Decision:** log an `{"step" => "otp_cancelled"}` entry. `KycData#pending_otp_request_id` returns nil when the
  newest entry with a `request_id` is older than the newest `otp_cancelled` entry. `otp_sent_at` and
  `otp_resend_count` stay. The message says to fetch CKYC data again.
- **Why:** one small reader change; the allowance stays the cost cap.
- **Not chosen:** `clear_otp_state!` (refills the allowance).
- **Where:** `CkycKraService#get_ckyc_data_v1`, `#send_ckyc_otp_v1`; `KycData#pending_otp_request_id`.

#### D16. Download only, individuals only

- **Problem:** the document also describes upload, update, bulk and legal-entity download. CKYC's OTP works only for
  individual records.
- **Decision:**
  - `KycVerify` has exactly three CKYC 1.0 calls: search, get_otp, download. Nothing else is added.
  - A 1.0 lookup on a KYC with `kyc_type` `non_individual` makes no call and answers "CKYC lookup by OTP works only
    for individuals. Continue with KRA data if you have it, or fill the KYC by hand."
- **Why:** user decision (download only); a company search would cost a paid call that can never lead to an OTP.
- **Not chosen:** legal-entity download by date of incorporation (no OTP). Possible later; not asked for.
- **Where:** `CkycKraService#search_ckyc_data_and_send_otp_v1`.

**FAQ**

| Question | Answer |
|---|---|
| Why not a per-fund version? | The user ruled it out. 2.0 must not run anywhere until it is live. |
| Why branch inside `CkycKraService` instead of choosing a class once? | Four methods, one `if` each. A strategy object adds a class for two callers. |
| Can `CKYC_VERSION=2` be set by accident? | Only in a server's env file. Nothing in the app writes it. |
| Why does restore come before robustness? | The user asked for it. Phase 1 can be checked against the old tests before anything new changes. |
| Why align to the document in a separate phase? | Phase 1 proves the restore with the old tests unchanged. Phase 2 then changes calls, fixtures and messages together, so every difference from pre-#1980 is in one reviewable step. |

---

## 3. One card per box

#### D17. 1.0 calls go to the fund's own DigiCKYC service

- **Problem:** the v1.3 document's `/digio-ckyc/v4` API is DigiCKYC, which runs in Docker on the client's own
  server under the client's FI registration and key. It is not served from `api.digio.in`.
- **Decision:** `KycVerify#ckyc_service` reads the entity's `CkycConnection`: `service_url` as the base and the API
  client id and secret as Basic auth. It raises `KycVerify::CkycNotSetUp` unless the connection is `usable?`;
  `CkycKraService` shows `CKYC_NOT_SET_UP` and makes no call. KRA still uses `digio_credentials`.
- Admin › CKYC connections and its policy are now available under both versions.
- **Why:** the user's decision (7 Dec 2026); the connection model, the host allow-list and the Test button already
  exist from 2.0.
- Enable CKYC is refused under both versions until the connection is usable (`validate_ckyc_connection`, E24,
  user decision 7 Dec 2026). Entities that already have CKYC on still save; their lookups show `CKYC_NOT_SET_UP`
  until connected.
- **Where:** `kyc_verify.rb`, `ckyc_kra_service.rb`, `ckyc_connection_policy.rb`,
  `admin/ckyc_connections_controller.rb`, `entity_enabled.rb`. IDs E24, E32, E33.

#### D18. Certificate-expiry email under both versions

- **Problem:** the fund's key (one per fund, valid 365 days) expires silently; on that day CERSAI refuses every
  call for the fund.
- **Decision:** `CkycCertificateExpiryJob` runs under both versions, and its cron entry is created in the India
  region whatever `CKYC_VERSION` is (the other two 2.0 jobs stay 2.0-only). Under 1.0, ops pastes the fund's
  `.cer` into the connection's signing certificate: that key signs every request. The email's renewal text follows
  the version and, under 1.0, points to `docs/operations/ckyc_1_3_setup.md`.
- **Not chosen:** a new certificate column (would need a migration, D11).
- **Where:** `ckyc_certificate_expiry_job.rb`, `config/initializers/sidekiq.rb`, `certificate_expiring.html.erb`.
  ID E34.

#### D19. Key backup keeps 1.0's keystore

- **Problem:** `CkycKeyVault` required 2.0's three private keys and stored every file as text, so a 1.0 `.jks`
  was refused, or would have been corrupted.
- **Decision:** it also accepts `ckyc-keys/` (`.jks`, `.cer`, `.pem`); a tar with `ckyc-keys/` must hold
  `ckyc-keys/private_key.jks`; `.jks` files are kept as bytes (base64 in the YAML).
- **Where:** `lib/tasks/support/ckyc_key_vault.rb`. ID E35.

### ① Version switch

The single helper that says whether 2.0 is on.

| Owns | Reads / receives | Produces |
|---|---|---|
| `Ckyc.v2?` | `ENV["CKYC_VERSION"]` | true / false |

```mermaid
flowchart LR
    E["ENV CKYC_VERSION"] --> S{"strip == '2'?"}
    S -- "yes" --> T["true: 2.0"]
    S -- "no / nil" --> F["false: 1.0"]
```

- Callers: `CkycKraService`, `KycDatasController#new/#create`, the views in ②⑤⑦, the policies, `EntityEnabled`,
  `InvestorKyc`, `InvestorKycList`, `WithESignatures`, the three jobs, the Sidekiq initializer, `features/support`.

**Worked examples:** H1, E1–E3 ([business rules § 1](business-rules.md#1-version-switch--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why a file `services/ckyc.rb`? | `ckyc/` is the implicit `Ckyc` namespace. Zeitwerk lets an explicit `ckyc.rb` define module methods on it. |
| Can the initializer call it at boot? | The Sidekiq block already calls app code (`DrillStack`). To keep boot simple, it reads `ENV` with the same rule; a comment points at `Ckyc.v2?`. |

### ② Lookup form and KRA step

Collects PAN, date of birth and mobile, and hands the KYC to KRA and then CKYC.

| Owns | Reads / receives | Produces |
|---|---|---|
| Mobile field, phone validation, hand-off | form params, entity permissions, `Ckyc.v2?` | KYC saved, CKYC row with phone, redirect |

```mermaid
flowchart TD
    N["Next"] --> V{"phone given and<br/>not 10 digits?"}
    V -- "yes" --> ERR["'Mobile number must be<br/>a 10-digit mobile number'<br/>nothing saved"]
    V -- "no" --> SAVE["save KYC"]
    SAVE --> P{"CKYC on and 1.0?"}
    P -- "yes (phase 3)" --> ROW["fetch_ckyc_data(create, phone)"]
    P -- "no" --> K
    ROW --> K{"KRA on?"}
    K -- "yes" --> KRA["download_kra_data"]
    K -- "no" --> CK["fetch_ckyc_data"]
    KRA -- "Continue to CKYC" --> CK
```

- **Phase 1 (restore):** the mobile field in `_initial_form` and `kyc_datas/_form` when CKYC is on and `!Ckyc.v2?`.
  The phone check in `compare_kyc_datas` and `?phone=` on the redirects come back as before #1980. `fetch_kra_data`
  carries `phone` to Continue to CKYC (disabled when invalid, tooltip as before).
- **Phase 3 (D7, D8):** the phone moves to the row and `?phone=` is removed everywhere. `submit-once` and the lookup
  token apply with CKYC on.
- Routes: unchanged (`POST /investor_kycs/compare_kyc_datas`, `GET /investor_kycs/:id/download_kra_data`,
  `GET /investor_kycs/:id/fetch_ckyc_data`).

**Worked examples:** H2–H5, E4–E7, X1 ([§ 2](business-rules.md#2-lookup-and-mobile--phase-1)), H9, E20–E23 ([§ 8](business-rules.md#8-robustness--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| A blank mobile? | The KYC saves. The CKYC step then says a 10-digit mobile is needed (as before #1980). |
| Investors? | Same form, same rules (the investor KYC journey reuses `_initial_form`). |

### ③ CKYC 1.0 lookup

The 1.0 search → OTP → download, the record choice and the failure wording.

| Owns | Reads / receives | Produces |
|---|---|---|
| `*_v1` methods, `ckyc_failure_message`, `log_ckyc_failure`, `KycVerify` 1.0 calls | row, OTP, chosen number | `[success, message, request_id]`, row updates |

```mermaid
flowchart TD
    S["search_ckyc_data_and_send_otp"] --> B{"not fetchable or<br/>otp_block_reason?"}
    B -- "yes" --> R1["[false, reason]"]
    SR["KycVerify#search_ckyc"]
    B -- "no" --> CO{"company KYC?<br/>(phase 2)"}
    CO -- "yes" --> R2["[false, 'individuals only']<br/>no call"]
    CO -- "no" --> SR
    SR --> OK{"success?"}
    OK -- "no" --> NF["status Not Found<br/>'No CKYC record…'"]
    OK -- "yes" --> N{"search_results > 1?"}
    N -- "yes" --> MF["status Multiple Found"]
    N -- "no" --> SO["send_ckyc_otp<br/>ckyc_id = reference id"]
    SO --> SOK{"success?"}
    SOK -- "no" --> SF["status Send OTP Failed<br/>mismatch / no mobile"]
    SOK -- "yes" --> RS["record_otp_sent!<br/>[true, msg, request_id]"]
```

- Every method keeps its `rescue StandardError` → `unexpected_failure`, which keeps the call log and hides exception
  text.
- `RegistryUnavailable` (timeout, HTTP 5xx, non-JSON) → `REGISTRY_DOWN_MESSAGE` through `unexpected_failure`, as
  for KRA.

**Messages after phase 2.** The registry's text is matched case-insensitively and kept in brackets after the
message.

| Step | Registry text contains | Status | Message |
|---|---|---|---|
| search | anything, `success: false` (e.g. "No record found") or HTTP 400 `message` | `Not Found` | "No CKYC record was found for PAN ABCDE1234F. Continue with KRA data if you have it, or fill the KYC by hand." |
| get_otp | "does not match" | `Send OTP Failed` | "••••••1111 isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave their bank or registry, then change it and try again." |
| get_otp | "not registered in the KYC record" | `Send OTP Failed` | "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand." |
| get_otp | anything else | `Send OTP Failed` | "The OTP could not be sent to ••••••2345. The mobile must be the one registered with CKYC." |
| download | "Invalid OTP" + "Remaining attempts:N" | `Failed` | "That OTP is not correct (N attempts left). Please check it with the investor and try again." (stays on the OTP screen) |
| download | "OTP validation was unsuccessful" | `Failed`, OTP cancelled (D15) | "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP." |
| download | "expired" | `Failed` | "This OTP has expired. Use Resend OTP to get a new one." |
| download | anything else | `Failed` | "The CKYC record could not be downloaded. Please try again, or use Resend OTP." |
| resend | "re-sent successfully" | `OTP Sent` | "The OTP was sent again to ••••••2345." |
| resend | "after 90s" | unchanged | "An OTP was sent a moment ago. Please wait N seconds before requesting another." |
| resend | "resend OTP exceeded" | OTP cancelled (D15) | "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP." |

**Worked examples:** H2, H6–H8, E8–E11, X2–X9 ([§ 3](business-rules.md#3-several-records--phase-1), [§ 4](business-rules.md#4-failures-and-otp-limits--phase-1)); H10–H12, E25–E31, X12, X13 ([§ 7](business-rules.md#7-digio-v13-alignment--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why keep `rescue StandardError`? | It was in 1.0 and tested ("call log is kept when something unexpected fails"). |
| Same OTP limits as KRA? | KRA has no OTP. The limits are CKYC-only and live on `KycData`. |

### ④ CKYC data row

The `kyc_data` row: mobile, OTP state, call log, record, version.

| Owns | Reads / receives | Produces |
|---|---|---|
| `phone` validation (v1), OTP limits, `pending_otp_request_id`, `switch_to_ckyc_v1` | service calls | readers used by ⑤ and the compare screen |

- Phase 1 needs no model change: `ckyc_v1?` validations, `otp_block_reason`, `masked_phone`,
  `ckyc_search_candidates` (reads 1.0 log entries) and `Ckyc::Record` v1 all exist.
- Phase 2: `ckyc_search_candidates` keys each record by `ckyc_reference_id` (the masked `ckyc_number` is shown, never
  sent); `pending_otp_request_id` honours `otp_cancelled` (D15); `Ckyc::Record` reads one shape (D13).
- `fetch_inputs_changed?` already resets on a phone change for v1 rows.
- `switch_to_ckyc_v1` lives in `CkycKraService` (next to `switch_to_ckyc_v2`), not on the model.

**Worked examples:** E12, E13 ([§ 6](business-rules.md#6-rows-left-on-20--phase-1)), X14 ([§ 7](business-rules.md#7-digio-v13-alignment--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why not reset rows with a script? | It needs a production write. The lazy move needs none. |

### ⑤ OTP and choose-record screens

Enter OTP, resend, pending OTP on refresh, choose record.

| Owns | Reads / receives | Produces |
|---|---|---|
| `send_ckyc_otp`, `download_ckyc_with_otp`, `choose_ckyc_record`, `select_ckyc_record` (controller); 2 templates | row, `Ckyc.v2?` | OTP screen, redirects |

- The controller actions already handle both versions. The 2.0 branches (`CONSENT_NEEDED`, success without
  `request_id`) never occur under 1.0.
- The flash on a pending OTP shows `masked_phone` for v1 rows ("An OTP was already sent to ••••••2345…").
- `enter_ckyc_otp` uses the 1.0 alert text for v1 rows: "registered mobile ••••••2345". The Change it link is
  already shown for v1.
- `choose_ckyc_record`: "Send OTP to this record" and "the mobile registered on that record" for v1. Phase 2: the
  radio value is the record's `ckyc_reference_id`, and each record shows "Mobile ••••2345" from its masked
  `mobile_number`.
- Phase 2: Resend OTP on a pending request keeps the same OTP screen and says "The OTP was sent again to ••••••2345.";
  a wrong OTP re-renders with the attempts left.
- `params[:otp_channel]` is ignored by 1.0.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET/PUT `/kyc_datas/:id/send_ckyc_otp` | `send_ckyc_otp` | GET re-shows pending OTP; PUT resends | OTP screen / redirect |
| PUT `/kyc_datas/:id/download_ckyc_with_otp` | `download_ckyc_with_otp` | download | redirect / 422 OTP screen |
| GET `/kyc_datas/:id/choose_ckyc_record` | `choose_ckyc_record` | list candidates | page |
| PUT `/kyc_datas/:id/select_ckyc_record` | `select_ckyc_record` | send OTP for choice | OTP screen / redirect |

| Role | Access | Scoping |
|---|---|---|
| Fund user with KYC update | yes | `KycDataPolicy#update?` via `policy_scope` (entity) |
| Investor on own KYC | yes | `KycDataPolicy` investor rule (unchanged) |
| Other firm | refused | entity scope |

**Worked examples:** H3, H6, E9, X3, X4 ([§ 2](business-rules.md#2-lookup-and-mobile--phase-1)–[§ 4](business-rules.md#4-failures-and-otp-limits--phase-1)), H12, E25, E27 ([§ 7](business-rules.md#7-digio-v13-alignment--phase-2)), E22 ([§ 8](business-rules.md#8-robustness--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Is `safe_back_to` kept? | Yes. It's a #1980 security fix that doesn't depend on the version. |

### ⑥ Digio v1.3

The external registry, through `KycVerify`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `api_search_ckyc`, `api_send_otp`, `api_download_ckyc_response` | the document's sample request bodies + `fi_code` (D12) | parsed JSON or `RegistryUnavailable` |

```mermaid
sequenceDiagram
    participant KV as KycVerify
    participant DG as Digio cloud
    KV->>DG: POST {base}/digio-ckyc/v4/client/kyc/ckyc/search
    DG-->>KV: search_response (+ search_results if several)
    KV->>DG: POST {base}/digio-ckyc/v4/client/kyc/ckyc/get_otp
    DG-->>KV: success, request_id
    KV->>DG: POST {base}/digio-ckyc/v4/client/kyc/ckyc/download (otp)
    DG-->>KV: personal_details, image_details
    KV->>DG: POST …/download (otp "", resend)
    DG-->>KV: success false, "OTP re-sent successfully"
```

- `{base}` is the fund's `CkycConnection#service_url`; the Basic login is its API client id and secret (D17).
  Without a usable connection (missing, not tested, failed, UAT on production, or outside India) no call is made
  and the user sees `CKYC_NOT_SET_UP` (E33).
- Setting up a fund's service: `docs/operations/ckyc_1_3_setup.md`.
- Download only: these are the only CKYC 1.0 calls (D16).
- `TIMEOUTS`, `parse_registry_response` and `store_kyc_data` are shared with KRA. A non-200 that is JSON (HTTP 400
  `BAD_REQUEST`) is parsed and treated as a refusal, not as "registry down"; HTTP 5xx still is.

**Worked examples:** X8 ([§ 4](business-rules.md#4-failures-and-otp-limits--phase-1)); H10, H11, E32, E33, X13 ([§ 7](business-rules.md#7-digio-v13-alignment--phase-2)); live check in [Post-deploy steps](#post-deploy-steps).

**FAQ**

| Question | Answer |
|---|---|
| Is staging different? | Same code. Staging's connection is the fund's UAT service on the staging CKYC host, usable only with `CKYC_ALLOW_UAT=1`. |
| Why `fi_code` on every call when the samples send it only on search? | It keeps all three calls under the fund's own code. The field tables allow it on all three. |
| Search photos in the call log? | The search reply carries base64 photos; the call log keeps whole replies, as it always has. The choose screen reads them from there. |

### ⑦ CKYC 2.0 gates

Everything 2.0 that must not be seen, reached or run under 1.0.

| Owns | Reads / receives | Produces |
|---|---|---|
| `Ckyc.v2?` checks in policies, views, hooks, jobs, initializer | `Ckyc.v2?` | refusal / nothing rendered / early return |

| 2.0 surface | Gate |
|---|---|
| `InvestorKycPolicy#ckyc_details?` / `update_ckyc_details?` / `ckyc_register?` / `ckyc_update?` | `Ckyc.v2? &&` |
| `InvestorKycsController#ckyc_districts` (`authorize(InvestorKyc, :index?)`) | new `InvestorKycPolicy#ckyc_districts?` = `Ckyc.v2? && index?` |
| `KycDataPolicy#ckyc_consent?` / `send_ckyc_consent_form?` / `use_ckyc_uploaded_form?` / `ckyc_face_auth?` | `Ckyc.v2? &&` |
| `CkycSubmissionPolicy` (matches, decide) | `Ckyc.v2? &&` |
| `CkycConnectionPolicy` (admin CRUD, test, certificate) | `Ckyc.v2? &&` |
| `investor_kycs/_show` → `_ckyc_panel` | render only if `Ckyc.v2?` |
| `investor_kycs/_index` CKYC filter + column | only if `Ckyc.v2?` |
| `InvestorKycList` `includes(:ckyc_identity)` | only if `Ckyc.v2?` |
| `InvestorKyc.ransackable_scopes` `ckyc_status_eq` | listed only if `Ckyc.v2?` |
| `AdminNavigationHelper` `ckyc_connections` | listed only if `Ckyc.v2?` |
| `users/_form` officer fieldset, `User::TAG_SUGGESTIONS` CkycOfficer | only if `Ckyc.v2?` |
| `UsersController#user_params` officer keys | permitted only if `Ckyc.v2?` |
| `kyc_datas/_show` "Fetched from CKYC 1.0" badge | only if `Ckyc.v2?` |
| `EntityEnabled#validate_ckyc_connection`, `#record_ckyc_enabled` | return unless `Ckyc.v2?` |
| `InvestorKyc#assign_ckyc_identity` (before_save), `#ckyc_identity!` | no-op unless `Ckyc.v2?` |
| `WithESignatures` → `Ckyc::ConsentDocuments.signed` | only if `Ckyc.v2?` |
| `CkycStatusPollJob`, `CkycDecisionExpiryJob` | `perform` returns unless `Ckyc.v2?` |
| `CkycCertificateExpiryJob` | runs under both versions (D18) |
| Sidekiq cron registration | create if `in_region && v2`, else `Sidekiq::Cron::Job.destroy` |

```mermaid
flowchart LR
    U["Direct request<br/>/investor_kycs/7/ckyc_details"] --> C["controller authorize"]
    C --> P{"Ckyc.v2? &&<br/>role rule"}
    P -- "false" --> R["Pundit::NotAuthorizedError<br/>standard refusal"]
    P -- "true" --> A["2.0 action"]
```

- Left as they are: `rack_attack` (also throttles the 1.0 paths), `filter_parameter_logging`, `DevPiiScrubber`,
  `SecurityEventCatalogue` entries, routes, the `Ckyc::*` classes, the mailers, and the 2.0 tables.
- The `CkycOfficer` validations in `User` run only for users with the tag (none, since the tag field is hidden).

**Worked examples:** E14–E19, E24, X10, X11 ([§ 5](business-rules.md#5-20-dark--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why not one `before_action` in each controller? | Policy rules are where refusals belong (checklist item 1). `ckyc_districts` gets its own predicate for the same reason. |
| What if a cron job was already enqueued? | `perform` returns early. |
| Does destroying cron jobs lose anything? | No. They are re-created at the next boot with `CKYC_VERSION=2`. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Switch {
        class Ckyc {
            <<Module>>
            +v2?() bool
        }
    }
    namespace Lookup {
        class CkycKraService {
            <<Service>>
            +fetch_ckyc_data(kyc, phone, create)
            +search_ckyc_data_and_send_otp(row)
            +send_ckyc_otp(row)
            +get_ckyc_data(otp, row, request_id, channel)
            +choose_ckyc_record_and_send_otp(row, number)
            -search_ckyc_data_and_send_otp_v1(row)
            -send_ckyc_otp_v1(row)
            -get_ckyc_data_v1(otp, row, request_id)
            -choose_ckyc_record_and_send_otp_v1(row, number)
            -switch_to_ckyc_v1(row)
            -ckyc_failure_message(step, row, response)
            -log_ckyc_failure(row, response, status)
        }
        class KycVerify {
            <<Service>>
            +search_ckyc(row)
            +send_otp(row)
            +download_ckyc_response(otp, row, request_id)
            +resend_ckyc_otp(row, request_id)
            -api_search_ckyc(body)
            -api_send_otp(body)
            -api_download_ckyc_response(body)
        }
    }
    namespace Gates {
        class InvestorKycPolicy {
            <<Policy>>
            +ckyc_details?()
            +ckyc_register?()
            +ckyc_districts?()
        }
        class KycDataPolicy {
            <<Policy>>
            +ckyc_consent?()
            +ckyc_face_auth?()
        }
        class CkycStatusPollJob {
            <<Job>>
            +perform()
        }
    }
    CkycKraService --> Ckyc : v2?
    CkycKraService --> KycVerify : 1.0 calls
    InvestorKycPolicy --> Ckyc
    KycDataPolicy --> Ckyc
    CkycStatusPollJob --> Ckyc
```

### Data model and schema changes

N/A — no table or column changes (D11). 1.0 uses the existing `kyc_data` columns `phone`, `otp_sent_at`,
`otp_resend_count`, `external_identifier`, `status`, `response`, `response_data` and `api_version`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `Ckyc.v2?` boolean | ③ asks ①; ① never calls out |
| ① → ⑦ | `Ckyc.v2?` boolean | gates ask ① |
| ② → ④ | `fetch_ckyc_data(kyc, phone:, create: true)` returns the row (phase 3) | form writes the row through ③'s service |
| ② → ③ | `GET fetch_ckyc_data` → `search_ckyc_data_and_send_otp(row)` | controller → service |
| ③ → ⑥ | JSON POST `{connection service_url}/digio-ckyc/v4/client/kyc/ckyc/{search,get_otp,download}`, the document's sample bodies (phase 2; `/v3/...` in phase 1) | outbound only |
| ③ → ④ | `update(status:, external_identifier:, response:)`, `record_otp_sent!`, `clear_otp_state!`, call log via `store_kyc_data` | service writes the row |
| ④ → ⑤ | `pending_otp_request_id`, `masked_phone`, `remaining_otp_attempts`, `otp_wait_seconds`, `ckyc_search_candidates` | read-only |
| ⑤ → ③ | `get_ckyc_data(otp, row, request_id)`, `send_ckyc_otp(row)`, `choose_ckyc_record_and_send_otp(row, reference_id)` | controller → service |

### Cross-cutting concerns

#### Transactions and queries

- Each step writes one `kyc_data` row (`update` / `save`). No multi-table write.
- `switch_to_ckyc_v1` and the following `save` happen in one `save` call on the row.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Registry timeout / 5xx / non-JSON | the user on screen | flash + `UserAlert` | `REGISTRY_DOWN_MESSAGE` |
| Registry down (as above) | — | status `Unavailable` on the row | `Rails.logger.warn` |
| Unexpected exception in a step | the user | flash "Something went wrong while contacting CKYC…"; `Rails.logger.error` with backtrace (`unexpected_failure`, as before #1980) | call log keeps the error |
| Mobile mismatch, no mobile, wrong OTP, cancelled OTP | the user | flash | registry text in brackets (③ message table) |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All changes stay in `core/investor_kycs`, `core/entities`, `core/users`, `core/base`, `core/documents`; no new pack | — | all boxes |
| 2 | Thin controllers | Controllers keep calling `CkycKraService`; 1.0 logic is in the service | `CkycKraService` (KRA) | ③ |
| 3 | Single responsibility | `Ckyc.v2?` only decides; the service only looks up | — | ①③ |
| 4 | Reuse before you add | `submit_once_controller.js`, lookup token, `resend_otp_controller.js`, `KycData` OTP limits, `unexpected_failure` | KRA phase 1 | ②⑤ |
| 5 | Configuration as data | not needed: a server switch, not something a fund changes | — | ① |
| 6 | Explicit state machines | `kyc_data.status` lifecycle drawn above; unchanged from 1.0 | — | ④ |
| 7 | Append-only audit records | The call log appends; a v2 answer moved into it, never deleted | `KycData#log_registry_event` | ④ |
| 8 | Background work | No new job; three 2.0 jobs no-op | — | ⑦ |
| 9 | Notifications | No new notifier; 2.0 mailers stop with their jobs | — | Notifications |
| 10 | UI | Restored partial markup; existing Stimulus controllers; no new CSS | `submit-once` | ②⑤ |
| 11 | Queries and data | No new query; KYC list drops a preload under 1.0 | — | ⑦ |
| 12 | AI | not needed — no AI | — | — |
| 13 | Rollout | Per server via `CKYC_VERSION`; phase 1 restore, phase 2 align to the document, phase 3 robustness | — | ① |
| 14 | YAGNI / DRY | One helper; no v1 view copies; no new class for 1.0 | — | all |

#### Performance

- Volume: one KYC at a time, 3–5 requests per lookup. Registry calls are synchronous, with `KycVerify::TIMEOUTS`
  (as before #1980).
- `Ckyc.v2?` is an ENV read, with no query.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| New KYC lookup form | 1 KYC | ≤ 12 | — | — |
| `compare_kyc_datas` (Next) | 1 KYC, 1 CKYC row | ≤ 20 | — | — |
| `fetch_ckyc_data` (search + OTP) | 1 row | ≤ 15 | — | — |
| OTP screen (render) | 1 row | ≤ 10 | — | — |
| Choose record | 1 row, 2–10 candidates (from JSON) | ≤ 10 | candidates from `response_data`, no query | no query per candidate |
| KYC list (CKYC on, 1.0) | 25–500 KYCs | as today minus the `ckyc_identity` preload | existing | no per-row CKYC label |
| 2.0 jobs under 1.0 | 0 | 0 | — | — |

- Phase gates run the CKYC features with `PROSOPITE=1`.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | 1.0 actions keep their existing `authorize`; 2.0 predicates require `Ckyc.v2?`; `ckyc_districts` gets its own predicate | ⑤⑦ | X10, E14 |
| 2 | Tenant isolation | Unchanged `policy_scope`/entity rules on `kyc_data` and `investor_kycs` | ⑤ | existing `ckyc_kra` investor scenarios; X11 |
| 3 | Mass assignment | `phone` was already permitted on both forms; officer keys are no longer permitted under 1.0 | ②⑦ | E17 |
| 4 | No code from data | No `send`/`constantize` on input | — | N/A — none added |
| 5 | Injection | No SQL built; Ransack scope `ckyc_status_eq` is removed from the allowlist under 1.0 | ⑦ | E15 |
| 6 | Background jobs | 2.0 jobs return early, except certificate expiry (D18); no new job | ⑦ | E19, E34 |
| 7 | Files and documents | N/A — no uploads; the consent-form hook is off | ⑦ | E18 |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | `safe_back_to` kept; no redirect from params | ⑤ | existing |
| 10 | Rate limiting and cost | OTP limits on the server; `ckyc_calls/ip` throttle covers the 1.0 paths; `submit-once` (phase 3); company KYCs make no call (D16) | ④⑦ | E9, E22, E31 |
| 11 | Audit and logging | Call log per row; **phase 3 removes the mobile from URLs** (access logs) | ②④ | E21 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/ckyc_2_0_dark.feature` | — | X10 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | The fund's connection URL only, limited to `CKYC_ALLOWED_HOSTS` (D17) | ⑥ | E32, E33 |
| 16 | Enforce at the endpoint | Every hidden 2.0 control is refused in its policy | ⑦ | X10 |
| 17 | Impersonation | Unchanged; face check (2.0) refused anyway | ⑦ | X10 |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | `verified` unchanged; registry data still can't be selected into a verified KYC (existing) | — | existing "Registry data can't be selected into a verified KYC" |
| 20 | Security events | `ckyc_connection.changed` stops being recorded under 1.0 (2.0-only event); no new privileged action | ⑦ | E16 |
| 21 | PII and secrets | `kyc_data.phone` is PII but **not** in `DevPiiScrubber` today: phase 3 adds `"phone" => :digits` to its `kyc_data` entry; no new column; the mobile no longer goes in URLs | ④ | E21, E23 |
| 22 | Emails that carry access | N/A — no email | — | — |
| 23 | Front end | Restored markup escapes values (`<%= %>`); no `innerHTML` | ②⑤ | — |
| 24 | Inbound and switch-on | Switch is off-by-default for 2.0; no log-only protection | ① | E1 |
| 25 | Writes to outside registries | None: 1.0 is download only (D16) | ⑥ | X13 |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "Initialising/Searching CKYC Data…", failure alerts | CKYC steps (unchanged from 1.0) | the user doing the lookup | in-app `UserAlert` broadcast | no | on | per request |
| CKYC OTP SMS | `get_otp` | the investor's registered mobile | SMS by the registry, not CapHive | no | on | each OTP (limits apply) |
| `CkycOpsMailer#certificate_expiring`, `#login_refused` | 2.0 jobs | CapHive ops | email | no | **suppressed under 1.0** (job no-op) | — |
| `CkycSubmissionMailer#status_changed` | 2.0 status poll | fund users | email | no | **suppressed under 1.0** | — |

- Investors: CapHive sends them nothing new. The registry's OTP SMS is the only investor-facing message, as before
  #1980.

### Worked examples

Every H/E/X row (shared setup, happy path, edge and error cases, with their spec scenario and feature) lives in
[business-rules.md](business-rules.md): **H1–H12, E1–E35, X1–X14**. The cards above cite the IDs; the QA checklist
and tasks reuse them.

### Testing

- Cucumber only. 1.0 Digio is faked at `KycVerify`'s `api_*` level (`fake_registry`, restored in
  `ckyc_kra_errors_steps.rb`) and with the `sample_*` fixtures in `kyc_data.rb`.
- Phase 1: the restored scenarios run on the restored fixtures, unchanged.
- Phase 2: the fixtures become the document's examples, and the restored scenarios' registry texts and CKYC numbers
  follow (names unchanged). A few `@ckyc-http` scenarios stub Digio with WebMock to check the exact paths and
  request bodies (H10, E32, X13); the tag already turns WebMock on (`webmock_toggle.rb`).
- New scenarios go in `features/kyc/ckyc_1_0_lookup.feature` (phase 2), `features/kyc/ckyc_1_0_robustness.feature`
  (phase 3) and `features/security/ckyc_2_0_dark.feature` (phase 1).
- Every scenario carries `# <ID> — <path>`, and code comments name the IDs they implement.

### Risks and open questions

- Digio's live reply differs from the documented example → the staging live check (post-deploy) reads the call log;
  fix before production.
- The document disagrees with itself on get_otp: the sample sends `ckyc_id`, the field table says `ckyc_no`. We send
  the sample's `ckyc_id` (user decision). If the live check's get_otp is refused, try `ckyc_no` first.
- We send `fi_code` on all three calls, though the samples send it only on search. If get_otp or download is
  refused because of it on the live check, compare with the samples in the call log.
- A resend answers `success: false` ("OTP re-sent successfully"). Matching on that text is the only way to tell it
  from a failure; if Digio rewords it, resends show as failures. The call log shows it.
- A hunk lost while re-applying 1.0 onto KRA-phase-1 files → the restored 1.0 scenarios fail. The LLD restore
  map lists every hunk.
- The Sidekiq cron jobs are still registered in production Redis → the initializer destroys them at boot, and
  `perform` returns early.
- A fund's FI code on staging is a placeholder → the live check uses an entity with its real FI code. Noted in the
  post-deploy step.
- The known flake `ckyc_kra.feature:99` (fails only in ~75-scenario runs) → run in chunks with one worker, and look
  at it if it reappears.

No open questions. All decisions were made with the user during explore (7 Dec 2026).

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| ckyc-version-unset | staging_in | `grep CKYC_VERSION` in the app's env file; it must be absent | 1.0 must run | absent; app + Sidekiq restarted after deploy |
| ckyc-1-0-live-check | staging_in | On an entity with a real FI code and CKYC on: New KYC with a colleague's PAN + registered mobile → OTP → download; then on the CKYC data page compare the call log with the document (search_response, request_id, personal_details) | First live use of v1.3 | "CKYC Data found" and the log matches the document; if not, call log sent to engineering before production |
| ckyc-2-0-steps-skip | staging_in | Answer any open `ckyc-2-0-digio` step with `skip CKYC 2.0 parked (restore-ckyc-1-0)` | 2.0 is off | no open ckyc-2-0-digio steps |
| qa-checklist | staging_in | Run `openspec/changes/archive/2026-12-24-restore-ckyc-1-0/qa-checklist.md` | Sign-off | signed off |
| ckyc-version-unset-prod | production_in | Same as `ckyc-version-unset` | 1.0 must run | absent |
| ckyc-1-0-live-check-prod | production_in | One real lookup with a fund that uses CKYC | Confirms live | "CKYC Data found" |
| ckyc-2-0-steps-skip-prod | production_in | Same as `ckyc-2-0-steps-skip` | 2.0 is off | none open |
| ckyc-cs-note | production_in | Tell funds with CKYC on: CKYC lookups work again and ask for the investor's registered mobile | They saw errors since V9.3.17 | message sent |

- production_us: none. CKYC is India-only.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [LLD restore map](lld.md#restore-map), then card ⑦'s gate table. |
| How do I turn 2.0 on for a test? | Set `CKYC_VERSION=2` in that server's env and restart app + Sidekiq. |
| What proves 1.0 still matches before #1980? | Phase 1: the restored scenarios, unchanged except their ID comments. Phase 2 then changes only fixtures, registry texts and the documented differences. |
