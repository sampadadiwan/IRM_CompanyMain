# Use Registered KRA records to fill a KYC — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/kyc/kra-lookup/spec.md)

> **Planning phase — no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
  - [① Saved answer](#-saved-answer)
  - [② Two questions](#-two-questions)
  - [③ Screens](#-screens)
  - [④ Lookup message and log](#-lookup-message-and-log)
  - [⑤ CKYC registration details](#-ckyc-registration-details)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- One new question about a stored KRA answer: *is it a Registered record from CVL?*
- "Can we show and copy it?" becomes Validated **or** Registered. "Is it validated?" stays Validated only.
- Follows the existing pattern: everything is derived from `KycData#response` at read time, like `kra_success`.

### The idea in one picture

```mermaid
flowchart LR
    A["① Saved answer<br/>what CVL returned"] -- "status code" --> B["② Two questions<br/>can we show it?<br/>is it validated?"]
    B -- "can show" --> C["③ Screens<br/>badge + prefill"]
    B -- "not validated" --> D["④ Message and log<br/>says Registered"]
    B -- "validated only" --> E["⑤ CKYC registration<br/>trusted values"]
```

### Key concepts

```mermaid
flowchart TB
    A["CVL state<br/>02 Registered, 07 Validated"] --> B["Validated<br/>kra_success"]
    A --> C["Registered<br/>kra_registered?"]
    B --> D["Usable<br/>usable_response?"]
    C --> D
    B --> E["Trusted"]
```

- The state comes from CVL.
- Usable = may be shown and copied by a person.
- Trusted = may be used without a person picking it.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Validated | CVL state 07 | `status_code` `007` | `kyc_datas.response` |
| Registered | CVL state 02, any holder | `cvl_status_code` `102` (NDML) | `kyc_datas.response` |
| Usable | Values are shown and can be copied | Validated or Registered | Not stored |
| Trusted | Values may feed something automatically | Validated | Not stored |

### Walkthrough: one example, start to finish

| # | What happens | Behind the scenes | Result |
|---|---|---|---|
| 1 | Meera looks up ABCDE1234F | CVL returns state 02 held by NDML; the answer is saved (①) | Row saved, `status` Failed |
| 2 | The KRA step renders | The model (②) says usable, not validated | **Badge + field review** (③) |
| 3 | She refreshes | Reuse window, no call to CVL | Same as row 2 |
| 4 | She clicks **Use selected** | Existing assign action reads the usable values (③) | Addresses on the KYC |
| 5 | Next week, **Re-fetch**, CVL times out | `status` becomes Unavailable; `response` is untouched (①) | "Registry isn't responding"; record still selectable |
| 6 | CKYC registration details are prepared | Box (⑤) asks "validated?" | Nothing taken from KRA |

**What to notice**
- No new column, no new status value, no backfill.
- Row 5: the *message* follows the latest attempt, the *values* follow the saved answer.
- Row 6 is why one predicate isn't enough.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Derive, don't store | Registered is read from the saved answer | [①](#-saved-answer) |
| 2 | Split usable from trusted | Two predicates, not one loosened | [②](#-two-questions) |
| 3 | The lookup still "fails" | Callers that ask "did KRA validate?" keep their answer | [④](#-lookup-message-and-log) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users? | No. It only offers more |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① KycData#response<br/><i>kyc_information.cvl_status_code</i>"]:::reuse -- "cvl_status_code" --> B["② KycData<br/><i>kra_registered?, usable_response?, kra_success</i>"]:::mod
    B -- "usable_response?" --> C["③ fetch_kra_data, kyc_datas views<br/><i>badge and field review</i>"]:::mod
    B -- "kra_registered?" --> D["④ CkycKraService<br/><i>words the message, logs the status</i>"]:::mod
    B -- "kra_success" --> E["⑤ Ckyc::RegistrationDetails<br/><i>validated values only</i>"]:::mod
```

Colour = footprint: **amber** modified, **grey** reused unchanged. Files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | What it does | When it runs | What it decides |
|---|---|---|---|---|
| ① | Saved answer | Holds CVL's state | Written at lookup, as today | Nothing |
| ② | `KycData` | Answers usable and validated | On read | Registered = `cvl_status_code` matches holder digit + `02` |
| ③ | Views | Badge, review, banner | Request | Where the badge shows |
| ④ | `CkycKraService` + controllers | Message, log line, redirects | Request | Registered wording vs failure wording |
| ⑤ | `Ckyc::RegistrationDetails` | KRA values for a CKYC upload | Request | Validated only |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant C as InvestorKycsController
    participant S as CkycKraService
    participant K as KycData
    participant V as fetch_kra_data view
    U->>C: open the KRA step
    C->>S: get_kra_data
    S->>K: update status Failed, response
    S-->>C: false, Registered message
    C->>K: kra_registered_result?
    C-->>V: render, no form error
    V->>K: full_name, addresses
    V-->>U: badge + Use selected
```

### Lifecycles

```mermaid
stateDiagram-v2
    [*] --> NotFetched
    NotFetched --> Registered: lookup returns<br/>state 02
    NotFetched --> Validated: lookup returns<br/>state 07
    Registered --> Validated: re-fetch after<br/>KRA validates
    Registered --> NotFetched: PAN or DOB<br/>changed
    Validated --> NotFetched: PAN or DOB<br/>changed
```

- All states are derived from `response`. `kyc_datas.status` keeps today's values (Success, Failed, Unavailable…).

### What users see

**At a glance**

| Where | Today | After | Who sees it |
|---|---|---|---|
| KRA step | "KRA record not available" + retry form | "KRA record found, not validated" + field review | Fund user, investor |
| KRA data page | Status Failed, empty fields | Status "Registered, not validated", values shown | Fund user, investor |
| Review screen | No KRA column | KRA column with the badge | Fund user, investor |
| KYC page › KYC Actions | No **Select CKYC/KRA Data** | **Select CKYC/KRA Data** | Fund user, investor |

Main journey and wireframe: [proposal › What you see](proposal.md#what-you-see).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KRA step | Lookup step | Its own Validated state | Unchanged | None | None, full page as today | None | None | Existing buttons, no Try again | Badge tooltip | Unchanged |
| KRA data page | Show | Its own Success state | Unchanged | None | Unchanged | None | None | Existing row | Badge tooltip | Unchanged |
| Review screen | Form | Itself, with a badge in the column header | Unchanged | None | Unchanged | None | None | Unchanged | Badge tooltip | Unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Derive Registered from the saved answer | Existing rows work with no backfill |
| D2 | Split usable from trusted | CKYC registration must not take unvalidated values |
| D3 | CVL answers only | We know CVL's state codes; we have no Registered sample from Digio |
| D4 | `get_kra_data` keeps returning false | The API contract means "validated" |
| D5 | One badge partial | Three screens, one wording |

#### D1. Derive Registered from the saved answer

- **Problem:** a row fetched yesterday is stored as `Failed` with the full record in `response`.
- **Decision:** `KycData.kra_registered?(response)` reads `kyc_information.cvl_status_code`.
- **Why:** no migration; same style as `kra_verified?`; works for rows already on production.
- **Not chosen:** a new `status` value `Registered` — needs a backfill and touches the reuse windows.
- **Where:** `KycData`.

#### D2. Split usable from trusted

- **Problem:** `usable_response?` gates the screens *and* `Ckyc::RegistrationDetails#kra_values`.
- **Decision:** widen `usable_response?`; move `kra_values` to `kra_success`.
- **Why:** prefill is a person's choice; a CERSAI upload's defaults are not.
- **Not chosen:** a new `prefillable?` next to an unchanged `usable_response?` — every getter and match helper would have to switch to it.
- **Where:** `KycData`, `Ckyc::RegistrationDetails`.

#### D3. CVL answers only

- **Problem:** Digio's answers have `status_code` values too, on a scheme we haven't verified for Registered.
- **Decision:** key on `cvl_status_code`, which only the CVL translator writes.
- **Why:** nothing changes for Digio funds by accident.
- **Not chosen:** matching the status text "Registered" — would pick up unknown Digio wording.
- **Where:** `KycData.kra_registered?`.

#### D4. `get_kra_data` keeps returning false

- **Problem:** `get_kra_data`'s boolean drives API status codes and success flashes.
- **Decision:** a Registered answer returns `[false, registered message]`; the HTML paths that would add an error or bounce back to a form check `KycData#kra_registered_result?` (status Failed **and** Registered).
- **Why:** API clients keep reading 422 as "not validated"; Unavailable after a Registered fetch is still shown as down.
- **Not chosen:** a third return value — touches every caller.
- **Where:** `CkycKraService#kra_failure_reason`, `InvestorKycsController#download_kra_data`, `KycDatasController#create/update/refresh`.

#### D5. One badge partial

- **Problem:** the same words and tooltip appear on three screens.
- **Decision:** `kyc_datas/_registered_badge`, rendered by the status badge, the field review header and the KRA step.
- **Why:** one place for the wording.
- **Not chosen:** a ViewComponent — there is no logic in it.
- **Where:** `app/packs/core/investor_kycs/views/kyc_datas/`.

**FAQ**

| Question | Answer |
|---|---|
| Does the reuse window change? | No. A Registered row is stored as Failed, so 6 hours, as today |
| Does an investor still get sent to the lookup on Edit? | No, once a usable record exists — same rule as Validated (E4) |

---

## 3. One card per box

### ① Saved answer

Unchanged. `Kra::Cvl::Translator` already writes `cvl_status_code` and all values for every state.

| Owns | Reads / receives | Produces |
|---|---|---|
| `kyc_datas.response` | CVL's answer | `kyc_information.cvl_status_code` |

**Worked examples:** H3

**FAQ**

| Question | Answer |
|---|---|
| Is anything missing from old rows? | No. They were stored with the full record |

### ② Two questions

`KycData` answers "usable?" and "validated?" separately.

| Owns | Reads / receives | Produces |
|---|---|---|
| `kra_registered?`, `kra_registered_result?` | `response`, `status` | Booleans |

- `usable_response?` for KRA = `kra_success` or `kra_registered?`.
- `kra_status` returns the status name for Registered too.
- `InvestorKyc#kra_downloaded?` follows `usable_response?`, so `registry_data_downloaded?` does too.

**Worked examples:** E1, E2, E3, E4

**FAQ**

| Question | Answer |
|---|---|
| What about code 022? | Inquiry-only code; a fetched record's state is 01–07, so it never ends up as `02` here unless CVL says Registered |

### ③ Screens

Existing screens, with a badge.

| Owns | Reads / receives | Produces |
|---|---|---|
| `_registered_badge` | `kra_registered?` | Banner, badge, field review |

- KRA step: the review shows when the record is Validated or `kra_registered_result?`, under the same CKYC conditions as today.
- KRA step: the retry form and **Try again** are hidden for `kra_registered_result?`.
- Field review: the badge sits in the KRA column header. Default picks are unchanged.
- Status badge: `kra_registered_result?` renders the Registered badge instead of Failed.

**Worked examples:** H1, H2, H3, X2

**FAQ**

| Question | Answer |
|---|---|
| Why hide Try again? | The PAN and date of birth matched; there is nothing to correct |

### ④ Lookup message and log

`CkycKraService` words the answer and logs it.

| Owns | Reads / receives | Produces |
|---|---|---|
| Message, log line | `kyc_information` | Text for the user, one log line |

- Message: a Registered branch ahead of the generic "its status is …" branch.
- Log: when there is no error text and there is a status, log `kyc_data_id`, status name and code at info.
- `KycDatasController#update` sends a Registered result to the after-fetch page instead of back to the edit form.

**Worked examples:** H4, X1

**FAQ**

| Question | Answer |
|---|---|
| Why info, not error? | Nothing failed. It is a normal answer |

### ⑤ CKYC registration details

`kra_values` asks "validated?" instead of "usable?".

| Owns | Reads / receives | Produces |
|---|---|---|
| Default values for a CKYC upload | `kra_success` | Values, or none |

- `Ckyc::KycDiff` builds on the same class and follows.

**Worked examples:** E5

**FAQ**

| Question | Answer |
|---|---|
| CKYC 2.0 is off. Why bother? | Without this line the change would alter it silently when it is switched on |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    class KycData {
        <<Model>>
        +kra_registered?(response)$
        +kra_registered_result?()
        +usable_response?()
        +kra_success()
        +kra_status()
    }
    class CkycKraService {
        <<Service>>
        +get_kra_data(kra_data, force)
    }
    class RegistrationDetails {
        <<Service>>
        -kra_values()
    }
    class InvestorKycsController {
        <<Controller>>
        +download_kra_data()
    }
    class KycDatasController {
        <<Controller>>
        +create()
        +update()
        +refresh()
    }
    CkycKraService --> KycData
    RegistrationDetails --> KycData
    InvestorKycsController --> CkycKraService
    KycDatasController --> CkycKraService
```

### Data model and schema changes

N/A — no table or column changes.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `cvl_status_code` string, absent for Digio | Model reads, never writes |
| ② → ③ | `usable_response?`, `kra_registered?`, `kra_registered_result?` | Views don't parse `response` |
| ② → ④ | `kra_registered?(response)` | Service words, model classifies |
| ② → ⑤ | `kra_success` | Never `usable_response?` for KRA |

### Notifications

- None sent, added, changed or suppressed, for investors or internal users. The change is on-screen text and one log line.

### Cross-cutting concerns

#### Transactions and queries

N/A — no new reads or writes.

#### Exception handling and monitoring

N/A — no new failure modes. Registry-down and account-refused paths are untouched.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All in `core/investor_kycs` | — | All boxes |
| 2 | Thin controllers, skinny models | Controllers only branch on a model predicate | `kra_reuse_answer?` | ④ |
| 3 | Single responsibility | Classification in one place | `kra_verified?` | ② |
| 4 | Reuse before you add | Existing review partial and assign action | `_field_review` | ③ |
| 5 | Configuration as data | Not needed — no per-fund switch | — | — |
| 6 | State machines | Not needed — state is derived | — | ② |
| 7 | Append-only audit | Call log unchanged | `response_data` | ① |
| 8 | Background work | Not needed — no jobs | — | — |
| 9 | Notifications | Not needed — none sent | — | — |
| 10 | UI | One partial, existing styling | `_status_badge` | ③ |
| 11 | Queries and data | No new queries | — | — |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | On for every CVL fund at deploy | — | — |
| 14 | YAGNI / DRY | No setting, no new status value | — | ② |

#### Performance

- No new pages, frames, jobs or queries. The predicates read a column already loaded on the row.

**Query budget**

| Page / frame / job | Rows | Queries | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| None added | — | 0 new | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | No new action; existing policies | `InvestorKycPolicy#assign_kyc_data?` | E4 |
| 2 | Tenant isolation | No new loading | Existing `kyc_datas` scoping | Existing `features/security/kyc_data_access.feature` |
| 3 | Mass assignment | No new params | — | N/A — no params added |
| 4 | No code from data | Regex match on a stored string | ② | N/A — nothing evaluated |
| 5 | Injection | No SQL; values rendered escaped as today | ③ | N/A — no new query or raw output |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — KRA returns no files | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none added | — | — |
| 10 | Rate limiting and cost | No new paid calls; reuse window unchanged | ④ | E3 |
| 11 | Audit and logging | New log line has id, status, code only | ④ | X1 |
| 12 | Verification | Brakeman and bundler-audit on the change; no new action to cover | — | Tasks 2.2 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | N/A — none | — | — |
| 16 | Enforce at the endpoint | Fill lock is enforced in `assign_kyc_data`, unchanged | Controller | E4 |
| 17 | Impersonation | N/A — no privileged action | — | — |
| 18 | Second person on money | N/A — no money fields | — | — |
| 19 | Verification flags | Nothing sets `verified`; Registered is never `kra_success` | ② | H4, E5 |
| 20 | Security events | N/A — no privileged action | — | — |
| 21 | PII and secrets | No new columns; log line carries no PII | ④ | X1 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Server-rendered, escaped | ③ | N/A — no JS |
| 24 | Inbound and switch-on | N/A — no flag, nothing inbound | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund | Entity with a tested CVL connection, KRA on, CKYC off unless said | — |
| KYC | Unverified, PAN `ABCDE1234F`, born 16/08/1985 | — |
| CVL record | Rahul K Mehta | 12 Lake View, Andheri, Mumbai - 400053 |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | NDML-held Registered, prefilled | CVL holds 102; KYC addresses empty | Open the KRA step, click Use selected | Banner, message, badge; addresses are CVL's | Registered at another KRA; KRA step with CKYC off | `features/kyc/kra_registered_prefill.feature` |
| H2 | Beside CKYC | CKYC on; a Registered KRA row and a downloaded CKYC row | Open the review screen | Badge on the KRA column only | Review screen with CKYC on | same |
| H3 | Fetched before the release | A row with status Failed and a stored 102 answer, 2 days old | Open the KRA data page, then the review screen | Status badge and values; CVL not called | KRA data page; Stored before the change | same |
| H4 | API caller | CVL holds 102 | POST a KRA lookup as JSON | 422 `kra_failed` with the Registered message | API lookup | same |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | CVL-held Registered | CVL holds 002 | Open the KRA step | Field review with the badge | Registered at CVL | same |
| E2 | Everything else stays hidden | CVL holds 101, 103, 104, 106 in turn; a stored Digio answer with code 002 | Look up each | No name, no Use selected | Other CVL states; On Hold; Not validated through Digio | same |
| E3 | Reuse, and Validated unchanged | A Registered answer 5 minutes old; then a KYC where CVL holds 107 | Re-open the step; open the second KYC | One fetch for the first; no badge on the second | Stored answer shown again; Validated | same |
| E4 | Filled-in KYC of an investor | Registered row; KYC has name and addresses; signed in as the investor | Send the assign request directly | Nothing copied | Investor with a filled-in KYC | same |
| E5 | CKYC registration defaults | Only a Registered KRA row | Build registration details | No KRA address, email or mobile | CKYC registration details | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Log line | CVL holds 102 | Open the KRA step | Log has `Registered (held by NDML)` and `102`; no `Unknown error`, no PAN. Nobody alerted | Registered answer logged | same |
| X2 | Re-fetch times out | Registered row past its window; CVL times out | Open the KRA step | "The KRA registry isn't responding right now"; no "record found, not validated" | Re-fetch cannot reach KRA | same |

### Testing

- Cucumber only. New `features/kyc/kra_registered_prefill.feature`, one scenario per row above, each under a `# <ID> —` line.
- Reuses `features/support/cvl_kra_fake.rb` and the steps in `kra_direct_lookup_steps.rb`; new steps go in `kra_registered_prefill_steps.rb`.
- `kra_direct_lookup.feature` X5 (On Hold) must stay green unchanged.

### Risks and open questions

- A user takes a Registered record for a valid KYC → badge on every screen that offers it, plus the message.
- A future caller uses `usable_response?` as "validated" → the predicate's comment says so; E5 covers the one caller that exists.
- The unarchived `kra-direct-cvl` change also has a delta for `kyc/kra-lookup` → its "Record not Validated" scenario uses On Hold, so the two don't conflict; archive it first.
- No open questions.

### Post-deploy steps

None — no flag, setting, task or backfill. Stored Registered records show as soon as the code is live.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D2: it is the only place this could leak further than intended |
