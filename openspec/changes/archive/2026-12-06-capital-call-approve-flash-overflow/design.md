# Capital Call Approve — No Error Page on Long Warnings — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/funds/capital-call-journey/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Scale to the change.** This is a two-file bug fix: six boxes, short cards, and CONDITIONAL
> sections marked N/A where they do not apply.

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
  - [① Approve dialog and ② Approval checks](#-approve-dialog-and--approval-checks)
  - [③ Name lists](#-name-lists)
  - [④ Approval](#-approval)
  - [⑤ Message after Approve and ⑥ Call page](#-message-after-approve-and--call-page)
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

- The capital call Approve action redirects with the rule messages in the flash. The flash lives in
  the 4 KB cookie session, so a long message raises `ActionDispatch::Cookies::CookieOverflow`.
  This happens after the approval has been saved.
- The fix shortens the one message known to grow with the investor count. It follows the existing
  10-name cap of `investors_without_notification_subscribers`.
- It also bounds every Approve flash to 500 characters. That covers entity-written wording, which
  can be any length.

### The idea in one picture

```mermaid
flowchart LR
    D["① Approve dialog<br/>shows the warnings"]
    R["② Approval checks<br/>which rules fire"]
    N["③ Name lists<br/>who is missing what"]
    A["④ Approval<br/>saves approved = true"]
    M["⑤ Message after Approve<br/>approved + warnings"]
    P["⑥ Call page<br/>reads the cookie flash"]
    N -- "names, max 10" --> R
    R -- "warnings,<br/>blockers" --> D
    D -- "Confirm & Save" --> A
    R -- "warnings" --> M
    A -- "success" --> M
    M -- "≤ 500 chars<br/>via redirect" --> P
```

### Key concepts

```mermaid
flowchart TB
    subgraph RULES["The rules"]
        VR["Validation rule<br/>global default"] --> OV["Entity override<br/>wording, severity"]
    end
    subgraph RUN["One Approve click"]
        CTX["Context value<br/>e.g. the name list"] --> MSG["Rule message"]
        MSG --> FL["Flash<br/>message for next page"]
    end
    OV --> MSG
    FL --> CK["Cookie session<br/>4 KB in total"]
```

- The rules are data: a global default per check, which an entity can reword or re-grade.
- One Approve click fills each fired rule's message from context values, such as the name list.
- The redirect carries the messages to the next page in the flash, which is stored in the cookie session.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Validation rule | A check that runs on Approve, warning or blocker | `capital_call_notices_not_generated` | `validation_rules` |
| Entity override | An entity's own wording or severity for a rule | True North: "… Please generate documents before approving." | `validation_rule_overrides.message_override` |
| Context value | A value a rule's message is filled with | `remittances_without_notices` = "Anselm…, BNM… and 14 more" | Not stored |
| Warning / blocker | Fired rule that allows / refuses Approve | Notices missing / notices unapproved | Not stored |
| Flash | A message carried across one redirect | "Capital call was successfully approved. Warning: …" | Session |
| Cookie session | The signed session cookie; holds the flash | `_caphive_session`, 4,096-byte limit | Browser cookie |
| CookieOverflow | Rails error when the session cookie is too big | 500 after Confirm & Save on call 2080 | — |

#### Cookie session — why a long flash fails after the save

- **What:** `config/initializers/session_store.rb` uses `:cookie_store`. The whole session (user
  id, CSRF token, flash and anything else) is serialised, signed and encrypted into one cookie.
- **Why it matters:** Rails raises `CookieOverflow` when the result passes 4,096 bytes. That happens
  while the response is committed, after the controller action has finished.

| What sits in the session | Typical size |
|---|---|
| Warden user key, CSRF token, misc | ~ 300-600 bytes |
| Flash notice for call 2080 (53 names) | ~ 1,700 characters before encryption and base64 |
| Encryption + base64 overhead | ~ × 1.4 |

**What it does NOT cover:** bulk approve (`CapitalCallsBulkActionJob`) and JSON approve. Neither
writes the flash.

```mermaid
sequenceDiagram
    actor U as Approver
    participant C as CapitalCallsController
    participant DB as Database
    participant MW as Cookie middleware
    U->>C: POST approve (force_save=1)
    C->>DB: approved = true (committed)
    C->>MW: redirect, flash[:notice] = 1,700 chars
    MW-->>U: 500 CookieOverflow
    Note right of DB: call stays approved
```

**Rules**
- Anything written to the flash must stay small, whatever data or entity wording it contains.
- Repo precedent: `NotificationAttachmentPreflight.flash_headline` and `reminder` in the same
  controller already flash a headline, not the full message.

### Walkthrough: one example, start to finish

Setup: True North Fund VII 2, Call 6 (id 2080), uploaded with 53 remittances for 24 investors and no
generated notices. The entity has reworded `capital_call_notices_not_generated` to end "Please
generate documents before approving." Aseem has the approver role.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Before | Aseem clicks Approve | the dialog (①) asks the checks (②), which read the name list (③) | Dialog: 10 names "… Lesslabs and 14 more" |
| 2 | Confirm | Aseem clicks Confirm & Save | the approval (④) saves `approved = true` | Call approved |
| 3 | Redirect | CapHive builds the success message | the message (⑤) is "approved" + warnings, cut to 500 chars | Notice ≤ 500 chars |
| 4 | Next page | Call page loads | the call page (⑥) reads the flash from the cookie | Green bar; call Approved |
| 5 | Mistake | Aseem clicks Approve again on the approved call | the Approve action is not offered (policy `approve?`) | Same as row 4 |
| 6 | Stall | Entity makes the rule a blocker while Aseem's dialog is open | the checks (②) refuse at submit; the refusal (⑤) is cut to 500 chars | Red bar; call Unapproved; no 500 |

Snapshot at row 4:

```
+--------------------------------------------------------------------+
| Capital call was successfully approved. Warning: Call notices have |
| not been generated for: Anselm Julius Desouza, BNM Finserv LLP,    |
| ... Lesslabs and 14 more. Please generate documents before ...     |
+--------------------------------------------------------------------+
```

**What to notice**
- The list is shortened at its source (③), so the dialog and the message both get the short version.
- The 500-character limit (⑤) is a backstop for wording CapHive does not control.
- Nothing about whether the call is approved changes. Only what the next page shows does.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Shorten at source | The name list is unique, sorted and capped where it is built | [③](#-name-lists) |
| 2 | Bound the flash | Every Approve flash is ≤ 500 chars | [⑤](#-message-after-approve-and--call-page) |
| 3 | One cap helper | Both name lists use the same helper | [③](#-name-lists) |

**FAQ**

| Question | Answer |
|---|---|
| Why does the call end up approved? | The save is committed before the redirect response is serialised. |
| Why not cap only the flash? | The dialog would still show 53 names. Shortening at source fixes readability too. |
| Why not cap only the list? | Entity wording (seen on True North) and custom rules can be any length. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    D["① rule_validation_controller.js<br/>+ ValidationRulesController#evaluate<br/><i>shows warnings before submit</i>"]:::reuse
    R["② ValidationRuleEvaluator<br/><i>fires rules, fills messages</i>"]:::reuse
    N["③ CapitalCallRuleContextProvider<br/><i>builds the capped name lists</i>"]:::mod
    A["④ CapitalCallApproval<br/>→ CapitalCallApprove<br/><i>saves the approval</i>"]:::reuse
    M["⑤ CapitalCallsController#approve<br/><i>bounds the flash to 500</i>"]:::mod
    P["⑥ cookie_store session<br/>+ layouts/_alerts<br/><i>shows the flash</i>"]:::reuse
    N -- "context hash" --> R
    R -- "Result[]" --> D
    D -- "POST approve<br/>force_save=1" --> A
    R -- "Result[] warnings" --> M
    A -- "Result" --> M
    M -- "flash[:notice]<br/>flash[:alert]" --> P
    click D "#-approve-dialog-and--approval-checks" "Open card ①"
    click R "#-approve-dialog-and--approval-checks" "Open card ②"
    click N "#-name-lists" "Open card ③"
    click A "#-approval" "Open card ④"
    click M "#-message-after-approve-and--call-page" "Open card ⑤"
    click P "#-message-after-approve-and--call-page" "Open card ⑥"
```

Colour = footprint: **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Approve dialog | `rule_validation_controller.js`, `ValidationRulesController#evaluate` | Shows rule results before submit | On Approve click | Confirm allowed? | [card ①②](#-approve-dialog-and--approval-checks) |
| ② | Approval checks | `ValidationRuleEvaluator`, `ValidationRuleOverride` | Fires rules, interpolates messages | Dialog + submit | Warning / blocker | [card ①②](#-approve-dialog-and--approval-checks) |
| ③ | Name lists | `CapitalCallRuleContextProvider` | Builds `remittances_without_notices` and `investors_without_notification_subscribers` | Each evaluation | Which names, how many more | [card ③](#-name-lists) |
| ④ | Approval | `CapitalCallApproval`, `CapitalCallApprove` | Saves the approval | Submit | Success / blocked | [card ④](#-approval) |
| ⑤ | Message after Approve | `CapitalCallsController#approve` | Builds and bounds the flash | Submit | Message text | [card ⑤⑥](#-message-after-approve-and--call-page) |
| ⑥ | Call page | `session_store.rb`, `layouts/_alerts` | Carries and shows the flash | Next request | — | [card ⑤⑥](#-message-after-approve-and--call-page) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as Approver
    participant JS as rule_validation_controller
    participant EV as ValidationRuleEvaluator
    participant CP as CapitalCallRuleContextProvider
    participant CC as CapitalCallsController
    participant AP as CapitalCallApproval
    U->>JS: click Approve
    JS->>EV: POST evaluate
    EV->>CP: call(record)
    CP-->>EV: names (10 + "and 14 more")
    EV-->>JS: warnings
    U->>JS: Confirm & Save
    JS->>CC: POST approve, force_save=1
    CC->>AP: call(capital_call, user)
    AP->>EV: call (same rules)
    AP-->>CC: success, warnings
    CC-->>U: redirect, notice ≤ 500 chars
```

### Lifecycles

N/A — the call's approved / unapproved status is unchanged; no new stored or derived status.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Review Before Approving dialog | One name per remittance, no limit | Each investor once, max 10 + "and N more" | Approvers |
| Call page after Confirm & Save | 500 error when the message is long | Green bar ≤ 500 chars | Approvers |
| Call page after a server-side refusal | 500 error when the blocker message is long | Red bar ≤ 500 chars | Approvers |

Mockups and exact messages: [proposal › What you see](proposal.md#what-you-see).

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Capital call show (flash bar only) | show | capital_calls/show (unchanged) | unchanged | unchanged | unchanged (HTML redirect) | unchanged | n/a | unchanged | unchanged | unchanged |

- No screen layout changes. Only the text inside the existing dialog and flash bar gets shorter.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Deduplicate, sort and cap `remittances_without_notices` at 10 | Readable dialog; same as the subscribers list |
| D2 | One private `capped_names` helper for both lists | Two callers, one wording |
| D3 | Bound all three Approve flashes to 500 chars with `String#truncate` | Backstop for entity wording and custom rules |
| D4 | Keep the cookie session store | Global change; out of proportion to the bug |

#### D1. Shorten the missing-notices list at its source

- **Problem:** call 2080 listed 53 names for 24 investors. An investor with several commitments
  is named once per remittance.
- **Decision:** `remittances_without_notices` plucks `investor_name` with `.order(:investor_name).distinct`
  and passes it to the cap (D2).
- **Why:**
  - The dialog and the flash both read this one value, so one change fixes both.
  - It matches `investors_without_notification_subscribers`, which is already capped for the
    cookie flash.
- **Not chosen:** grouping by `investor_id`. Two investors could share a display name, but the
  message only shows names, so name-level uniqueness is what the reader sees.
- **Where:** `CapitalCallRuleContextProvider#remittances_without_notices`.

#### D2. One cap helper

- **Problem:** the subscribers list already builds "A, B and N more" inline. A second copy would drift.
- **Decision:** private `capped_names(names)`, which takes sorted unique names and returns the
  first `MAX_NAMES_IN_MESSAGE` (10) joined by ", " plus " and N more" when there are more. Both
  lists call it.
- **Why:** two real callers; the wording stays identical.
- **Not chosen:** a shared helper outside the provider, which has no third caller (YAGNI).
- **Where:** `CapitalCallRuleContextProvider`. `MAX_NAMES_IN_MESSAGE` moves above `private`
  (rubocop `Lint/UselessConstantScoping`).

#### D3. Bound every Approve flash to 500 characters

- **Problem:** entities can reword any rule (`message_override`) or escalate a warning to a blocker
  (`resolved_severity`). True North already rewords this one. D1 cannot bound text CapHive does
  not write.
- **Decision:** `APPROVE_FLASH_LIMIT = 500` in `CapitalCallsController`. `.truncate(APPROVE_FLASH_LIMIT)`
  is applied to the success notice, the blocked alert (`result.errors`) and the failure alert.
- **Why:**
  - 500 chars, even after encryption overhead, leaves the 4 KB cookie lots of room.
  - The user has already read the full text in the dialog (①).
  - Short messages are unchanged.
- **Not chosen:** dropping the warnings from the notice. That loses the after-the-fact reminder,
  and the blocked path would still need a limit.
- **Where:** `CapitalCallsController#approve`.

#### D4. Keep the cookie session store

- **Problem:** a server-side session store would remove the 4 KB limit everywhere.
- **Decision:** no change to `session_store.rb`.
- **Why:** it affects every user, the cross-subdomain `domain: :all` set-up and sign-in. That is too
  much for a bug fix, and the repo already handles long messages by keeping flashes short.
- **Not chosen:** `:cache_store` / `:active_record_store`, which would need its own change.
- **Where:** `config/initializers/session_store.rb` (unchanged).

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | X3 also gives the blocker a 5,000-character entity wording | With 24 short names the blocker text is ~280 chars, so the 500 cut on the blocked path would go untested |
| 2 | The new feature's Background seeds the default validation rules | Rules are data; a fresh test DB has none, so no warning fired |
| 3 | Overrides in the new feature are created by a step, not a factory | No `:validation_rule_override` factory exists; the step mirrors the existing override step in `validation_rules.rb` |

**FAQ**

| Question | Answer |
|---|---|
| Why 10 names? | The same constant the subscribers list uses; one value for both. |
| Why 500 and not, say, 1,000? | Well clear of 4 KB after encryption overhead, and still more than a banner a user reads. |
| Does truncation cut mid-word? | `String#truncate` cuts at the limit and adds "..."; acceptable for a banner. |

---

## 3. One card per box

### ① Approve dialog and ② Approval checks

Reused unchanged. The dialog posts the form to `evaluate` and renders each fired rule's message.
The evaluator applies the entity override's wording and severity.

| Owns | Reads / receives | Produces |
|---|---|---|
| Nothing new | Context from ③ | Warnings / blockers with interpolated messages |

**Worked examples:** E1-E4 (message content shown in the dialog).

**FAQ**

| Question | Answer |
|---|---|
| Does the dialog change? | Only its text, because ③ produces a shorter list. |

### ③ Name lists

Builds the two investor lists that rule messages name. See D1 and D2.

| Owns | Reads / receives | Produces |
|---|---|---|
| `remittances_without_notices`, `investors_without_notification_subscribers`, `capped_names` | Remittance ids, `documents` with `owner_tag: "Generated"` | "A, B, … J and N more" or nil |

```mermaid
flowchart TD
    A["missing remittance ids"] --> B{"any?"}
    B -- "no" --> N["nil (rule does<br/>not fire)"]
    B -- "yes" --> C["distinct names,<br/>by name"]
    C --> D{"more than 10?"}
    D -- "no" --> E["A, B, C"]
    D -- "yes" --> F["first 10<br/>+ 'and N more'"]
```

**Worked examples:** E1, E2, E3, E4, E5.

**FAQ**

| Question | Answer |
|---|---|
| Is the subscribers list's behaviour changed? | No. Same output; it now calls the shared helper (E5 regression). |
| What about a nil `investor_name`? | `set_investor_name` fills it on save. Sorting happens in SQL, so a nil does not raise. |

### ④ Approval

Reused unchanged. `CapitalCallApproval` runs the rules, returns `blocked` with joined blocker
messages, or approves via `CapitalCallApprove`.

| Owns | Reads / receives | Produces |
|---|---|---|
| The approval save | Call, user | `Result(success, blocked, warnings, errors)` |

**Worked examples:** H1, X1-X3.

**FAQ**

| Question | Answer |
|---|---|
| Does bulk approve need the limit? | No. `CapitalCallsBulkActionJob` reports via its own alert and email, not the flash. |

### ⑤ Message after Approve and ⑥ Call page

`CapitalCallsController#approve` builds the flash for the three outcomes and bounds each to 500
characters (D3). The call page shows it as today.

| Owns | Reads / receives | Produces |
|---|---|---|
| `APPROVE_FLASH_LIMIT`, the three flash strings | `Result` from ④ | `flash[:notice]` / `flash[:alert]` ≤ 500 chars |

| Outcome | Flash key | Text before the limit |
|---|---|---|
| Blocked | `alert` | `result.errors` (joined blocker messages) |
| Approved | `notice` | "Capital call was successfully approved." + " Warning: " + warnings |
| Failed | `alert` | "Call not approved: " + errors |

**Worked examples:** H1, H2, X1, X2, X3.

**FAQ**

| Question | Answer |
|---|---|
| Is JSON approve affected? | No. It renders JSON and writes no flash. |
| Does the `annotate_crud_flash` after-action add size? | No. It only runs for create / update / destroy. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace capital_calls {
        class CapitalCallRuleContextProvider {
            <<Service>>
            +MAX_NAMES_IN_MESSAGE = 10
            +call(record, entity, params) Hash
            -remittances_without_notices(ids) String
            -investors_without_notification_subscribers(call) String
            -capped_names(names) String
        }
        class CapitalCallsController {
            <<Controller>>
            +APPROVE_FLASH_LIMIT = 500
            +approve()
        }
        class CapitalCallApproval {
            <<Service>>
            +call(capital_call, user) Result
        }
    }
    CapitalCallsController --> CapitalCallApproval
    CapitalCallApproval ..> CapitalCallRuleContextProvider : via ValidationRuleEvaluator
```

### Data model and schema changes

N/A — no tables or columns change.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ③ → ② | Context hash; `remittances_without_notices` is nil or a capped name string | Provider never returns more than 10 names |
| ② → ① | `{warnings:, blockers:}` JSON of rule results | Unchanged |
| ① → ④ | `POST /capital_calls/:id/approve` with `force_save=1` | Unchanged |
| ② → ⑤ | `Result#warnings` messages | Unchanged |
| ④ → ⑤ | `CapitalCallApproval::Result` | Unchanged |
| ⑤ → ⑥ | `flash[:notice]` / `flash[:alert]`, ≤ 500 chars | Controller bounds; view unchanged |

### Notifications

None. Approve sends nothing to **investors**: notices go out only through Send Notification, which
this change does not touch. Approve sends nothing to **internal users** on the single-call path, and
the bulk-approve job's alert and email are unchanged. No CustomNotification is affected.

### Cross-cutting concerns

#### Transactions and queries

- ③ runs the same queries as today. The `pluck` gains `ORDER BY investor_name` and `DISTINCT` on
  ≤ a few hundred remittances.
- The subscribers list now plucks all unsubscribed names instead of `LIMIT 10`: one column, same query count.

#### Exception handling and monitoring

| Failure | Before | After |
|---|---|---|
| `CookieOverflow` on Approve redirect | 500 + error mail; call approved | Cannot occur from Approve messages |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Both edits stay in `funds/capital_calls` | — | ③ ⑤ |
| 2 | Thin controllers | Controller only bounds strings; list logic stays in the provider | — | ⑤ |
| 3 | Single responsibility | Provider builds names; controller formats the flash | — | ③ ⑤ |
| 4 | Reuse before you add | Reuses `MAX_NAMES_IN_MESSAGE` and Rails `String#truncate` | subscribers cap | ③ |
| 5 | Configuration as data | Not needed — limits are UI safety bounds, not business settings | ValidationRuleOverride untouched | — |
| 6 | Explicit state machines | Not needed — no status change | — | — |
| 7 | Append-only audit | Not needed — approval audit unchanged | — | — |
| 8 | Background work | Not needed — request path only | — | — |
| 9 | Notifications | Not needed — none sent | — | — |
| 10 | UI | No new UI; same dialog and flash partial | layouts/_alerts | ⑥ |
| 11 | Queries and data | `distinct.pluck` in SQL | — | ③ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Ships for all entities; no flag needed | — | — |
| 14 | YAGNI / DRY | One private helper, two callers | — | ③ |

#### Performance

- Volume: ≤ a few hundred remittances per call; one extra `ORDER BY` / `DISTINCT` on that set.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| `POST validation_rules/evaluate` (CapitalCall) | 1-500 remittances | unchanged (≤ 8 for the provider) | `pluck` into a Set; `distinct.pluck` | No per-remittance document lookup |
| `POST capital_calls/:id/approve` | 1-500 remittances | unchanged | same | same |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Unchanged: `set_capital_call` authorizes `approve?` | ⑤ | existing journey_approve_step.feature |
| 2 | Tenant isolation | Provider reads only the call's own remittances | ③ | N/A — no new query surface |
| 3 | Mass assignment | N/A — no new params | — | — |
| 4 | No code from data | N/A — no dynamic dispatch | — | — |
| 5 | Injection | Names are rendered by the existing escaped flash/JS paths; no `html_safe` added | ① ⑥ | — |
| 6 | Background jobs | N/A — no jobs | — | — |
| 7 | Files and documents | N/A — reads document existence only | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | N/A | — | — |
| 10 | Rate limiting and cost | N/A — no new endpoint | — | — |
| 11 | Audit and logging | Approval auditing unchanged | ④ | — |
| 12 | Verification | Brakeman clean for the two files | — | tasks 2.x |
| 13 | Stored paths and merge fields | N/A — `%{}` interpolation unchanged | ② | — |
| 14 | File names from data | N/A | — | — |
| 15 | Hosts and URLs | N/A | — | — |
| 16 | Enforce at the endpoint | Unchanged; blocker re-checked server side (X3) | ④ | X3 |
| 17 | Impersonation | N/A — no privileged change | — | — |
| 18 | Second person on money | Maker–checker on Approve unchanged | ④ | existing maker-checker features |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | N/A — none added | — | — |
| 21 | PII and secrets | Fewer investor names in the cookie; no new PII column | ⑤ | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Dialog's existing rendering of `r.message` unchanged; no new `innerHTML` | ① | — |
| 24 | Inbound and switch-on | N/A | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund | RuleTestFund | INR |
| Capital call | First Close call | Unapproved, remittances per row |
| Approver | the step's user | approver role |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Approve with short warning | 3 investors, no notices | Approver confirms Approve | Approved; notice shows all 3 names in full | Short warnings are shown in full | features/fund/capital_call_approve_long_warnings.feature |
| H2 | Approve with long warnings | 24 investors (53 remittances), no notices, nobody subscribed | Approver confirms Approve | Approved; call page; notice starts "Capital call was successfully approved." and is ≤ 500 chars | Approving a call whose warnings are long | features/fund/capital_call_approve_long_warnings.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Investor with two remittances | 1 investor, 2 commitments, no notices | Rules evaluated | Name appears once | Investor with several remittances missing notices is named once | features/core/validation_rule_engine.feature |
| E2 | 13 investors | "Bulk Investor 01"…"13", no notices | Rules evaluated | "…Bulk Investor 10 and 3 more"; no "Bulk Investor 11" | More than ten investors missing notices | features/core/validation_rule_engine.feature |
| E3 | Exactly 10 investors | "Bulk Investor 01"…"10" | Rules evaluated | All 10 named; no "more" | Exactly ten investors missing notices | features/core/validation_rule_engine.feature |
| E4 | 11 investors | "Bulk Investor 01"…"11" | Rules evaluated | "…Bulk Investor 10 and 1 more" | More than ten investors missing notices | features/core/validation_rule_engine.feature |
| E5 | Subscribers list unchanged | Existing "Only the investors with nobody subscribed are named, in name order" | Rules evaluated | Same output as before | (regression of existing requirement) | features/core/validation_rule_engine.feature (existing) |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Long warnings no longer 500 | As H2 | Confirm Approve | No error page; no error mail; notice ends "..." | Approving a call whose warnings are long | features/fund/capital_call_approve_long_warnings.feature |
| X2 | Entity wording 5,000 chars | Override `message_override` 5,000 chars on `capital_call_notices_not_generated` | Confirm Approve | Approved; notice ≤ 500 chars | Entity has reworded a warning at great length | features/fund/capital_call_approve_long_warnings.feature |
| X3 | Entity escalates to blocker | Override severity blocker with 5,000-char wording; 24 investors no notices | Approve request sent with `force_save=1` | Refused; alert ≤ 500 chars ending "..."; call unapproved | Entity has turned the warning into a blocker | features/fund/capital_call_approve_long_warnings.feature |

### Testing

- Cucumber only. E1-E5 reuse `features/step_definitions/validation_rules.rb` (two new Givens, one Then).
- H1, H2 and X1-X3 go in the new `features/fund/capital_call_approve_long_warnings.feature`. They reuse
  `capital_call_journey_steps.rb` approve steps and override steps from `validation_rules.rb`.
- Every scenario carries a `# <ID> — …` comment; code comments name D1/D3 paths by ID.

### Risks and open questions

- Truncation hides warnings past 500 chars → the user saw them all in the dialog; short messages unchanged.
- Another flash path elsewhere (fund or valuation saves with rule warnings) could overflow the
  same way → out of scope; noted in the proposal's Not covered table.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Skip `capital_call_notices_not_generated` for imported calls? | The journey treats notices as N/A for imported calls; product to decide | Deferred (not needed for this fix) |

### Post-deploy steps

None — no data, settings, flags or jobs; calls approved during the bug are already correctly approved.

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D1 and D3, then the two Approve scenarios X1 and X3. |
| Do already-approved calls need fixing? | No. The approvals were saved; only the redirect failed. |
