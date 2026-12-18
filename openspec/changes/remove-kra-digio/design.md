# Remove KRA lookups via Digio — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
  - [① The lookup gate](#-the-lookup-gate)
  - [② The message](#-the-message)
  - [③ CVL, unchanged](#-cvl-unchanged)
  - [④ Saved answers](#-saved-answers)
  - [⑤ The provider setting](#-the-provider-setting)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- One rule: no usable `KraConnection`, no KRA call.
- Everything that only existed to call Digio for KRA is deleted.
- Follows the pattern CKYC already has: `KycVerify::CkycNotSetUp` raised by `KycVerify`, worded by `CkycKraService`.

### The idea in one picture

```mermaid
flowchart LR
    A["① The gate<br/>is the fund's<br/>connection usable?"] -- "no" --> B["② The message<br/>KRA isn't set up"]
    A -- "yes" --> C["③ CVL<br/>as today"]
    C -- "answer" --> D["④ Saved answers<br/>shown and copied"]
    E["⑤ Provider setting<br/>removed"] -. "no longer asked" .-> A
```

### Key concepts

```mermaid
flowchart TB
    A["Fund's KRA connection"] --> B["Usable<br/>Connected, Live,<br/>Server IP, India"]
    B --> C["A new lookup may run"]
    D["Saved answer<br/>from CVL or Digio"] --> E["May be shown<br/>and copied"]
```

- The connection decides whether a **new call** may be made.
- A saved answer doesn't depend on the connection at all.
- That split is the whole design.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Usable connection | `KraConnection#usable?`, unchanged | Live, Connected, `10.0.1.111` | `kra_connections` |
| Saved answer | A KRA response kept on the KYC's KRA row | A Digio record from November | `kyc_datas.response` |
| Reuse window | How long a saved answer is shown instead of asking again | 10 minutes when Validated | Not stored |
| Service provider | The KRA Digio was told to ask | `CDSL` | `entity_settings.kra_service_provider` |

### Walkthrough: one example, start to finish

| # | What happens | Behind the scenes | Result |
|---|---|---|---|
| 1 | Meera looks up ABCDE1234F for a fund with no connection | The gate (①) raises before any request | **"KRA isn't set up for this fund yet."** (②); row has no status |
| 2 | She refreshes | Nothing was recorded as an answer, so the gate (①) runs again | Same as row 1 |
| 3 | Priya adds the connection and clicks **Test connection** | Status becomes Connected | Same as row 1 until the next lookup |
| 4 | Meera looks up again | The gate (①) passes; CVL (③) answers | **Record saved and shown** (④) |
| 5 | A week later the password changes and the test is not re-run | Connection is Not tested | Saved record still shown and copyable (④) |
| 6 | Meera clicks **Re-fetch** | The gate (①) raises | **"KRA isn't set up…"** (②); saved record untouched |

**What to notice**
- "Not set up" is never stored, so connecting the fund is enough to unblock it.
- Losing the connection never loses data.
- There is no route on which Digio is called.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Gate at the call | The check sits where the call is made, after the reuse rule | [①](#-the-lookup-gate) |
| 2 | Keep the readers | Code that reads a saved Digio answer stays | [④](#-saved-answers) |
| 3 | Tests move first | Existing scenarios run on CVL before anything is deleted | [③](#-cvl-unchanged) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything block users? | Only new KRA lookups for a fund with no usable connection |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① KycVerify#get_kra_pan_response<br/><i>raises KraNotSetUp</i>"]:::mod -- "KraNotSetUp" --> B["② CkycKraService, fetch_kra_data view<br/><i>message, no retry form</i>"]:::mod
    A -- "connection" --> C["③ Kra::Cvl::Gateway<br/><i>inquiry and fetch</i>"]:::reuse
    C -- "answer hash" --> D["④ KycData<br/><i>reads saved answers</i>"]:::reuse
    E["⑤ EntitySetting, EntityEnabled, dashboard<br/><i>setting removed</i>"]:::mod -. "no validation" .-> A
```

Colour = footprint: **amber** modified, **grey** reused unchanged. Files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | What it does | When it runs | What it decides |
|---|---|---|---|---|
| ① | `KycVerify` | Calls CVL or raises | A lookup past the reuse rule | `kra_connection&.usable?` |
| ② | Service + view | Words the refusal | On `KraNotSetUp` | Message; whether Try again shows |
| ③ | `Kra::Cvl::*` | Unchanged | — | — |
| ④ | `KycData` | Unchanged | On read | — |
| ⑤ | Entity setting | Field and validation gone | Admin save | Nothing |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Meera
    participant C as InvestorKycsController
    participant S as CkycKraService
    participant K as KycVerify
    participant V as fetch_kra_data view
    U->>C: open the KRA step
    C->>S: get_kra_data
    S->>S: reuse rule, nothing saved
    S->>K: get_kra_pan_response
    K-->>S: raise KraNotSetUp
    S-->>C: false, not-set-up message
    C-->>V: render
    V-->>U: message, no Try again
```

### Lifecycles

N/A — no status is added or changed. A refused lookup leaves `kyc_datas.status` as it was.

### What users see

**At a glance**

| Where | Today | After | Who sees it |
|---|---|---|---|
| KRA step, no usable connection | A Digio answer | "KRA isn't set up for this fund yet." | Fund user, investor |
| KRA step, connected fund | A CVL answer | Same | Fund user, investor |
| Admin › Entity settings | KRA service provider field | No such field | CapHive super user |

Main journey and wireframe: [proposal › What you see](proposal.md#what-you-see).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| KRA step | Lookup step | Its own failure state, minus the retry form | Unchanged | None | Unchanged | None | None | Back, Continue without KRA data | Unchanged | Unchanged |
| Entity settings form | Admin form | Itself, one field fewer | Unchanged | None | Unchanged | None | None | Unchanged | Unchanged | Unchanged |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Gate in `KycVerify`, after the reuse rule | Same place as CKYC; saved answers keep working |
| D2 | A refusal stores no status | Connecting the fund unblocks it at once |
| D3 | Keep code that reads saved Digio answers | Old records must still render and prefill |
| D4 | Remove the setting, keep the column | A rollback still finds its data |
| D5 | Move the tests before deleting the code | Proves CVL covers what the Digio tests covered |

#### D1. Gate in `KycVerify`, after the reuse rule

- **Problem:** today `kra_setup_missing_reason` blocks before the reuse rule, and the Digio branch is the fallback inside `KycVerify`.
- **Decision:** `get_kra_pan_response` raises `KycVerify::KraNotSetUp` unless the connection is usable; `get_kra_data` rescues it. `kra_setup_missing_reason` is deleted.
- **Why:** mirrors `ckyc_call`; one place decides; a saved answer inside its window is still shown.
- **Not chosen:** a check at the top of `get_kra_data` — it would hide a saved answer the moment a connection goes Not tested.
- **Where:** `KycVerify`, `CkycKraService`.

#### D2. A refusal stores no status

- **Problem:** a stored `Failed` is reused for 6 hours.
- **Decision:** `KraNotSetUp` goes through `unexpected_failure` like `CkycNotSetUp`: call-log entry and warn log, no status or response change.
- **Why:** the lookup works the minute the connection is tested.
- **Not chosen:** status `Not Configured` — it is not reused either, but it overwrites what the row said about a saved answer.
- **Where:** `CkycKraService#unexpected_failure`.

#### D3. Keep code that reads saved Digio answers

- **Problem:** "delete the Digio code" could take the readers with it.
- **Decision:** delete what **calls** Digio for KRA or handles its live replies. Keep what **reads** a stored row: `KycData.kra_verified?` with its text fallback, the address and `pincode` reading, the `ERR-*` wording lists, the `Not Configured` badge text.
- **Why:** production has rows fetched through Digio; KYCs are filled from them.
- **Not chosen:** converting old rows to CVL's shape — a data migration for no gain.
- **Where:** `KycData`, `CkycKraService`, `_status_badge`.

#### D4. Remove the setting, keep the column

- **Problem:** `entity_settings.kra_service_provider` has no reader after this.
- **Decision:** remove the field, constant, normaliser and both validations. No migration.
- **Why:** reverting the release needs the values; two app servers run old and new code during a deploy.
- **Not chosen:** dropping the column now — a later release can.
- **Where:** `EntitySetting`, `EntityEnabled`, `EntitySettingDashboard`.

#### D5. Move the tests before deleting the code

- **Problem:** the screen, reuse, retry and prefill scenarios get their KRA answer by stubbing `api_get_kra_pan_response`. Deleting that with the code deletes the safety net.
- **Decision:** phase 1 changes only step definitions: the same helpers give the fund a tested connection and answer from `Kra::Cvl::Gateway#lookup`. All green on unchanged app code before phase 2 starts.
- **Why:** `Kra::Cvl::Translator` already returns the hash shape Digio did, so the answers carry over as they are.
- **Not chosen:** rewriting the features from scratch against the CVL HTTP fake — far more churn, and a weaker before/after comparison.
- **Where:** `features/step_definitions/kyc/`.

**FAQ**

| Question | Answer |
|---|---|
| What if a fund's connection breaks after release? | Its lookups say KRA isn't set up. `KraOpsMailer` still emails support when CVL refuses the account |
| Does `RegistryUnavailable#reply` go? | No. CERSAI's translator uses it |

---

## 3. One card per box

### ① The lookup gate

`KycVerify#get_kra_pan_response` becomes: usable connection → `cvl_kra_lookup`, else raise.

| Owns | Reads / receives | Produces |
|---|---|---|
| `KycVerify::KraNotSetUp` | `entity.kra_connection` | A CVL answer, or the exception |

- Deleted with the branch: `KRA_FETCH_PATH`, `api_get_kra_pan_response`, `digio_credentials`, `parse_registry_response`, `json_reply`.
- Kept: `BASE_URL`, `AUTH_TOKEN`, `auth_headers_json`, `auth_headers_multipart` — PAN and bank verification use them.

**Worked examples:** E1, E2, E3, E5, X3

**FAQ**

| Question | Answer |
|---|---|
| Are `DIGIO_*_PROD` keys still read? | No. Only `digio_credentials` read them. They are left in place |

### ② The message

`CkycKraService::KRA_NOT_SET_UP`, returned as the failure message; the KRA step hides its retry form for a fund with no usable connection.

| Owns | Reads / receives | Produces |
|---|---|---|
| The wording, the hidden retry form | `KraNotSetUp`, `kra_connection&.usable?` | `[false, message]` |

- Deleted: `KRA_ACCOUNT_ERRORS`, `kra_account_failure`, their two branches in `get_kra_data`.
- API callers get the existing 422 `kra_failed` with this message.
- The message doesn't mention CKYC: the KRA screens must not when CKYC is off.

**Worked examples:** E8, X1, X2

**FAQ**

| Question | Answer |
|---|---|
| Why not hide the KRA step entirely? | CKYC doesn't, and the message tells the user what to ask for |

### ③ CVL, unchanged

No file under `services/kra/cvl/` changes.

| Owns | Reads / receives | Produces |
|---|---|---|
| Inquiry, fetch, translation | Connection, PAN, date | Answer hash |

**Worked examples:** H1, E6

**FAQ**

| Question | Answer |
|---|---|
| Could this change what a connected fund gets? | No. Its branch is the one that stays, untouched |

### ④ Saved answers

Unchanged readers.

| Owns | Reads / receives | Produces |
|---|---|---|
| `KycData` readers | `kyc_datas.response` | Name, addresses, badges |

**Worked examples:** E4

**FAQ**

| Question | Answer |
|---|---|
| Is a test kept on a Digio-shaped row? | Yes. E4, and the existing "stored before the change" pincode scenario |

### ⑤ The provider setting

Removed from the model, the KRA-enable validation and the admin dashboard.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing after this | — | — |

**Worked examples:** H2

**FAQ**

| Question | Answer |
|---|---|
| What guards switching KRA on by mistake? | Nothing needs to. Without a connection it makes no call |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    class KycVerify {
        <<Service>>
        +get_kra_pan_response(kra_data)
    }
    class KraNotSetUp {
        <<Exception>>
    }
    class CkycKraService {
        <<Service>>
        +get_kra_data(kra_data, force)
    }
    class KraConnection {
        <<Model>>
        +usable?()
    }
    class Gateway {
        <<Service>>
        +lookup(pan, date)
    }
    KycVerify --> KraConnection
    KycVerify --> Gateway
    KycVerify ..> KraNotSetUp
    CkycKraService --> KycVerify
    CkycKraService ..> KraNotSetUp
```

### Data model and schema changes

N/A — no migration. `entity_settings.kra_service_provider` stays, unread ([D4](#d4-remove-the-setting-keep-the-column)).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `KycVerify::KraNotSetUp` | Verify raises, service words |
| ① → ③ | A usable `KraConnection` | Never called without one |
| ③ → ④ | Answer hash, unchanged shape | Readers don't know the route |
| ⑤ → ① | None | Nothing reads the setting |

### Notifications

- None added. `KraOpsMailer` (CVL refused the fund's account) is unchanged, for internal users. A fund with no connection sends no email to anyone: it is a setup state, shown on screen.

### Cross-cutting concerns

#### Transactions and queries

N/A — no new reads or writes.

#### Exception handling and monitoring

| Failure | Who is told | Channel | Detail |
|---|---|---|---|
| No usable connection | The user | On screen | Warn log with the KycData id |
| CVL refuses the account | Support, once a day per fund | Email, as today | Unchanged |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | `core/investor_kycs` and `core/entities`, as today | — | ①⑤ |
| 2 | Thin controllers, skinny models | No controller logic added | — | ② |
| 3 | Single responsibility | One place decides whether to call | `ckyc_call` | ① |
| 4 | Reuse before you add | Same exception-and-message pattern as CKYC | `CkycNotSetUp` | ①② |
| 5 | Configuration as data | The connection row is the switch | `KraConnection` | ① |
| 6 | State machines | Not needed — no state added | — | — |
| 7 | Append-only audit | Call log records the refusal | `response_data` | ② |
| 8 | Background work | Not needed — no jobs | — | — |
| 9 | Notifications | Not needed — none added | — | — |
| 10 | UI | Existing failure state, fewer controls | `fetch_kra_data` | ② |
| 11 | Queries and data | No new queries | — | — |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Checked before deploy that every fund with KRA on is connected | — | Post-deploy |
| 14 | YAGNI / DRY | Net deletion; no flag to switch Digio back on | — | All |

#### Performance

- One association read per lookup that already happens today.

**Query budget**

| Page / frame / job | Rows | Queries | Preloads | Per-row lookups avoided |
|---|---|---|---|---|
| KRA step (existing) | 1 | +0 on the lookup path, +1 at most for the retry-form check | `kra_connection` read once | No loops |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | No new action; existing policies | Controllers | Existing `kyc_data_access.feature` |
| 2 | Tenant isolation | The connection is read through the KYC row's own entity | ① | E1 |
| 3 | Mass assignment | One attribute fewer in admin params | ⑤ | H2 |
| 4 | No code from data | N/A — nothing evaluated | — | — |
| 5 | Injection | N/A — no query or output added | — | — |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — none | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A — none added | — | — |
| 10 | Rate limiting and cost | Removes a paid route on CapHive's account | ① | X1 |
| 11 | Audit and logging | Refusal is warn-logged with the row id, no PAN | ② | X1 |
| 12 | Verification | Brakeman and bundler-audit on the change | — | Tasks 4.2 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | One outbound host fewer | ① | X1 |
| 16 | Enforce at the endpoint | The gate is in the service, so API, re-fetch and force re-fetch are refused too | ① | X2, X3 |
| 17 | Impersonation | N/A — no privileged action added | — | — |
| 18 | Second person on money | N/A — no money fields | — | — |
| 19 | Verification flags | Unchanged | ④ | E4 |
| 20 | Security events | Unchanged; connection changes still recorded | `KraConnection` | — |
| 21 | PII and secrets | No new columns; Digio keys for other checks unchanged | ① | E7 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Server-rendered; a form is hidden, none added | ② | X1 |
| 24 | Inbound and switch-on | N/A — no flag, nothing inbound | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund | KRA on, CKYC off, no KRA connection unless said | — |
| KYC | Unverified | PAN `ABCDE1234F`, born 16/08/1985 |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Connected fund | Live, Connected connection; CVL holds status 007 | Open the KRA step | Record shown; no request to Digio | Connected fund; Day greater than 12 | `features/kyc/kra_direct_only.feature` |
| H2 | Switch KRA on | An entity with no FI code and no connection | Turn KRA on; open the admin form | Saves; no service provider field | No service provider needed; FI code required for CKYC only | same |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Not tested, then Failed | Connection in each status | Look up | Not-set-up message both times; no request | Untested or failed connection | same |
| E2 | No Server IP | Connected, `server_ip` blank | Look up | Not-set-up message; no request | Connection without a server | same |
| E3 | UAT in production | Connected UAT, production env | Look up | Not-set-up message; no request | UAT connection in production | same |
| E4 | Old Digio record | A Validated row in Digio's shape, 2 months old; no connection | Open the review screen, Use selected | KYC filled; no request | Record fetched through Digio earlier | same |
| E5 | Inside the reuse window | An answer stored 5 minutes ago; connection now Not tested | Re-open the KRA step | Saved answer shown | Stored answer inside its reuse window | same |
| E6 | Connected afterwards | A lookup was refused | Test the connection, look up again | Record from CVL; dates sent day-first, incorporation date for a company | Connected afterwards; Day 12 or less; Company KYC | same |
| E7 | PAN and bank still on Digio | A KYC with a PAN card and bank details | Run both verifications | Both call Digio | Other Digio checks | same |
| E8 | Saved Registered record, no connection | A Registered answer past its window; no connection | Look up again | Not-set-up message; not announced as "KRA record found, not validated"; saved answer unchanged | Re-fetch without a connection | same |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | No connection | Shared setup | Open the KRA step | Message; no Try again; row status blank; no request. Nobody emailed | No connection; Registry down stays covered by `kra_direct_lookup.feature` X8 | same |
| X2 | API | Shared setup | POST a KRA lookup as JSON | 422 `kra_failed` with the message | API lookup | same |
| X3 | Re-fetch and force re-fetch | A saved row past its window; support user | Re-fetch, then force | Message both times; saved answer unchanged | Re-fetch without a connection | same |

- "Date of birth error code" and "Registry down" in the modified failure requirement are covered by existing scenarios X5 and X8 of `kra_direct_lookup.feature`, which this change keeps.

### Testing

- Cucumber only. New `features/kyc/kra_direct_only.feature`, one scenario per row above, each under a `# <ID> —` line.
- Phase 1 moves existing KRA scenarios onto CVL by changing their step helpers. Scenarios that are only about Digio are deleted in phase 2; the list is in [lld.md › Test Plumbing](lld.md#test-plumbing).

### Risks and open questions

- A fund has KRA on with no usable connection on the day → checked before deploy on both production regions (post-deploy step `kra-funds-connected`).
- Deployed together with `ckyc-server-per-client`: if its migration didn't fill Server IP, KRA would stop instead of falling back → post-deploy step `kra-lookup-works` catches it on the day.
- Both delta specs modify requirements from unarchived changes → archive `kra-direct-cvl` and `ckyc-server-per-client` before this one.
- The Purpose of `kyc/kra-lookup` says "(through Digio)" → edit it when archiving.
- No open questions.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| `kra-funds-connected` | production | Before deploying: in a console, `Entity.find_each.select { \|e\| e.permissions.enable_kra? }.map { \|e\| [e.name, e.kra_connection&.status, e.kra_connection&.environment] }` | These funds lose KRA if not connected | Every row is `connected`, `live`, or the fund has been told |
| `kra-lookup-works` | production_in | After deploying: one KRA lookup for a connected fund | Proves the only route works | The KRA record comes back |
| `kra-staging-note` | staging_in | Read only | KRA on staging now needs a KRA connection (UAT needs `KRA_ALLOW_UAT=1`) | Read |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D1 and D3: where the gate sits, and what is *not* deleted |
