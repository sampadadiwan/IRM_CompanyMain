# KRA Lookup — Phase 1 — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/kra-lookup/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Diagrams and tables only; real class, method and path names sit inside them.

> **Zoom one picture.** Part 1 draws the picture in plain words, Part 2 redraws it with real names, Part 3
> has one card per box (same numbers), Part 4 is reference.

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
  - [① Lookup form](#-lookup-form)
  - [② Save and route](#-save-and-route)
  - [③ Reuse rule](#-reuse-rule)
  - [④ KRA call](#-kra-call)
  - [⑤ Stored answer and ⑥ Reading it](#-stored-answer-and--reading-it)
  - [⑦ KRA step screen](#-kra-step-screen)
  - [⑧ Apply picks](#-apply-picks)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Fixes the KRA request and answer handling against Digio's published spec (`/swagger/post_downloadPanDetails.json`): day-first DOB, `pin_code`, `deserialize_codes`, `error_details`.
- Puts one reuse/retry rule on the stored KRA answer row, the same way `KycData#otp_block_reason` already guards CKYC OTPs.
- Hardens the existing lookup screens (required DOB, fix-and-retry, field review when CKYC is off, Back, no duplicates, one request per click) by reusing `_field_review`, `registry_input_errors`, the session pattern of `remember_registry_skip`, and one small Stimulus controller.

### The idea in one picture

```mermaid
flowchart LR
    F["① Lookup form<br/>PAN + date of birth"]
    S["② Save and route<br/>check, save KYC once"]
    R["③ Reuse rule<br/>call KRA or not?"]
    K["④ KRA call<br/>ask Digio, day-first DOB"]
    A["⑤ Stored answer<br/>what KRA said, when"]
    D["⑥ Reading it<br/>addresses, status, errors"]
    V["⑦ KRA step screen<br/>review or fix and retry"]
    P["⑧ Apply picks<br/>copy chosen fields"]
    F -- "PAN, DOB" --> S
    S -- "KYC saved" --> R
    R -- "new inputs" --> K
    K -- "answer" --> A
    R -- "same inputs" --> A
    A --> D
    D -- "fields, message" --> V
    V -- "fix: new DOB" --> S
    V -- "picks" --> P
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph IN["What the user gives"]
        PAN["PAN"]
        DOB["Date of birth"]
    end
    subgraph ROW["One stored KRA answer per KYC + PAN"]
        ANS["KRA answer<br/>status, response, time"]
        OUT["Outcome<br/>Validated / failed / down"]
    end
    subgraph USE["What the user can do"]
        REV["Field review"]
        RET["Try again"]
    end
    PAN --> ANS
    DOB --> ANS
    ANS --> OUT
    OUT -- "Validated" --> REV
    OUT -- "failed or down" --> RET
    RET -- "inputs changed" --> ANS
```

- Top: the two lookup inputs; changing either one clears the stored answer.
- Middle: one KRA answer row per KYC and PAN, with its outcome and the time it was fetched.
- Bottom: a Validated outcome leads to the field review; anything else leads to Try again, governed by the reuse rule.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| KRA answer | The last reply KRA gave for this KYC's PAN + DOB | Rahul, Validated, 30 Nov 10:02 | `kyc_datas` (source `kra`): `response`, `status`, `updated_at` |
| Call log | Every request/response pair, keyed by time | 2 entries for Rahul | `kyc_datas.request_data`, `response_data` |
| Outcome | What the last call ended as | "Success", "Failed", "Unavailable" | `kyc_datas.status` |
| Validated | KRA status code 007 — the only usable status | `kyc_information.status_code = "007"` | Inside `response` |
| Lookup inputs | PAN and DOB on the KRA row | ABCDE1234F, 1985-08-16 | `kyc_datas.PAN`, `birth_date` |
| Reuse window | Time in which the same inputs never call KRA again: 10 min for Success, 6 h for Failed | Failed at 10:02 → reused until 16:02 | Derived from `updated_at` |
| Force re-fetch | Support-only override of the reuse window, shown with `debug=true` | Support re-asks KRA at 10:05 | Logged in `response_data` |
| Field review | Per-field choice: current KYC value or KRA's | Keep name, take addresses | Not stored (form posts `review[...]`) |
| Fill lock | Investor may not overwrite a filled name/addresses | Rahul's own KYC, already filled | Derived: `InvestorKyc#registry_fill_locked_for?` |
| Lookup token | One-time id for a new-KYC lookup form | `a3f9…` → KYC 812 | Session `kyc_lookup_tokens` |

#### Reuse rule

- **What:** one decision on the KRA row: show the stored answer, or call KRA.
- **Why:** each KRA call is paid; the same inputs return the same answer; GET pages are refreshed and revisited.

| Situation | Calls KRA? | Example |
|---|---|---|
| No outcome yet (new row or inputs just changed) | Yes | First lookup for Rahul |
| Outcome "Unavailable" (registry down) | Yes | Timeout at 10:00, retry 10:01 |
| Outcome Success, `updated_at` < 10 min ago | No — stored answer shown | Refresh at 10:05 |
| Outcome Failed, `updated_at` < 6 h ago | No — stored answer shown | Try again at 11:00 |
| Outcome past its window | Yes | Try again at 17:00 |
| Support forces it (`debug=true`) | Yes | Support checks a fixed KRA record |

**What it does NOT cover:** CKYC rows (their OTP rules stay as they are); a changed PAN or DOB always clears the outcome first (`KycData#reset_fetched_data`), so the rule never blocks a corrected lookup.

```mermaid
sequenceDiagram
    actor U as Meera
    participant App as CapHive
    participant KRA as Digio KRA
    U->>App: Next (DOB 16/08/1958)
    App->>KRA: KRA fetch 16/08/1958
    KRA-->>App: ERR-90013 DOB mismatch
    App-->>U: DOB doesn't match, Try again greyed
    U->>App: Refresh page
    App-->>U: same message, no call
    U->>App: DOB 16/08/1985, Try again
    App->>KRA: KRA fetch 16/08/1985
    KRA-->>App: Validated
    App-->>U: Field review
```

**Rules**
- Inputs changed → outcome cleared → call allowed (existing callback).
- "Unavailable" never blocks.
- Validated answers are reused for 10 minutes (re-fetch on the KRA data page says "checked less than 10 minutes ago").
- Support override: `force=1` from a support user (`User#support?`) skips the window; anyone else's `force` is ignored.

#### Lookup token

- **What:** a random token rendered into the new-KYC lookup form; after the first save the session maps it to the KYC id.
- **Why:** browser Back shows the cached new form without the KYC id, so Next would create a second KYC.

| Case | Result |
|---|---|
| First submit, token unknown | KYC created; `token → id` remembered |
| Back + Next, token known | Same KYC loaded through `policy_scope` and updated |
| Other browser / API caller, no token | As today |

**What it does NOT cover:** two different users creating KYCs for the same investor — that is a business duplicate, not a Back issue.

**Rules:** keep the last 5 tokens; a token mapping to a KYC the user can no longer reach is ignored (falls back to create).

### Walkthrough: one example, start to finish

- Setup: fund manager "Arka Capital" has KRA on, CKYC off. Meera (fund ops) creates a KYC for investor Rahul Mehta, PAN ABCDE1234F, true DOB 16 Aug 1985.
- Legend: ✓ done · ● **current — waiting on this, not done yet** · ○ not started.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Meera opens New KYC › Individual | Lookup form (①) renders with token `a3f9` | ●&nbsp;**Details**<br>○&nbsp;KRA<br>○&nbsp;Review<br>○&nbsp;Complete&nbsp;KYC |
| 2 | 10:01 | Types DOB 16/08/1958 by mistake, double-clicks Next | Lookup form (①) disables Next; save and route (②) creates KYC 812, maps `a3f9 → 812` | ✓&nbsp;Details<br>●&nbsp;**KRA**<br>○&nbsp;Review<br>○&nbsp;Complete&nbsp;KYC |
| 3 | 10:01 | KRA asked | Reuse rule (③) finds no outcome; KRA call (④) sends `16/08/1958`; stored answer (⑤) = Failed, ERR-90013 | Same as row 2 |
| 4 | 10:01 | Meera sees the DOB message with editable fields | Reading it (⑥) maps ERR-90013; KRA step (⑦) greys Try again | Same as row 2 |
| 5 | 10:02 | Presses browser Back, then Next again (mistake) | Save and route (②) finds `a3f9 → 812`, updates KYC 812; reuse rule (③) sees same inputs → stored answer | Same as row 2 — still one KYC |
| 6 | 10:03 | Corrects DOB to 16/08/1985, Try again | Save and route (②) saves DOB; KRA row resets; KRA call (④) sends `16/08/1985`; answer Validated | ✓&nbsp;Details<br>✓&nbsp;KRA<br>●&nbsp;**Review**<br>○&nbsp;Complete&nbsp;KYC |
| 7 | 10:04 | Keeps her typed name, takes KRA addresses, Use selected | Apply picks (⑧) copies the two addresses and KRA email/phone | ✓&nbsp;Details<br>✓&nbsp;KRA<br>✓&nbsp;Review<br>●&nbsp;**Complete&nbsp;KYC** |

```
+-- KRA lookup ----------------------------------------------------------+
| [!] KRA found PAN ABCDE1234F, but the date of birth doesn't match.     |
| PAN [ABCDE1234F]   Date of birth [16/08/1958]                          |
| [< Back]          [Continue without KRA data]  [Try again] (greyed)    |
+------------------------------------------------------------------------+
```

**What to notice**
- The reuse rule (③) made rows 3–5 cost one KRA call, not three.
- The token made the Back + Next in row 5 harmless.
- The fix happened on the KRA step itself (row 6), through the same save path as the lookup form.
- The field review (⑦/⑧) kept Meera's typed name.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Spec-correct request | DD/MM/YYYY, `fetch_type E`, `deserialize_codes`, `download_pan` | [④](#-kra-call) |
| 2 | One reuse rule on the row | Same inputs + inside window (10 min / 6 h) + not down → no call | [③](#-reuse-rule) |
| 3 | Fix through the same save path | Failure screen posts to `compare_kyc_datas` | [②](#-save-and-route) |
| 4 | Field review reused | `_field_review` with KRA only when CKYC off | [⑦](#-kra-step-screen) |
| 5 | Session token, no migration | Back + Next updates the same KYC | [②](#-save-and-route) |

**FAQ**

| Question | Answer |
|---|---|
| Why not fix just the DOB format? | The screens still repeat paid calls, duplicate KYCs and dead-end on failures |
| Does CKYC change? | No. CKYC-on screens keep today's flow; only shared labels name the enabled registries |
| Any new tables? | No — everything lives on the existing `kyc_datas` row and the session |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    F["① _initial_form + submit_once_controller<br/><i>collects PAN and DOB</i>"]:::mod
    S["② InvestorKycsController#compare_kyc_datas<br/>+ InvestorKycUpserter<br/><i>validates, saves once</i>"]:::mod
    R["③ KycData#kra_reuse_answer?<br/><i>decides call or reuse</i>"]:::new
    K["④ KycVerify#get_kra_pan_response<br/><i>calls Digio KRA fetch</i>"]:::mod
    A["⑤ KycData row source kra<br/><i>keeps answer and log</i>"]:::reuse
    D["⑥ KycData readers + CkycKraService<br/>#kra_failure_message<br/><i>addresses, status, errors</i>"]:::mod
    V["⑦ fetch_kra_data + _field_review<br/>+ _kra_retry_form<br/><i>review or fix and retry</i>"]:::mod
    P["⑧ InvestorKycsController#assign_kyc_data<br/><i>copies picked fields</i>"]:::mod
    F -- "investor_kyc params<br/>+ lookup_token" --> S
    S -- "redirect<br/>download_kra_data" --> R
    R -- "fetchable" --> K
    K -- "JSON hash" --> A
    R -- "reuse" --> A
    A --> D
    D -- "readers,<br/>message" --> V
    V -- "PUT compare<br/>kyc_datas" --> S
    V -- "review[...]" --> P
    click F "#-lookup-form" "Open card ①"
    click S "#-save-and-route" "Open card ②"
    click R "#-reuse-rule" "Open card ③"
    click K "#-kra-call" "Open card ④"
    click A "#-stored-answer-and--reading-it" "Open card ⑤"
    click D "#-stored-answer-and--reading-it" "Open card ⑥"
    click V "#-kra-step-screen" "Open card ⑦"
    click P "#-apply-picks" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Lookup form | `_initial_form.html.erb`, `submit_once_controller.js` | PAN + required DOB, token, one submit | New KYC / investor link | — | [card ①](#-lookup-form) |
| ② | Save and route | `compare_kyc_datas`, `registry_input_errors`, `InvestorKycUpserter` | Validates, resolves token, saves, redirects | Form post | Create vs update | [card ②](#-save-and-route) |
| ③ | Reuse rule | `KycData#kra_reuse_answer?`, `#kra_refetch_block_reason` | Call or reuse | Every KRA entry point | Whether to pay for a call | [card ③](#-reuse-rule) |
| ④ | KRA call | `KycVerify#get_kra_pan_response`, `api_get_kra_pan_response` | Sends the spec request | When ③ allows | — | [card ④](#-kra-call) |
| ⑤ | Stored answer | `kyc_datas` row | Holds answer, outcome, log | After each call | — | [card ⑤⑥](#-stored-answer-and--reading-it) |
| ⑥ | Reading it | `KycData#perm_address`, `#corr_address`, `.kra_verified?`, `CkycKraService#kra_failure_message` | Readable fields, Validated check, messages | On render | Usable or not; which message | [card ⑤⑥](#-stored-answer-and--reading-it) |
| ⑦ | KRA step screen | `fetch_kra_data.html.erb`, `_field_review`, new `_kra_retry_form`, `kyc_datas/show`, `_form`, KYC `show` menu | Review, fix-and-retry, navigation | GET `download_kra_data` | Which panel and buttons | [card ⑦](#-kra-step-screen) |
| ⑧ | Apply picks | `assign_kyc_data`, `InvestorKyc#assign_registry_fields`, `#registry_fill_locked_for?` | Copies picked fields | Use selected | Who may overwrite | [card ⑧](#-apply-picks) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant Form as initial_form
    participant Ctl as InvestorKycsController
    participant Up as InvestorKycUpserter
    participant Svc as CkycKraService
    participant Row as KycData
    participant Api as KycVerify
    participant Dg as Digio
    U->>Form: PAN, DOB, Next
    Form->>Ctl: POST compare_kyc_datas (lookup_token)
    Ctl->>Ctl: registry_input_errors (DOB required)
    Ctl->>Up: call(params)
    Up-->>Ctl: KYC 812 created
    Ctl->>Ctl: session token a3f9 to 812
    Ctl-->>U: redirect download_kra_data
    U->>Ctl: GET download_kra_data
    Ctl->>Svc: fetch_kra_data(create: true)
    Svc->>Row: find or prepare, sync DOB
    Ctl->>Svc: get_kra_data(row)
    Svc->>Row: kra_reuse_answer?
    Row-->>Svc: false
    Svc->>Api: get_kra_pan_response(row)
    Api->>Dg: POST KRA fetch dob 16/08/1985
    Dg-->>Api: Validated 007
    Api->>Row: store request and response
    Svc->>Row: status Success, response
    Ctl-->>U: fetch_kra_data with _field_review
    U->>Ctl: PUT assign_kyc_data review[...]
    Ctl-->>U: redirect edit KYC
```

### Lifecycles

KRA row outcome (`kyc_datas.status`, stored; "reusable" is derived from `updated_at`):

```mermaid
stateDiagram-v2
    [*] --> NoOutcome: row created
    NoOutcome --> Success: 007 answer
    NoOutcome --> Failed: not found,<br/>DOB, status
    NoOutcome --> Unavailable: timeout,<br/>5xx
    Success --> NoOutcome: PAN or DOB<br/>changed
    Failed --> NoOutcome: PAN or DOB<br/>changed
    Unavailable --> Success: retry ok
    Unavailable --> Failed: retry answer
    Success --> Success: refetch after<br/>10 min or force
    Failed --> Failed: retry after<br/>6 h or force
    Failed --> Success: retry after<br/>6 h or force
```

- `NoOutcome` = `status` nil (set by `KycData#reset_fetched_data` when inputs change).
- Inside the window (Success 10 min, Failed 6 h from `updated_at`), the outcome is terminal for the same inputs (③), except for a support force.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Lookup form | DOB optional, "Continue without CKYC/KRA" | DOB required with KRA; label names enabled registries | Fund users, investors |
| KRA step, success, CKYC off | Full dump + Select KRA Data | Field review + collapsed details | Fund users, investors |
| KRA step, failure | Message + Re-fetch same inputs | Message + editable PAN/DOB + gated Try again | Fund users, investors |
| KRA data page | Stacked Refetch/Edit/Delete | One row + Review & use + Back to KYC | Fund users |
| KRA data form | "Save" | "Fetch KRA data" + Cancel | Fund users |
| KYC page menu | "Assign CKYC/KRA Data" only if both on | "Review KRA data" when KRA on and answer exists | Fund users |
| Compare screen intro | Mentions CKYC always | Names enabled registries | Fund users, investors |

Main journey wireframe (CKYC off):

```
+-- (1) Details > (2) KRA > (3) Review > (4) Complete KYC -----------+  <- step pills
| KRA lookup                                                         |
| [ok] KRA record found - Validated                          (a)     |
| Field | Current KYC | KRA                                  (b)     |
| ...                                                                |
| > All KRA details                                          (c)     |
| [< Back]          [Continue without KRA data] [Use selected] (d)   |
+--------------------------------------------------------------------+
```

| Step | The user… | They see |
|---|---|---|
| (a) | arrives after Next | Success banner (existing alert style) |
| (b) | picks per field | `_field_review` with KRA column only |
| (c) | expands details | `kyc_datas/_show` inside a collapse |
| (d) | clicks Use selected | Edit KYC with picked fields filled |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Lookup form | form | itself (`NewCard` + `FormCard`) | KYCs › investor › New KYC | none | full page (`turbo: false`, external call) | none | none | Next (primary), Continue without (outline) | field tooltips ⓘ | col-md-8 |
| KRA step | form/review | `kyc_datas/compare_ckyc_kra` (card + `_field_review`) | KYCs › investor › KRA | none | full page | none | none | Back (link), Continue without (outline), one primary | ⓘ tooltips; alert only for failure | col-md-8 → col-lg-11 when review shown |
| KRA data page | show | `capital_calls/show` actions row | KYCs › investor › KRA Data | none | full page | none | none | Back to KYC + right-aligned row | tooltips on disabled Re-fetch | as today |
| KRA data form | form | `FormCard` like `_initial_form` | as today | none | full page | none | none | Fetch KRA data (primary), Cancel | field tooltips | as today |

- No action here changes a single row in place; every action ends in a full redirect because it calls KRA or leaves the step.
- Help stays in tooltips; coloured alerts only for found/failed outcomes (existing).
- Icons: `ti-building-bank` KRA, `ti-reload` Try again/Re-fetch, `ti-checks` Use selected, `ti-arrow-left` Back.

### Design decisions

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| B1 | `KycData#kra_reuse_answer?` checks unsaved PAN/DOB/status (`will_save_change_to_*`) instead of `changed?` | The call log's JSON columns read as "changed in place" in the request that wrote them, so `changed?` hid the reason on the KRA step |
| B2 | KRA data page keeps Re-fetch enabled (reason in its tooltip); the server returns the stored answer with the reason | Keeps the X3 path usable and testable; the rule is enforced in `CkycKraService` either way |
| B3 | `submit_once_controller.js` written in phase 2 (task 3.1) | Phase 2 views already reference it |
| B4 | Force entry logged after the KRA call, not before | `KycVerify#store_kyc_data` writes a same-second key that overwrote the earlier entry |
| B5 | `kra_retry_controller` listens on its wrapper and compares dates in one format | The app's date widget swaps the input for a visible text box (dd/mm/yyyy) plus a hidden field |
| B7 | Back re-fetches the new-KYC page, so a per-form token alone did not stop duplicates: a new lookup form for an investor whose KYC this session started < 30 min ago (not submitted/verified) continues it, says so, and offers "Start a separate KYC instead" (`fresh=1`) | Found by E4 in Playwright; keeps the fix in the session (no migration) and never overwrites silently |
| B6 | Existing `ckyc_kra.feature`: blank-DOB example now expects the lookup form error; KRA-only flows click "Use selected"; KRA data form button "Fetch KRA data" | Behaviour changed by E1, D5 and E16 |

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Fix the request/answer in `KycVerify` and `KycData` | Two small classes own the Digio contract |
| D2 | Reuse rule as a `KycData` method, checked in `CkycKraService#get_kra_data` | One choke point for every KRA entry |
| D3 | 10 min window for Success, 6 h for Failed, support force | Short for good data, longer for repeat failures, escape hatch for support |
| D4 | Fix-and-retry posts to `compare_kyc_datas` | Same validation and save as the lookup form |
| D5 | Field review on the KRA step via `_field_review` | Reuse the screen that already exists |
| D6 | Lookup token in the session | No migration; Back is a same-browser problem |
| D7 | Generic `submit-once` Stimulus controller | No rails-ujs, so `data-disable-with` is inert |
| D8 | KRA calls `download_pan`; staging's KRA uses live Digio | `get_pan_details` is discontinued; the sandbox has no real records |
| D9 | Back to lookup via `edit?lookup=1` | Reuses `_initial_form` for a persisted KYC |
| D10 | KRA service provider per entity; Digio account errors not blamed on the investor | Digio needs the agency; a 403 `CREDENTIALS_NOT_CONFIGURED` blocked retries for 6 h |

#### D1. Request and answer fixes where the contract lives

- **Problem:** Digio expects `dob` as DD/MM/YYYY and returns `pin_code`; we send `%m/%d/%Y` and read `pincode`, so 16/08/1985 fails and pincodes vanish.
- **Decision:** `KycVerify#get_kra_pan_response` formats `%d/%m/%Y`, adds `fetch_type: "E"`, calls with `deserialize_codes=true`; `KycData::ADDRESS_FIELDS[:kra]` lists `address_line1..3 city state country pin_code`.
- **Why:**
  - Both classes already own exactly this contract.
  - Stored answers already use `pin_code`, so old rows are fixed by the same reader change.
- **Not chosen:** a state/country code lookup table — Digio's `deserialize_codes` does it upstream.
- **Where:** `KycVerify`, `KycData`.

#### D2. One reuse rule on the row

- **Problem:** KRA is called from `download_kra_data` (GET), `kyc_datas#create/update/refresh`; each re-calls on refresh or repeat clicks.
- **Decision:** `KycData#kra_reuse_answer?` (and `#kra_refetch_block_reason` for the message) — checked at the top of `CkycKraService#get_kra_data`, which then returns the stored outcome instead of calling `KycVerify`.
- **Why:**
  - Every KRA entry already goes through `get_kra_data`.
  - Mirrors `KycData#otp_block_reason` for CKYC.
  - Replaces the controller-only `KRA_REUSE_FOR` check.
- **Not chosen:** a controller-level cache — misses `kyc_datas#refresh` and the API callers.
- **Where:** `KycData`, `CkycKraService`, `InvestorKycsController#download_kra_data`.

#### D3. Windows per outcome, with a support override

- **Problem:** how long a stored answer stops a repeat paid call, and how support gets past it when an investor has just fixed their KRA record.
- **Decision:** `KycData::KRA_REUSE_WINDOWS = { "Success" => 10.minutes, "Failed" => 6.hours }`; "Unavailable" and no outcome are never reused. A support user (`User#support?`) on a page opened with `debug=true` gets a **Force re-fetch** button → `kyc_datas#refresh?force=1`, honoured only when `KycDataPolicy#force_refetch?`.
- **Why:**
  - Found data is short-lived so refreshes and Back stay free but a later re-check is fresh.
  - Repeat failures are the costly case; 6 h covers a working session.
  - Support needs an escape hatch without a code change; the policy check means hiding the button is not the only guard.
- **Not chosen:** one 24 h window — too long for support re-checks (user decision, Nov 2026).
- **Where:** `KycData`, `CkycKraService#get_kra_data(force:)`, `KycDataPolicy#force_refetch?`, `KycDatasController#refresh`.

#### D4. Fix-and-retry through the lookup save

- **Problem:** the failure screen must let the user correct PAN/DOB and retry without a new path.
- **Decision:** `_kra_retry_form` posts `investor_kyc[id, PAN, birth_date]` to `compare_kyc_datas`, which validates (`registry_input_errors`), saves via `InvestorKycUpserter`, and redirects to `download_kra_data`; `fetch_kra_data` syncs the row DOB (`find_or_prepare`), which resets the outcome.
- **Why:**
  - Same validation and audit path as the first submit.
  - No new controller action or route.
- **Not chosen:** editing via `kyc_datas#update` — it changes only the KRA row, not the KYC the investor completes.
- **Where:** `InvestorKycsController#compare_kyc_datas`, `CkycKraService#fetch_kra_data`.

#### D5. Field review on the KRA step

- **Problem:** with CKYC off, users get only "Select KRA Data" (all fields), disabled once the KYC is filled.
- **Decision:** `fetch_kra_data.html.erb` renders `kyc_datas/_field_review` with `kra_data:` only and `disabled: @investor_kyc.registry_fill_locked_for?(current_user)`; `kyc_datas/_show` goes in a collapse below.
- **Why:**
  - `_field_review` already supports one source and defaults to current values.
  - `registry_fill_locked_for?` is the rule `assign_kyc_data` already enforces.
- **Not chosen:** redirect to `compare_ckyc_kra` — an extra hop and a different step pill.
- **Where:** `fetch_kra_data.html.erb`, `_field_review`, `compare_ckyc_kra.html.erb` (disabled rule aligned).

#### D6. Lookup token in the session

- **Problem:** Back + Next on a new KYC creates a second KYC (no uniqueness on KYCs).
- **Decision:** `_initial_form` renders `lookup_token` for new KYCs; `compare_kyc_datas` maps it through `session[:kyc_lookup_tokens]` (last 5) to an id, loads it via `policy_scope(InvestorKyc)`, and updates.
- **Why:**
  - No migration (user requirement); zero queries to resolve.
  - Same pattern as `remember_registry_skip`.
- **Not chosen:** `json_fields` — needs a JSON search and pollutes custom fields; `Rails.cache` — needs user-scoped keys for the same effect.
- **Where:** `InvestorKycsController` (private helpers), `_initial_form`.

#### D7. One submit-once controller

- **Problem:** lookup forms use `turbo: false`, the app has no rails-ujs, so double-clicks submit twice.
- **Decision:** `submit_once_controller.js` disables submit buttons with a spinner on `submit`, and re-enables on `pageshow` (bfcache Back).
- **Why:**
  - One generic controller for every form in this flow.
  - Re-enable on `pageshow` avoids dead buttons after Back.
- **Not chosen:** extend `kyc_rerun_disable_controller` — it is tied to the agent progress panel.
- **Where:** `app/javascript/controllers/submit_once_controller.js`, the forms in ①⑦.

#### D8. KRA calls download_pan; staging's KRA uses live Digio

- **Problem:** we called `get_pan_details`, which isn't in Digio's spec; the documented path is `/v3/client/kyc/kra/download_pan`. On Digio's sandbox (2 Dec 2026), `get_pan_details` answered `API_DEPRECATED` ("This API has been discontinued"). The sandbox also has no real registry data, and staging pointed KRA at it, so staging could never show a real KRA answer.
- **Decision:**
  - KRA always calls `KycVerify::KRA_FETCH_PATH` = `download_pan`. The `DIGIO_KRA_FETCH_ENDPOINT` switch is gone.
  - KRA picks its Digio account through `KycVerify#digio_credentials`. Where the live account's keys are set (`DIGIO_CLIENT_ID_PROD` / `DIGIO_SECRET_PROD` credentials plus `DIGIO_BASE_URL_PROD`), which is only staging, KRA goes to live Digio.
  - Production always uses its own account, which is live. Without the live keys (development), KRA uses the environment's own account, the sandbox.
  - CKYC is not part of this: since CKYC 2.0 (#1980) it calls each fund manager's own CKYC connection (`Ckyc::Client`).
- **Why:**
  - The old endpoint is discontinued.
  - Staging's lookups are real, so the smoke test proves the live call before production.
- **Cost:** staging KRA calls are paid and hit real records. Use only a consenting team member's PAN.
- **Where:** `KycVerify#api_get_kra_pan_response`, `KycVerify#digio_credentials`.

#### D9. Back to the lookup form

- **Problem:** the KRA step has no Back; the edit page shows the full form for staff and for investors once a KRA row exists.
- **Decision:** `edit_investor_kyc_path(kyc, lookup: 1)` sets `@form = "initial_form"` when KRA/CKYC is enabled and the user may update the KYC.
- **Why:** `_initial_form` already handles a persisted KYC (hidden id).
- **Not chosen:** browser history Back — the very path that causes duplicates and repeat calls.
- **Where:** `InvestorKycsController#edit`, `fetch_kra_data.html.erb`.

**FAQ**

| Question | Answer |
|---|---|
| Does the reuse rule affect CKYC? | No — `kra_reuse_answer?` is only consulted by `get_kra_data` |
| What if `download_pan` doesn't work for us? | Staging's live smoke test shows it before production; raise it with Digio, as `get_pan_details` is discontinued |
| Why not a DB uniqueness rule on KYCs? | Investors legitimately have several KYCs; the issue is only Back |

---

## 3. One card per box

### ① Lookup form

The existing `_initial_form`, with a required DOB, a lookup token and submit-once.

| Owns | Reads / receives | Produces |
|---|---|---|
| Field markup, token field, button labels | Entity permissions (`enable_kra?`, `enable_ckyc?`) | `investor_kyc[...]`, `lookup_token`, `commit` |

- DOB field gets `required` when KRA is on; "Continue without …" keeps `formnovalidate`.
- Skip button text = "Continue without " + enabled registries; its `value` stays "Continue without CKYC/KRA" so `compare_kyc_datas` and API callers are unchanged.
- `data-controller="submit-once"` on the form.
- Token only for a new KYC (`!@investor_kyc.persisted?`).

**Worked examples:** H1, E1, E2, E9, X1

**FAQ**

| Question | Answer |
|---|---|
| Why keep the old commit value? | `compare_kyc_datas` compares it; changing only the label is safe |

### ② Save and route

`compare_kyc_datas` with a DOB-required check and token resolution.

| Owns | Reads / receives | Produces |
|---|---|---|
| Create vs update, input errors | `investor_kyc` params, `lookup_token`, session | Saved KYC, redirect to `download_kra_data` |

```mermaid
flowchart TD
    A["POST compare_kyc_datas"] --> B{"id given?"}
    B -- "yes" --> U["Update that KYC"]
    B -- "no" --> C{"token in<br/>session?"}
    C -- "yes, in scope" --> U
    C -- "no" --> N["Create KYC"]
    N --> M["Remember token"]
    U --> V{"skip?"}
    M --> V
    V -- "yes" --> E["Edit KYC"]
    V -- "no" --> K["download_kra_data"]
```

- `registry_input_errors`: add "is required for KRA" when `enable_kra?`, PAN present, DOB blank (before saving).
- Token resolution happens before `authorize`; the loaded KYC is authorized like any `id` path.

**Worked examples:** H1, E1, E3, E4, X1

**FAQ**

| Question | Answer |
|---|---|
| What if the token's KYC was deleted? | `policy_scope` finds nothing → create, as today |

### ③ Reuse rule

Explained in [Key concepts › Reuse rule](#reuse-rule).

| Owns | Reads / receives | Produces |
|---|---|---|
| `kra_reuse_answer?`, `kra_refetch_block_reason` | `status`, `response`, `updated_at` | Boolean + message |

- `CkycKraService#get_kra_data`: if `kra_reuse_answer?` → return `[kra_success, stored message]` without calling.
- Stored failure message = `kra_failure_message(row, row.response)`; requires `response` to be saved on failure too (today only `status` is). Failure path saves `response` (validated answers and error bodies alike).
- `download_kra_data` drops `KRA_REUSE_FOR`.

**Worked examples:** H3, E5, E6, E7, E8, X3

**FAQ**

| Question | Answer |
|---|---|
| Where are the windows? | `KycData::KRA_REUSE_WINDOWS = { "Success" => 10.minutes, "Failed" => 6.hours }` |

### ④ KRA call

`KycVerify` request and endpoint.

| Owns | Reads / receives | Produces |
|---|---|---|
| Request body, path, query, timeouts | `kyc_data.PAN`, `birth_date` | Parsed JSON hash or `RegistryUnavailable` |

| Field | Today | After |
|---|---|---|
| `dob` | `%m/%d/%Y` | `%d/%m/%Y` |
| `fetch_type` | absent | `"E"` |
| Query | none | `deserialize_codes=true` |
| Path | `/v3/client/kyc/kra/get_pan_details` | `/v3/client/kyc/kra/download_pan`; live Digio on staging (D8) |

**Worked examples:** H1, H2, E2

**FAQ**

| Question | Answer |
|---|---|
| Does a 400 still raise? | No — 4xx with JSON returns the body (existing `parse_registry_response`) |

### ⑤ Stored answer and ⑥ Reading it

The `kyc_datas` row is unchanged in shape; the readers change.

| Owns | Reads / receives | Produces |
|---|---|---|
| Address assembly, Validated check, failure text | `response`, `contact_information.*_address` | `perm_address`, `corr_address`, messages |

- Addresses: lines 1–3, city, state, country, `pin_code` (falls back to `pincode`), joined with the existing " - pincode" formatting.
- Validated: unchanged `KycData.kra_verified?` (code 007 or the verified text).
- `kra_failure_message` reads, in order: `error_details.error_description`, `code`/`message` (HTTP 400), `kyc_information.status*`.

| KRA said | Message key |
|---|---|
| `ERR-90013`, `WEBERR-012`, text matching dob/birth | DOB doesn't match |
| `WEBERR-027`, `WEBERR-999`, `ERR-90021`, `ERR-00009` | Invalid PAN |
| `ERR-90136`, `ERR-90144`, `WEBERR-013`, `ERR-90085` | Record not shareable |
| status present, not 007 | Status explained |
| `REQUEST_VALIDATION_FAILED` | Details rejected |
| anything else | Not found |

**Worked examples:** H2, E10, X2, X4, X5, X6

**FAQ**

| Question | Answer |
|---|---|
| Will old stored answers show names for state/country? | No — they keep codes; only pincode is recovered |

### ⑦ KRA step screen

`fetch_kra_data.html.erb` plus the KRA data page, form and KYC menu.

| Owns | Reads / receives | Produces |
|---|---|---|
| Which panel, which buttons | `@kra_result`, `@kra_data`, `enable_ckyc?`, `registry_fill_locked_for?` | Review form, retry form, links |

```mermaid
flowchart TD
    A["fetch_kra_data"] --> B{"Validated?"}
    B -- "yes" --> C{"CKYC on?"}
    C -- "no" --> R["_field_review<br/>+ collapsed _show"]
    C -- "yes" --> T["Continue to CKYC<br/>(today)"]
    B -- "no" --> F["_kra_retry_form"]
    F --> G{"block reason?"}
    G -- "yes" --> H["Try again disabled<br/>+ reason"]
    G -- "no" --> I["Try again enabled"]
```

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/investor_kycs/:id/download_kra_data` | existing | Lookup or reuse | `fetch_kra_data` |
| GET `/investor_kycs/:id/edit?lookup=1` | existing `edit` | Lookup form for this KYC | `edit` with `initial_form` |
| POST `/investor_kycs/compare_kyc_datas` | existing | Retry with new inputs | redirect |
| PUT `/kyc_datas/:id/refresh` | existing | Re-fetch (rule applies) | redirect + flash |
| GET `/kyc_datas/compare_ckyc_kra?investor_kyc_id=` | existing | Review & use target | review screen |

Build notes:
- `_kra_retry_form`: PAN + DOB inputs pre-filled from the KYC; a small Stimulus value check enables Try again when a value differs (server still decides via ③); when the block reason is nil, Try again is enabled.
- Button row: `d-flex justify-content-between`; left Back link; right outline "Continue without KRA data" + one primary.
- `kyc_datas/show.html.erb`: one `d-flex gap-2` row; `button_to` with `form: { class: "d-inline" }`; "Review & use" → `compare_ckyc_kra_kyc_datas_path(investor_kyc_id:)`; Re-fetch disabled with tooltip when blocked.
- `kyc_datas/_form.html.erb`: submit "Fetch KRA data" (CKYC: "Fetch CKYC data"), Cancel link to the KYC, DOB `required`, inline errors.
- KYC `show.html.erb` menu: "Review KRA data" when `kra_enabled && kra_data.present?`; the combined item when both are on stays.
- `compare_ckyc_kra.html.erb` intro: name only enabled registries.

**Worked examples:** H4, H5, H6, E11, E12, E13, X3

**FAQ**

| Question | Answer |
|---|---|
| Is the client-side Try again check trusted? | No — ③ re-checks on the server |

### ⑧ Apply picks

`assign_kyc_data` with `review[...]` — unchanged logic, aligned disable rule.

| Owns | Reads / receives | Produces |
|---|---|---|
| Fill lock enforcement | `review[...]`, `kyc_data_id`, current user | Updated KYC, KRA contact custom fields |

| Role | Filled name/addresses | Can apply |
|---|---|---|
| Fund user with KYC update | either | Yes, picked fields only |
| Investor (own KYC) | empty | Yes |
| Investor (own KYC) | filled | No — refused at the action (existing) |
| Anyone | KYC verified | No — policy `assign_kyc_data?` (existing) |

- Screens pass `disabled: registry_fill_locked_for?(current_user)` everywhere (today `fetch_kra_data` greys it for fund users too).

**Worked examples:** H4, H6, E12, X7

**FAQ**

| Question | Answer |
|---|---|
| Is `entity_id` scoping unchanged? | Yes — `set_investor_kyc` + `authorize`, rows loaded through `@investor_kyc.kyc_datas` |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace InvestorKycs {
        class InvestorKycsController {
            <<Controller>>
            +compare_kyc_datas()
            +download_kra_data()
            +edit()
            +assign_kyc_data()
            -registry_input_errors(entity)
            -resolve_lookup_token()
            -remember_lookup_token(kyc)
        }
        class KycDatasController {
            <<Controller>>
            +refresh()
        }
        class CkycKraService {
            <<Service>>
            +fetch_kra_data(kyc, create)
            +get_kra_data(row)
            -kra_failure_message(row, response)
        }
        class KycVerify {
            <<Service>>
            +get_kra_pan_response(row)
            -api_get_kra_pan_response(body)
        }
        class KycData {
            <<Model>>
            +KRA_REUSE_WINDOWS
            +kra_reuse_answer?()
            +kra_refetch_block_reason()
            +perm_address()
            +corr_address()
            +kra_verified?(response)$
        }
        class InvestorKyc {
            <<Model>>
            +registry_fill_locked_for?(user)
            +assign_registry_fields(picks, sources, user)
        }
    }
    namespace Frontend {
        class SubmitOnceController {
            <<Stimulus>>
            +submit()
            +pageshow()
        }
    }
    InvestorKycsController --> CkycKraService
    KycDatasController --> CkycKraService
    CkycKraService --> KycData
    CkycKraService --> KycVerify
    InvestorKycsController --> InvestorKyc
```

### Data model and schema changes

N/A — no tables or columns change; the reuse rule reads `kyc_datas.status`, `response`, `updated_at`, and the token lives in the session.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `investor_kyc[id?, investor_id, PAN, birth_date, phone]`, `lookup_token`, `commit` | Form never decides create vs update |
| ② → ③ | Redirect to `download_kra_data(id:)` | Controller never calls KRA directly |
| ③ → ④ | `get_kra_data` calls `KycVerify` only when `kra_reuse_answer?` is false | Single choke point |
| ④ → ⑤ | Parsed hash stored via `store_kyc_data`; status set by the service | `KycVerify` never sets status |
| ⑤ → ⑥ | Readers on `response` | Readers never call KRA |
| ⑥ → ⑦ | `@kra_result {success, message}`, readers, `kra_refetch_block_reason` | View decides layout only |
| ⑦ → ② | POST `compare_kyc_datas` with `investor_kyc[id, PAN, birth_date]` | Same validation as ① |
| ⑦ → ⑧ | PUT `assign_kyc_data` with `review[full_name, address, corr_address, kra_id]` | Server re-checks fill lock |

### Cross-cutting concerns


#### D10. KRA service provider per entity; Digio account errors

- **Problem:**
  - Digio's `download_pan` takes `service_provider` (NDML, CDSL or CAMS): the KRA agency the lookup goes through. We didn't send it.
  - On staging, live Digio answered HTTP 403 `CREDENTIALS_NOT_CONFIGURED` ("Credentials not configured for this Id"), 2 Dec 2026. That's our account, not the investor. But the screen said "check the PAN and date of birth" and blocked a retry for 6 hours.
- **Decision:**
  - New `entity_settings.kra_service_provider`, one of `EntitySetting::KRA_SERVICE_PROVIDERS` (NDML, CDSL, CAMS; stored upper-case). It's sent as `service_provider` on every KRA lookup.
  - In admin it's a dropdown next to FI code, with a help line and tooltip, so no typos.
  - It's required when KRA is turned on. An entity that already had KRA on can still be saved, and its lookups are refused with a "set the provider" message and no paid call until it is set.
  - `CREDENTIALS_NOT_CONFIGURED` and `API_DEPRECATED` are account errors. The status is "Not Configured", which is never reused, so the lookup can run again as soon as Digio fixes the account. The message says KRA isn't set up on our Digio account, and the log records it as a setup problem with Digio's reference.
- **Why:**
  - Digio needs the agency.
  - A setup problem shouldn't send people to re-check correct details or lock them out for 6 hours.
- **Not chosen:**
  - A free-text field: typos would only show up as Digio errors.
  - Requiring the provider on every entity save: it would block unrelated edits to entities that already have KRA on.
- **Where:**
  - `EntitySetting`, `EntityEnabled#validate_critical_flags`
  - `KycVerify#get_kra_pan_response`
  - `CkycKraService#kra_setup_missing_reason` / `#kra_account_failure`
  - `HintedSelectField`, `EntitySettingDashboard`

#### Transactions and queries

N/A — single-row saves already wrapped by the existing services; no new multi-table writes.

#### Exception handling and monitoring

N/A — unchanged: `KycVerify::RegistryUnavailable` → "Unavailable" + log warning; other errors logged with backtrace (`CkycKraService#unexpected_failure`). No new alerts.

#### Notifications

The change sends, adds, changes or suppresses **no** notifications for either audience: investors get no email or WhatsApp from a KRA lookup today and none is added; internal users see only the existing in-page `UserAlert` toasts ("Fetching KRA Data…"), which stay as they are. Nothing is customisable or needs a sent-once guard.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All changes inside `core/investor_kycs` (+ one shared Stimulus controller) | — | ①–⑧ |
| 2 | Thin controllers | Rule in `KycData`, decision in `CkycKraService`; controllers route | `otp_block_reason` | ③ |
| 3 | Single responsibility | `KycVerify` = wire format; `KycData` = reading + rule; service = flow | existing split | ④⑤⑥ |
| 4 | Reuse before you add | `_field_review`, `_show`, `registry_input_errors`, `compare_kyc_datas`, session pattern | `remember_registry_skip` | ②⑦ |
| 5 | Configuration as data | not needed — fixed registry rules, no per-entity tuning | — | — |
| 6 | Explicit state machines | KRA outcome lifecycle drawn above; transitions in `reset_fetched_data` + service | existing | ⑤ |
| 7 | Append-only audit records | Call log (`request_data`/`response_data`) keeps every call | existing | ⑤ |
| 8 | Background work | not needed — synchronous lookup with 10/30 s timeouts, as today | — | ④ |
| 9 | Notifications | none sent | — | — |
| 10 | UI | Stimulus `submit-once`; existing cards, alerts, `StepPills` | `NewCard`, `FormCard` | ①⑦ |
| 11 | Queries and data | one row lookup per page; no loops | — | ③ |
| 12 | AI | not used | — | — |
| 13 | Rollout | Applies to entities with `enable_kra`; no flag | — | — |
| 14 | YAGNI / DRY | No new tables, routes or actions; one window constant | — | all |

#### Performance

- One KRA row per KYC; every page loads ≤ 1 KYC, ≤ 2 `kyc_datas` rows.
- The paid external call is the cost that matters; ③ cuts repeats.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Lookup form (new/edit) | 1 KYC, investor list | ≤ 12 | `entity.investors` once | — |
| `download_kra_data` (KRA step) | 1 KYC, 1 KRA row | ≤ 15 | `kyc_datas` via `kra_data` once | none in loops |
| `compare_ckyc_kra` | 1 KYC, ≤ 2 rows | ≤ 15 | as today | — |
| `kyc_datas#show` | 1 row | ≤ 10 | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Existing `authorize` on every action; token-resolved KYC loaded via `policy_scope` then authorized | ②, `set_investor_kyc` | X7, X8 |
| 2 | Tenant isolation | Rows read only through `@investor_kyc.kyc_datas`; token → id passes `policy_scope` | ②⑧ | X8 |
| 3 | Mass assignment | No new permitted attributes; `lookup_token` read outside strong params | ② | X8 |
| 4 | No code from data | No `send`/`public_send` on params; `REGISTRY_FIELDS` allowlist unchanged | ⑧ | — |
| 5 | Injection | No SQL built; Digio text shown escaped | ⑥⑦ | — |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — `fetch_type E`, no images or uploads | ④ | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | Lookup token: random, session-only, last 5, no expiry needed beyond session; `back_to` unchanged | ② | X8 |
| 10 | Rate limiting and cost | Reuse rule caps paid calls per inputs per day; submit-once stops doubles | ③① | E5–E8, E9 |
| 11 | Audit and logging | KYC saves audited as today; call log kept, forced calls logged with the user id; no PAN/DOB added to logs | ⑤ | H7 |
| 12 | Verification | Brakeman clean; investor-overwrite and token-scope scenarios | — | X7, X8 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | Digio host from env as today; no request-host use | ④ | — |
| 16 | Enforce at the endpoint | Fill lock enforced in `assign_kyc_data`; reuse rule in the service; `force` honoured only via `KycDataPolicy#force_refetch?` (support), not by the hidden button | ③⑧ | X3, X7, X9 |
| 17 | Impersonation | N/A — no credentials or tokens issued | — | — |
| 18 | Second person on money | N/A — no money fields | — | — |
| 19 | Verification flags | `verified` untouched; verified KYC stays read-only | ⑧ | E12 |
| 20 | Security events | N/A — no role/credential changes | — | — |
| 21 | PII and secrets | PAN/DOB already stored; no new columns; session holds only ids | ② | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Stimulus uses `disabled`/classes only, no `innerHTML` of data | ① | — |
| 24 | Inbound and switch-on | N/A — no inbound, no flags | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Arka Capital | `enable_kra` on, `enable_ckyc` off, no `fi_code` (KRA doesn't need one), `kra_service_provider` CDSL |
| Entity | Birch Partners | `enable_kra` and `enable_ckyc` on |
| Fund user | Meera | KYC create/update access at Arka |
| Investor | Rahul Mehta | Investor of Arka, own user login |
| KYC | KYC 812 | Individual, PAN ABCDE1234F, DOB 1985-08-16 |
| KRA fake | Digio | Faked at `KycVerify#api_*` with spec sample bodies |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Day > 12 DOB found | Arka, new KYC | Meera enters ABCDE1234F, 16/08/1985, Next | Request dob "16/08/1985", `fetch_type` "E"; "KRA record found" | Day greater than 12; Validated | kra_lookup.feature |
| H2 | Address with pincode and names | KRA returns spec sample (deserialized) | Meera views the KRA step | Perm address ends "Maharashtra, India - 400053" | Pincode and names | kra_lookup.feature |
| H3 | Refresh reuses | Lookup returned "not found" 2 min ago | Meera refreshes the KRA step | Same message; KRA called once in total | Refresh after a failure | kra_lookup.feature |
| H4 | Keep name, take addresses | KYC name "Rahul Mehta", addresses empty | Use selected with defaults | Name unchanged, both addresses from KRA | Keep name, take addresses | kra_lookup_screens.feature |
| H5 | No CKYC wording | Arka | Meera runs a lookup | Pills Details/KRA/Review/Complete KYC; "Continue without KRA"; no "CKYC" text | No CKYC wording | kra_lookup_screens.feature |
| H6 | Fund user on filled KYC | KYC 812 filled | Meera picks KRA correspondence address | Only that address changes | Fund user on a filled-in KYC | kra_lookup_screens.feature |
| H7 | Support forces a re-fetch | Success 2 min ago; support user | Opens KRA data page with debug=true, Force re-fetch | KRA called; call log has `force_refetch` | Support forces within the window | kra_lookup.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Blank DOB refused | Arka, new KYC | PAN, blank DOB, Next | Nothing saved; "Date of birth is required for KRA"; no call | Blank date of birth | kra_lookup.feature |
| E2 | Day ≤ 12 | DOB 1990-03-05 | Lookup runs | dob "05/03/1990" | Day 12 or less | kra_lookup.feature |
| E3 | Company DOI | Non-individual KYC, DOI 2011-06-14 | Lookup runs | dob "14/06/2011" | Company KYC | kra_lookup.feature |
| E4 | Back then Next | New KYC submitted once | Browser Back, Next again (same token) | One KYC for Rahul with second values | Back then Next | kra_lookup_screens.feature |
| E5 | Unchanged retry refused | Failed 10 min ago | Try again, same inputs | Disabled with reason; no call | Unchanged retry refused | kra_lookup.feature |
| E6 | Retry after down | Last outcome Unavailable | Try again, same inputs | KRA called | Retry after registry down | kra_lookup.feature |
| E7 | Failure past its window | Failed 7 h ago | Try again, same inputs | KRA called | Failure past its window | kra_lookup.feature |
| E8 | Corrected DOB retries | DOB mismatch for 16/08/1958 | Change to 16/08/1985, Try again | KYC DOB updated; call with "16/08/1985" | Corrected date of birth | kra_lookup_screens.feature |
| E9 | Double-click Next | New KYC | Double-click Next | One KYC, one KRA call | Double-click on Next | kra_lookup_screens.feature |
| E10 | Old stored answer pincode | Row saved before change with `pin_code` | View KRA data | Address includes pincode | Stored answer from before the change | kra_lookup.feature |
| E11 | Older KYC without DOB | KYC 812 DOB blank, KRA step opened | Page renders | Editable empty DOB; no call | Older KYC without a date of birth | kra_lookup_screens.feature |
| E12 | CKYC on unchanged | Birch, Validated KRA | KRA step | "Continue to CKYC" as today | CKYC on is unchanged | kra_lookup_screens.feature |
| E13 | Skip without DOB | Arka, new KYC | Blank DOB, Continue without KRA | KYC saved, full form | Skipping the lookup | kra_lookup.feature |
| E14 | Back from KRA step | KRA step of KYC 812 | Click Back | Lookup form with PAN/DOB, same KYC | Back from the KRA step | kra_lookup_screens.feature |
| E15 | Review from KYC menu | Arka, KYC 812 has KRA answer | Open menu | "Review KRA data" opens field review | Review from the KYC page with CKYC off | kra_lookup_screens.feature |
| E16 | KRA data form wording | KYC page › Fetch KRA Data | Form opens | "Fetch KRA data" + Cancel | KRA data form wording | kra_lookup_screens.feature |
| E18 | Force hidden without debug | Support user | Opens KRA data page without debug | No Force re-fetch button | Hidden without debug | kra_lookup_screens.feature |
| E20 | Start a separate KYC | Lookup form continuing KYC for PAN ABCDE1234U | "Start a separate KYC instead", PAN ABCDE1234V, Next | Two KYCs: …U and …V | Start a separate KYC instead | kra_lookup_screens.feature |
| E19 | Live Digio only where its keys are set | No live Digio keys / staging's live keys / production with live keys | KRA fetch and CKYC search | Sandbox URL / `https://api.digio.in`, KRA path `download_pan` / production's own URL | Live Digio only where its keys are set | kra_lookup.feature |
| E21 | FI code for CKYC only | Entity with no FI code | Turn on KRA; then turn on CKYC | KRA saves; CKYC is refused with "FI code is required to enable CKYC" | FI code required for CKYC only | kra_lookup.feature |
| E22 | Provider required to turn KRA on | Entity with KRA off and no provider; an entity already with KRA on and no provider | Turn KRA on; save the other; set "NSDL"; set " cams " | Refused "KRA service provider (NDML, CDSL or CAMS) is required to enable KRA"; saves; refused "must be NDML, CDSL or CAMS"; stored "CAMS" | KRA service provider required | kra_lookup.feature |
| E23 | Lookup without a provider | KRA on, provider not set | Fetch KRA | "its KRA service provider (NDML, CDSL or CAMS) isn't set"; no call | KRA service provider required | kra_lookup.feature |
| E17 | Address match | KYC address equals KRA's ignoring punctuation | View KRA data | "Match" badge | Address matches the KYC | kra_lookup.feature |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Future DOB | Arka, new KYC | DOB tomorrow, Next | "can't be in the future"; no save | Blank date of birth | kra_lookup.feature |
| X2 | ERR-90013 | KRA returns `error_details` ERR-90013 | Lookup | DOB message + "(KRA said: ERR-90013 …)" | Date of birth error code | kra_lookup.feature |
| X3 | Re-fetch Validated within 10 min | Success 2 min ago | KRA data page › Re-fetch | "KRA was checked less than 10 minutes ago"; no call | Unchanged retry refused | kra_lookup.feature |
| X4 | HTTP 400 validation | KRA 400 `REQUEST_VALIDATION_FAILED` | Lookup | "rejected the details" + KRA text; not "No KRA record was found" | Request rejected | kra_lookup.feature |
| X5 | Timeout | KRA times out | Lookup | "The KRA registry isn't responding…"; outcome Unavailable | Registry down | kra_lookup.feature |
| X6 | On Hold | status On Hold 003 | Lookup | Status explained, no field review | On Hold | kra_lookup.feature |
| X7 | Investor on filled KYC | Rahul's own KYC filled | Rahul opens review; direct PUT `assign_kyc_data` | Choices disabled; PUT refused with "already filled in" | Investor on a filled-in KYC | kra_lookup_screens.feature |
| X9 | Non-support force ignored | Success 2 min ago; Meera (no support role) | PUT refresh with force=1 | No call; "KRA was checked less than 10 minutes ago" | Non-support force ignored | kra_lookup.feature |
| X10 | Not set up on our Digio account | Digio answers 403 `CREDENTIALS_NOT_CONFIGURED` | Fetch KRA, then fetch again | "KRA isn't set up on our Digio account yet…", no "Check the PAN"; status "Not Configured"; second fetch calls KRA again | Digio account not set up | kra_lookup.feature |
| X8 | Token for another firm's KYC | Session token maps to a KYC outside user scope | Next | New KYC created; other KYC untouched | Back then Next | kra_lookup_screens.feature |

### Testing

- Cucumber only: new `features/misc/kra_lookup.feature` (rules, request, readers) and `features/misc/kra_lookup_screens.feature` (screens, Back, double-click with a JS driver).
- Reuse `features/step_definitions/ckyc_kra_errors_steps.rb` (`fake_registry` at `KycVerify#api_*`); replace KRA fakes with Digio's spec sample bodies; update existing KRA reuse/refetch scenarios in `ckyc_kra_errors.feature` to the 24 h rule.
- Traceability: every scenario carries a comment with its H/E/X ID; code comments name the IDs they implement.

### Risks and open questions

- `deserialize_codes=true` changes more than state/country (e.g. gender, nationality) → only address readers consume those fields; covered by H2.
- `download_pan` is only proven against live Digio by staging's smoke test (D8). If it fails there, raise it with Digio before production.
- Existing KRA scenarios assume a 1 h reuse → updated in the same task as ③.
- Session cookie size → token map capped at 5 entries of short strings.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Which KRA endpoint works for our account: `download_pan` or `get_pan_details`? | `get_pan_details` answered `API_DEPRECATED` on the sandbox (2 Dec 2026); `download_pan` only (D8) | Resolved; proven live by staging `kra-smoke` |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| qa-checklist | staging_in | Run qa-checklist.md (rows marked *dev build* need a developer) and record the sign-off | Manual pass over every H/E/X row | Sign-off table filled |
| digio-kra-account | staging_in | Ask Digio to configure KRA (`download_pan`) for our live client id and say which agency (NDML, CDSL, CAMS) it uses; refs `EX261202150326435YMC`, `EX261202150407528VGU` | Live Digio answered `CREDENTIALS_NOT_CONFIGURED` (D10) | Digio confirms both |
| kra-service-provider | staging_in | List entities with KRA on and their provider (read-only), then set each missing one in Admin › Entity settings | Lookups need it (D10) | Every KRA entity has a provider |
| kra-service-provider-prod | production_in | Same on production | Same | Every KRA entity has a provider |
| staging-live-digio | staging_in | Check the staging server has `DIGIO_BASE_URL_PROD=https://api.digio.in` in its env file and `DIGIO_CLIENT_ID_PROD` / `DIGIO_SECRET_PROD` in its credentials, and restart | Without them staging's KRA and CKYC fall back to the sandbox (D8) | All three present |
| kra-smoke | staging_in | Run one KRA lookup on staging with a team member's own PAN and a DOB whose day > 12 | Only a live call proves the date format and `download_pan` | Validated answer with pincode shown |
| kra-smoke-prod | production_in | Same smoke test with a consenting team member's PAN | Confirms production Digio account and KRA credentials | Validated answer shown |
| — | production_us | None — KRA is India-only | — | — |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ③ (reuse rule) and card ④ (request) — they carry the money and correctness risk |
| Why do smoke tests cost money? | Each live KRA lookup is a paid Digio call; one per environment is enough |
