# Support Console: no personal data to the AI — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/support-console/spec.md) · [Business rules](business-rules.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Explain the design with mermaid diagrams and tables. Do NOT paste Ruby/JS
> class bodies, migrations, route blocks or policy code. Put real class, method, table and path
> names inside the diagrams and tables instead.

> **Zoom one picture.** The whole design hangs off ONE numbered picture. Part 1 draws it in plain
> words. Part 2 redraws the SAME picture, same shape and same numbers, with real names. Part 3 has
> one card per box, in the same order. Part 4 is reference material that spans several boxes. The
> numbers ①②③ mean the same box everywhere, so a reader always knows where they are.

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
  - [① Personal-fields list](#①-personal-fields-list)
  - [② Question cleaning](#②-question-cleaning)
  - [③ Lookup check](#③-lookup-check)
  - [④ Stand-ins](#④-stand-ins)
  - [⑤ Last check](#⑤-last-check)
  - [⑥ AI assistant](#⑥-ai-assistant)
  - [⑦ Lookup record and alert](#⑦-lookup-record-and-alert)
  - [⑧ Answer screen](#⑧-answer-screen)
  - [⑨ Hide personal data switch](#⑨-hide-personal-data-switch)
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

- A **personal-fields list** shipped with every release, and four checks built on it:
  - questions are cleaned before they leave CapHive;
  - lookups may use a personal field only in ways that do not reveal it;
  - returned personal values become stand-ins with facts;
  - a last check scans whatever is still going to the AI.
- A **Hide personal data switch** per conversation (on by default, fixed after the first question)
  decides whether any of this runs; switched off, the console runs exactly today's code.
- It follows the **tenant-scope pattern** exactly: the same parse-check-rebuild of each statement
  (`prepareStatement`), a list generated into the release's code archive (like `join_map.json`),
  a post-query net under the SQL checks (like `heldBack`), and the same lookup record and flagged alert.

### The idea in one picture

```mermaid
flowchart LR
    L["① Personal-fields list<br/>which fields are personal,<br/>how text is treated"]
    Q["② Question cleaning<br/>typed details → record ids"]
    A["⑥ AI assistant<br/>reads code, writes lookups,<br/>answers"]
    C["③ Lookup check<br/>personal fields used<br/>only safely"]
    S["④ Stand-ins<br/>values → codes + facts"]
    N["⑤ Last check<br/>anything still personal<br/>→ blanked"]
    R["⑦ Lookup record and alert<br/>counts, catches, bell"]
    U["⑧ Answer screen<br/>notice, hidden badges,<br/>help line"]
    G["⑨ Hide personal data switch<br/>per conversation,<br/>on by default"]
    L -- "detectors,<br/>known kinds" --> Q
    Q -- "cleaned question" --> A
    A -- "lookup SQL" --> C
    L -- "field kinds" --> C
    C -- "checked statement<br/>+ column kinds" --> S
    S -- "masked rows" --> N
    L -- "detectors" --> N
    N -- "clean rows" --> A
    N -- "counts, catches" --> R
    A -- "answer with ids<br/>and stand-ins" --> U
    G -- "on / off" --> Q
    G -- "on / off" --> C
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph LIST["The rules (① shipped with each release)"]
        PF["Personal field<br/>kind: name, email, pan…"]
        TG["Text group<br/>safe · cleaned · never"]
        DT["Detectors<br/>patterns for email, PAN…"]
        KN["Known names<br/>the client's people"]
    end
    subgraph LOOKUP["One lookup"]
        SU["Safe use<br/>allowed places for<br/>a personal field"]
        SI["Stand-in + facts"]
        MK["Marker ‹EMAIL›"]
        CA["Catch<br/>a marker outside<br/>a cleaned field"]
    end
    subgraph TURN["One question"]
        CL["Cleaned question"]
        CK["Conversation key"]
        HS["Hide personal data switch<br/>(mode for the conversation)"]
    end
    PF --> SU --> SI
    TG --> MK
    DT --> MK
    KN --> MK
    MK --> CA
    DT --> CL
    KN --> CL
    CK --> SI
    HS -- "hidden" --> SU
    HS -- "hidden" --> CL
```

- **Top:** what CapHive knows about its own fields and the client's people. It changes only with a release.
- **Middle:** what happens to one lookup's statement and rows on the support machine.
- **Bottom:** what is fixed per question and per conversation.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Personal field | A column whose values identify a person, with a kind | `investor_kycs.PAN` → `pan` | `config/support_console/personal_fields.yml` |
| Kind | The sort of personal value | name, email, phone, pan, aadhaar, bank, ifsc, address, dob, id_number | the list |
| Personal-looking field | A column not in the list whose name matches the list's name pattern | `investors.nominee_name` | Not stored — worked out at publish |
| Text field | A `text` or `json` column (any length), or a `string` column marked as text in the list | `import_uploads.error_text` | `db/schema.rb` + the list |
| Text group | How a text field reaches the AI: `safe`, `cleaned` or `never` | `error_text` = cleaned | the list (default `never`) |
| Reply key | A non-personal key readable inside a provider reply | `status` in `pan_verification_response` | the list |
| Custom-field key | A key inside `json_fields`; its value is readable when the key does not look personal | `class_of_units` yes, `father_name` no | the list's key pattern |
| Detector | A pattern for one kind of value written in text | PAN: 5 letters, 4 digits, 1 letter | the list |
| Known names | The client's investor, KYC, investor-access and user full names | "Anil Mehta" | Not stored — loaded per turn |
| Safe use | A place a personal field may appear in a lookup | `k.PAN = k2.PAN`, `PAN IS NULL` | Rules in ③ |
| Stand-in | `‹KIND·code›`, the code from the value and the conversation key | `‹PAN·a91c0b7e›` | Not stored — computed per lookup |
| Tidy code | The code of the value after trimming, collapsing spaces and lower-casing | " abcpm1234k" → same tidy code as `ABCPM1234K` | Not stored |
| Facts | Non-identifying truths beside a stand-in | present, length 10, format valid | Not stored |
| Marker | `‹KIND›` without a code, put where a detector or known name matched in text | `‹EMAIL›` | Not stored |
| Catch | A marker placed in a field that is not `cleaned` — a gap in the list | email in `reference_no` | `support_console_queries.flagged` + `reason` |
| Conversation key | The secret that makes codes differ between conversations | HMAC of the relay secret and `18:4410` | Not stored — derived each turn |
| Cleaned question | The question as sent to the AI | "Why did KYC #501's PAN verification fail?" | `agent_chat_messages.metadata["sent_question"]` |
| Replacement | One swap made by question cleaning | "Anil Mehta → KYC #501" | `metadata["replacements"]` |
| Hide personal data switch | The per-conversation choice; on by default; fixed after the first question | Ravi's conversation: off | first user message `metadata["hide_pii"]`, `["hide_pii_by_id"]` |
| Mode | What a conversation runs as: hidden, visible, or legacy (started before this change, runs as visible) | conversation 4102 = legacy | Derived from the key above |

#### Stand-in and facts

- **What:** each personal value in a lookup's result becomes `‹KIND·code›`, e.g. `‹PAN·a91c0b7e-44d1›`.
- **Why:** troubleshooting needs to know "same / different / missing / malformed", not the value.

| What the AI sees | What it means | Example |
|---|---|---|
| the same whole code | identical values | KYCs 501 and 502: `‹PAN·a91c0b7e-44d1›` |
| the same part before the dash | equal ignoring spaces and capitals (phones: the last 10 digits) | KYC 503, " abcpm1234k": `‹PAN·a91c0b7e-9c02›` |
| "invalid, N characters" | malformed PAN, IFSC or email | `‹IFSC·5d20c1aa-9b7e invalid, 10 characters›` |
| `""` or `null` | blank or missing | shown as stored |

**What it does NOT cover:** spelling. Two names one letter apart get unrelated codes.

```mermaid
sequenceDiagram
    participant AI as AI assistant
    participant DT as Data tool
    participant DB as Read replica
    AI->>DT: id and PAN of investor 1368's KYCs
    DT->>DB: same statement (checked, rebuilt)
    DB-->>DT: 501 and 502 the same PAN, 503 with a space
    DT-->>AI: 501 a91c0b7e-44d1, 502 a91c0b7e-44d1, 503 a91c0b7e-9c02
```

**Rules**
- Same value + same conversation → same code; another conversation → another code.
- One short text per cell, not an object of facts: 200 rows of objects would cost thousands of tokens.
- The AI is told never to guess a value and to point at the record instead.

#### Text group

- **What:** every text field is `safe`, `cleaned` or `never`.
- **Why:** troubleshooting needs some text (error messages, ledger explanations) but text can hold anything.

| Group | What reaches the AI | Example |
|---|---|---|
| safe | Figures kept; emails, PAN, IFSC codes, spaced Aadhaar numbers and known names blanked | `account_entries.explanation`, `folio_id` |
| cleaned | As safe, and phone, bank and plain Aadhaar numbers blanked too | `import_uploads.error_text`, every `name`, `notes` |
| never | Nothing — named in a lookup it is refused "text field not readable"; in a `*` it shows `‹HIDDEN›` | provider replies, credentials |
| (not grouped) | Same as never | a text column added by a new release |

**What it does NOT cover:** a person's name that is not one of the client's known names, inside a cleaned field.

```mermaid
sequenceDiagram
    participant AI as AI assistant
    participant DT as Data tool
    AI->>DT: SELECT id, error_text FROM import_uploads WHERE entity_id = 18 AND id = 77
    DT-->>AI: "Row 14: investor ‹NAME› (‹EMAIL›) not found"
    AI->>DT: SELECT pan_verification_response FROM investor_kycs WHERE entity_id = 18 AND id = 501
    DT-->>AI: refused — text field not readable
```

**Rules**
- Provider replies are `never`, but the list may name reply keys readable with `JSON_EXTRACT(col, '$.key')`.
- `json_fields`: `JSON_KEYS` always allowed; `JSON_EXTRACT(json_fields, '$.key')` allowed when the key does
  not match the custom-field key pattern; the value is cleaned.

#### Safe use

- **What:** the only places a personal field may appear in a lookup.
- **Why:** without it a stand-in could be worked around with `LIKE 'A%'`, `SUBSTRING` or `ORDER BY`.

| Place | Allowed | Refused (reason) |
|---|---|---|
| Output list | the column; trimmed or with its case changed; joined with other personal columns; `ANY_VALUE`; `COUNT` | any other function, arithmetic, `GROUP_CONCAT`, mixing with a typed value or a plain column (personal field transformed) |
| Conditions and joins | blank or not; `=`, `<>`, `IN` against **another personal field** | `LIKE`, `REGEXP`, ranges, a typed value — also one dressed as a column (personal field used to search) |
| `GROUP BY` | allowed | — |
| `ORDER BY`, also in window functions and `UNION` arms; `MIN`/`MAX` | — | any (personal field used to sort) |
| Text (`safe`, `cleaned`) | searched, sorted, returned whole, joined to a separator, `LEFT(column, n)` (cut after the last check) | pieces, bytes, numbers (text cut up or converted) |
| `*` | allowed: personal columns come as stand-ins | — |
| `UNION` | personal beside personal | personal beside anything else (personal field transformed) |

**What it does NOT cover:** fields of the client's own business (amounts, statuses, ids) — unrestricted.

**Rules**
- A refusal happens before the statement runs and is recorded as `blocked` (like any refusal today).
- An output column whose source cannot be traced is refused "unreadable".

#### Question cleaning

- **What:** the question is rewritten before it is sent; the typed question is kept for display.
- **Why:** a question is the easiest way for a personal value to reach the AI.

| Found in the question | Matches | Becomes |
|---|---|---|
| A known name | one record | `KYC #501` (or `Investor #1368`, `User #344`) |
| A known name | several | `one of KYC #501, #777` (at most 5) |
| Email / phone | a user or investor access of the client | `User #344` / `Investor access #9021` |
| PAN / bank | a KYC or investor of the client | `KYC #501` |
| A long number | nobody's account | unchanged: it is an amount or a payment reference |
| The client's own, a fund's or a portfolio company's name | — | unchanged: business names |
| Any detector | nothing of the client | `‹EMAIL›`, `‹PAN›`, … |
| An unknown name | — | unchanged (the help line asks for links) |

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as Turn job
    participant DB as CapHive database
    participant AI as AI assistant
    M->>J: "Why did Anil Mehta's PAN verification fail?"
    J->>DB: known names of Golden Angels (one grouped load)
    DB-->>J: "anil mehta" → KYC 501
    J-->>M: notice "Anil Mehta → KYC #501"
    J->>AI: "Why did KYC #501's PAN verification fail?"
```

**Rules**
- Runs on every question, follow-ups included, inside the turn job (never in the web request).
- No replacement → no notice.

#### Catch

- **What:** a marker placed by the last check in a field that is not `cleaned`.
- **Why:** markers in cleaned fields are expected; anywhere else the list has a gap someone must fix.
- **Not covered:** markers in error messages from MySQL — blanked, not flagged.
- **Rules:** one catch flags the lookup (`flagged`, reason `personal data caught: <column>`); the
  rows still go to the AI, blanked.

#### Hide personal data switch

- **What:** a switch shown on a new conversation, on by default; the choice is taken with the first
  question and fixed for the conversation.
- **Why:** some troubleshooting needs the real value (a misspelt name); the support user can choose that
  knowingly, per conversation, and it is recorded.
- **Why per conversation:** the AI re-reads its memory of the whole conversation on every follow-up, so a
  value seen while off would be re-sent after switching on.

| Mode | How it arises | What runs | Example |
|---|---|---|---|
| Hidden | switch left on (default) | ②③④⑤ and the badges | Meera's "PAN failures" |
| Visible | switch turned off before the first question | today's path; recorded as visible | Ravi's "import 77" |
| Legacy | conversation started before this change | today's path (as visible) | conversation 4102 |

**What it does NOT cover:** changing the mode of a running conversation; a per-user or per-client default.

```mermaid
sequenceDiagram
    actor R as Ravi
    participant C as create_turn
    participant J as Turn job
    participant RL as Relay
    R->>C: first question, hide_pii=0
    C->>C: first message metadata hide_pii false, by Ravi
    C->>J: enqueue
    J->>RL: POST /turns {hide_pii: false, question as typed}
    RL->>RL: SUPPORT_HIDE_PII=0 (today's path)
    actor M as Meera
    M->>C: follow-up, hide_pii=1 (forged)
    C->>C: ignored — conversation exists
```

**Rules**
- Any support user mapped to the client may switch it off (the existing `ask?` rule; no new permission).
- The machine treats a missing or unreadable choice as hidden.
- Every lookup records the mode (`support_console_queries.hide_pii`).

### Walkthrough: one example, start to finish

- **Setup:** Meera (support, mapped to Golden Angels, client 18) is asked why Anil Mehta's PAN check
  failed and why his import row was rejected. Data is in [business-rules.md › Shared setup](business-rules.md#shared-setup).
- **Legend:** ✓ done · ● we are here: working on this step, not done yet · ○ not reached · ↺ refused and retried.
- The steps of one answer: Clean question · Check lookup · Swap values · Last check · Answer.

```mermaid
timeline
    title One question, one follow-up
    Question : cleaned (Anil Mehta → KYC #501)
    Lookup 1 : refused (LIKE on a name)
    Lookup 2 : runs, PANs as stand-ins
    Lookup 3 : import error text cleaned
    Lookup 4 : catch in reference_no, Arjun alerted
    Answer : ids as links, hidden badges
    Later : Ravi's conversation, switch off
```

**Phase 1 — the question**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:02 | Meera asks "Why did Anil Mehta's PAN verification fail, and why was his import row rejected?" | the answer screen (⑧) queues the turn | **●&nbsp;Clean&nbsp;question**<br>○&nbsp;Check&nbsp;lookup<br>○&nbsp;Swap&nbsp;values<br>○&nbsp;Last&nbsp;check<br>○&nbsp;Answer |
| 2 | 10:02 | "Anil Mehta" matches KYC 501 only; the notice shows under the question | question cleaning (②) uses the detectors from the personal-fields list (①) | ✓&nbsp;Clean&nbsp;question<br>**●&nbsp;Check&nbsp;lookup**<br>○&nbsp;Swap&nbsp;values<br>○&nbsp;Last&nbsp;check<br>○&nbsp;Answer |

**Phase 2 — the lookups**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 3 | 10:02 | The AI tries `… WHERE full_name LIKE 'Anil%'` — **mistake** | the lookup check (③) refuses "personal field used to search"; recorded `blocked` | ↺&nbsp;Check&nbsp;lookup<br>○&nbsp;Swap&nbsp;values<br>○&nbsp;Last&nbsp;check<br>○&nbsp;Answer |
| 4 | 10:03 | The AI looks up KYCs of investor 1368 with PAN and status | the lookup check (③) passes; stand-ins (④) give 501 and 502 the same code, 503 a different code with the same tidy code | ✓&nbsp;Check&nbsp;lookup<br>✓&nbsp;Swap&nbsp;values<br>**●&nbsp;Last&nbsp;check**<br>○&nbsp;Answer |
| 5 | 10:03 | Nothing personal left | the last check (⑤) finds nothing; the lookup record (⑦) gets `masked_count` 3 | ✓&nbsp;Last&nbsp;check<br>**●&nbsp;Answer** |
| 6 | 10:03 | The AI reads import 77's error text | stand-ins (④) send `error_text` (cleaned) to the last check (⑤): "Anil Mehta" → `‹NAME›`, email → `‹EMAIL›`; no alert | Same as row 5 |
| 7 | 10:04 | The AI reads remittance payments; one `reference_no` is "UPI/anil.mehta@okhdfc" | the last check (⑤) blanks it to "UPI/‹EMAIL›" — a **catch** (field not in the list); the lookup record (⑦) is flagged; Arjun gets the bell | Same as row 5 |

**Phase 3 — the answer**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 8 | 10:04 | The answer: "KYC [501] failed: name on PAN does not match… KYC [503] has the same PAN with stray spaces…" | the answer screen (⑧) renders `‹PAN·…›` as a "hidden PAN" badge | ✓&nbsp;Clean&nbsp;question<br>✓&nbsp;Check&nbsp;lookup<br>✓&nbsp;Swap&nbsp;values<br>✓&nbsp;Last&nbsp;check<br>✓&nbsp;Answer |

**Phase 4 — a stall, and a conversation with the switch off**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 9 | (rehearsal on staging) | Every lookup is refused "personal-fields list missing" — **stall** | the archive was built by an older `publish_code`; the lookup check (③) fails closed; the machine check shows ✗ | ↺&nbsp;Check&nbsp;lookup (every lookup) |
| 10 | (rehearsal) | Fixed by re-running `support_console:publish_code` | the archive gains `personal_fields.json` | ✓&nbsp;Check&nbsp;lookup |
| 11 | 11:30 | Ravi starts a new conversation, switches "Hide personal data from the AI" off and asks "Why didn't import 77 match Anil Metha?" | the switch (⑨) stores `hide_pii: false` on his first question; no cleaning (②); the machine runs today's path (③④⑤ off); every lookup recorded "visible" | Clean&nbsp;question — skipped<br>Check&nbsp;lookup — tenant scope only<br>Swap&nbsp;values — skipped<br>Last&nbsp;check — skipped<br>**●&nbsp;Answer** |
| 12 | 11:35 | Meera adds a follow-up in Ravi's conversation | the mode stays visible; the header says "chosen by Ravi" | Same as row 11 |

**What Meera sees at row 8**

```
                    Why did Anil Mehta's PAN verification fail, and why was his
                    import row rejected?                                          Meera
              🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501
  ○ Looking up data
  ○ Looking up data
  ○ Looking up data
  ○ Looking up data

  KYC [501] failed PAN verification: the name on the PAN does not match the KYC name.
  KYC [502] has the same PAN [hidden PAN] and passed. KYC [503] holds the same PAN
  with stray spaces or lower-case letters — import row 14 of upload [77] was
  rejected because "investor [hidden name] not found" did not match it.
```

**What to notice**
- The AI never needed a value: equal codes, tidy codes and status fields answered both questions.
- A refused lookup is a normal retry, as with tenant scope.
- Only the catch in a field outside the list alerts anyone; the cleaned error text does not.
- A missing list stops every lookup rather than letting values through.
- The switch decides once per conversation; with it off, everything runs as today and is recorded as such.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One list, generated into the release | Rails and the machine read the same list; the machine fails closed without it | [①](#①-personal-fields-list) |
| 2 | Clean the question with real ids | CapHive knows the client's people; the AI gets record ids it can query | [②](#②-question-cleaning) |
| 3 | Personal fields only in safe places | Stops piecing a value together; reuses the tenant-scope parse | [③](#③-lookup-check) |
| 4 | Stand-ins with facts | Equality, presence and format survive; values do not | [④](#④-stand-ins) |
| 5 | A net under the checks | Patterns + known names over every string; catches alert | [⑤](#⑤-last-check) |
| 6 | One switch per conversation | On by default, fixed after the first question; off = today's path; the machine fails closed | [⑨](#⑨-hide-personal-data-switch) |

**FAQ**

| Question | Answer |
|---|---|
| Why not just tell the AI not to repeat personal data? | Telling it is not preventing it: the data still reaches the provider. Every box here works before the AI sees anything. |
| Why both ③ and ⑤? | ③ is precise but only knows listed fields; ⑤ is broad but only knows patterns and names. Each covers the other's gap, as the scope check and `heldBack` do for tenant scope. |
| Does the AI ever see a real value? | In a conversation with the switch off, yes — as today, and recorded. With it on: only in `safe` text and non-personal columns. A personal value can arrive only if it is in neither the list nor the detectors nor the known names — the documented residual risk. |
| Why record ids in questions but stand-ins in rows? | The question is cleaned in CapHive, which knows which record a name belongs to; the AI can then query by id. Rows are masked on the machine, where the record is already known. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    L["① personal_fields.yml<br/>SupportConsoleCodeArchive → personal_fields.json<br/><i>lists personal fields, groups, detectors</i>"]:::new
    Q["② SupportConsoleQuestionCleaner<br/>in SupportConsoleTurnJob<br/><i>rewrites the question with record ids</i>"]:::new
    A["⑥ Claude Code headless<br/>claude_command.js + support_brief.md<br/><i>reads code, writes lookups</i>"]:::mod
    C["③ sql_rules.js prepareStatement<br/>+ personalUse<br/><i>refuses unsafe use, labels columns</i>"]:::mod
    S["④ stand_ins.js maskRows<br/>called by db.js runLookup<br/><i>values → codes + facts</i>"]:::new
    N["⑤ last_check.js scrubRows<br/>+ knownNames<br/><i>blanks leftovers, finds catches</i>"]:::new
    R["⑦ SupportConsoleQuery.masked_count<br/>SupportConsoleQueryFlaggedNotifier<br/><i>records counts, alerts catches</i>"]:::mod
    U["⑧ ai_chat/_question · AiChatHelper<br/>support_console/_composer<br/><i>notice, badges, help line</i>"]:::mod
    G["⑨ _composer switch · create_turn<br/>TurnJob#hide_pii? · SUPPORT_HIDE_PII<br/><i>chooses the mode once per conversation</i>"]:::new
    L -- "detectors(), kinds<br/>(YAML in Rails)" --> Q
    Q -- "request.question<br/>= sent_question" --> A
    A -- "mcp__db__query<br/>{sql}" --> C
    L -- "personal_fields.json<br/>loadPersonalFields()" --> C
    C -- "{sql, outputs[]}" --> S
    S -- "rows + masked count<br/>+ cleaned cells" --> N
    L -- "detectors" --> N
    N -- "tool result JSON" --> A
    N -- "query event:<br/>masked_count, flagged" --> R
    A -- "answer markdown" --> U
    G -- "hide_pii?" --> Q
    G -- "SUPPORT_HIDE_PII<br/>(mcp.json, hook env)" --> C
    click L "#①-personal-fields-list" "Open card ①"
    click Q "#②-question-cleaning" "Open card ②"
    click C "#③-lookup-check" "Open card ③"
    click S "#④-stand-ins" "Open card ④"
    click N "#⑤-last-check" "Open card ⑤"
    click A "#⑥-ai-assistant" "Open card ⑥"
    click R "#⑦-lookup-record-and-alert" "Open card ⑦"
    click U "#⑧-answer-screen" "Open card ⑧"
    click G "#⑨-hide-personal-data-switch" "Open card ⑨"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Personal-fields list | `config/support_console/personal_fields.yml`, `SupportConsolePersonalFields`, `SupportConsoleCodeArchive#write_personal_fields`, machine `lib/personal_fields.js` | Classifies every column; ships detectors | Edited by developers; generated at `publish_code` | Kind / group per column; personal-looking defaults | [card ① →](#①-personal-fields-list) |
| ② | Question cleaning | `SupportConsoleQuestionCleaner`, `SupportConsoleTurnJob#run_turn` | Replaces typed personal details | Every turn, in the job | Which record each detail belongs to | [card ② →](#②-question-cleaning) |
| ③ | Lookup check | `sql_rules.js` `prepareStatement` → new `personalUse` | Refuses unsafe use; labels each output column | Every lookup (hook and data tool) | Allowed or refused; each column's treatment | [card ③ →](#③-lookup-check) |
| ④ | Stand-ins | `lib/stand_ins.js` `maskRows`, `conversationKey` | Turns personal values into codes + facts; cuts text by group | Every lookup that ran | Code, tidy code, facts | [card ④ →](#④-stand-ins) |
| ⑤ | Last check | `lib/last_check.js` `scrubRows`, `scrubText`, `knownNames` | Blanks leftovers; reports catches | Every lookup result and error | Marker per match; catch or expected | [card ⑤ →](#⑤-last-check) |
| ⑥ | AI assistant | `relay/claude_command.js`, `claude/support_brief.md`, `db-mcp/server.js` `describe_tables` | Gets the conversation key to the data tool; tells the AI the rules | Every turn | — | [card ⑥ →](#⑥-ai-assistant) |
| ⑦ | Lookup record and alert | `SupportConsoleQuery` (+`masked_count`), `SupportConsoleQueryFlaggedNotifier#message`, `SupportConsoleQueryDashboard` | Records counts; alerts catches | Per query event | Alert text by reason | [card ⑦ →](#⑦-lookup-record-and-alert) |
| ⑧ | Answer screen | `ai_chat/_question`, `AiChatItem#replacements`, `AiChatHelper` strict render, `support_console/_composer` | Notice, hidden badges, help line | On render and Turbo broadcast | — | [card ⑧ →](#⑧-answer-screen) |
| ⑨ | Hide personal data switch | `support_console/_composer` switch, `SupportConsoleController#create_turn`, `SupportConsoleTurnJob#hide_pii?`, relay `SUPPORT_HIDE_PII`, header badge | Chooses and carries the mode | First question; every turn | Hidden, visible or legacy | [card ⑨ →](#⑨-hide-personal-data-switch) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as SupportConsoleTurnJob
    participant QC as QuestionCleaner
    participant RL as Relay
    participant CC as Claude Code
    participant HK as scope_guard hook
    participant DT as db-mcp runLookup
    participant DB as Replica
    participant Q as SupportConsoleQuery
    M->>J: question (stored as typed)
    J->>QC: call(entity 18, question)
    QC-->>J: sent_question + replacements
    J-->>M: broadcast question bubble with notice
    J->>RL: POST /turns {question: sent_question, resume_id, hide_pii: true}
    RL->>CC: spawn with mcp.json (SUPPORT_PII_KEY, SUPPORT_HIDE_PII=1)
    CC->>HK: PreToolUse mcp__db__query {sql}
    HK-->>CC: exit 0 (prepareStatement ok)
    CC->>DT: query {sql}
    DT->>DT: prepareStatement → {sql, outputs}
    DT->>DB: rebuilt statement
    DB-->>DT: rows + field origins
    DT->>DT: maskRows → scrubRows
    DT-->>CC: rows with stand-ins
    DT->>RL: events.ndjson {outcome ran, masked_count 3}
    RL-->>J: query event, then result
    J->>Q: record_event!(masked_count 3)
    J-->>M: answer (badges for stand-ins)
```

### Lifecycles

A conversation's personal-data mode (stored on its first question's metadata; fixed for life):

```mermaid
stateDiagram-v2
    [*] --> Hidden: first question<br/>switch on (default)
    [*] --> Visible: first question<br/>switch off
    [*] --> Legacy: started before<br/>this release
    Hidden --> Hidden: follow-up
    Visible --> Visible: follow-up
    Legacy --> Legacy: follow-up
    Hidden --> [*]: 90-day retention
    Visible --> [*]: 90-day retention
    Legacy --> [*]: 90-day retention
```

- `Hidden`: stored — `metadata["hide_pii"] == true`.
- `Visible`: stored — `metadata["hide_pii"] == false` with `hide_pii_by_id`.
- `Legacy`: derived — no `hide_pii` key; behaves as `Visible`.

A lookup's outcome is unchanged (`ran` / `blocked` / `failed`, plus `flagged`); a catch is `ran` + `flagged`.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Support Console › question bubble | The question | + "🛡 Sent with N personal details replaced: …" when anything was replaced | Support users mapped to the client |
| Support Console › answer | Values as the AI wrote them | `‹KIND·code›` → "hidden PAN" badge | Same |
| Support Console › new conversation | Box + Ask | + switch "Hide personal data from the AI" (on) with ⓘ tooltip | Same |
| Support Console › conversation header | Client name, model | + badge "🛡 Personal data hidden" or "Personal data visible to the AI" (tooltip: who chose it / started before this option existed) | Same |
| Support Console › question box (hidden mode) | Box + Ask | + help line "Don't type personal details — paste the record's link or id instead." | Same |
| Admin › Support Console queries | Outcome, flagged, rows | + "Personal data" (hidden / visible) and "Hidden values" columns; reasons for personal-data refusals and catches | Super users |
| Notifications bell | "…read another client's rows" | + "…personal data caught in <table.column> for <client>" | Super users |

**Main journey**

```
  ┌───────────────────────────────────────────────────────────────────────┐
  │ Golden Angels                          ④ 🛡 Personal data hidden  Sonnet│
  │                         Why did Anil Mehta's PAN check fail?    Meera │
  │        ① 🛡 Sent with 1 personal detail replaced: Anil Mehta → KYC #501│
  │  ○ Looking up data                                                     │
  │  KYC [501] … same PAN ② [hidden PAN] as KYC [502] …                    │
  │───────────────────────────────────────────────────────────────────────│
  │  ③ Don't type personal details — paste the record's link or id instead│
  │  [ Ask about Golden Angels…                                   ] [Ask] │
  └───────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| 1 | asks with a name | ① the notice once cleaning is done |
| 2 | reads the answer | ② badges where a value is hidden; ids are links to open the record |
| 3 | asks again | ③ the help line under the box |
| 4 | looks at the header | ④ the conversation's mode; on a new conversation, the switch "Hide personal data from the AI" sits beside the model picker instead |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Support Console › conversation (existing `support_console/show`) | show (chat) | itself — notice styled like the existing turn-status line in `ai_chat/_answer` (`small text-muted`, one icon); the switch is a Bootstrap `form-check form-switch` beside the model picker in `_composer`; the header badge sits beside the existing client name in `_chat` | unchanged | none | the existing per-message `broadcast_replace_to`; the question bubble is re-broadcast once after cleaning; the switch is part of the existing composer form (no extra request) | none | unchanged | unchanged | switch ⓘ tooltip; help line is the box's existing `form-text`; hidden-value badge tooltip "Personal data is hidden from the AI"; header badge tooltip "chosen by …" | unchanged |
| Admin › Support Console queries (existing Administrate dashboard) | index | itself — one `Field::Boolean` and one `Field::Number` column | unchanged | none | none | none | unchanged | unchanged | column tooltip "Values shown to the AI as stand-ins" | unchanged |

- Badges use `badge bg-secondary-subtle text-secondary` (one icon: `ti ti-eye-off`).
- No new screen, no new CSS file.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Stand-ins with facts, not refusal | Troubleshooting needs equality and presence; refusal broke ~12 of 37 real lookups |
| D2 | One YAML list, generated into the release archive | One source for Rails and the machine; versioned with the schema |
| D3 | Unknown personal-looking → personal; ungrouped text → never; no release is blocked | Fail closed at run time, remind at test time |
| D4 | Conversation key derived on the machine | No new secret to store; the AI can't read it |
| D5 | Trace columns with the parse tree alone | MySQL reports a renamed column under its new name (spike 1.1), so it cannot confirm anything |
| D6 | A fixed list of safe uses | Small, testable grammar; everything else refused |
| D7 | Catches alert only outside cleaned fields | Expected blanks would drown the alert |
| D8 | Clean questions in the Rails job into record ids | CapHive knows the people; ids are queryable |
| D9 | A switch per conversation, on by default, fixed after the first question | Real values when knowingly needed; AI memory never mixes modes |
| D10 | All investor and KYC names personal | Can't reliably tell a company from a person |
| D11 | Business names stay visible | Client, fund and company names are not personal data |
| D12 | Keep DevPiiScrubber separate; a test keeps them in step | Different jobs (fake vs hide); no coupling |
| D13 | Store the mode on the first question's metadata | No column on the shared `agent_chat_sessions` table; immutable by construction |
| D14 | The machine fails closed: anything but an explicit "off" hides | A missing field or a bug can only hide more |
| D15 | Hidden questions go to their own relay address | A machine on an older release answers 404 instead of running them visible |
| D16 | Number patterns only in free text | Amounts arrive as text, and payment references look like account numbers |
| D17 | Names beside record links, on the support user's screen | Lists of people stay readable; the AI never gets the names |

#### D1. Stand-ins with facts, not refusal

- **Problem:** the AI must not see personal values, but 12 of 37 real lookups used a name or PAN as a
  label and 2–3 hunted duplicate KYCs by PAN.
- **Decision:** return [stand-ins and facts](#stand-in-and-facts) in place of values (④).
- **Why:**
  - equality, presence, length and format answer most troubleshooting questions;
  - lookups keep their shape, so the AI's habits still work;
  - refusal would force the AI into id-only lookups and more retries.
- **Not chosen:** refuse any lookup returning a personal field — simpler, but loses duplicate hunts and labels.
- **Where:** `stand_ins.js`, `sql_rules.js` outputs, `support_brief.md`.

#### D2. One YAML list, generated into the release archive

- **Problem:** Rails (②) and the machine (③④⑤) need the same kinds and detectors.
- **Decision:** `config/support_console/personal_fields.yml` is the only hand-edited source.
  `SupportConsoleCodeArchive` resolves it against `db/schema.rb` into `personal_fields.json` in the archive,
  as it does `tables_with_entity_id.json` and `join_map.json`.
- **Why:**
  - the list ships with the schema it describes;
  - the machine needs no YAML parser and no Rails;
  - detectors are written once, in a regex subset both Ruby and JavaScript read the same way.
- **Not chosen:** a DB table with entity overrides — fields are a property of the code, not of a client.
- **Where:** `personal_fields.yml`, `SupportConsolePersonalFields`, `SupportConsoleCodeArchive`, `lib/personal_fields.js`.

#### D3. Unknown personal-looking → personal; ungrouped text → never; no release is blocked

- **Problem:** a release adds `investors.nominee_name` or a `notes` text column nobody classified.
- **Decision:** at publish, a column not in the list whose name matches the list's name pattern is written
  as personal (kind `name` unless the pattern says otherwise); a text/json column in no group is written
  as `never`. The machine's node test `personal_fields.test.js` fails while any such column exists.
- **Why:**
  - the run-time default is the safe one;
  - a failing test reminds the developer without blocking a deploy;
  - a deploy blocked by a classification would be worse for support.
- **Not chosen:** fail `publish_code` — couples deploys to a data-protection review.
- **Where:** `SupportConsoleCodeArchive#write_personal_fields`, `test/personal_fields.test.js`.

#### D4. Conversation key derived on the machine

- **Problem:** codes must match within a conversation, differ across conversations, and be unguessable.
- **Decision:** the relay derives `HMAC-SHA256(relay secret, "pii:" + session_key)` per turn and passes it
  to the data tool as `SUPPORT_PII_KEY` in `mcp.json` (never to Claude's environment, per `PASS_ENV`).
- **Why:**
  - nothing new to store, rotate or send from Rails;
  - the per-turn folder holding `mcp.json` is already denied to Claude's Read tool (X22 of the console).
- **Not chosen:** a key stored per conversation in Rails — a new secret column and a new request field.
- **Where:** `relay/server.js` `postTurn`, `claude_command.js` `buildClaudeRun`, `stand_ins.js`.

#### D5. Trace columns with the parse tree alone

- **Problem:** `SELECT x.e FROM (SELECT primary_email AS e …) x` returns an email under another name.
- **Decision:** `personal_use.js` gives every expression a treatment, through aliases, derived tables, CTEs and
  UNION arms; a column nothing returns is refused "unreadable".
- **Why:** it runs on the very tree that executes (the tenant-scope rebuild).
- **Not chosen:** MySQL's column origin as a second source — the spike showed it reports the new name (`e`), not `primary_email`.
- **Where:** `personal_use.js`, called by `prepareStatement`.

#### D6. A fixed list of safe uses

- **Problem:** a value can be pieced together with `LIKE`, `SUBSTRING`, `ORDER BY` or `= 'guess'`.
- **Decision:** the [safe use](#safe-use) table is the whole grammar; anything else naming a personal
  field is refused with one of four reasons.
- **Why:** an allow-list of shapes is testable; a deny-list of tricks never ends.
- **Not chosen:** allow `= 'literal'` — the AI could confirm guesses one at a time.
- **Where:** `sql_rules.js` `personalUse`.

#### D7. Catches alert only outside cleaned fields

- **Problem:** cleaned fields (error text) will often contain names; alerting on each would bury real gaps.
- **Decision:** a marker in a `cleaned` field is counted, not flagged; a marker anywhere else is a
  [catch](#catch): flagged + bell.
- **Why:** an alert must mean "fix the list".
- **Not chosen:** alert on every marker — noise.
- **Where:** `last_check.js`, `SupportConsoleQueryFlaggedNotifier`.

#### D8. Clean questions in the Rails job into record ids

- **Problem:** "Anil Mehta" in a question reaches the AI before any lookup.
- **Decision:** `SupportConsoleQuestionCleaner` in `SupportConsoleTurnJob` swaps details for record ids
  (or markers), stores `sent_question` and `replacements` on the user message, and sends `sent_question`.
- **Why:**
  - CapHive's own database (decrypted, primary) knows which record a name or PAN belongs to;
  - an id is something the AI can query; a stand-in from the question would match nothing;
  - the job is already the place that builds the request; the web request stays fast.
- **Not chosen:** clean on the machine — it would need the client's names before the AI starts and
  could not show the user a notice before the answer.
- **Where:** `SupportConsoleQuestionCleaner`, `SupportConsoleTurnJob#run_turn`, `#question`.

#### D9. A switch per conversation, on by default, fixed after the first question

- **Problem:** some troubleshooting needs the real value (a misspelt name in an import), but by default the
  AI should never see personal data.
- **Decision:** a [Hide personal data switch](#hide-personal-data-switch) on new conversations, on by
  default; any support user may switch it off; the choice is fixed with the first question.
- **Why:**
  - the AI re-reads its memory of the conversation on every follow-up, so a per-question switch would
    re-send values seen while off;
  - visible mode is today's code path, so it needs no new behaviour and no purge of old AI memory —
    conversations from before the change simply run as visible (legacy);
  - the mode is recorded on every lookup, so super users can see how often it is used.
- **Not chosen:** always on with no switch (loses the misspelling cases); a per-question switch (protects
  nothing, see above); a super-user-only switch (the user chose any support user).
- **Where:** `_composer`, `SupportConsoleController#create_turn`, `SupportConsoleTurnJob#hide_pii?`, relay, `db.js`.

#### D10. All investor and KYC names personal

- **Problem:** "Orchid Holdings LLC" is a company; "Anil Mehta" is a person; both are `investor_name`.
- **Decision:** every investor, KYC, commitment and investor-access name is kind `name`.
- **Why:** `kyc_type` is not set everywhere and investors carry no reliable flag; a wrong guess leaks.
- **Not chosen:** show non-individual names — saves a click, risks a leak.
- **Where:** `personal_fields.yml`.

#### D11. Business names stay visible

- **Problem:** the client brief lists the client and its funds; answers name portfolio companies.
- **Decision:** `entities.name`, `funds.name`, `portfolio_companies`/`investments` names are not personal.
  The known-names net still blanks an entity name that equals a client investor's name.
- **Why:** they are business data the support user needs, not personal data.
- **Not chosen:** mask them — answers become unreadable for no privacy gain.
- **Where:** `personal_fields.yml`, `SupportConsoleClientBrief` (unchanged).

#### D12. Keep DevPiiScrubber separate; a test keeps them in step

- **Problem:** `DevPiiScrubber::COLUMNS` already lists identity numbers and replies for dev copies.
- **Decision:** seed the list from it; a Cucumber-run node test checks every `DevPiiScrubber` column is
  personal or `never` in the list.
- **Why:** the scrubber fakes values in place; the console hides them in transit — one list per job,
  one test tying them.
- **Not chosen:** make the scrubber read the YAML — couples two unrelated tasks for one shared fact.
- **Where:** `test/personal_fields.test.js`, `features/support_console/no_pii_rollout.feature`.

#### D13. Store the mode on the first question's metadata

- **Problem:** the mode belongs to the conversation, but `agent_chat_sessions` is shared by every AI chat.
- **Decision:** `create_turn` writes `hide_pii` (and `hide_pii_by_id` when off) into the first user
  message's `metadata`; the job reads it from the session's first user message.
- **Why:** no schema change to a shared table; the first message is never edited, so the mode can't change.
- **Not chosen:** a `hide_pii` column on `agent_chat_sessions` — an existing shared model change for one feature.
- **Where:** `SupportConsoleController#create_turn`, `SupportConsoleTurnJob#hide_pii?`, `support_console/_chat`.

#### D14. The machine fails closed

- **Problem:** an older Rails, a malformed request or a bug could omit the choice.
- **Decision:** the relay writes `SUPPORT_HIDE_PII=0` only for an explicit `hide_pii: false`; the data tool and
  hook treat any other value as hidden.
- **Why:** the safe default must win when anything is missing.
- **Not chosen:** default to visible when missing — would silently send values on a bug.
- **Where:** `relay/server.js`, `claude_command.js`, `db.js`, `scope_guard.js`.

#### D15. Hidden questions go to their own relay address

- **Problem:** Rails deploys before the support machine updates; an old machine would ignore `hide_pii` and run the
  question with personal data visible while the header says "hidden".
- **Decision:** `SupportConsoleRelayClient` posts hidden questions to `/turns/hidden`; an old relay answers 404, which
  shows as "unavailable".
- **Why:** the refusal is part of the request itself, so there is no check to race or forget.
- **Not chosen:** asking `/health` first for a capability — two requests, and the machine can change between them.
- **Where:** `support_console_relay_client.rb`, `relay/server.js`.

#### D16. Number patterns only in free text

- **Problem:** `1000000000.0000` and "NEFT 987654321012" match a bank or Aadhaar pattern.
- **Decision:** phone, bank, SSN, EIN and plain Aadhaar patterns run only in `cleaned` text, error messages and
  questions; a value that is only a number is never changed.
- **Why:** figures are what troubleshooting needs; false alerts would hide real gaps.
- **Not chosen:** every pattern everywhere — one in ten 12-digit references passes Aadhaar's check digit.
- **Where:** `personal_fields.yml` `detectors`, `last_check.js`.

#### D17. Names beside record links, on the support user's screen

- **Problem:** "which investors haven't paid?" would return 30 bare ids.
- **Decision:** when a hidden answer completes, `SupportConsoleRecordNames` looks up the linked records' names (one query
  per kind of record, this client only) and stores them with the answer; `AiChatHelper` shows them after each link.
- **Why:** the support user may see them; the AI is never sent them.
- **Not chosen:** swapping stand-ins back to values — needs a stored table of codes.
- **Where:** `support_console_record_names.rb`, `AiChatHelper#name_record_links`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | A stand-in is one short text, not an object of facts | Token cost over 200 rows |
| 2 | Column origin from MySQL dropped (D5) | Spike 1.1 |
| 3 | `SELECT *` runs, with stand-ins and `‹HIDDEN›`, instead of being refused | Fewer retries, nothing revealed |
| 4 | Comparing ignoring case, and whole names joined, are allowed | Both are everyday troubleshooting, and neither reveals anything |
| 5 | A personal column may not share a UNION column with anything else | A typed guess would get the same code when right |
| 6 | The list names columns for every table, with exceptions, instead of each table's columns | 454 text and json columns; a text column in no group is simply never shown |
| 7 | Credential columns (passwords, tokens, secrets) are never shown | Found while classifying: `users.encrypted_password` was readable |
| 8 | `folio_id`, `full_path`, `bank_name`, `bank_branch` joined the safe group | False alerts on a real client's data |
| 9 | Emails and PANs written in the published code are replaced by placeholders | Review: the AI reads the code too |
| 10 | The steps show the assistant's reasoning, its remarks and what each lookup reads | First local try: long silences, and steps that all said "Looking up data" |
| 11 | Local mode keeps the code outside `tmp/support_console` | Claude may read nothing in the folder that holds the database password, so it could not read the code |

**FAQ**

| Question | Answer |
|---|---|
| Why is ② in Rails but ③④⑤ on the machine? | ③④⑤ must sit between the database and the AI, which is the data tool. ② must run before the question leaves CapHive. |
| Can the AI ask the data tool to unmask? | No tool exists for it, the key is not in its environment, and HMAC codes can't be reversed. |
| What if the relay secret rotates mid-conversation? | Codes change from the next turn; earlier answers' codes no longer match. Acceptable: rotations are rare and the AI re-queries. |
| Does masking change row counts or totals? | No. Only cell values change. |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Personal-fields list

The hand-edited YAML and the JSON the release ships. New to the terms? Read [Key concepts](#key-concepts) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `config/support_console/personal_fields.yml` | `db/schema.rb` (columns and types), `DevPiiScrubber::COLUMNS` (in the test) | `personal_fields.json` in the archive; `SupportConsolePersonalFields` in Rails |

**Sections of the YAML**

| Section | Holds | Example entry |
|---|---|---|
| `personal` | table → column → kind | `investor_kycs: {full_name: name, PAN: pan, bank_account_number: bank, ifsc_code: ifsc, address: address, birth_date: dob}` |
| `text` | `safe` / `cleaned` lists of `table.column` | `cleaned: [import_uploads.error_text, capital_remittance_payments.notes]` |
| `string_text` | varchar columns treated as text (free-typed) | `capital_remittance_payments.reference_no` (after the walkthrough's catch) |
| `reply_keys` | `table.column` → readable keys | `investor_kycs.pan_verification_response: [status, message, code]` |
| `custom_field_key_pattern` | keys whose values are hidden | `name|pan|aadhaar|passport|email|phone|mobile|address|dob|birth|father|mother|spouse|nominee|bank|account|ifsc` |
| `personal_name_pattern` | column names treated as personal when unlisted | same words as a column-name regex |
| `detectors` | kind → pattern | `pan: \b[A-Z]{5}[0-9]{4}[A-Z]\b` (case-insensitive) |

**Generation at publish**

```mermaid
flowchart LR
    Y["personal_fields.yml"] --> G{"for every column<br/>in schema.rb"}
    S["db/schema.rb"] --> G
    G -- "in personal" --> P["personal: kind"]
    G -- "name matches<br/>pattern" --> P2["personal: guessed<br/>+ unlisted"]
    G -- "text/json or<br/>string_text" --> T{"in a group?"}
    T -- "yes" --> TG["text: safe / cleaned"]
    T -- "no" --> TN["text: never<br/>+ unlisted"]
    G -- "otherwise" --> PL["plain (omitted)"]
    P & P2 & TG & TN --> J["personal_fields.json<br/>{columns, reply_keys,<br/>detectors, unlisted}"]
```

- Plain columns are omitted from the JSON: anything absent is plain.
- `unlisted` is written into the JSON so the machine check and the node test can show it.
- The first version is seeded from the 116 candidate columns in 48 tables found by the name scan,
  `DevPiiScrubber::COLUMNS`, and every text/json column, then hand-reviewed (false positives such as
  `pan_verified`, `email_enabled`, `will_receive_email` become plain).

**Machine side:** `lib/personal_fields.js` `loadPersonalFields(codeDir)`; a missing or unreadable file
makes every lookup refused "personal-fields list missing" (fail closed, like the link list).

**Worked examples:** [business-rules § 1](business-rules.md#1-personal-fields-list--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Why YAML in `config/support_console/`? | It is excluded from the code archive (deploy config lives there), so only the resolved JSON ships — no hand-edited copy on the machine. |
| What about a column renamed in a migration? | It is unlisted under its new name → personal-looking or `never` → the node test fails until the YAML follows. |
| Who reviews changes to the list? | It is code: reviewed in the pull request like the tenant-scope link rules. |

### ② Question cleaning

Rewrites the question in the turn job before it is sent. New to it? Read [Question cleaning](#question-cleaning) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `SupportConsoleQuestionCleaner.call(entity, text)` | detectors and kinds (`SupportConsolePersonalFields`); the client's investors, KYCs, investor accesses, users | `Result(text, replacements)`; user message `metadata["sent_question"]`, `["replacements"]` |

**How a detail is matched**

```mermaid
flowchart TD
    T["question text"] --> D["run detectors<br/>(email, pan, phone,<br/>aadhaar, bank, ifsc)"]
    T --> N["word windows 2–5<br/>normalised"]
    D --> LK["one grouped lookup per kind<br/>(emails, PANs, phones, banks)"]
    N --> NM["known-names hash<br/>(one load)"]
    LK --> R{"records found?"}
    NM --> R
    R -- "one" --> ID["Type #id"]
    R -- "several" --> ONE["one of Type #a, #b<br/>(max 5)"]
    R -- "none, detector hit" --> MK["‹KIND›"]
    R -- "none, name window" --> KEEP["unchanged"]
```

- Names: `investors.investor_name`, `investor_kycs.full_name`, `investor_kycs.investor_name`,
  `investor_accesses.first_name + last_name`, `users.first_name + last_name` for `entity_id = 18`,
  loaded with `distinct.pluck` into one Hash `normalised name → [[type, id]]`. Only names of two or more
  words, 5+ characters, are matched (single first names would replace common words).
- Detected values are looked up with one `where(column: values)` per kind — no per-value query:
  emails and phones in `users` and `investor_accesses`; PAN in `investor_kycs.PAN` and `investors.pan`;
  bank numbers in `investor_kycs.bank_account_number` (all `entity_id = 18`).
- A KYC and its own investor matching the same name or PAN count as **one** match, the KYC (the AI reaches
  the investor through `investor_kycs.investor_id`).
- Longest window wins; overlapping matches are not replaced twice.
- Order inside the job: clean → store metadata → broadcast the question bubble → post the turn.

| Responsibility | Queue | Retries | Idempotency | Transaction |
|---|---|---|---|---|
| clean + store + broadcast | `support_console` (the turn job's) | none (`retry: 0`, as today) | a turn is claimed once (`claim_turn`) | one `update!` of the user message metadata |

**Worked examples:** [business-rules § 6](business-rules.md#6-question-cleaning--phase-2).

**FAQ**

| Question | Answer |
|---|---|
| Why not ask the AI to clean the question? | That sends the question to the AI. |
| What if a name is also a common phrase? | Two-word minimum and the client's own names only; a false match replaces it with a record id, which the user sees in the notice. |
| Is the original question still stored? | Yes, in `content`, as today; the AI gets `sent_question`. |
| What about an email in a follow-up quoting an old answer? | Every question is cleaned, follow-ups included. |

### ③ Lookup check

Extends `prepareStatement` with personal-field rules and returns each output column's treatment. New
to it? Read [Safe use](#safe-use) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `personalUse(ast, fields)` inside `prepareStatement` | the checked, rebuilt tree; `personal_fields.json` | `{sql, scopeColumns, outputs}` or `{reason}` |

**Decision flow per column reference**

```mermaid
flowchart TD
    R["column reference"] --> K{"personal or text<br/>(per the list)?"}
    K -- "no" --> OK["allowed"]
    K -- "text: never" --> X1["refuse: text field<br/>not readable"]
    K -- "yes" --> W{"where is it?"}
    W -- "output, bare<br/>or ANY_VALUE" --> O["output: kind or group"]
    W -- "COUNT / COUNT<br/>DISTINCT" --> OK
    W -- "condition in the<br/>safe-use table" --> OK
    W -- "ORDER BY" --> X2["refuse: personal<br/>field used to sort"]
    W -- "inside a function<br/>or operator" --> X3["refuse: personal<br/>field transformed"]
    W -- "other condition" --> X4["refuse: personal<br/>field used to search"]
```

- **Tracing:** each output column maps to its base `table.column` set through aliases, derived tables,
  CTEs and UNION arms (UNION: the strictest arm wins). Untraceable → refuse "unreadable".
- **`*`:** expanded only for tables with no personal or text field; otherwise refuse "list the columns you need".
- **JSON:** `JSON_EXTRACT(col, '$.key')` / `->` / `->>` allowed when `col` has `reply_keys` containing `key`,
  or `col` is `json_fields` and `key` does not match `custom_field_key_pattern`; output group `cleaned`.
  `JSON_KEYS(col)` is always allowed. Any other use of a JSON column → "text field not readable".
- The hook (`scope_guard.js`) runs the same function, so a refusal reaches the AI before the data tool.
- New help texts in the hook's table: one line per reason, e.g. "Compare it with another field, check it
  for blank, count it, or look the record up by id."

**Worked examples:** [business-rules § 2](business-rules.md#2-lookup-check--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Why refuse `= 'ABCPM1234K'` if the AI can't know the value? | It could if a value slipped into a question; and repeated guesses would confirm a value. |
| Does this slow the check? | One more walk of a tree already parsed twice; microseconds. |
| What if `node-sql-parser` can't express a shape? | It is refused "unreadable", as today. |

### ④ Stand-ins

Turns each personal cell into a stand-in with facts and routes text by group. New to it? Read
[Stand-in and facts](#stand-in-and-facts) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `maskRows(rows, fields, outputs, key)`, `conversationKey()` | rows, MySQL field origins, `outputs` from ③, `SUPPORT_PII_KEY` | masked rows, `masked_count`, the list of cleaned cells for ⑤ |

```mermaid
flowchart LR
    C["cell"] --> T{"treatment<br/>(③ outputs ∨<br/>MySQL origin)"}
    T -- "personal kind" --> S["‹KIND·code›<br/>+ facts"]
    T -- "text: cleaned" --> CL["to ⑤ as<br/>expected"]
    T -- "text: safe" --> SF["as stored<br/>(still to ⑤)"]
    T -- "plain" --> P["as stored<br/>(strings to ⑤)"]
```

- code = first 8 hex of `HMAC-SHA256(key, kind + ":" + value)`; tidy = same over the tidied value.
- If ③'s outputs and MySQL's origin disagree, the stricter treatment wins (personal > cleaned > safe > plain).
- The hidden `__scope_*` columns are removed first (unchanged `withoutScope`).
- `masked_count` = number of non-null personal cells masked.

**Worked examples:** [business-rules § 3](business-rules.md#3-stand-ins-and-text-groups--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Why 8 hex characters? | 4 billion codes: no practical collision across ~10,000 values; short enough for answers. |
| Why give length for names? | It helps spot a truncated or blank-padded value; it doesn't identify anyone. |
| Why are `MIN`/`MAX` refused? | The larger of two values says which comes first; repeated, that sorts the column. `ANY_VALUE` gives one value per group instead. |

### ⑤ Last check

Scans every string going to the AI. New to it? Read [Catch](#catch) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| `scrubRows`, `scrubText`, `knownNames(conn, entityId)` | rows from ④, detectors, the client's names, MySQL error messages | blanked rows; `catches` (`table.column` list); blanked error text |

```mermaid
sequenceDiagram
    participant DT as runLookup
    participant LC as last_check
    participant DB as Replica
    DT->>LC: scrubRows(rows, outputs)
    LC->>DB: knownNames (first use in this turn only)
    DB-->>LC: ≤ 50,000 distinct names
    LC->>LC: detectors + name windows on every string
    LC-->>DT: rows with ‹KIND› markers, catches [capital_remittance_payments.reference_no]
    DT->>DT: event {flagged: true, reason: "personal data caught: …"}
```

- Known names: one `UNION` statement over the client's name sources (KYC full and investor names,
  investor names, investor-access and user full names, commitment investor names), run on its own
  session settings (`sql_select_limit` raised for that statement only, 30 s limit kept), cached for the
  turn's process. Capped at 50,000; above the cap the newest are kept and the machine log notes it.
- Every string cell is scanned, including plain and safe columns; numbers and dates are not.
- Error messages from MySQL go through `scrubText` before reaching the AI or the events file.
- Catch rule: a marker in a cell whose column is not `cleaned`.

**Worked examples:** [business-rules § 4](business-rules.md#4-last-check--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Why scan safe columns too? | "Safe" is a judgement; the net costs little and finds wrong judgements. |
| Won't the phone detector hit amounts? | Money arrives as numbers, not strings; the detector needs 10 digits with an optional `+91`/`0` prefix and separators, and skips values in numeric columns. |
| Why not use the known names in ③ to refuse? | Names are values, not fields — only ⑤ sees values. |

### ⑥ AI assistant

The existing headless Claude Code run, given the key and the rules.

| Owns | Reads / receives | Produces |
|---|---|---|
| `buildClaudeRun` (adds `SUPPORT_PII_KEY` to `dbEnv`), `support_brief.md` section "Personal data", `describe_tables` (adds `personal` / `text` per column) | `sent_question`, brief, tool results | answer markdown with ids and stand-ins |

- The brief tells the AI: stand-ins and facts mean; never guess a value; link record ids; the four
  refusal reasons and what to do; quote a stand-in as written.
- `describe_tables` labels columns so the AI picks safe shapes first time.
- `PASS_ENV` is unchanged: the key reaches only the data tool via `mcp.json`.

**Worked examples:** [business-rules § 3](business-rules.md#3-stand-ins-and-text-groups--phase-1): E29, E31.

**FAQ**

| Question | Answer |
|---|---|
| Could a prompt in client data make the AI read `mcp.json`? | Its folder is denied to Read (existing X22 rule), and values in client data are now masked anyway. |
| Does the brief change cost tokens? | About 25 lines once per turn. |

### ⑦ Lookup record and alert

Records the hidden-value count and alerts catches.

| Owns | Reads / receives | Produces |
|---|---|---|
| `support_console_queries.masked_count`, `SupportConsoleQueryFlaggedNotifier#message` by reason | query events with `masked_count`, `flagged`, `reason` | the record, the bell alert, the dashboard column |

- `record_event!` stores `masked_count` (default 0 for older events).
- The notifier's message: reason starting `personal data caught` → "Support Console lookup flagged: personal
  data caught in <field> for <client>"; otherwise the existing text.
- Progress lines are unchanged: they come from the AI's tool calls, before any result exists.

**Worked examples:** [business-rules § 5](business-rules.md#5-lookup-record-and-alert--phase-1).

**FAQ**

| Question | Answer |
|---|---|
| Why not a separate notifier? | Same recipients, channel and screen; only the sentence differs. |
| Is the SQL text itself personal? | After ② and ③ it holds no personal literal (`= 'value'` on personal fields is refused). |

### ⑧ Answer screen

The existing console screen, three small additions. Copies: itself (see Screen standards).

| Owns | Reads / receives | Produces |
|---|---|---|
| `AiChatItem#replacements`, notice in `ai_chat/_question`, stand-in badge in `AiChatHelper` strict mode, help line in `support_console/_composer` | user message metadata, answer markdown | HTML |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| (none new) | — | the turn job re-broadcasts the question bubble after cleaning | existing Turbo stream |

- Badges are added after sanitising, like the existing layout classes, so an answer can't fake one.
- The notice is plain text from metadata, escaped.
- `ai_chat/_question` is shared with other chat screens; the notice renders only when `replacements` exist.

**Worked examples:** [business-rules § 7](business-rules.md#7-answer-screen--phase-2).

**FAQ**

| Question | Answer |
|---|---|
| Why hide the code in the badge? | It means nothing to a person and invites copying it into questions. |
| Do other chat screens change? | No: no `replacements`, no stand-ins. |

### ⑨ Hide personal data switch

The per-conversation choice, and how it reaches every other box. New to it? Read
[Hide personal data switch](#hide-personal-data-switch) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| the switch in `support_console/_composer` (new conversations only), `SupportConsoleController#create_turn` reading `params[:hide_pii]` for the first question only, `SupportConsoleTurnJob#hide_pii?`, the request field `hide_pii`, the relay's `SUPPORT_HIDE_PII`, the header badge | the conversation's first user message metadata | `metadata["hide_pii"]`, `["hide_pii_by_id"]` on the first question; `hide_pii` on each query event and record |

```mermaid
flowchart TD
    Q["create_turn"] --> N{"new conversation?"}
    N -- "yes" --> P{"params[:hide_pii]<br/>== '0'?"}
    P -- "yes" --> OFF["first message:<br/>hide_pii false,<br/>hide_pii_by_id"]
    P -- "no" --> ON["first message:<br/>hide_pii true"]
    N -- "no" --> IG["param ignored"]
    OFF & ON & IG --> J["turn job reads the<br/>first message"]
    J --> K{"hide_pii key?"}
    K -- "true" --> R1["clean question;<br/>request hide_pii: true"]
    K -- "false" --> R0["no cleaning;<br/>request hide_pii: false"]
    K -- "absent (pre-release)" --> R0
    R1 & R0 --> M{"relay: hide_pii<br/>=== false?"}
    M -- "yes" --> E0["SUPPORT_HIDE_PII=0<br/>today's path"]
    M -- "no / missing" --> E1["SUPPORT_HIDE_PII=1<br/>③④⑤ on"]
```

- **Fixed by construction:** the choice lives on the conversation's first user message, which is never
  edited; follow-ups never write it, and `create_turn` ignores the parameter when a `session_id` is given.
- **Fail closed on the machine:** the relay writes `0` only for an explicit `false`; the data tool and
  the hook treat anything other than `"0"` as hidden.
- **Off path:** `prepareStatement` runs with personal rules disabled (tenant-scope rules unchanged), and
  `runLookup` skips ④ and ⑤; the event carries `hide_pii: false`, `masked_count: 0`.
- **Brief:** the "Personal data" section is appended by the relay only when hidden (kept in its own file,
  `claude/personal_data_brief.md`), so a visible conversation gets today's brief.
- **Resume:** unchanged. Each conversation keeps one mode for life, so its AI memory never mixes modes.
- **Header badge:** "🛡 Personal data hidden" (`bg-success-subtle text-success`) or "Personal data visible to
  the AI" (`bg-secondary-subtle text-secondary`), tooltip "chosen by <name>" or "started before this
  option existed".

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `POST /support_console/:entity_id/turns` (existing) | `create_turn` | reads `hide_pii` only when starting a conversation | existing redirect |

**Worked examples:** [business-rules § 8](business-rules.md#8-hide-personal-data-switch--phase-2).

**FAQ**

| Question | Answer |
|---|---|
| Why on the first message, not a column on the conversation? | `agent_chat_sessions` is shared by every AI chat; the first question already belongs only to the console and is never edited. |
| Why not let the user switch it on half-way? | The AI re-reads its memory on each follow-up, so values seen while off would be re-sent anyway. |
| What if the switch is tampered with on a follow-up? | The parameter is ignored once the conversation exists (E56). |
| What if Rails forgets to send the field? | The machine hides (E59). |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Rails_support_console {
        class SupportConsolePersonalFields {
            <<Service>>
            +self.config() Hash
            +self.detectors() Hash
            +self.kind(table, column) Symbol
        }
        class SupportConsoleQuestionCleaner {
            <<Service>>
            +self.call(entity, text) Result
        }
        class SupportConsoleTurnJob {
            <<Job>>
            +perform(assistant_message_id)
            -run_turn()
            -hide_pii?() Boolean
        }
        class SupportConsoleController {
            <<Controller>>
            +create_turn()
        }
        class SupportConsoleQuery {
            <<Model>>
            +masked_count Integer
            +self.record_event(event, message, code_rev, user)
        }
        class SupportConsoleQueryFlaggedNotifier {
            <<Notifier>>
            +message() String
        }
        class SupportConsoleCodeArchive {
            <<Service>>
            +self.write_personal_fields(dest, schema)
        }
    }
    namespace Rails_ai_chat {
        class AiChatItem {
            <<Value>>
            +replacements() Array
        }
        class AiChatHelper {
            <<Helper>>
            +render_answer(item, mode)
        }
    }
    namespace Machine {
        class personal_fields_js {
            <<Module>>
            +loadPersonalFields(codeDir)
        }
        class sql_rules_js {
            <<Module>>
            +prepareStatement(sql, entityId, tables, db, joinMap, fields)
            +personalUse(ast, fields)
        }
        class stand_ins_js {
            <<Module>>
            +conversationKey()
            +maskRows(rows, fieldMeta, outputs, key)
        }
        class last_check_js {
            <<Module>>
            +knownNames(conn, entityId)
            +scrubRows(rows, outputs, names, detectors)
            +scrubText(text, names, detectors)
        }
        class relay_server_js {
            <<Module>>
            +piiKey(sessionKey)
            +hidePiiEnv(turn)
        }
    }
    SupportConsoleController --> SupportConsoleTurnJob
    SupportConsoleTurnJob --> SupportConsoleQuestionCleaner
    SupportConsoleQuestionCleaner --> SupportConsolePersonalFields
    SupportConsoleCodeArchive --> SupportConsolePersonalFields
    SupportConsoleTurnJob --> SupportConsoleQuery
    SupportConsoleQuery --> SupportConsoleQueryFlaggedNotifier
    sql_rules_js --> personal_fields_js
    stand_ins_js --> personal_fields_js
    last_check_js --> personal_fields_js
```

### Data model and schema changes

```mermaid
erDiagram
    support_console_queries {
        bigint id PK
        bigint user_id FK
        bigint entity_id FK
        string outcome "ran | blocked | failed"
        boolean flagged
        string reason
        integer row_count
        integer masked_count "NEW, default 0, not null"
        boolean hide_pii "NEW, default false, not null"
    }
    agent_chat_messages {
        bigint id PK
        json metadata "NEW keys: hide_pii, hide_pii_by_id (first question), sent_question, replacements"
    }
```

**Indexes:** none new.

**Schema changes**

**`support_console_queries`** (changed): the record must show how much personal data each lookup hid.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `masked_count` | Added: integer, not null, default 0 | Super users can see which lookups touched personal data and how much |
| `hide_pii` | Added: boolean, not null, default false | Super users can see which lookups ran with personal data visible. The new machine always states the mode; an event without it comes from an older machine that hid nothing, so `false` is the true value and existing rows need no backfill |

**Changes to existing models:**
- `SupportConsoleQuery.record_event!` reads `event["masked_count"]` — the console's own audit model
  (flagged for approval per the "ask before changing existing models" rule; no other model changes).
- `agent_chat_messages.metadata` gains keys (`hide_pii`, `hide_pii_by_id` on the first question;
  `sent_question`, `replacements` on each question); no column change.
- `SupportConsoleController#create_turn` reads one more parameter when starting a conversation.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `SupportConsolePersonalFields.detectors`, `.kind` (YAML loaded once per process) | Rails reads the YAML; never the JSON |
| ② → ⑥ | relay request `question` = `sent_question` | Raw question never leaves Rails |
| ⑥ → ③ | `mcp__db__query {sql}` (hook and data tool) | Unchanged contract |
| ① → ③ | `personal_fields.json` `{columns: {table: {column: "personal:pan" \| "text:cleaned" …}}, reply_keys, detectors, patterns, unlisted}` | Missing → refuse every lookup |
| ③ → ④ | `{sql, scopeColumns, outputs: [{name, treatment, kind, source}]}` | One output per result column, in order |
| ④ → ⑤ | `{rows, maskedCount, cleanedColumns}` | ④ never sends raw personal values on |
| ① → ⑤ | `detectors` from the same JSON | — |
| ⑤ → ⑥ | tool result `{columns, rows, total_rows, truncated, lag_seconds, duration_ms}` (cells may be stand-in objects or contain markers) | Shape unchanged except cell values |
| ⑤ → ⑦ | events.ndjson `query` event + `masked_count`, `flagged`, `reason` | Relay forwards; Rails records |
| ⑥ → ⑧ | answer markdown | Rails sanitises, then adds badges |
| ⑨ → ② | `SupportConsoleTurnJob#hide_pii?` from the first question's metadata | Absent = legacy = visible |
| ⑨ → ③④⑤ | request `hide_pii` → relay `SUPPORT_HIDE_PII` in `mcp.json` db env and the hook env | Only an explicit `false` gives `0`; anything else hides |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "Support Console lookup flagged: personal data caught in <field> for <client>" (new message of `SupportConsoleQueryFlaggedNotifier`) | a query event with `flagged` and reason `personal data caught: …` | CapHive super users (the existing notifier's recipients) | in-app bell only | No — internal alert | On, always | Yes: the record's unique `(agent_chat_message_id, event_seq)` makes a re-read event a no-op, so no second alert |
| Existing "…read another client's rows" | unchanged | unchanged | unchanged | No | On | Unchanged |

- **Investors / LPs:** nothing is sent; the console is internal and investors never see it.
- **Fund users (the client's staff):** nothing is sent; catches are CapHive's own data-protection matter.
- **Support users:** no notification — they see the notice, badges and help line in the screen.

### Cross-cutting concerns

#### Transactions and queries

- ② one `update!` of the user message's metadata; no multi-table write.
- ⑦ one `create!` per event (existing); `masked_count` added to the same insert.
- Reads in ② are grouped plucks/wheres (see the query budget); none inside loops.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| `personal_fields.json` missing on the machine | Support user sees refusals; machine check ✗ | screen + `machine_check` | fail closed; fix by `publish_code` |
| ② raises (e.g. bad YAML) | Developers | `ErrorReport.notify` (existing in the job) | the turn fails with the "unavailable" message; the question is **not** sent uncleaned |
| Known-names load fails or times out | — | machine log | ⑤ still runs detectors; the lookup is refused "names unavailable" so no unchecked names pass |
| Catch | Super users | bell (Noticed) | see Notifications |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New Rails code in `app/packs/ai/support_console`; uses `ai_chat` through its existing helper/item API | `AiChatHelper`, `AiChatItem` | ②⑦⑧ |
| 2 | Thin controllers, skinny models | No controller change; cleaning is a service with `.call`; the model gains one column | `SupportConsoleClientBrief.call` | ②⑦ |
| 3 | Single responsibility, deep modules | One module per machine box (`personal_fields`, `stand_ins`, `last_check`), each a small API | `sql_rules.js`, `tables.js` | ①③④⑤ |
| 4 | Reuse before you add | `prepareStatement`, `withoutScope`, archive generation, events file, flagged notifier | tenant-scope boxes | ③④⑦ |
| 5 | Configuration as data | The list is data (YAML → JSON); not entity-overridable because fields are a property of the code | `join_map.json` | ① |
| 6 | Explicit state machines | Not needed — the mode is set once and never transitions; drawn in Lifecycles | — | ⑨ |
| 7 | Append-only audit records | `SupportConsoleQuery` stays read-only after create | `SupportConsoleQuery#readonly?` | ⑦ |
| 8 | Background work | Cleaning runs in `SupportConsoleTurnJob`; machine work is per turn | existing turn job | ② |
| 9 | Notifications | Existing Noticed notifier, new sentence | `SupportConsoleQueryFlaggedNotifier` | ⑦ |
| 10 | UI | Turbo broadcast of the existing partial; no new CSS; Bootstrap subtle badge | `ai_chat/_answer` status line | ⑧ |
| 11 | Queries and data | Grouped plucks; one UNION for names; no large tables touched | `SupportConsoleClientBrief` pluck | ②⑤ |
| 12 | AI | The AI call path is unchanged (Claude Code on the machine); this change only shrinks what it receives | — | ⑥ |
| 13 | Rollout | Three phases, each shippable alone; one release-wide switch-on (no flag — protection, not behaviour) | tenant-scope rollout | all |
| 14 | YAGNI / DRY | One list for both runtimes; no per-entity overrides; no new notifier | — | ① |

#### Performance

- Volumes: ≤ 200 rows per lookup; ≤ 50,000 known names per client (largest today ~8,100 KYCs).
- Machine: HMAC per personal cell and a word-window scan per string cell — milliseconds per lookup.
- Known names loaded once per turn process, lazily on the first lookup.
- No large table (`account_entries`, `audits` …) is read by the new code.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| `SupportConsoleTurnJob` — question cleaning | 1 question; up to ~10,000 names | ≤ 9 (5 name plucks + ≤ 4 detector `where(col: values)`) | `distinct.pluck(:id, :name)` per source | no lookup per detected value or per name |
| `support_console/show` — conversation | 1–200 messages | unchanged (notice from metadata: 0 extra) | existing | no per-message query for replacements |
| Admin › Support Console queries | 25 per page | unchanged (+1 column from the same row) | existing | — |
| Data tool — one lookup (machine) | ≤ 200 rows | +1 per turn (known names), 0 per lookup after | one UNION ALL | no per-row name lookup |

- Budget scenarios: "the question cleaning runs at most 9 database queries" on a client with 500 KYCs
  and 50 users; the conversation page budget scenario of the console is re-run unchanged.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new action; the turn job re-checks `SupportConsolePolicy#ask?` (unchanged) before cleaning | `SupportConsoleTurnJob` | X14 |
| 2 | Tenant isolation | Cleaning reads only `entity_id = conversation's client`; known names likewise; tenant-scope checks unchanged | ② ⑤ | E44, E33 |
| 3 | Mass assignment | One new parameter, `hide_pii`, read as `params[:hide_pii] != "0"` only when starting a conversation; never assigned to a model | ⑨ `create_turn` | E56 |
| 4 | No code from data | YAML loaded with `YAML.safe_load`; detectors compiled from the list only, never from requests | ① | X2 |
| 5 | Injection | Cleaning uses `where(col: values)`; the machine's name load is a fixed statement with `?` binds; AI SQL still parsed and rebuilt | ② ⑤ ③ | § 2 rows |
| 6 | Background jobs | The job loads by id, re-checks access, `retry: 0`; cleaning failure never sends the raw question | ② | X13 |
| 7 | Files and documents | N/A — no uploads; document contents still unreadable | — | — |
| 8 | AI / LLM | This change *is* the minimum-PII rule: personal values never sent; question cleaned; hidden by default per conversation, visible only by an explicit, recorded choice; the AI gets no unmask tool and no key | ②③④⑤⑨ | §§ 2–8 of business-rules |
| 9 | Webhooks, tokens, links | Relay signing unchanged; the conversation key is derived, never transmitted | ⑥ | E31 |
| 10 | Rate limiting and cost | Unchanged (one turn per conversation; max turns) | — | — |
| 11 | Audit and logging | Every lookup still recorded with outcome and now `masked_count`; markers, not values, in events and logs | ⑦ | H15, E36–E38 |
| 12 | Verification | Brakeman + bundler-audit in the phase gates; no new controller, so no new `features/security/` scenario; machine node tests + probes extended | all | phase gates |
| 13 | Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 | File names from data | N/A — no files are written or deleted | — | — |
| 15 | Hosts and URLs | N/A — no new links or fetches | — | — |
| 16 | Enforce at the endpoint, not the button | The rules sit in the data tool (and the hook), not in the prompt; the brief only helps; the mode is fixed server-side, so a follow-up request can't switch it | ③④⑤⑨ | E22, E56 |
| 17 | Impersonation | N/A — the console is not usable while impersonating (unchanged) | — | — |
| 18 | Second person on money | N/A — read-only feature | — | — |
| 19 | Verification flags | N/A — no flags written | — | — |
| 20 | Security events | N/A — no role, credential or export change; catches go to the existing flagged alert | ⑦ | — |
| 21 | PII and secrets | The list classifies every PII column for the console; `sent_question`/`replacements` hold PII only in CapHive's DB (as `content` already does); no new secret column | ① ② | E5, X3 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Notice escaped; badges added after sanitising (strict mode); no `innerHTML` | ⑧ | E53 |
| 24 | Inbound and switch-on | Hidden is the default for every new conversation from the release; the machine fails closed; post-deploy steps confirm per region | all | E59, X16, post-deploy steps |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature —
lives in [business-rules.md](business-rules.md) (113 rows). The cards above cite the
sections; the QA checklist and tasks reuse the IDs.

### Testing

- Cucumber only, three files: `features/support_console/no_pii_lookups.feature` (machine rows, run through
  the existing step "the support machine tests matching {string} run"; node tests named `no-pii <ID> — …`),
  `no_pii_question.feature` (browser, with the existing relay stub asserting the request it received),
  `no_pii_rollout.feature` (archive generation, record and alert) — the switch rows (§ 8) live in
  `no_pii_question.feature` because they drive the screen.
- Reused steps: `support_console_ask_steps.rb`, `support_console_relay_steps.rb`, `support_console_record_steps.rb`;
  new: `support_console_no_pii_steps.rb`.
- Every scenario carries `# <ID> — <path>: …`; code comments name the IDs of the paths they implement.
- `support_console/probes/attacks.mjs` gains the extraction attacks; `replay.mjs` reports the new
  treatments per real lookup (used in Part A of the journey, not in CI).

### Risks and open questions

- Names outside the client's known names, typed or in cleaned text → help line in the composer; the
  replay review moves risky fields to `never`; documented as residual risk.
- Over-refusal hurts troubleshooting → replay of production's lookup history before go-live; every
  refusal reviewed; `describe_tables` labels reduce first-try refusals.
- Tracer misses a shape → MySQL's column origin as a second source; untraceable → refused.
- PAN encryption (`encrypt-investor-pii-at-rest`) lands → the replica holds ciphertext: format facts become
  meaningless for encrypted columns, equality still works for deterministic PAN, not for bank numbers.
  The list marks encrypted columns so ④ reports `format: "encrypted"` instead of a wrong "invalid".
- Known-names load slow on a very large client → capped, lazy, one statement; measured in the replay.
- Support users switch it off out of habit → on by default, the choice is named in the header and recorded on
  every lookup; super users can filter Admin › Support Console queries by Personal data = visible and follow up.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Production sign-in mode: Claude subscription token or Bedrock? | Independent of this change (no personal data is sent either way after it); recommend Bedrock for production for its data-handling terms — operations to confirm per region | Deferred to ops |
| 2 | Show real names beside ids on the support user's screen | Built (D17) | Closed |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| machine-check-in | production_in | `bundle exec rake "support_console:machine_check[production.in]"` | Hidden questions need the new machine release and the list | "✓ Personal-fields list", "✓ No unlisted personal-looking columns" |
| machine-check-us | production_us | `bundle exec rake "support_console:machine_check[production.us]"` | Same, its own machine | Same |
| qa-checklist | staging_in | Run the QA checklist | Manual confirmation | Signed off |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ③ (the grammar), then ④/⑤ (what the AI receives), then ② (the question). |
| What is the riskiest part? | ③'s tracing through derived tables and UNIONs — see § 2 rows and the probes. |
| Is there a switch to turn this off? | No. A protection with an off switch gets left off; a bad rule is fixed by a release. |
| Does anything change for the US region? | Same code; its own machine and list from the same release. |
