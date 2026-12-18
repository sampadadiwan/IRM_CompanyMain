# CKYC / KRA data form fixes — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/registry-data-form/spec.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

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
  - [① Data form](#-data-form)
  - [② Lookup form](#-lookup-form)
  - [③ Correction check](#-correction-check)
  - [④ KYC and ⑤ Data row](#-kyc-and--data-row)
  - [⑥ Registry fetch](#-registry-fetch)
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

- The CKYC/KRA data form learns the KYC's type, which the model already knows (`KycData#ckyc_business?`).
- One small service decides what a submitted PAN or date may do to the KYC: refuse it (verified) or carry it over.
- It extends the existing `KycDatasController#carry_pan_to_kyc` pattern from PAN to the date, and moves that logic into the service.

### The idea in one picture

```mermaid
flowchart LR
    A["① Data form<br/>PAN + mobile or date"]
    B["② Lookup form<br/>PAN + date on the KYC"]
    C["③ Correction check<br/>is this change allowed?"]
    D["④ KYC<br/>gets the corrected PAN and date"]
    E["⑤ Data row<br/>what the registry is asked with"]
    F["⑥ Registry fetch<br/>CKYC or KRA"]
    A -- "submitted values" --> C
    B -- "submitted values" --> C
    C -- "correction" --> D
    C -- "allowed save" --> E
    E -- "PAN + date<br/>or mobile" --> F
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph REC["One investor"]
        K["KYC<br/>PAN, date, verified"]
        R["Data row<br/>PAN, date, mobile, answer"]
    end
    subgraph RULES["The rules"]
        O["Own-PAN row<br/>row PAN = KYC PAN"]
        L["Lock<br/>KYC is verified"]
    end
    R --> O
    O -- "date may go back" --> K
    L -- "refuses PAN<br/>and date changes" --> K
```

- The KYC is the record people see and verify.
- A data row is one registry's lookup for one PAN of that KYC; a KYC can have rows for other PANs.
- Every new lookup copies the KYC's date onto its row (`CkycKraService#find_or_prepare`), which is why a date fixed only on the row does not last.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| KYC | The investor's record | Kumar Traders Pvt Ltd | `investor_kycs` |
| Data row | Inputs and answer of one lookup | CKYC, AAACK1234F, 24/03/1987 | `kyc_datas` |
| Own-PAN row | A data row whose PAN equals the KYC's | AAACK1234F on both | Not stored (derived) |
| Date used | Whether the lookup sends the row's date | KRA: yes; company CKYC: yes; person's CKYC: no | Not stored (derived) |
| Correction | A submitted PAN or date that would change the KYC | 14/03/1987 → 24/03/1987 | Not stored |
| Lock | Refusal of a correction on a verified KYC | PAN edit on a verified KYC | `investor_kycs.verified` |

#### Correction — what goes back to the KYC

- **What:** the part of a form submission that is written to the KYC.
- **Why:** the KYC finds its data by its own PAN, and seeds every new lookup with its own date.

| Kind / trigger | What it does | Example |
|---|---|---|
| PAN changed on an existing row | KYC's PAN becomes the row's (as today) | ABCDE1234F → ABCPQ1234Z |
| Date changed, own-PAN row, date used | KYC's `birth_date` becomes the row's | 14/03/1987 → 24/03/1987 |
| Date changed, row for another PAN | Nothing | Old row for ABCDE1234X |
| Mobile changed | Nothing | 9820012345 → 9820088888 |

**What it does NOT cover:** name, addresses, bank details, and PAN verification results.

```mermaid
sequenceDiagram
    actor M as Meera
    participant F as Data form
    participant C as Correction check
    participant K as KYC
    M->>F: date 24/03/1987, Save
    F->>C: row with the new date
    C->>K: unverified, own PAN: birth_date = 24/03/1987
    C-->>F: saved, fetch now
```

**Rules**
- A verified KYC refuses the whole submission: no row save, no KYC save, no registry call.
- The check runs before the row is saved, because `KycData#reset_fetched_data` clears the answer on a PAN or date change.
- There is no undo step: a wrong correction is corrected again on the same form.

### Walkthrough: one example, start to finish

- Setup: company KYC 41, Kumar Traders Pvt Ltd, PAN AAACK1234F, date of incorporation typed as 14/03/1987 (really 24/03/1987), not verified.
- Marks: ✓ done · **●** we are here, waiting on this · ○ not started.

| # | When | What happens (plain words) | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Meera runs CKYC | the data row (⑤) takes the KYC's date; the registry fetch (⑥) is refused | Search&nbsp;PAN ✓<br>**Download&nbsp;record ●** |
| 2 | 10:01 | She clicks Re-fetch | the data form (①) sees a company and shows the date field | Same as row 1 |
| 3 | 10:02 | She clears the date by mistake and saves | the correction check (③) refuses a blank date | Same as row 1 |
| 4 | 10:03 | She enters 24/03/1987 and saves | the correction check (③) allows it, writes the KYC (④) and the row (⑤); the registry fetch (⑥) succeeds | Search&nbsp;PAN ✓<br>Download&nbsp;record ✓ |
| 5 | Next week | A colleague runs CKYC from the KYC again | the data row (⑤) takes the KYC's date, now 24/03/1987, so nothing is cleared | Same as row 4 |
| 6 | Next month | KYC is verified; someone posts date 25/03/1987 | the correction check (③) refuses; nothing is saved or sent | Same as row 4 |

Row 6, what the user sees:

```
+------------------------------------------------------+
| ! This KYC is verified, so its PAN and date of       |
|   incorporation can't be changed. The KYC has to be  |
|   marked unverified first.                           |
+------------------------------------------------------+
```

**What to notice**
- Row 3 and row 6 are refused before anything is written.
- Row 5 works only because row 4 wrote the KYC, not just the row.
- The data form (①) never decides anything; hiding or locking a field is display only.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Form follows the KYC type | Company: date; person: mobile | [①](#-data-form) |
| 2 | One rule, two doors | Data form and lookup form call the same check | [③](#-correction-check) |
| 3 | Check before save | A refused change must not clear a downloaded record | [③](#-correction-check) |
| 4 | Date goes back like PAN | Only for the KYC's own PAN | [④⑤](#-kyc-and--data-row) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything new block users? | Only a PAN or date change on a verified KYC, and a blank or future date on these forms. |
| Any new registry call? | No. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① kyc_datas/_form<br/>KycDatasController<br/><i>shows fields, submits</i>"]:::mod
    B["② InvestorKycsController<br/>#compare_kyc_datas<br/><i>saves the lookup inputs</i>"]:::mod
    C["③ KycDataCorrection<br/><i>refuses or carries over</i>"]:::new
    D["④ InvestorKyc<br/><i>PAN, birth_date, verified</i>"]:::reuse
    E["⑤ KycData<br/><i>inputs and answer</i>"]:::reuse
    F["⑥ CkycKraService<br/><i>asks CERSAI or CVL</i>"]:::mod
    A -- "#save" --> C
    B -- ".locked_message" --> C
    C -- "save(validate: false)" --> D
    C -- "save" --> E
    E -- "get_kra_data /<br/>send_ckyc_otp" --> F
    click A "#-data-form" "Open card ①"
    click B "#-lookup-form" "Open card ②"
    click C "#-correction-check" "Open card ③"
    click D "#-kyc-and--data-row" "Open card ④"
    click E "#-kyc-and--data-row" "Open card ⑤"
    click F "#-registry-fetch" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Data form | `kyc_datas/_form`, `KycDatasController#new/create/edit/update` | Renders and submits | Request | Which fields and labels | [card ① →](#-data-form) |
| ② | Lookup form | `InvestorKycsController#compare_kyc_datas` | Saves PAN and date on the KYC | Request | Nothing new itself | [card ② →](#-lookup-form) |
| ③ | Correction check | `KycDataCorrection` | Guards and applies | Request, before any save | Refuse or allow | [card ③ →](#-correction-check) |
| ④ | KYC | `InvestorKyc` | Holds PAN, date | — | — | [card ④ →](#-kyc-and--data-row) |
| ⑤ | Data row | `KycData` | Holds inputs, answer | — | Clears the answer on input change (as today) | [card ⑤ →](#-kyc-and--data-row) |
| ⑥ | Registry fetch | `CkycKraService` | Calls the registry | After ③ allows | OTP or company download (as today) | [card ⑥ →](#-registry-fetch) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as User
    participant A as KycDatasController
    participant C as KycDataCorrection
    participant D as InvestorKyc
    participant E as KycData
    participant F as CkycKraService
    U->>A: PUT /kyc_datas/:id birth_date 1987-03-24
    A->>E: assign_attributes
    A->>C: save
    C->>D: verified?
    D-->>C: false
    C->>E: save (clears the old answer)
    C->>D: birth_date = 1987-03-24, save(validate: false)
    C-->>A: true
    A-->>U: redirect to send_ckyc_otp
    U->>A: GET send_ckyc_otp
    A->>F: send_ckyc_otp(row)
    F-->>A: success, no request_id
    A-->>U: review page, "CKYC Data found"
```

### Lifecycles

N/A — no new stored or derived status. `KycData#status` and `InvestorKyc#verified` keep their transitions.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| CKYC / KRA data form, edit | Blue box above the fields | ⓘ beside the submit button | Fund users, investor, email-link visitor |
| CKYC data form, person | Button "Save" | Button "Save & send OTP" | Same |
| CKYC data form, company | PAN + mobile, "Save" | PAN + date of incorporation, "Save & fetch CKYC" | Same |
| Data form, verified KYC | PAN editable | PAN and date read-only, with the reason | Fund users, signed-in investor |
| Review page, Re-fetch tooltip | "PAN and mobile" for a company | "PAN and date of incorporation" | Same |

**Everyday journey**

```
+--------------------------------------------+
|  CKYC Data                                 |
|  PAN (i)                [ AAACK1234F     ] |
|  Date of incorporation* [ 24/03/1987     ] | (1)
|  Required for CKYC. No OTP is needed.      |
|  [ Save & fetch CKYC ]  (i)                | (2) (3)
+--------------------------------------------+
```

| Step | The user… | They see |
|---|---|---|
| (1) | Corrects the date | A date field pre-filled with the wrong date |
| (2) | Hovers the ⓘ (3) first, then clicks the button | What saving does; then the busy button (`submit-once`) |
| (3) | Lands on the review page | "CKYC Data found for PAN: AAACK1234F" |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| CKYC / KRA data form | form | the same form's KRA branch (date field, label tooltip) and `investor_kycs/_initial_form` (company date field) | unchanged | none | unchanged: `turbo: false`, full submit | none | none | submit + ⓘ; KRA keeps Cancel | field tooltips on PAN, mobile, date; ⓘ beside submit | unchanged |
| CKYC–KRA review | show | itself | unchanged | none | unchanged | none | none | tooltip text only | unchanged | unchanged |

- No action changes one row in place; every submit already navigates to the next lookup step, so full page loads stay.
- The info icon is focusable (`tabindex="0"`) so keyboard and touch users can open it.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One service for guard + carry-over | Two doors, one rule |
| D2 | Guard before the row is saved | Saving a changed input clears the record |
| D3 | Date goes back only for the KYC's own PAN | Another PAN's date is another person's |
| D4 | Lookup form guarded on PAN and date only | That is the agreed rule; wider locking is a separate call |
| D5 | Locked fields are `readonly`, not `disabled` | Their values must still submit |

#### D1. One service for guard + carry-over

- **Problem:** PAN is carried back today by a private controller method with no verified check; the date needs the same, on create and update, and the lookup form needs the same refusal.
- **Decision:** `KycDataCorrection` in the investor KYC pack's services; `carry_pan_to_kyc` is deleted and replaced by it.
- **Why:**
  - One place states when a KYC's PAN or date may change from a registry form.
  - Two real callers from day one (`KycDatasController`, `InvestorKycsController`).
- **Not chosen:** a validation on `KycData` — `find_or_prepare` legitimately saves rows for verified KYCs, so the model would need to know who is saving.
- **Where:** `KycDataCorrection`.

#### D2. Guard before the row is saved

- **Problem:** today `update` saves the row first and carries the PAN second. Refusing at the carry step would already have wiped a verified KYC's downloaded record.
- **Decision:** the controller assigns attributes, then calls `KycDataCorrection#save`, which checks first and saves row and KYC in one transaction.
- **Why:**
  - A refusal changes nothing at all.
  - A failed KYC write rolls the row back.
- **Not chosen:** `KycDataPolicy#update?` returning false for verified — that would also refuse re-fetching and mobile corrections, and shows "access denied" instead of the reason.
- **Where:** `KycDataCorrection#save`.

#### D3. Date goes back only for the KYC's own PAN

- **Problem:** a KYC can hold rows for other PANs (added by hand, or left from before its PAN was corrected).
- **Decision:** the date is written to the KYC only when the row's PAN, after the save, equals the KYC's PAN, and the lookup uses the date (`kra?` or `ckyc_business?`).
- **Why:**
  - A person's CKYC row has no date input, so it must never write one.
  - A stale row must not rewrite the current KYC.
- **Not chosen:** always carry the date — corrupts the KYC from a stale row.
- **Where:** `KycDataCorrection`.

#### D4. Lookup form guarded on PAN and date only

- **Problem:** `compare_kyc_datas?` has no verified check and `InvestorKycUpserter` assigns every permitted field. The screens hide this for a verified KYC; a direct request does not.
- **Decision:** `compare_kyc_datas` asks `KycDataCorrection.locked_message` before anything is saved and refuses a differing PAN or date.
- **Why:**
  - It closes the rule as agreed.
  - Refusing the whole action for verified KYCs would break the bank-change guard's existing path through this endpoint (M14 E9).
- **Not chosen:** `!record.verified` in `compare_kyc_datas?` — wider than agreed, see above.
- **Where:** `InvestorKycsController#compare_kyc_datas`.

#### D5. Locked fields are `readonly`

- **Problem:** on a verified person's CKYC form the mobile stays editable and must submit together with the form.
- **Decision:** PAN and date render locked with the reason above them: PAN `readonly`; the date `disabled`, because `LocaleDateFormBuilder` applies `disabled` only to its display input and calendar picker, and its hidden ISO input still submits.
- **Why:**
  - A plain `disabled` field doesn't submit.
  - The server check in ③ is what enforces the rule either way.
- **Not chosen:** hiding the fields — users need to see which PAN is being looked up.
- **Where:** `kyc_datas/_form`.

**FAQ**

| Question | Answer |
|---|---|
| Why not `InvestorKycPolicy#update?` for the data form? | It refuses a verified KYC outright, which would also stop re-fetch and mobile corrections. |
| What about New CKYC Data with a different PAN on a verified KYC? | Allowed, as today. It creates a row for that PAN and writes nothing to the KYC. |

---

## 3. One card per box

### ① Data form

The one partial behind new and edit for both sources.

| Owns | Reads / receives | Produces |
|---|---|---|
| Fields, labels, tooltips, button text | `kyc_data`, its `investor_kyc` | `kyc_data[PAN, birth_date, phone]` |

```mermaid
flowchart TD
    S{"Source?"} -- "KRA" --> K["PAN + date<br/>Fetch KRA data"]
    S -- "CKYC" --> V{"Live CKYC<br/>and company?"}
    V -- "yes" --> B["PAN + date of incorporation<br/>Save & fetch CKYC"]
    V -- "no" --> W{"CKYC 2.0?"}
    W -- "no" --> P["PAN + mobile<br/>Save & send OTP"]
    W -- "yes" --> T["PAN<br/>Save & fetch CKYC"]
```

- `new` fills a blank `birth_date` from the KYC for a company (the link from the KYC's Kyc Data tab passes no date).
- The success toast in `create` / `update` reads "Fetching CKYC Data" for a company and stays "Sending OTP" otherwise.

**Worked examples:** H3, H4, H5, H6, E6, E7, X8

**FAQ**

| Question | Answer |
|---|---|
| Does CKYC 2.0 change? | Only the shared button label and the icon; its fields are untouched. |

### ② Lookup form

The KYC lookup form and the KRA "Try again" form both post here.

| Owns | Reads / receives | Produces |
|---|---|---|
| Saving lookup inputs on the KYC | `investor_kyc[PAN, birth_date, …]` | A saved KYC, or a refusal |

- Only a persisted, verified KYC is checked, directly after `authorize` and before the upserter.
- HTML refusal: redirect to the KYC page with the message as alert. JSON refusal: 422 with the message.
- A submission whose PAN and date equal the KYC's (after PAN normalisation, dates compared as dates) is not refused.

**Worked examples:** E3, X6, X7

**FAQ**

| Question | Answer |
|---|---|
| Does "Continue without CKYC/KRA" go through the check? | Yes. It saves the KYC too. |

### ③ Correction check

The only place that decides whether a registry form may change a KYC's PAN or date.

| Owns | Reads / receives | Produces |
|---|---|---|
| The lock and the carry-over | A `KycData` with assigned, unsaved attributes; or a KYC with submitted values | `true`, or `false` with an error on the row |

```mermaid
flowchart TD
    A["Row with submitted values"] --> B{"Date used and<br/>blank or future?"}
    B -- "yes" --> X["Refuse: date message"]
    B -- "no" --> C{"KYC verified?"}
    C -- "no" --> S["Save row, carry PAN<br/>and date to the KYC"]
    C -- "yes" --> D{"Existing row's<br/>PAN changed?"}
    D -- "yes" --> L["Refuse: verified message"]
    D -- "no" --> E{"Own-PAN row and date<br/>differs from KYC's?"}
    E -- "yes" --> L
    E -- "no" --> R["Save row only"]
```

- "Blank" applies to a company's CKYC row and a KRA row; "future" to any date the lookup uses.
- A row that fails its own validations (bad PAN format, duplicate PAN) is returned with those errors, as today.

**Worked examples:** H1, H2, E2, E4, E5, X1, X2, X3, X4, X5, X10

**FAQ**

| Question | Answer |
|---|---|
| A date changed to equal the verified KYC's date? | Allowed: the KYC doesn't change. |

### ④ KYC and ⑤ Data row

Existing models, unchanged.

| Owns | Reads / receives | Produces |
|---|---|---|
| Stored PAN, date, answer | Writes from ③ and ② | Inputs for ⑥ |

- ④ is written with `save(validate: false)`, as `carry_pan_to_kyc` does today: a half-filled KYC must still take the correction.
- ④'s `before_save` hooks still run (a PAN change re-links the CKYC identity).
- ⑤ still clears its answer on an input change (`reset_fetched_data`); no change.

**Worked examples:** E1

**FAQ**

| Question | Answer |
|---|---|
| Is PAN verification re-run? | No. It is a step of the KYC update operation, not a callback, and was not run by the PAN carry-over either. |

### ⑥ Registry fetch

Unchanged calls; one message changes.

| Owns | Reads / receives | Produces |
|---|---|---|
| CERSAI / CVL calls | A saved row | Record, OTP or failure message |

- `ckyc_failure_message(:business_download)` drops "on the KYC" from "correct it on the KYC and try again", because the form it returns to now has the field.
- A refused company download from the form already comes back to the form (`send_ckyc_otp` with `from_form`).

**Worked examples:** X9

**FAQ**

| Question | Answer |
|---|---|
| Do OTP limits apply to a company? | No, as today. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Controllers {
        class KycDatasController {
            <<Controller>>
            +new()
            +create()
            +update()
        }
        class InvestorKycsController {
            <<Controller>>
            +compare_kyc_datas()
        }
    }
    namespace Services {
        class KycDataCorrection {
            <<Service>>
            +save() bool
            +locked_message(investor_kyc, submitted)$ String
        }
        class CkycKraService {
            <<Service>>
            +send_ckyc_otp(row)
            +get_kra_data(row)
        }
    }
    namespace Models {
        class KycData {
            <<Model>>
            +ckyc_business?() bool
        }
        class InvestorKyc {
            <<Model>>
            +verified bool
        }
    }
    KycDatasController --> KycDataCorrection
    InvestorKycsController --> KycDataCorrection
    KycDataCorrection --> KycData
    KycDataCorrection --> InvestorKyc
    KycDatasController --> CkycKraService
```

### Data model and schema changes

N/A — no table or column changes.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ③ | `KycDataCorrection.new(row).save` → boolean, errors on the row | ③ never renders |
| ② → ③ | `KycDataCorrection.locked_message(kyc, submitted)` → message or nil | Read-only call |
| ③ → ④ | `PAN` and/or `birth_date`, `save(validate: false)` | Only when not verified |
| ③ → ⑤ | `save` in the same transaction as ④ | Both or neither |
| ⑤ → ⑥ | A saved row | No registry call inside the transaction |

### Notifications

- None sent, added, changed or suppressed, for investors or internal users.
- Considered: a corrected PAN or date on an unverified KYC has no notification today, and a refusal is shown on screen to the person who tried it.
- The existing in-app progress toast changes wording for a company ("Fetching CKYC Data" instead of "Sending OTP"); same recipient, same trigger.

### Cross-cutting concerns

#### Transactions and queries

- One transaction: the row save and the KYC save.
- Reads: the row's `investor_kyc`, one record. No loops, so no N+1 risk.

#### Exception handling and monitoring

N/A — no new failure mode beyond validation-style refusals shown to the user; nothing to alert on.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `core/investor_kycs` | — | ①②③ |
| 2 | Thin controllers, skinny models | Rule moves out of the controller into a service | `CkycKraService` | ③ |
| 3 | Single responsibility | One class, two public entry points | — | ③ |
| 4 | Reuse before you add | `ckyc_business?`, `non_individual?`, label tooltip markup, `submit-once` | KRA branch of the same form | ① |
| 5 | Configuration as data | Not needed — a fixed rule | — | — |
| 6 | State machines | Not needed — no new status | — | — |
| 7 | Append-only audit records | Not needed — the row's call log is unchanged | — | ⑤ |
| 8 | Background work | Not needed — no new slow work | — | — |
| 9 | Notifications | Not needed — none | — | — |
| 10 | UI | Existing form partial, Bootstrap tooltip, no new CSS or JS | `_form` PAN label tooltip | ① |
| 11 | Queries and data | Single-record reads | — | ③ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | No flag; ships as a fix | — | — |
| 14 | YAGNI / DRY | New class has two real callers | — | ③ |

#### Performance

- No new page, frame, popup or job; no list; no computed badge.
- Cost does not grow with data.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Data form edit / new (existing page) | 1 row | As today (the KYC is already loaded) | None needed | No loops |
| Data form submit (existing action) | 1 row, 1 KYC | ≤ 1 extra write, 0 extra reads | None needed | No loops |
| Lookup form submit (existing action) | 1 KYC | 0 extra | Uses the loaded KYC | No loops |

- No "at most N queries" scenario is added: no page or job is added and no budget changes.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Existing `authorize` calls stay; the lock runs after them | ①② | X5, X6 |
| 2 | Tenant isolation | No new loading; rows and KYCs are loaded and authorized as today | ①② | `features/security/kyc_data_access.feature` |
| 3 | Mass assignment | Permitted params unchanged (`PAN, birth_date, phone` on update) | ① | X1, X2 |
| 4 | No code from data | N/A — no dynamic dispatch on input | — | — |
| 5 | Injection | N/A — no new SQL, no `html_safe` | — | — |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | Signed KYC link handling unchanged; `back_to` still goes through `safe_back_to` | ① | `kyc_signed_link_lookup.feature` |
| 10 | Rate limiting and cost | A refused submission makes no paid call; OTP limits unchanged | ③ | X1, X2, X3 |
| 11 | Audit and logging | Model auditing unchanged; new log lines carry ids only, never a PAN or date | ③ | Code review |
| 12 | Verification | Brakeman and bundler-audit for the change; direct-request scenarios | ② | X6, X7 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | N/A — no new links or fetches | — | — |
| 16 | Enforce at the endpoint, not the button | Read-only fields are display only; ③ refuses on the server, including API | ②③ | X1, X4, X6, X7 |
| 17 | Impersonation | Support signed in as a client gets the same lock; no privileged action added | ③ | X5 (same code path) |
| 18 | Second person on money | N/A — no money or payout fields touched | — | — |
| 19 | Verification flags | `verified` is read, never written; a verified KYC's PAN and date stop changing under the flag | ③ | X1, X2, X3 |
| 20 | Security events | N/A — no role, credential, export or support-access change | — | — |
| 21 | PII and secrets | No new PII column; PAN and date are not logged | ③ | Code review |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Tooltip text is static strings in an escaped attribute; no `innerHTML` | ① | H3 |
| 24 | Inbound and switch-on | N/A — no inbound path, no flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Company KYC | Kumar Traders Pvt Ltd | PAN AAACK1234F, incorporated 14/03/1987 (correct: 24/03/1987), unverified |
| Person KYC (KRA) | Rahul Mehta | PAN ABCDE1234F, born 16/08/1958 (correct: 16/08/1985), unverified |
| Person KYC (CKYC) | Rahul Mehta | PAN ABCDE1234F, mobile 9820012345, unverified |

Feature files: **C** = `features/kyc/kyc_data_form_corrections.feature`, **S** = `features/kyc/kyc_data_form_screens.feature`.

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Company date corrected | Company KYC, failed download | Submit 24/03/1987 | KYC date 24/03/1987; CERSAI asked with 24-03-1987 | Corrected date of incorporation | C |
| H2 | KRA date corrected | Person KYC (KRA), failed lookup | Submit 16/08/1985 | KYC date 16/08/1985; KRA asked with it | Corrected date of birth for KRA | C |
| H3 | Person's CKYC form | Person KYC with CKYC data | Open edit | No banner; "Save & send OTP"; icon text | Individual CKYC form | S |
| H4 | KRA form | Person KYC with KRA data | Open edit | No banner; "Fetch KRA data"; icon text | KRA form | S |
| H5 | Company's CKYC form | Company KYC, failed download | Click Re-fetch CKYC Data | Date field, no mobile, "Save & fetch CKYC" | Re-fetch after a wrong date | S |
| H6 | New CKYC data, company | Company KYC dated 24/03/1987, no CKYC data | Open New CKYC Data, enter PAN, submit | Date was pre-filled; CERSAI asked with 24-03-1987 | New CKYC data for a company | S |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Correction survives | After H1's steps | Run the CKYC step from the KYC again | CERSAI asked with 24-03-1987 | Next lookup keeps the correction | C |
| E2 | Row for another PAN | KRA row for ABCDE1234X on a KYC with PAN ABCDE1234F | Submit a new date on that row | KYC still 16/08/1958 | Data for another PAN | C |
| E3 | Lookup form, same values, verified | Verified person KYC | Post the lookup form with its own PAN and date | Not refused | Lookup form with unchanged values | C |
| E4 | Re-fetch, same values, verified | Verified person KYC with KRA data | Submit the KRA form unchanged | KRA lookup runs | Re-fetch with unchanged values | C |
| E5 | Mobile only, verified | Verified person KYC with CKYC data | Submit with mobile 9820088888 | OTP asked for 9820088888 | Mobile corrected | C |
| E6 | Locked fields | Verified company KYC with CKYC data | Open edit | PAN and date read-only; reason shown | Locked fields on the form | C |
| E7 | Review tooltip | Company KYC, CKYC row with no record | Open the review page | "Check the PAN and date of incorporation and fetch CKYC again" | Company tooltip | S |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | PAN change, verified | Verified person KYC with CKYC data | Submit PAN ABCPQ1234Z | "…its PAN can't be changed…"; PAN unchanged; 0 OTPs | PAN changed on the data form | C |
| X2 | Date change, verified company | Verified company KYC with a downloaded record | Submit 25/03/1987 | "…its PAN and date of incorporation can't be changed…"; record kept; CERSAI not called | Date of incorporation changed on the data form | C |
| X3 | Date change, verified KRA | Verified person KYC with KRA data | Submit 17/08/1958 | "…its PAN and date of birth can't be changed…"; KRA not called | Date of birth changed on the KRA form | C |
| X4 | New data, other date, verified | Verified company KYC, no CKYC data | Submit New CKYC Data with 25/03/1987 | Refused; no row; CERSAI not called | New data with a different date | C |
| X5 | Investor, verified | Signed-in investor, own verified KYC | Submit PAN ABCPQ1234Z | Refused; PAN unchanged | The investor is refused too | C |
| X6 | Direct PAN post | Verified person KYC | POST the lookup form with PAN ABCPQ1234Z | Refused with the message; PAN unchanged; no registry call | PAN changed through the lookup form | C |
| X7 | Direct date post | Verified person KYC | POST the lookup form with 17/08/1958 | Refused; date unchanged; no registry call | Date changed through the lookup form | C |
| X8 | Date cleared | Company KYC with CKYC data | Submit with the date empty | "Date of incorporation is required: CKYC checks it against the company's record."; nothing saved | Date cleared | S |
| X9 | Wrong again | Company KYC; CERSAI refuses 25/03/1987 | Submit 25/03/1987 | Same form, "…correct it and try again." | Wrong again | S |
| X10 | Future date | Person KYC (KRA) | Submit a date after today | "Date of birth can't be in the future"; KRA not called | Future date | C |

### Testing

- Cucumber only. Reuse the KYC setup steps, `cersai_ckyc` fake and KRA stubs from `ckyc_1_0_lookup.feature`, `ckyc_1_0_business_steps.rb` and the `kra_lookup_*` features.
- New steps go in `features/step_definitions/kyc/kyc_data_form_steps.rb`.
- Every scenario has a `# <ID> — <path>` comment above it; code branches in ③ name the IDs that run through them.

### Risks and open questions

- A staff member relied on changing a verified KYC's PAN through Re-fetch → the message names the way through (unverify first).
- The "Save" rename breaks existing steps that click it → the screens phase updates them and runs those scenarios.
- A company's KYC typed as Individual by mistake still gets the mobile form → out of scope; the KYC type decides, as everywhere else in the lookup.
- No open questions.

### Post-deploy steps

None — code and view changes only; no flag, migration, backfill or per-fund switch.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | [③ Correction check](#-correction-check), then [D2](#d2-guard-before-the-row-is-saved). |
| Is anything done about PANs already changed on verified KYCs? | No. Out of scope; no data is read or written for it. |
