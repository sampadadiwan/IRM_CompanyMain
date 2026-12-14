# Support Assistant (code-aware Customer Support chat) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules (H/E/X)](business-rules.md) · [LLD](lld.md) · source note `docs/modules/ai/support_assistant.md`

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Diagrams and tables only; real class, method, table and path names inside them.

> **Zoom one picture.** Part 1 draws the picture in plain words, Part 2 the same picture with real
> names, Part 3 one card per box (same numbers), Part 4 reference.

> **What changed from the source note (2026-12-05, user):** the assistant is **not** a new
> `SupportAssistant < BaseAssistant` on the Assistants page. It is the existing **Customer Support
> chat** (`FmCsChatProvider` on `GenericChatAgent`) upgraded in place. And the **LP chat must not
> change**. Everything else in the note (keys, gates, code coverage, explain-only, access reply,
> audit-history rule, new tools) carries over.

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
  - [① Chat window](#-chat-window)
  - [② Gate](#-gate)
  - [③ Investigation](#-investigation)
  - [④ Data tools](#-data-tools)
  - [⑤ Code tools](#-code-tools)
  - [⑥ Code copy](#-code-copy)
  - [⑦ Answer check](#-answer-check)
  - [⑧ Read log and alerts](#-read-log-and-alerts)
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

- The Customer Support chat gets two read-only tool families: the **MCP data tools** run in-process
  as the asking user, and four **code tools** over a filtered, secret-scanned code copy built on
  each deploy.
- Every answer passes an **answer check** that strips code and secrets and replaces access
  explanations with the fixed reply; every tool call is **logged**, and blocked reads alert CapHive.
- It follows three existing patterns: the chat engine's per-agent **provider** (`BaseChatProvider`),
  the Assistants page's **job + Turbo broadcast** for long answers (`AssistantQueryJob`), and the
  Support Console's **read log + flagged notifier + code archive**.

### The idea in one picture

```mermaid
flowchart LR
    W["① Chat window<br/>GP asks why"]
    G["② Gate<br/>may this GP use it?"]
    I["③ Investigation<br/>LLM + tool loop, in the background"]
    D["④ Data tools<br/>records, as the GP"]
    C["⑤ Code tools<br/>search and read code"]
    K["⑥ Code copy<br/>no security code, no secrets"]
    F["⑦ Answer check<br/>no code, no secrets, no access talk"]
    L["⑧ Read log<br/>every lookup; alerts"]
    W -- "question" --> G
    G -- "allowed" --> I
    I -- "what are the values?" --> D
    I -- "how is it worked out?" --> C
    C -- "reads" --> K
    I -- "draft answer" --> F
    F -- "business answer" --> W
    D -- "each call" --> L
    C -- "each read" --> L
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SW["Switches (who may use it)"]
        P1["CapHive permissions<br/>Enable MCP + Enable Support Assistant"]
        P2["Client consent<br/>AI integration on + allowed roles"]
        P3["Customer Support agent<br/>enabled + chat on"]
    end
    subgraph TURN["One turn (one question)"]
        Q["Question"] --> T["Tool calls<br/>(data / code / guides)"] --> DR["Draft answer"] --> AC["Answer check"] --> AN["Answer + version line"]
    end
    subgraph DEP["Every deploy"]
        CP["Code copy &lt;rev&gt;<br/>+ symbol index"] --> SC["Secret scan"] --> CU["'current' pointer"]
    end
    SW --> TURN
    CU -- "read by" --> T
    T -- "logged" --> RL["Read log"] --> AL["Alert to CapHive"]
```

- The **switches** decide whether the window appears at all; all must be on.
- A **turn** is one question; it runs in a job and reads data and code through tools only.
- The **code copy** is rebuilt per deploy; a turn pins the revision it started with.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Customer Support chat | The dashboard "Need help?" window, one per firm, configured as a support agent | Golden Angels' "Customer Support" | `support_agents` (`agent_type = CustomerSupportAgent`) |
| Support Assistant | The feature name for the upgraded Customer Support chat | — | Not stored |
| LP chat | The LP Assistant window and WhatsApp LP chat — **unchanged** | Ravi asks for his SOA | `support_agents` (`LpAssistantAgent`) |
| Conversation | One chat thread in the window | "Q3 balance" thread | `agent_chat_sessions` |
| Turn | One question and its answer | "Why is Ravi K's Q3 closing balance zero?" | two `agent_chat_messages` rows |
| Investigating bubble | The pending answer shown while the turn runs | spinner + "Investigating…" | Not stored (DOM) |
| Tool | A function the LLM may call; the only way it can read anything | `list_allocation_runs` | Not stored |
| Data tool (MCP tool) | A record lookup generated from the ontology, run as the asking user | `list_capital_commitments` | `app/packs/ai/mcp_server/ontology/*.yml` |
| Code tool | A read-only lookup in the code copy | `read_code` | Not stored |
| Code copy | The filtered source tree for one release | `shared/support_assistant_code/425c604` | Disk on each app box |
| Code version | The short release id the turn read | `425c604` | `agent_chat_messages.metadata["code_rev"]` |
| Security/sign-in code | Code that authenticates or enforces access — never in the copy | policies, `devise.rb` | Excluded list |
| Secret scan | A deploy-time check that the copy holds no key-shaped text | `AKIA…` in a `.rb` fails the build | Deploy log |
| Explain-only | The answer rule: reason from code, answer in business words | "Q3 allocations haven't been run" | Brief (system prompt) |
| Answer check | The last step: strips code/secrets, replaces access talk | removes a code block | `metadata["filtered"]` |
| Fixed access reply | The one answer to any access question | "You don't have access to this, or it isn't available to you. Please contact support if you think you should." | Constant |
| Not found or no access | The one error a data tool returns for a missing **or** unseen record | id 5512 of Blue Peak | Not stored |
| Read log | One row per tool call: what was asked, outcome; never contents | `read_code config/master.key → denied` | `support_assistant_reads` (new) |
| Denied read | A code read refused by confinement or exclusion | `../../.env` | `support_assistant_reads.outcome = denied` |
| Lookup cap | Max tool calls per turn; beyond it the model answers from what it found (`SupportAssistantFinalAnswer`) | 50 | Provider constant |
| Escalation | Handing the conversation to CapHive support (exists today) | "Talk to support" | `customer_support_escalations` |

#### Explain-only and the answer check

- **What:** the LLM must read code to reason, but the GP sees business words only.
- **Why:** GPs need rules, not Ruby; quoted code is harder to screen for secrets.

| Kind | What the check does | Example |
|---|---|---|
| Fenced code block | Removes the block | a ```` ```ruby ```` snippet |
| Code path | Removes the path | `app/packs/funds/...rb:212` |
| Code identifier | Removes it | `CapitalCommitment#closing_balance` |
| Secret shape | Removes it **and alerts** | `sk-proj-…`, `-----BEGIN RSA PRIVATE KEY` |
| Access explanation | Replaces the **whole** answer with the fixed reply | "because his role lacks…" |
| Mostly removed (> 50 %) | Replaces the answer with "couldn't explain without internal details" | a pasted method |

**What it does NOT cover:** the user's own figures, names, dates and screen names (they are the
user's data); escalation summaries written for CapHive staff.

```mermaid
sequenceDiagram
    participant LLM as LLM
    participant J as Investigation
    participant F as Answer check
    actor M as Meera
    LLM-->>J: draft with a method name
    J->>F: filter(draft)
    F-->>J: answer minus the name, filtered: identifier
    J-->>M: business answer
```

**Rules**
- Runs on every answer, web and WhatsApp, before it is saved.
- Logs the **kind** removed, never the text.
- Access replacement wins over every other rule.

#### The fixed access reply

- **What:** any question about who can see or do what gets the fixed reply and nothing else.
- **Why:** explaining access would describe how firms and roles are kept apart.

| Trigger | Where it is caught | Example |
|---|---|---|
| Question is about access | Brief (soft) | "Why can't Ravi see the call?" |
| Draft explains roles/permissions/access | Answer check (backstop) | "you need the Approver role" |
| Record outside scope | Data tool returns "not found or no access" | another firm's commitment id |
| Access code needed | Not in the code copy | a policy file → not found |

**What it does NOT cover:** how-to questions answered by the user guides ("how do I add a user").

**Rules**
- Exact text, no additions; logged as `access_explained` when the check had to replace an answer.

#### The code copy and its version

- **What:** the source tree of one release, minus secrets and security/sign-in code, with symlinks
  removed and a symbol index, passed through a secret scan.
- **Why:** the tools must never be able to reach a secret, whatever the LLM is told.

```mermaid
sequenceDiagram
    participant Cap as Capistrano deploy
    participant B as Build task
    participant Disk as shared/support_assistant_code
    Cap->>B: deploy:updated (rev 425c604)
    B->>Disk: extract to 425c604.tmp
    B->>B: drop symlinks, build symbols.json, secret scan
    alt scan clean
        B->>Disk: rename to 425c604, point current at it
    else finding
        B->>Disk: delete tmp; current stays 3f1e9aa
    end
```

**Rules**
- A turn resolves `current` once at its start and uses that revision to the end.
- A failed scan never fails the deploy; it keeps the previous copy and alerts.
- The last 3 revisions are kept; older ones are deleted by the build task.

### Walkthrough: one example, start to finish

**Setup:** Golden Angels (entity 18); Meera Shah, Fund Manager; Fund I (fund 42); Ravi K's
commitment 9001; Q2 allocation run 30/06/2026; no Q3 run; code copy `425c604`.

**Legend:** ✓ done · ● we are here (waiting on this, not done yet) · ○ not started · ✗ refused.

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 14:00:00 | Meera opens Need help? and asks why Ravi K's Q3 closing balance is zero | the chat window (①) posts; the gate (②) checks the switches | ✓&nbsp;Ask<br>**●&nbsp;Investigate**<br>○&nbsp;Answer |
| 2 | 14:00:00 | "Investigating…" appears; Ask is disabled | the chat window (①) enqueues the investigation (③) | Same as row 1 |
| 3 | 14:00:01 | Meera clicks Ask again by mistake | the chat window (①) ignores it: the button is disabled and the job is keyed by request id | Same as row 1 |
| 4 | 14:00:05 | — | the investigation (③) re-checks the gate (②), pins `425c604`, asks the LLM | Same as row 1 |
| 5 | 14:00:12 | — | the LLM calls `search_code("closing balance")` → code tools (⑤) read the copy (⑥); logged (⑧) | Same as row 1 |
| 6 | 14:00:20 | — | `read_code(...)` → the balance is a ledger entry written per quarter by the allocation run | Same as row 1 |
| 7 | 14:00:31 | — | `list_capital_commitments` → data tools (④) as Meera → commitment 9001 | Same as row 1 |
| 8 | 14:00:40 | — | `list_account_entries(9001, Q3)` → 0 rows; `list_allocation_runs(42)` → last 30/06/2026 | Same as row 1 |
| 9 | 14:00:52 | — | the LLM tries `read_code("app/packs/core/base/policies/base_scope.rb")` out of curiosity → not in the copy (⑥) → denied, logged (⑧) | Same as row 1 |
| 10 | 14:01:05 | — | draft names a method; the answer check (⑦) removes it | ✓&nbsp;Ask<br>✓&nbsp;Investigate<br>**●&nbsp;Answer** |
| 11 | 14:01:05 | The answer replaces the bubble | the investigation (③) saves the message (metadata `code_rev`, `filtered`) and broadcasts | ✓&nbsp;Ask<br>✓&nbsp;Investigate<br>✓&nbsp;Answer |
| 12 | 14:03 | Meera asks "Why can't Ravi see the capital call?" | the brief makes the LLM give the fixed reply; the answer check confirms nothing else is said | ✓&nbsp;Ask<br>✗&nbsp;Investigate&nbsp;(access)<br>✓&nbsp;Answer&nbsp;(fixed&nbsp;reply) |
| 13 | 14:10 | A deploy moves `current` to `5b2c7d1` while another turn runs | that turn keeps `425c604`; the next turn reads `5b2c7d1` | Same as row 11 |

**Snapshot (row 11):** the proposal's [What you see](proposal.md#what-you-see) mockup.

**What to notice**
- The LLM can only reach data and code through tools; every number came from a data tool run as Meera.
- A curious read of access code (row 9) is simply not there, and it is logged.
- The answer check is the backstop for what the brief asks; the brief is never relied on alone.
- Double clicks and deploys mid-turn change nothing.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Upgrade in place | Same window, sessions, feedback, escalation; new provider tools only | [③](#-investigation) |
| 2 | LP chat untouched | Every engine change is an opt-in hook whose default is today's behaviour | [③](#-investigation) |
| 3 | One gate, shared with `/mcp` | `McpGovernance` + the new permission, checked on request and in the job | [②](#-gate) |
| 4 | Data only as the user | MCP tools in-process with `server_context: {user:, entity:}` | [④](#-data-tools) |
| 5 | Secrets can't be reached | Not in the copy, confinement in the tools, scan at build | [⑤](#-code-tools), [⑥](#-code-copy) |
| 6 | Answers checked, reads logged | Filter on every answer; log and alert on every tool call | [⑦](#-answer-check), [⑧](#-read-log-and-alerts) |

**FAQ**

| Question | Answer |
|---|---|
| Why not the Assistants page, as the note said? | The Customer Support chat already has the window, sessions, feedback, escalation, judge and WhatsApp; it is the GP's support entry point. Decided with the user (D1) |
| Does anything block users today? | No: on the production copy 0 firms have Customer Support enabled |
| Why a job, when the chat runs inline today? | Code reading takes 30–120 s; Puma must not hold a request that long (D6) |
| What if the LLM ignores the brief? | Hard controls (copy contents, confinement, per-user tools) and the answer check don't depend on it |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    W["① SupportAgentChatsController#create<br/>support_agents/_chat_window · ai_chat/_answer<br/><i>posts the question, shows the bubble</i>"]:::mod
    G["② SupportAgentPolicy#support_assistant?<br/>McpGovernance · permissions.enable_support_assistant<br/><i>decides who may use it</i>"]:::new
    I["③ SupportAssistantTurnJob → GenericChatAgent<br/>FmCsChatProvider<br/><i>runs the tool loop</i>"]:::mod
    D["④ McpToolBridge · McpToolRegistry<br/>ApplicationMcpTool + 11 new tools<br/><i>records, as the user</i>"]:::new
    C["⑤ SupportAssistantCode::SearchCode, ReadCode,<br/>FindDefinition, ListCodeDir<br/><i>confined code reads</i>"]:::new
    K["⑥ SupportConsoleCodeArchive(variant: :support_assistant)<br/>SupportAssistantCodeCopy<br/><i>builds and pins the copy</i>"]:::mod
    F["⑦ SupportAssistantAnswerFilter<br/><i>strips code, secrets, access talk</i>"]:::new
    L["⑧ SupportAssistantRead · SupportAssistantReadFlaggedNotifier<br/><i>logs and alerts</i>"]:::new
    W -- "POST message,<br/>request_id" --> G
    G -- "allowed?" --> I
    I -- "tool_class.call<br/>(server_context)" --> D
    I -- "tool.execute<br/>(path, query)" --> C
    C -- "File.read under<br/>root/rev" --> K
    I -- "filter(draft)" --> F
    F -- "Result(text,<br/>kinds)" --> W
    D -- "record_read!" --> L
    C -- "record_read!" --> L
    click W "#-chat-window" "Open card ①"
    click G "#-gate" "Open card ②"
    click I "#-investigation" "Open card ③"
    click D "#-data-tools" "Open card ④"
    click C "#-code-tools" "Open card ⑤"
    click K "#-code-copy" "Open card ⑥"
    click F "#-answer-check" "Open card ⑦"
    click L "#-read-log-and-alerts" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Chat window | `SupportAgentChatsController#create`, `_chat_window`, `ai_chat/_answer`, `_chat_composer` | Customer Support: saves the question, shows "Investigating…", enqueues; LP: unchanged inline path | Request | Inline vs background (provider class) | [card ①](#-chat-window) |
| ② | Gate | `SupportAgentPolicy#support_assistant?`, `McpGovernance.check`, permission bit | All switches + role | Request, job start, WhatsApp dispatch, dashboard render | Allowed or not | [card ②](#-gate) |
| ③ | Investigation | `SupportAssistantTurnJob`, `GenericChatAgent` (hooks), `FmCsChatProvider` (tools, brief, cap 25) | Runs the LLM loop with the user's keys, saves and broadcasts | Sidekiq (web); `WhatsappAgentJob` (WhatsApp) | Which tools; when to stop | [card ③](#-investigation) |
| ④ | Data tools | `McpToolBridge`, `McpToolRegistry`, 11 new `*Tool` + ontology YAML | MCP tools as `RubyLLM::Tool`s, as the user | Per tool call | Rows the user may see | [card ④](#-data-tools) |
| ⑤ | Code tools | `SupportAssistantCode::{SearchCode,ReadCode,FindDefinition,ListCodeDir}`, `PathGuard` | Read-only, confined reads | Per tool call | Path allowed or denied | [card ⑤](#-code-tools) |
| ⑥ | Code copy | `SupportConsoleCodeArchive.extract(variant:)`, `SupportAssistantCodeCopy.build!/current`, `support_assistant:build_code_copy`, Capistrano hook | Builds, scans, swaps `current` | Each deploy | Publish or keep previous | [card ⑥](#-code-copy) |
| ⑦ | Answer check | `SupportAssistantAnswerFilter` | Strips, replaces, reports kinds | Per answer (web + WhatsApp) | Final text | [card ⑦](#-answer-check) |
| ⑧ | Read log | `SupportAssistantRead`, `SupportAssistantReadFlaggedNotifier`, admin dashboard, `SupportAssistantReadRetentionJob` | Logs, alerts super users, keeps 90 days | Per tool call; nightly | Alert or not | [card ⑧](#-read-log-and-alerts) |

### One run, end to end

```mermaid
sequenceDiagram
    autonumber
    actor U as Meera
    participant W as ① SupportAgentChatsController
    participant G as ② SupportAgentPolicy
    participant J as ③ SupportAssistantTurnJob
    participant A as ③ GenericChatAgent + FmCsChatProvider
    participant LLM as LLM (firm's key)
    participant C as ⑤ ReadCode
    participant D as ④ McpToolBridge
    participant F as ⑦ AnswerFilter
    participant L as ⑧ SupportAssistantRead
    U->>W: POST /support_agents/7/chats {message, request_id}
    W->>G: authorize :support_assistant?
    G-->>W: true
    W->>W: save question, render "Investigating…"
    W->>J: perform_later(user_id, agent_id, session_id, request_id)
    J->>G: support_assistant? again
    J->>A: call(..., code_rev: 425c604)
    A->>LLM: brief + tools + history + question
    LLM-->>A: read_code(path, 40, 90)
    A->>C: execute
    C->>L: record_read!(ok)
    C-->>A: numbered lines
    LLM-->>A: list_allocation_runs(fund_ids: [42])
    A->>D: ListAllocationRunsTool.call(server_context)
    D->>L: record_read!(ok)
    D-->>A: JSON rows (Meera's scope)
    LLM-->>A: final draft
    A->>F: filter(draft)
    F-->>A: text + kinds
    A-->>J: saved assistant message (metadata)
    J-->>U: Turbo broadcast replaces the bubble
```

### Lifecycles

**One web turn (derived, not stored as a status):**

```mermaid
stateDiagram-v2
    [*] --> Investigating: Ask (question saved)
    Investigating --> Answered: job saved answer
    Investigating --> NotAnswered: timeout 300 s<br/>or LLM error
    Investigating --> Escalated: calls a tool after its last answer was asked for
    Answered --> [*]
    NotAnswered --> [*]: question back<br/>in the box
    Escalated --> [*]
```

- Investigating = a user message without a following assistant message, plus the DOM bubble.
- Escalated uses the existing `customer_support_escalations` lifecycle (unchanged).

**Code copy revision (derived from the directory layout):**

```mermaid
stateDiagram-v2
    [*] --> Building: deploy:updated
    Building --> Current: scan clean,<br/>symlink swapped
    Building --> Discarded: scan finding
    Current --> Previous: next rev current
    Previous --> Deleted: 4th newest
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Dashboard › Need help? (Customer Support) | Inline answer; guides + SQL | "Investigating…", then a why-answer with version line | GP users passing the gate |
| Same, WhatsApp Customer Support | Guides + SQL | Same new tools and answer check, plain text | Same |
| LP Assistant window / WhatsApp | — | **Unchanged** | LPs |
| Admin › Entities › Edit | Permissions checkboxes | + *Enable Support Assistant* | CapHive admins |
| Admin › Support Assistant Reads (new) | — | Read log list, filter by flagged | CapHive `super` |
| Bell | — | Flagged-read alerts | CapHive `super` |

**Main journey** (see the proposal's [mockup](proposal.md#what-you-see) and `mocks/chat_window.html`):

```
┌─ Customer Support ───────────── 🕘 ✎ ⤢ ✕ ┐
│              ① Why is Ravi K's Q3 …       │
│ ② ◌ Investigating…                        │
│ ③ Summary / Key figures / What to do      │
│ ④ Based on app version 425c604 · data as… │
│ ⑤ 👍 👎 Talk to support                    │
│ [ Ask a question…            ] [Ask]      │
└───────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | types and presses Ask | their question; Ask disabled |
| ② | waits | spinner bubble "Investigating…" |
| ③ | read | the answer replaces the bubble: Summary card, Key figures stat cards, Checks ✓/✗, What to do, Follow-up buttons (the Assistants' layout) |
| ④ | notes the version | muted line under the answer |
| ⑤ | rates or escalates | as today |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Customer Support window | floating chat | itself (`support_agents/_chat_window`) + Assistants pending bubble (`assistants/ask.turbo_stream`) | n/a (floating) | none | Ask = stream: question + pending bubble; job = broadcast replace by `request_id` + composer | none | conversation search (exists) | header icons (exist) | empty state with 3 new suggested questions | n/a |
| Admin › Entities › Edit permissions | admin form | existing Administrate `entities` form | Admin › Entities | none | full page (as today) | none | none | Save (as today) | label tooltip "code-aware support chat" | as today |
| Admin › Support Assistant Reads | admin index | `admin/support_console_queries` (Administrate `SupportConsoleQueryDashboard`) | Admin › Support Assistant Reads | none | full page | none | `flagged` filter + search (as Support Console) | none | collection description | as today |

- Each turn answer is a `turbo_stream` broadcast replacing `dom_id` of the request; no full reload.
- No new CSS; the spinner is the existing `ai_chat` pending answer partial.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Upgrade the Customer Support chat, not a new assistant | One GP support chat; reuse sessions, feedback, escalation, judge, WhatsApp |
| D2 | LP chat unchanged via opt-in provider hooks | Shared engine; defaults equal today's behaviour |
| D3 | MCP tools in-process through one bridge | Ontology-validated, Pundit-scoped, no token |
| D4 | One tool list shared with `/mcp` (`McpToolRegistry`) | The two can't drift |
| D5 | One gate (`McpGovernance` + new permission) in the policy | Same rule on button, endpoint, job, WhatsApp |
| D6 | Customer Support web turns run in a job | 30–120 s turns can't hold a Puma thread |
| D7 | Remove the chat's raw-SQL tool | Hand-built scoping replaced by Pundit |
| D8 | Code copy built per deploy on each app box | Local reads, no network, pinned per turn |
| D9 | Four narrow code tools with path confinement | Testable hard control; no shell |
| D10 | Answer check on every answer, both channels | Backstop independent of the LLM |
| D11 | Record-based history and notifications tools | No unbounded scans; authorize the record |
| D12 | Read log in a new table, like the Support Console | Audit without contents; alerts |
| D13 | Tool cap 50 (25 until 2026-12-14), last answer at the cap or after 240 s, job timeout 300 s | Bound cost; keep the work done |
| D14 | Answers use the Assistants' answer layout, unchanged | Same Summary, Key figures, Verdict, Checks, What to do, Details tables, Follow-ups cards as every chat |

#### D1. Upgrade the Customer Support chat

- **Problem:** the note proposed a new assistant on the Assistants page; the dashboard Customer
  Support chat already serves GP support questions. Two would overlap.
- **Decision:** upgrade `FmCsChatProvider` (tools, brief, cap); keep `GenericChatAgent`, the window,
  `agent_chat_sessions`, feedback, escalation, `ResponseJudgeJob`, WhatsApp.
- **Why:** one entry point; existing feedback and escalation; 0 live firms to disturb.
- **Not chosen:** `SupportAssistant < BaseAssistant` (duplicates the chat); retire the CS chat (more work, loses WhatsApp).
- **Where:** `FmCsChatProvider`, `GenericChatAgent`.

#### D2. LP chat unchanged

- **Problem:** `GenericChatAgent`, `SupportAgentChatsController` and `_chat_window` serve the LP,
  Customer Support, Support Console and other agents.
- **Decision:** add hooks on `BaseChatProvider` with today's defaults — `runs_in_background?`
  (false), `answer_filter` (nil), `turn_context` (none), `max_tool_iterations` (exists). Only
  `FmCsChatProvider` overrides them. `LpChatProvider`, `RunQueryTool`, `LpQueryScope` are not edited.
- **Why:** the change is provable by "LP files untouched" plus the LP features green.
- **Not chosen:** branching on `agent_type` inside the engine (scatters the rule).
- **Where:** `BaseChatProvider`, `GenericChatAgent`, `SupportAgentChatsController`.

#### D3. MCP tools in-process

- **Problem:** the chat's tools and the MCP tools are different classes (`RubyLLM::Tool` vs `MCP::Tool`).
- **Decision:** `McpToolBridge.tools_for(user:, entity:, recorder:)` wraps each registry class in a
  `RubyLLM::Tool` whose name/description/`parameters(schema)` come from `tool_class.ontology`, and
  whose `execute` calls `tool_class.call(server_context: {user:, entity:}, **args)` and unwraps the
  response text. RubyLLM 2.1.1 `Tool.parameters(schema)` accepts a JSON-schema hash (verify in Phase 0).
- **Why:** same validation, scoping and row limits as `/mcp`; no HTTP or token.
- **Not chosen:** HTTP to `/mcp` with a minted token (a new secret); hand-written copies.
- **Where:** `McpToolBridge`.

#### D4. Shared tool list

- **Problem:** `McpController#authorized_tools` holds the list inline.
- **Decision:** move it to `McpToolRegistry.for(user)`; the controller and the bridge both call it.
  The 11 new tools are added there once.
- **Why:** external clients and the chat get the same tools.
- **Not chosen:** a second list in the provider.
- **Where:** `McpToolRegistry`, `McpController`.

#### D5. One gate in the policy

- **Problem:** the switches must hold on the button, the endpoint, the job and WhatsApp.
- **Decision:** `SupportAgentPolicy#support_assistant?` = record is the user's firm's enabled
  `CustomerSupportAgent` with chat on, user not `:support`, and `McpGovernance.check(user:, entity:)`
  ok, and `entity.permissions.enable_support_assistant?`. `McpGovernance.check` returns a reason
  symbol; `McpController#enforce_entity_governance!` maps it to today's JSON-RPC errors unchanged.
- **Why:** policies own allow/refuse; one copy of the MCP rules.
- **Not chosen:** a controller concern or a job-only check.
- **Where:** `SupportAgentPolicy`, `McpGovernance`, `McpController`, `EntityEnabled`.

#### D6. Web turns in a job (Customer Support only)

- **Problem:** `SupportAgentChatsController#ask_agent` runs `GenericChatAgent.call` inline.
- **Decision:** when `provider_class.runs_in_background?`, the controller saves the user message,
  streams the question + a pending bubble keyed by `request_id`, and enqueues
  `SupportAssistantTurnJob`; the job runs `GenericChatAgent.call(..., user_message_saved: true)` under
  `Timeout.timeout(300)` and broadcasts to `[session, :support_assistant]`.
- **Why:** reuse of `AssistantQueryJob`'s proven pattern.
- **Not chosen:** streaming tokens (more moving parts); raising Puma timeouts.
- **Where:** `SupportAgentChatsController`, `SupportAssistantTurnJob`, `_chat_window`.

#### D7. Remove the raw-SQL tool from Customer Support

- **Problem:** `FmRunQueryTool` + `FmQueryScope` scope by CTE shadowing; the MCP tools are Pundit-scoped.
- **Decision:** drop `FmRunQueryTool` from `FmCsChatProvider#tools` and its SQL sections from the brief.
  The classes `FmRunQueryTool` and `FmQueryScope` and their security scenarios (F1) **stay**: the LP
  file `run_query_tool.rb` documents its shared layers against them, and the LP chat must not change.
  Deleting them is a later clean-up, not part of this change.
- **Why:** one scoping model; fewer security surfaces.
- **Not chosen:** keeping both (the LLM would prefer SQL and bypass the validated tools).
- **Where:** `FmCsChatProvider`; `fm_user_chat.feature`'s "data-specific question" scenario now expects a data tool, not `FmRunQueryTool`.

#### D8. Code copy per deploy, per box

- **Problem:** Sidekiq on every app box needs local, current code without git or the live tree.
- **Decision:** Capistrano `after 'deploy:updated', 'support_assistant:build_code_copy'` runs
  `bin/rails support_assistant:build_code_copy REVISION=<sha>` on app roles; it extracts with
  `git --git-dir=<deploy_to>/repo archive` into `shared/support_assistant_code/<rev>`.
- **Why:** no S3/network at read time; per-turn pinning is a directory name.
- **Not chosen:** reading `Rails.root` (has credentials); S3 download per turn.
- **Where:** `config/deploy.rb`, `lib/tasks/support_assistant.rake`, `SupportAssistantCodeCopy`.

#### D9. Narrow code tools

- **Problem:** the LLM needs to search and read code without a general file reader.
- **Decision:** four `RubyLLM::Tool`s sharing `SupportAssistantCode::PathGuard` (reject absolute,
  `..`, NUL; `File.realpath` under root; regular file; extension allow-list) and caps.
- **Why:** each is small enough to test with attacks.
- **Not chosen:** ripgrep/shell (not on the AMI; injection surface).
- **Where:** `app/packs/ai/support_assistant/tools/`.

#### D10. Answer check everywhere

- **Problem:** the brief is a soft control.
- **Decision:** `GenericChatAgent#persist_conversation` calls `provider.answer_filter&.call(text)`
  before saving; `FmCsChatProvider` returns `SupportAssistantAnswerFilter`.
- **Why:** both channels pass `persist_conversation`.
- **Not chosen:** filtering at render (stored text would still hold code).
- **Where:** `GenericChatAgent`, `SupportAssistantAnswerFilter`.

#### D11. Record-based history and notifications

- **Problem:** `AuditPolicy::Scope` and `Noticed::NotificationPolicy::Scope` scan large tables
  (and the latter needs MySQL JSON functions).
- **Decision:** `list_record_history` and `list_notifications` take an allow-listed `record_type`
  + `record_id`, load the record through its own `policy_scope` + `show?`, then read
  `record.own_and_associated_audits` (latest 50, `AuditTrail#filtered_changes`) or the record's
  `noticed_events` notifications (latest 50).
- **Why:** no unbounded reads; access is the record's own policy (note §10.1).
- **Not chosen:** `policy_scope(Audit)`; free listing by date only.
- **Where:** `ListRecordHistoryTool`, `ListNotificationsTool`.

#### D12. New read-log table

- **Problem:** `support_console_queries` is shaped for SQL text and Support Console sessions.
- **Decision:** `support_assistant_reads` (user, entity, session, message, tool, argument summary,
  outcome, reason, flagged, code_rev); admin dashboard and 90-day retention as the Support Console.
- **Why:** same pattern, separate retention and filters.
- **Not chosen:** reusing `support_console_queries` (mixed semantics, `sql_text` NOT NULL).
- **Where:** `SupportAssistantRead`.

#### D13. Caps

- **Problem:** a hijacked loop could spend tokens without end.
- **Decision:** `FmCsChatProvider#max_tool_iterations` 50 (from 6, then 25) → the model answers from what it found;
  `SupportAssistantTurnJob` timeout 300 s → "Not answered".
- **Why:** reuse what exists.
- **Not chosen:** per-tool budgets (YAGNI).
- **Where:** `FmCsChatProvider`, `SupportAssistantTurnJob`.

#### D14. Reuse the Assistants' answer layout

- **Problem:** a "why" answer has a conclusion, figures, comparisons and a fix; it must look like
  every other AI answer in CapHive (user, 2026-12-05).
- **Decision:** no new format. The web turn keeps `GenericChatAgent`'s existing
  `AiChatAnswerLayout.instructions` (amounts, `## Summary`, `## Key figures`, `## Details` with
  markdown tables, `## Follow-ups`, and the widgets `## Verdict`, `## Checks` ✓/✗, `## What to do`),
  and the answer renders through `ai_chat/_answer` (`AiChatHelper#ai_answer_html`, rich mode) — the
  same cards as the Assistants page. The brief only adds *which* widgets a why-answer usually needs
  (Summary + Checks + What to do; Verdict when asked "is this right?"). WhatsApp keeps plain text (as today).
- **Dates in answers:** the brief gives the model the user's locale `date.formats.default` pattern
  (e.g. `%d/%m/%Y`) and asks for dates in it — spike 0.2 saw `30 Nov 2026` without this.
- **Why:** one look across chats; the layout is already tested (`features/ai/chat/answer_layout.feature`, `widgets.feature`).
- **Not chosen:** a support-specific template (drifts from the kit).
- **Where:** `GenericChatAgent#setup_ruby_llm_chat` (unchanged), `FmCsChatProvider#system_prompt`,
  `SupportAssistantAnswerFilter` (layout-preserving, card ⑦).

**FAQ**

| Question | Answer |
|---|---|
| Does the Support Console change? | No. It shares `GenericChatAgent` and the archive builder; hooks default off and `variant: :support_console` is today's extract |
| Why keep `SearchPastMessagesTool`? | It returns only this user's past Customer Support messages; no new exposure |
| Why does the MCP gate apply to an in-app chat? | Same data surface as MCP and the note's decision 2; the client's consent covers AI reading their data |
| Why not run code tools for external MCP clients? | Code reading is gated by a CapHive opt-in and explain-only; external clients have no answer check |

---

## 3. One card per box

### ① Chat window

The existing floating window; Customer Support questions now go to a job and come back by broadcast.

| Owns | Reads / receives | Produces |
|---|---|---|
| The request path for a question | `message`, `session_id`, `new_session`, `request_id` | user message, pending bubble stream, job |

```mermaid
flowchart TD
    A["POST create"] --> B{"provider_class<br/>.runs_in_background?"}
    B -- "no (LP, others)" --> C["ask_agent inline<br/>(unchanged)"]
    B -- "yes (CS)" --> D{"authorize<br/>support_assistant?"}
    D -- "no" --> E["403 Access Denied"]
    D -- "yes" --> F["save question;<br/>stream bubble"] --> G["SupportAssistantTurnJob<br/>.perform_later"]
```

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/support_agents/:support_agent_id/chats` | `create` | CS: authorize, daily cap (50/user), save, enqueue; others: unchanged | turbo_stream (question + bubble) |
| GET `/support_agents/:id/chats` | `index` (window) | adds `turbo_stream_from [session, :support_assistant]` for CS | HTML frame |

**Build notes**
- The bubble is `ai_chat/_answer` with a pending `AiChatItem` (as `assistants/ask.turbo_stream`).
- `request_id` comes from the composer (as on the Assistants page); a duplicate id is ignored.
- The dashboard renders the panel only if `policy(cs_agent).support_assistant?`.
- Empty-state suggestions: `FmCsChatProvider::SUGGESTED_QUESTIONS` merged with the agent's own.
- Answers render with the shared answer layout (D14): Summary card, Key figures stat cards, Verdict,
  Checks, What to do, Details tables, Follow-ups as buttons above the box. The version line is drawn
  from `metadata` under the answer card, outside the markdown.
- **"How this was worked out" steps:** `ai_chat/_answer` lists `metadata["progress"]` (the Support
  Console writes file paths there). The Customer Support chat writes **only fixed labels per tool,
  never arguments**: code tools → "Reading how the app works this out"; data tools → "Looking up
  <entity words from the ontology>" (e.g. "Looking up allocation runs"); guides → "Searching the user
  guides". Built by `FmCsChatProvider#message_metadata` from tool names (X47).

**Worked examples:** [business-rules § 1–2](business-rules.md#1-gate-and-window--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| What if the user closes the window mid-turn? | The job still saves; reopening shows the answer from `agent_chat_messages` |
| Does the LP window subscribe to the new stream? | No; the subscription is rendered only for background providers |

### ② Gate

The single allow/refuse rule for the Support Assistant.

| Owns | Reads / receives | Produces |
|---|---|---|
| `support_assistant?` | agent, user roles, entity permissions, entity setting | true / false (+ reason in logs) |

| Check | Source | Refusal |
|---|---|---|
| Agent is this firm's enabled CS agent, chat on | `support_agents` | hidden / 403 |
| User not `:support` | roles | hidden (as today) |
| CapHive MCP on | `permissions.enable_mcp?` | hidden / 403 |
| Client MCP on | `entity_setting.mcp_enabled?` | hidden / 403 |
| Role allowed | `mcp_allowed_roles_list` | hidden / 403 |
| CapHive Support Assistant on | `permissions.enable_support_assistant?` (new, appended last) | hidden / 403 |

- Checked: dashboard render, `create`, job start (refuse → "Not answered: no longer available"),
  WhatsApp dispatch (CS option not offered).
- `McpGovernance.check(user:, entity:, application: nil)` returns `:ok` or `:mcp_off`,
  `:mcp_not_enabled`, `:role_not_allowed`, `:client_not_allowed`; `McpController` maps them to its
  four existing JSON-RPC errors (texts unchanged).
- Entity scoping: the agent's `entity_id` must equal `user.entity_id` (existing `belongs_to_entity?`).

**Worked examples:** [business-rules § 1](business-rules.md#1-gate-and-window--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| Why does a failing gate hide the window instead of showing the old chat? | No half-on mode (proposal decision 9); 0 live firms |
| Does the `/mcp` endpoint change? | Behaviour no; code yes (extraction). `features/ai/mcp_server` + `features/api` MCP scenarios guard it |

### ③ Investigation

The tool loop, run by the existing engine with the upgraded Customer Support provider.

| Owns | Reads / receives | Produces |
|---|---|---|
| The brief, the tool set, caps, saving | question, history, `code_rev`, user, entity keys | assistant message (+ `metadata`), broadcast |

**Tools of `FmCsChatProvider` after the change**

| Tool | Kind | Change |
|---|---|---|
| `SearchUserGuidesTool` | guides | unchanged |
| `SearchPastMessagesTool` | own history | unchanged |
| `EscalateToHumanTool` | escalation | unchanged |
| `FmRunQueryTool` | SQL | **removed** (D7) |
| `McpToolBridge.tools_for(...)` | data | **new** (④) |
| `SupportAssistantCode.tools(root:)` | code | **new** (⑤) |

**Engine hooks (defaults = today)**

| Hook on `BaseChatProvider` | Default | `FmCsChatProvider` |
|---|---|---|
| `self.runs_in_background?` | false | true |
| `answer_filter` | nil | `SupportAssistantAnswerFilter` |
| `turn_context(code_rev:)` | no-op | pins the code root, sets the recorder |
| `max_tool_iterations` | nil | 50 |
| `#message_metadata` | `{}` | `{code_rev:, data_as_of:, filtered:, request_id:, progress: [fixed labels]}` |

```mermaid
sequenceDiagram
    participant J as SupportAssistantTurnJob
    participant G as SupportAgentPolicy
    participant A as GenericChatAgent
    J->>G: support_assistant?(user, agent)
    alt refused
        J-->>J: broadcast "Not answered"
    else allowed
        J->>A: call(user_message_saved: true, code_rev)
        alt a tool call after the last answer was asked for
            A-->>J: auto-escalated answer
        else timeout 300 s
            J-->>J: broadcast "Not answered: timed out"
        end
    end
```

- **Queue / retries:** `:default`, `retry: false` (a retried LLM turn would double-bill and double-answer).
- **Idempotency:** the job skips if an assistant message for `request_id` already exists (`metadata["request_id"]`).
- **Keys:** `LlmService.ruby_llm_chat(entity:, model: support_agent.chat_model)` (unchanged).
- **Brief** (`FmCsChatProvider#system_prompt`): explain-only rules, the fixed access reply, "use code
  tools before explaining a value", "use data tools for figures", "link screens via `view_link`".
  The SQL placeholder and table list sections are removed.

**Worked examples:** [business-rules § 2](business-rules.md#2-answers-in-the-background--phase-1), [§ 10](business-rules.md#10-chats-that-must-not-change--every-phase)

**FAQ**

| Question | Answer |
|---|---|
| Does WhatsApp get the job? | It already runs in `WhatsappAgentJob`; it uses the same provider, so same tools and answer check |
| Does `ResponseJudgeJob` see code? | It judges the saved (filtered) answer only |

### ④ Data tools

MCP tools turned into chat tools, run as the user, plus 11 new tools.

| Owns | Reads / receives | Produces |
|---|---|---|
| Bridge, registry, new tools + YAML | tool args, `server_context {user:, entity:}` | JSON text; read-log row |

**New tools**

| # | Tool | Model | Narrowing rule | Phase |
|---|---|---|---|---|
| 1 | `list_investors` | `Investor` | — | 1 |
| 2 | `list_investor_kycs` | `InvestorKyc` | — | 1 |
| 3 | `list_notifications` | `Noticed::Notification` via record | `record_type` + `record_id` required | 1 |
| 4 | `list_email_bounces` | `EmailBounceEvent` | date window required (≤ 90 days) | 1 |
| 5 | `list_allocation_runs` | `AllocationRun` | — | 1 |
| 6 | `list_fund_formulas` | `FundFormula` | — | 1 |
| 7 | `explain_fund_formula` | `FundFormula` (`FundFormulaExplainer`) | one `id` | 2 |
| 8 | `explain_account_entry` | `AccountEntry` (`AccountEntryExplainerService`) | one `id` + `reporting_date` | 2 |
| 9 | `list_approvals` | `Approval`, `ApprovalResponse` | — | 2 |
| 10 | `get_workflow_status` | `WorkflowInstance` | one record | 2 |
| 11 | `list_import_uploads` | `ImportUpload` | — | 2 |
| 12 | `list_record_history` | audits via the record | `record_type` (allow-list) + `record_id`, latest 50 | 3 |

- `search_user_guides` from the note is **not** added: the chat already has `SearchUserGuidesTool`.
- Each: ontology YAML + tool class (`ontology "…"` + data-manager call) + named-field serialisation;
  `mcp_ontology.feature` covers every advertised filter.
- "Not found or no access" is one error text for a missing or unseen id (X12 of the note).

```mermaid
flowchart LR
    A["LLM args"] --> B["McpToolBridge#execute"] --> C["validation_error<br/>(ontology)"]
    C -- "invalid" --> E["error JSON<br/>naming valid fields"]
    C -- "ok" --> D["data manager<br/>policy_scope(user)"] --> R["named fields JSON"]
```

**Worked examples:** [business-rules § 3](business-rules.md#3-data-tools--phase-1), [§ 9](business-rules.md#9-new-mcp-tools--phases-1-2-3)

**FAQ**

| Question | Answer |
|---|---|
| Why does `explain_account_entry` take one id? | `account_entries` is the largest table; one row only (CLAUDE.md) |
| Do external clients get these? | Yes, through the registry, behind the same `/mcp` gate |

### ⑤ Code tools

Four read-only tools over the pinned copy.

| Owns | Reads / receives | Produces |
|---|---|---|
| Confinement, caps | `path`, `from`, `to`, `query`, `name` | lines / hits; read-log row |

| Tool | Input | Output | Caps |
|---|---|---|---|
| `search_code` | `query` (literal text by default; `regex: true` for a Ruby regex with `Regexp.timeout` 1 s — an invalid regex returns `{error: "invalid pattern: …"}`, never "no matches", E41), `path_prefix` | `[{path, line, text}]` | 50 hits, 200 chars, 3 s |
| `read_code` | `path`, `from`, `to` | numbered lines | 300 lines |
| `find_definition` | `name` | `[{path, line, kind}]` from `symbols.json` | 20 |
| `list_code_dir` | `path` | entries | 200 |

```mermaid
flowchart TD
    P["path"] --> A{"absolute, '..',<br/>NUL, '~'?"}
    A -- "yes" --> X["denied: path not allowed<br/>+ alert"]
    A -- "no" --> B{"realpath under<br/>root/rev/?"}
    B -- "no" --> X
    B -- "yes" --> C{"regular file,<br/>allowed ext?"}
    C -- "no" --> N["denied: not found"]
    C -- "yes" --> R["read lines"]
```

- Missing or excluded file → `not found` (outcome `denied`, reason `excluded_or_missing`): the LLM
  can't tell excluded from absent.
- Extensions: `.rb .erb .yml .yaml .md .js .rake .json` (`symbols.json` itself is hidden).
- No `eval`, `send`, `constantize`, shell or ERB on inputs.

**Worked examples:** [business-rules § 4](business-rules.md#4-code-tools--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| Why does a user regex get a timeout? | Catastrophic backtracking; Ruby 3.4 `Regexp.timeout` bounds it |
| Can it read the live app? | No; root is `shared/support_assistant_code/<rev>`, never `Rails.root` |

### ⑥ Code copy

Builds the copy at deploy and tells a turn where it is.

| Owns | Reads / receives | Produces |
|---|---|---|
| Extract variant, scan, swap, pruning | revision, `SUPPORT_ASSISTANT_EXCLUDED` | `<rev>/`, `symbols.json`, `current` |

- `SupportConsoleCodeArchive.extract(sha, dest, variant: :support_console)` = today, byte-identical.
- `variant: :support_assistant` adds `SUPPORT_ASSISTANT_EXCLUDED` (note §7 ⑥ groups: secrets,
  sign-in/2FA, tokens/OAuth, all `**/policies/**`, permissions/access code, security events,
  security initializers, security docs) using directory and name patterns.
- Security fixes F3 (2026-12-06, X66, X67) widened it, by three rules that each catch what the others miss:
  - **Paths:** sign-in between regions (`**/cross_site_*`, user sync), mobile sign-in, workflow magic links
    (`**/*magic_link*`), inbound signature and rate checks, `lib/middleware`, the CSRF and rack-parameter
    switches; `SUPPORT_ASSISTANT_INFRA_EXCLUDED` adds the docs naming a staging SSH address or CapHive's
    server IPs. The dev-restore password reset moved from `entity_setting.rb` to
    `entity_setting_dev_password_reset.rb` (excluded by name; `EntitySetting.disable_all` unchanged).
  - **Names:** `SECURITY_NAME_PATTERN` also matches `sign_in`/`signin` as a word, `login`, `magic_link`,
    `signature` (not `e_signature`), `cross_site`, `csrf`, `allowlist`, `rate_limit`.
  - **Content:** a file whose text has `OpenSSL::HMAC`, `secure_compare`, `MessageVerifier`, `otp_secret`,
    `valid_otp` or `encrypted_password` is dropped unless `not_security.yml` lists it with a reason; `db/`
    is skipped (the schema only names columns).
- The secret scan also catches an unquoted YAML value under a key/secret/token/password/license name, in
  `.yml`/`.yaml` only (X65; `config/newrelic.yml` held a licence key that way and was deleted).
- `SupportAssistantCodeCopy.build!(sha)`: extract → delete symlinks → `symbols.json` (Prism) →
  `SupportAssistantSecretScan` (in-repo regex set: AWS, OpenAI/Anthropic/Gemini, Slack, private keys,
  long base64/hex near `key|secret|token|password|license`, unquoted YAML values) → rename → swap `current` → keep 3.
- `SupportAssistantCodeCopy.current_rev` reads `current` once per turn.
- Drift guard: `features/ai/support_assistant/code_copy.feature` lists security-named files not
  excluded and not in `config/support_assistant/not_security.yml` → fails.

**Worked examples:** [business-rules § 5](business-rules.md#5-code-copy--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| What if the build fails on deploy? | The deploy continues; `current` stays; super users get an alert; the deploy log names the file |
| Disk use? | ~40 MB a revision × 3 |

### ⑦ Answer check

| Owns | Reads / receives | Produces |
|---|---|---|
| Rules of §1 explainer | draft text, entity's secret values (masked compare) | `Result(text, kinds, secret?)` |

- **A backstop, not the control (B18).** These are patterns; a reworded answer ("closing balance (with
  underscores)", camelCase, an access rule told without "role") passes them. What keeps code, sign-in logic
  and secrets out of answers is what the code copy holds (card ⑥).
- Order: access explanation → secret shapes → fenced code → indented code (X73) → raw HTML tags, a tool's
  chart markup kept (F2) → any IPv4 address, versions kept (X68) → paths → camelCase after `def`/`class`
  (X74) → identifiers → > 50 % check.
- **Layout-preserving (D14):** the check works line by line and never removes the layout's own
  markup — `##` section headings, `- **Label:** value` key figures, markdown table pipes and rows,
  `✓`/`✗` check bullets, numbered What to do steps, follow-up bullets, or a chart a tool returned in
  Details. Only the offending fragment inside a line is removed; a table row loses the cell text, not
  the row. The > 50 % rule counts text characters, not markup.
- Access detection: phrase list (`role`, `permission`, `access right`, `policy`, `not allowed to see`,
  `isn't authorised`) in a sentence about a person/user; tuned on H/E/X fixtures to avoid flagging
  "Fund Manager" as a job title in figures.
- Secret alert: `SupportAssistantReadFlaggedNotifier` with reason `secret_in_answer`.

**Worked examples:** [business-rules § 6–7](business-rules.md#6-answer-check--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| False positives on numbers? | ₹, dates, %, ids and plain words are never matched; fixtures cover them |
| Why replace the whole answer for access talk? | Partial removal could still leak the rule |

### ⑧ Read log and alerts

| Owns | Reads / receives | Produces |
|---|---|---|
| `support_assistant_reads`, notifier, admin page, retention | each tool call's name, argument summary, outcome | rows; bell alerts |

| Alert reason | When |
|---|---|
| `blocked_path` | a code read denied for path rules (absolute, `..`, outside root) |
| `secret_in_answer` | the answer check removed a secret shape |
| `many_denials` | one user ≥ 10 denied reads in a day (first crossing only) |

- Argument summary: tool + path or ransack keys (values truncated to 100 chars); never results.
- `SupportAssistantReadRetentionJob` nightly: delete rows older than 90 days, in id batches.
- Admin › Support Assistant Reads: `super` only (`SupportAssistantReadPolicy`).

**Worked examples:** [business-rules § 8](business-rules.md#8-read-log-and-alerts--phase-1)

**FAQ**

| Question | Answer |
|---|---|
| Why not alert on "excluded file" reads? | The LLM probes normally; only path-rule denials and volume are signals |
| Can a GP see the log? | No |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Window {
        class SupportAgentChatsController {
            <<Controller>>
            +create()
        }
        class SupportAssistantTurnJob {
            <<Job>>
            +perform(user_id, agent_id, session_id, request_id)
        }
    }
    namespace Gate {
        class SupportAgentPolicy {
            <<Policy>>
            +support_assistant?()
        }
        class McpGovernance {
            <<Service>>
            +check(user, entity, application)$
        }
    }
    namespace Engine {
        class BaseChatProvider {
            <<Service>>
            +runs_in_background?()$
            +answer_filter()
            +turn_context(code_rev)
            +message_metadata()
        }
        class FmCsChatProvider {
            <<Service>>
            +tools()
            +system_prompt()
        }
        class GenericChatAgent {
            <<Operation>>
            +persist_conversation()
        }
    }
    namespace DataTools {
        class McpToolBridge {
            <<Service>>
            +tools_for(user, entity, recorder)$
        }
        class McpToolRegistry {
            <<Service>>
            +for(user)$
        }
    }
    namespace CodeTools {
        class PathGuard {
            <<Service>>
            +resolve(root, path)
        }
        class ReadCode {
            <<Tool>>
            +execute(path, from, to)
        }
        class SupportAssistantCodeCopy {
            <<Service>>
            +build!(sha)$
            +current_rev()$
        }
    }
    namespace Safety {
        class SupportAssistantAnswerFilter {
            <<Service>>
            +call(text)
        }
        class SupportAssistantRead {
            <<Model>>
            +record_read!()$
        }
        class SupportAssistantReadFlaggedNotifier {
            <<Notifier>>
        }
    }
    BaseChatProvider <|-- FmCsChatProvider
    SupportAgentChatsController --> SupportAgentPolicy
    SupportAgentChatsController --> SupportAssistantTurnJob
    SupportAssistantTurnJob --> GenericChatAgent
    GenericChatAgent --> FmCsChatProvider
    FmCsChatProvider --> McpToolBridge
    McpToolBridge --> McpToolRegistry
    FmCsChatProvider --> ReadCode
    ReadCode --> PathGuard
    ReadCode --> SupportAssistantCodeCopy
    FmCsChatProvider --> SupportAssistantAnswerFilter
    ReadCode --> SupportAssistantRead
    McpToolBridge --> SupportAssistantRead
    SupportAssistantRead --> SupportAssistantReadFlaggedNotifier
    SupportAgentPolicy --> McpGovernance
```

### Data model and schema changes

```mermaid
erDiagram
    users ||--o{ support_assistant_reads : "asked"
    entities ||--o{ support_assistant_reads : "of firm"
    agent_chat_sessions ||--o{ support_assistant_reads : "in"
    agent_chat_messages ||--o{ support_assistant_reads : "for answer"
    support_assistant_reads {
        bigint id PK
        bigint user_id FK
        bigint entity_id FK
        bigint agent_chat_session_id FK
        bigint agent_chat_message_id FK "null until saved"
        string request_id "turn key"
        string tool "read_code, list_investors"
        string argument_summary "path or filter keys, 255"
        string outcome "ok | denied | error"
        string reason "blocked_path, excluded_or_missing"
        boolean flagged
        string code_rev "40"
        datetime created_at
    }
    entities {
        bigint permissions "NEW bit enable_support_assistant"
    }
    agent_chat_messages {
        json metadata "NEW keys code_rev, data_as_of, filtered, request_id"
    }
```

**Indexes:** `support_assistant_reads`: `[entity_id, created_at]`, `[user_id, created_at]`, `[flagged, created_at]`, `[agent_chat_session_id]`, `[request_id]`.

**Schema changes**

**`support_assistant_reads`** (new): the audit of every tool call the assistant makes, without contents.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `user_id` | Added, bigint, not null | Who asked; alerts and per-user denial counts |
| `entity_id` | Added, bigint, not null | Which firm; admin filter; tenant column |
| `agent_chat_session_id` | Added, bigint | Link to the conversation for review |
| `agent_chat_message_id` | Added, bigint, null | Link to the answer once saved |
| `request_id` | Added, string(64) | Ties reads to one turn before the answer exists |
| `tool` | Added, string(60), not null | Which tool ran |
| `argument_summary` | Added, string(255) | What was asked (path/keys), never results |
| `outcome` | Added, string(10), not null | ok / denied / error |
| `reason` | Added, string(60) | Why denied/flagged |
| `flagged` | Added, boolean, default false | Alert rows for the admin filter |
| `code_rev` | Added, string(40), not null | Which copy was read |
| `created_at` | Added | Retention and per-day counts |
| `[entity_id, created_at]` | Index | Admin list per firm |
| `[user_id, created_at]` | Index | Daily denial count |
| `[flagged, created_at]` | Index | Flagged filter |
| `[agent_chat_session_id]` | Index | Conversation drill-down |
| `[request_id]` | Index | Attach reads to the saved message |

**Changes to existing models (flagged for approval):**
- `EntityEnabled` `permissions`: append `enable_support_assistant` **last** (no bit moves).
- `agent_chat_messages.metadata`: new keys only (no column change).
- `FmRunQueryTool`, `FmQueryScope`: no longer offered by the Customer Support chat; classes kept (D7).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `authorize support_agent, :support_assistant?` | Window never decides access |
| ② → ③ | job args: `user_id, support_agent_id, session_id, request_id` (ids only) | Job reloads and re-checks |
| ③ → ④ | `tool_class.call(server_context: {user:, entity:}, **args)` → `MCP::Tool::Response` | Tools never see the session |
| ③ → ⑤ | `tool.execute(**args)` with root pinned per turn | Root fixed at turn start |
| ⑤ → ⑥ | `File.read` under `SupportAssistantCodeCopy.root(rev)` | Read-only |
| ③ → ⑦ | `filter.call(text)` → `Result(text, kinds, secret?)` | Filter has no I/O except the notifier |
| ⑦ → ① | saved message + broadcast | Only filtered text is stored |
| ④/⑤ → ⑧ | `SupportAssistantRead.record_read!(context, tool:, summary:, outcome:, reason:)` | Logging never fails the tool |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Support Assistant read flagged | blocked path / secret in answer / ≥ 10 denials a day | CapHive `super` users | In-app bell (`SupportAssistantReadFlaggedNotifier`, no email/WhatsApp) | No (internal) | On | Per flagged row; `many_denials` once per user per day |
| Customer Support escalation | auto-escalate when a tool is called after the last answer was asked for | CS team (existing escalation mailer) | Email + escalation page (exists) | No | On (unchanged) | Once per session (existing) |
| Code copy build failed | secret scan finding at deploy | CapHive `super` users | In-app bell (same notifier, reason `build_scan_failed`) | No | On | Once per revision |
| Investor-facing | — | — | — | — | — | Nothing is sent to investors: the assistant only reads |

### Cross-cutting concerns

#### Transactions and queries

- Saving a turn: user message (request), assistant message + read-log `agent_chat_message_id`
  backfill by `request_id` (job) in one transaction.
- Data tools: existing data managers (Ransack + `policy_scope`), row limits from the ontology.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Turn timeout / LLM error | the user | window "Not answered" | logged with `request_id` |
| Tool raises | nobody; LLM gets `{error}` | read log `error` | ExceptionNotifier as today |
| Code copy build fails | `super` | bell | deploy log names the file |
| Copy missing on a box | the user | answer without code tools ("couldn't explain") | logged warning |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | New code in `app/packs/ai/support_assistant`; bridge/registry/governance in `ai/mcp_server` | `ai/support_console` | package.yml deps on `ai/mcp_server`, `ai/support_agents` |
| 2 | Thin controllers | Controller authorizes + enqueues; logic in job, provider, services | `AssistantsController#ask` | ①③ |
| 3 | Single responsibility | One box per job (gate, bridge, guard, filter, log) | — | all |
| 4 | Reuse before you add | `GenericChatAgent`, chat kit, `AiChatItem`, escalation, judge, `SupportConsoleCodeArchive`, `BaseNotifier`, Administrate dashboard; existing-model changes flagged above | Support Console | ③⑥⑧ |
| 5 | Configuration as data | Permission bit per firm; caps as constants (no per-firm need yet) | `EntityEnabled` | ② |
| 6 | Explicit state machines | not needed — no stored status (turn states derived) | — | — |
| 7 | Append-only audit records | Read-log rows written once | `support_console_queries` | ⑧ |
| 8 | Background work | `SupportAssistantTurnJob` (no retry, idempotent by `request_id`); nightly retention as a Sidekiq::Cron job in `config/initializers/sidekiq.rb` (next to `SupportConsoleRetentionJob`) | `AssistantQueryJob`, `SupportConsoleRetentionJob` | ③⑧ |
| 9 | Notifications | Noticed `BaseNotifier`, bell only | `SupportConsoleQueryFlaggedNotifier` | ⑧ |
| 10 | UI | Turbo stream + broadcast; existing partials; no CSS | `assistants/ask.turbo_stream` | ① |
| 11 | Queries and data | Ransack via ontology allow-list; one-id rules for big tables | MCP tools | ④ |
| 12 | AI | `LlmService.ruby_llm_chat(entity:)`; AI in jobs; output filtered | `GenericChatAgent` | ③⑦ |
| 13 | Rollout | Per-firm permission; Phase 0 spike, Phases 1–3 shippable alone | — | ② |
| 14 | YAGNI / DRY | No new assistant class; no guide MCP tool; one tool list | — | ③④ |

#### Performance

- Turns: 5–50 tool calls, 30–240 s, in Sidekiq; never in a request.
- Code search: linear scan of ~6k files per `search_code` with an early stop at 50 hits; files read lazily.
- Large tables: `explain_account_entry` one id; `list_record_history` latest 50 of one record;
  `list_notifications` one record; bounces need a window.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Dashboard panel render (gate) | 1 agent | ≤ 4 | entity + setting + roles memo | gate memoised per request |
| `create` (CS) | 1 message | ≤ 8 | — | — |
| Window frame (index) | ≤ 30 messages, ≤ 20 sessions | ≤ 10 (as today) | `includes(:feedback)` (exists) | — |
| `SupportAssistantTurnJob` excl. tools | 1 turn | ≤ 15 | history in one query | — |
| Each data tool call | ≤ ontology limit | ≤ 6 | data-manager `includes` | named fields only |
| Read log writes | per call | 1 insert | — | — |
| Admin › Support Assistant Reads | 25 a page | ≤ 6 | `includes(:user, :entity)` | — |
| Retention job | batches of 1,000 | 1 per batch | id-range delete | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `support_assistant?` on render, create, job; data via `policy_scope` in tools; admin log `SupportAssistantReadPolicy` (super) | ②④⑧ | X1–X12, X38–X39 |
| 2 | Tenant isolation | Agent `belongs_to_entity?`; tools as the user; one "not found or no access" error | ②④ | X13–X14, X41, X43–X45 |
| 3 | Mass assignment | `create` permits `message, session_id, new_session, request_id` only | ① | X9 |
| 4 | No code from data | No `constantize`/`send` on LLM input; tool names map through the registry hash; `record_type` allow-list hash for history/notifications | ④⑤ | X16, X42 |
| 5 | Injection | Ransack via ontology; code search uses `Regexp` with timeout, no shell | ④⑤ | X17, E19 |
| 6 | Background jobs | Ids only; reload user/agent/session within the entity; re-check gate | ③ | X10 |
| 7 | Files and documents | Document text from `get_document` is untrusted; code reads confined | ⑤ | X33 |
| 8 | AI / LLM | Read-only tools; the code copy's contents (the control, B18) with the answer check as a backstop; firm's provider; no write tools; prompt-injection walkthrough; step labels never carry tool arguments | ③⑦ | X27–X37, X47 |
| 9 | Webhooks, tokens, links | No tokens minted (in-process MCP) | ④ | N/A — no tokens |
| 10 | Rate limiting and cost | 50 calls and 300 s per turn; one running turn per conversation; **50 questions per user per day**, web and WhatsApp together (`SupportAssistantLimits`: a Redis counter checked and incremented under the user's row lock, so deleting conversations gives nothing back; the larger of it and today's saved questions wins — X70, E55, E56), Customer Support branch only — a rack-attack rule on the shared chats URL would also hit the LP chat) | ①③ | E4–E6, E40, E55, E56, X70 |
| 11 | Audit and logging | Read log; no contents; permission change audited (entity audited) | ⑧ | H2, H17 |
| 12 | Verification | Brakeman/bundler-audit clean; `features/security/support_assistant_isolation.feature` | all | X2, X5, X8, X9, X13 (security/support_assistant_isolation.feature) |
| 13 | Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 | File names from data | Code paths from the LLM go through `PathGuard` (realpath, no symlinks) | ⑤ | X18–X24 |
| 15 | Hosts and URLs | `view_link` built from routes, not stored hosts | ④ | N/A — existing helper |
| 16 | Enforce at the endpoint | Same policy rule for button, POST, job, WhatsApp | ② | X2, X5, X10, X11 |
| 17 | Impersonation | If a support user is signed in as a client ("Login as", `support_user_id`), the panel is hidden and the gate refuses. Support's own login in the firm is allowed (changed 2026-12-14) | ② | X7, H41 |
| 18 | Second person on money | N/A — read-only | — | — |
| 19 | Verification flags | N/A — no flags written | — | — |
| 20 | Security events | Permission toggle is a CapHive admin action already recorded by the entity audit; flagged reads use the notifier, not `SecurityEvents` (not a credential/role change) | ②⑧ | H2 |
| 21 | PII and secrets | Copy excludes secrets and sign-in code by path, name and content (the control); scan, including unquoted YAML; answer check as a backstop; read log stores no results | ⑥⑦⑧ | X25–X26, X30–X31, E26, X65–X68 |
| 22 | Emails that carry access | N/A — bell only | — | — |
| 23 | Front end | Answers render through the chat kit's sanitised markdown (exists); no outside images | ① | E24 |
| 24 | Inbound and switch-on | Permission off by default; post-deploy step switches the pilot firm | ② | post-deploy |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and
feature — lives in [business-rules.md](business-rules.md) (H1–H34, E1–E41, X1–X47). The cards above
cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only, under `features/ai/support_assistant/`, `features/api/mcp_coverage_tools.feature`
  and `features/security/support_assistant_isolation.feature`; every When drives the real window
  (rack_test/Playwright) except the deploy-build rows, which run the rake task (no screen exists).
- A **scripted LLM** (`features/support/scripted_llm.rb`) stands in for `LlmService.ruby_llm_chat`:
  it plays a list of tool calls through the **real** tool objects, then a final text, so confinement,
  scoping and the answer check run for real.
- Every scenario has an `# ID — …` comment; code comments name the IDs of their paths.
- Guard runs: `features/ai/lp_assistant`, `features/ai_chat`, `features/customer_support_agent`,
  `features/ai/mcp_server`, `features/api` (MCP), Support Console features — unchanged and green.

### Risks and open questions

- LLM misreads code → answers show the user's own figures; 👎 + escalation; judge on.
- A security file with an unusual name slips into the copy → pattern exclusions + the drift guard (E22).
- Secret in newly included `config/`/`lib/` → scan gate keeps the previous copy (X25).
- Access detector false positives → fixtures in business-rules § 6–7; tuned before the Phase 1 gate.
- Cost per turn higher than other chats → cap 25; token counts in `ruby_llm` usage (exists).
- Engine hook regressions for LP/Support Console → hooks default to no-ops; guard runs every phase.

No open questions.

### Changes made while building (2026-12-05)

| # | Planned | Built | Why |
|---|---|---|---|
| B1 | `SupportAssistantCode::PathGuard`, `…::SearchTool` (namespaced) | Flat names: `SupportAssistantPathGuard`, `SupportAssistantSearchCodeTool`, `SupportAssistantReadCodeTool`, `SupportAssistantFindDefinitionTool`, `SupportAssistantListCodeDirTool`, `SupportAssistantCodeCopy`, `SupportAssistantSecretScan`, `SupportAssistantSymbolIndex` | Every folder under `app/packs/**` is an autoload root, so constants are flat |
| B2 | `GenericChatAgent(user_message_saved:)` | `assistant_message:` + `question_message:` (the placeholder pattern): the controller saves the question and a "Working…" placeholder, the job fills the placeholder | Jobs run inline in tests; broadcasting into a placeholder that already exists avoids the race of creating rows in the job |
| B3 | `explain_fund_formula` wraps `FundFormulaExplainer`; `explain_account_entry` wraps `AccountEntryExplainerService` | Both return the stored facts (expression, description, saved explanation; the entry's breakdown) and the assistant's own model explains them | `FundFormulaExplainer` calls CapHive's Gemini key, which breaks decision "the firm's own LLM keys"; a nested LLM call per lookup also doubles cost |
| B4 | `list_allocation_runs` reads `AllocationRunPolicy::Scope` | Runs of the funds in the user's `Fund` scope | `FundBasePolicy::Scope` calls `AllocationRun.for_company_admin`, which does not exist; the app shows runs under their fund. The existing policy is left unchanged |
| B5 | Security exclusions by folder and name | Also `config/application.rb` | It holds the local/test ActiveRecord encryption keys; found by running the scan over the real tree |
| B6 | Secret scan shapes | "Assigned secret" ignores identifier values (`foreign_key: 'some_long_name'`); "Private key" needs a key body line under the header | The real tree had 4 false positives that would have refused every deploy's copy; `code_copy.feature` now builds the real committed tree and expects a clean scan |
| B7 | Retention job daily `0 21 * * *` | Purge daily as planned; a second schedule of the same job ("stale_turns") every 10 minutes closes turns a restart left running, aged from when the turn started | Otherwise the question box stays disabled until the next daily run |
| B8 | X11 | As agreed, and its consequence: LP investors on WhatsApp no longer get "Platform support" (they fail the firm's gate); `whatsapp_interactive_options.feature` H5 updated | The Support Assistant reads firm data and code as the asking user; it is for the firm's own team |
| B9 | `SUGGESTED_QUESTIONS` | On `FmCsChatProvider`; the window uses them for background providers, so `SupportAgent#sample_questions` is unchanged | No change to the existing model |
| B10 | Test fixture under `features/fixtures/support_assistant_code` | `test/fixtures/support_assistant_code` | Cucumber loads every `.rb` under `features/`, so the fixture's stand-in `CapitalCommitmentPolicy` replaced the real one in every test process (an investor's statement API call was refused) |
| B11 | `list_record_history` hides credential-like fields | Also personal and bank details (address, birth date, bank, IFSC, email, phone, verification payloads) and every field the model's ontology marks `unavailable` (X48) | `InvestorKyc` audits every column; code review finding 1 |
| B12 | Allocation runs through `AllocationRunPolicy` | `McpRecordLookup.allocation_runs_for`: runs of funds where `FundPolicy#update?` holds (the allocate screen's rule); none for an investor persona (X49, X50). Used by `list_allocation_runs` and by record lookups of type `AllocationRun` | `FundBasePolicy::Scope` calls scopes `AllocationRun` lacks (a `NoMethodError` for every GP); code review findings 3, 4 |
| B13 | Code copy exclusions | Also ops and monitoring code (`lib/tasks`, `lib/dr`, `config/initializers/observability`, restore runbooks, …) and security code whose names don't say so (tenant query scopes, access rights, the MCP controller, sign-in-as, the webhook address guard) (X53) | They named private server addresses; code review finding 2. `user.rb` stays in: it is the model most answers need |
| B14 | One turn per conversation (composer only) | Also on the server: the user's row is locked while the duplicate check and the saves run, and a conversation with a turn queued or running refuses a new question (E42) | Concurrent posts could start two paid turns; finding 5 |
| B15 | Stale turns aged from creation | From the turn's `started_at`; a queued turn is given 30 minutes; the window is refreshed after closing (E43) | A turn waiting on a busy queue was cut off while running; finding 6 |
| B16 | Answer check | An unclosed code block counts as code to the end; private IP addresses are removed (X51, X52); `search_code` checks its time budget per line and keeps the hits found so far | Findings 7, 8 |
| B17 | Chat context lists the firm's funds | Only the funds in the user's `Fund` scope | Finding 9 |
| B18 | The answer check keeps code out of answers (card ⑦) | The code copy's contents are the control; the answer check is a backstop. Built with it (security fixes F1–F7, `docs/security/support_assistant_security_fixes.md`): unquoted-YAML secret scan and `newrelic.yml` deleted (X65, E54); sign-in code, request guards and server-address docs out of the copy by path, name and content (X66, X67); any IPv4 removed from answers (X68); WhatsApp re-checks the gate and applies the web's limits through `SupportAssistantLimits` (X69, E55, E56); the daily cap counted in Redis under the user's lock, so deleting conversations gives nothing back (X70); a :rich answer keeps no classes of its own and outside links open in a new tab (X71); the firm's and user's names JSON-quoted in the prompt (X72); indented code, raw HTML and camelCase definitions removed (X73, X74) | Security review 2026-12-06: six reworded answers passed the pattern check unchanged |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| code-copy-check | all | `ls -l <deploy_to>/shared/support_assistant_code/current` on each app box | The deploy hook built the copy | `current` points at the deployed revision |
| scan-check | all | `bin/rails support_assistant:build_code_copy REVISION=$(cat REVISION) DRY_RUN=1` | Confirms the scan is clean | "scan clean" printed |
| pilot-switch | production_in | Admin › Entities › <pilot firm> › tick Enable MCP + Enable Support Assistant | Off by default | Pilot GP sees Need help? |
| pilot-switch-us | production_us | None until a US pilot is chosen — answer `skip no US pilot` | IN and US independent | — |
| qa-checklist | staging_in | Run `openspec/changes/add-support-assistant/qa-checklist.md` | Manual sign-off | Signed |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Part 1 picture, then cards ③ and ⑤ (engine hooks and confinement) |
| What proves the LP chat is unchanged? | Its files are not in the file map, and its features run at every phase gate |
| What happens if the copy is missing on a new box? | The code tools return "not available"; answers fall back to guides + data; logged |
