# WhatsApp Interactive Options — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/whatsapp-agent-chat/spec.md) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** Part 1 draws the idea in plain words, Part 2 the same picture with real
> names, Part 3 one card per box, Part 4 reference material. ①②③ mean the same box everywhere.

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
  - [① Reply reader](#-reply-reader)
  - [② Router](#-router)
  - [③ Choice set](#-choice-set)
  - [④ Assistant and ⑤ Answer splitter](#-assistant-and--answer-splitter)
  - [⑥ Choice sender](#-choice-sender)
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

- Every place the WhatsApp chat offers choices (assistant menu, fund menu, choices the assistant
  writes) goes through one **choice set** that is sent as WATI reply buttons, a WATI list, or the
  numbered text used today.
- It follows the web chat's pattern of an answer **section** the screen turns into buttons
  (`AiChatAnswerLayout` "Follow-ups"), adapted to WhatsApp with an "Options" section.
- A tap comes back on the existing webhook and is matched against the saved choice set, the same
  way typed numbers are matched today.

### The idea in one picture

```mermaid
flowchart LR
    R["① Reply reader<br/>message text or the tapped title"]
    D["② Router<br/>which menu is open?"]
    S["③ Choice set<br/>ordered choices, titles, matching"]
    A["④ Assistant<br/>answers the question"]
    P["⑤ Answer splitter<br/>pulls out the Options section"]
    X["⑥ Choice sender<br/>buttons, list or numbered text"]
    R -- "text or title" --> D
    D -- "match reply" --> S
    D -- "question or<br/>chosen option" --> A
    A -- "answer" --> P
    P -- "option bullets" --> S
    D -- "funds or<br/>assistants" --> S
    S -- "choices" --> X
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph SRC["Where choices come from"]
        M["Menu<br/>assistants or funds"]
        O["Options section<br/>written by the assistant"]
    end
    subgraph SET["One choice set"]
        C["Choice<br/>full text + title"]
    end
    subgraph OUT["How it is sent"]
        B["Reply buttons<br/>2-3"]
        L["List<br/>4-10"]
        N["Numbered text<br/>otherwise"]
    end
    M --> C
    O --> C
    C --> B
    C --> L
    C --> N
```

- Choices come from a menu the router builds or from the assistant's Options section.
- Whatever the source, they become one ordered **choice set** saved on the chat session.
- The set's size decides how it is sent; the order is the same in every form.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Choice | One option: full text plus a display title | "Domestic Opportunities Fund (INR)" / "Domestic Opportunities…" | `agent_chat_sessions.wa_metadata` |
| Choice set | Ordered choices offered in one message | 6 funds | `wa_metadata["fund_options"]` etc. |
| Title | What WhatsApp shows: ≤24 (row) / ≤20 (button) chars, unique | "Fund 1 (INR)" | Inside the choice |
| Options section | `## Options` + bullets ending an assistant answer | "- Show capital calls for Fund 1" | Not stored (stripped) |
| Pending options | The assistant's last choice set, valid for one reply | 2 options | `wa_metadata["pending_options"]` |
| Reply buttons | WATI interactive buttons message | *Capital calls* · *Distributions* | Not stored |
| List | WATI interactive list message | "Choose fund" | Not stored |
| Tapped reply | `listReply` / `buttonReply` / `interactiveButtonReply` on the webhook | title "One (INR)" | Not stored (logged) |

#### Choice set — one matcher for every menu

- **What:** an ordered list of choices; matches a reply by tapped title, by number, or by full
  text (case-insensitive).
- **Why:** today each menu matches only numbers, in its own code; one matcher keeps tap, number
  and name meaning the same thing everywhere.

| Source | Choices | Button text | On a match |
|---|---|---|---|
| Assistant menu | "Investment queries", "Platform support" | Choose | Selects the agent |
| Fund menu | Accessible funds | Choose fund | Selects the fund |
| Pending options | The assistant's bullets | Choose | Sends the full text to the assistant |

**What it does NOT cover:** fuzzy or partial matches ("capital" does not match "Capital calls").

```mermaid
sequenceDiagram
    actor I as Investor
    participant W as WATI
    participant D as Router
    participant S as Choice set
    D->>S: build from 6 funds
    S-->>D: rows in order
    D->>W: list "Choose fund"
    W-->>I: menu
    I->>W: taps "One (INR)"
    W->>D: listReply title "One (INR)"
    D->>S: match "One (INR)"
    S-->>D: choice 2, fund One
```

**Rules**
- Order is fixed when the set is built; row *n* and the typed number *n* are the same choice.
- Titles are shortened to fit and then de-duplicated within the set.
- Pending options are cleared by the next inbound message, matched or not.

### Walkthrough: one example, start to finish

Priya (LP, 6 funds, 2 assistants) chats on WhatsApp. Legend: ✓ done · ● we are here: waiting on
the investor · ○ not reached.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00 | Priya sends "show me my funds" | Reply reader (①) passes the text; the router (②) builds the assistant choice set (③); the choice sender (⑥) sends 2 buttons | ● Choose&nbsp;assistant<br>○ Choose&nbsp;fund<br>○ Ask |
| 2 | 10:00 | Priya taps *Investment queries* | ① reads `interactiveButtonReply`; ② matches it in ③ | ✓ Choose&nbsp;assistant<br>**● Choose&nbsp;fund**<br>○ Ask |
| 3 | 10:00 | Fund list arrives | ② builds 6 fund choices (③); ⑥ sends a list "Choose fund" | Same as row 2 |
| 4 | 10:01 | Priya types "9" by mistake | ② finds no match in ③; ⑥ re-sends the list with "Please choose a fund." | Same as row 2 |
| 5 | 10:01 | Priya taps *One (INR)* | ① reads `listReply`; ② matches choice 2 | ✓ Choose&nbsp;assistant<br>✓ Choose&nbsp;fund<br>**● Ask** |
| 6 | 10:02 | Priya asks "what can you show me?" | ② calls the assistant (④); the answer splitter (⑤) finds 3 bullets; ⑥ sends the text, then 3 buttons; ② saves pending options | Same as row 5 |
| 7 | 10:02 | Priya taps *Capital calls* | ② matches the pending option; ④ receives "Show capital calls for One (INR)" | Same as row 5 |
| 8 | 10:03 | WATI refuses a list (window closed) | ⑥ sends the same choices as numbered text and logs the refusal | Same as row 5 |

```
Fund 1 has 3 capital calls and 2 distributions so far.
What would you like to see?
┌────────────────────────────┐
│       Capital calls        │  ← title of "Show capital calls for One (INR)"
│       Distributions        │
│       Statement            │
└────────────────────────────┘
```

**What to notice**
- Tap, number and name go through one matcher (③), so row 4's mistake is handled like today.
- The assistant never sees a number: it gets the full option text (row 7).
- Failure to send interactively degrades to today's text, not to an error (row 8).

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | One choice set | All three menus share building, titles and matching | [③](#-choice-set) |
| 2 | Size decides the form | 2–3 buttons, 4–10 list, else numbered text | [⑥](#-choice-sender) |
| 3 | Options section | The assistant ends an answer with `## Options` bullets | [④⑤](#-assistant-and--answer-splitter) |
| 4 | Full text to the assistant | A tap sends the stored full option, never the short title | [②](#-router) |
| 5 | Taps are text | A tapped reply is read as its title and routed like typed text | [①](#-reply-reader) |

**FAQ**

| Question | Answer |
|---|---|
| Does anything need setting up? | No; it applies to every WhatsApp chat |
| Why not let the assistant call a tool to send buttons? | An answer section is simpler, testable as text, and mirrors the web chat (D1) |
| What if WATI's reply payload differs from what we expect? | ① reads `title`, then `text`, and logs the raw payload; typing still works |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    R["① WhatsappAgentJob<br/><i>reads text or tapped title</i>"]:::mod
    D["② WhatsappChatDispatcher<br/><i>routes by wa_state</i>"]:::mod
    S["③ WhatsappOptions<br/><i>orders, titles, matches</i>"]:::new
    A["④ GenericChatAgent<br/><i>answers; WhatsApp options rule</i>"]:::mod
    P["⑤ WhatsappOptions.split_answer<br/><i>strips the Options section</i>"]:::new
    X["⑥ WhatsappChatDispatcher#offer +<br/>WhatsappGeneralNotification<br/><i>buttons, list or text</i>"]:::mod
    R -- "message_text:" --> D
    D -- "match(text)" --> S
    D -- "user_message:" --> A
    A -- "ai_response" --> P
    P -- "[text, options]" --> S
    D -- "WhatsappOptions.new" --> S
    S -- "rows / buttons" --> X
    click R "#-reply-reader" "Open card ①"
    click D "#-router" "Open card ②"
    click S "#-choice-set" "Open card ③"
    click A "#-assistant-and--answer-splitter" "Open card ④"
    click P "#-assistant-and--answer-splitter" "Open card ⑤"
    click X "#-choice-sender" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in
[lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Reply reader | `WhatsappAgentJob#perform` | Text = tapped title, else `text`; logs raw reply | Sidekiq, per inbound message | Which text represents the message | [card ①](#-reply-reader) |
| ② | Router | `WhatsappChatDispatcher` | Builds menus, matches replies, calls the agent | Inside ① | Agent, fund, or option chosen | [card ②](#-router) |
| ③ | Choice set | `WhatsappOptions` (new PORO) | Titles, de-dup, match, metadata round-trip | Inside ② | Which choice a reply means | [card ③](#-choice-set) |
| ④ | Assistant | `GenericChatAgent#setup_ruby_llm_chat` | Adds the WhatsApp options rule to the prompt | Per agent turn | — | [card ④⑤](#-assistant-and--answer-splitter) |
| ⑤ | Answer splitter | `WhatsappOptions.split_answer` | Removes `## Options` and returns bullets | After ④ | Whether choices are offered | [card ④⑤](#-assistant-and--answer-splitter) |
| ⑥ | Choice sender | `WhatsappChatDispatcher#offer`, `WhatsappGeneralNotification.send_interactive_buttons` / `.send_interactive_list` | Sends the set in the right form | Inside ② | Buttons, list or text; fallback | [card ⑥](#-choice-sender) |

### One run, end to end

```mermaid
sequenceDiagram
    participant W as WATI
    participant J as WhatsappAgentJob
    participant D as WhatsappChatDispatcher
    participant O as WhatsappOptions
    participant G as GenericChatAgent
    participant N as WhatsappGeneralNotification
    W->>J: webhook (listReply title "One (INR)")
    J->>D: call(message_text: "One (INR)")
    D->>O: from_metadata(fund_options).match
    O-->>D: choice 2 (fund_id 12)
    D->>N: send_session_message("Great! ...")
    W->>J: webhook (text "what can you show me?")
    J->>D: call(message_text:)
    D->>G: call(user_message:, channel: whatsapp)
    G-->>D: ai_response with "## Options"
    D->>O: split_answer(ai_response)
    O-->>D: [text, 3 options]
    D->>N: send_session_message(text)
    D->>N: send_interactive_buttons(3 buttons)
    D->>D: wa_metadata["pending_options"] = set
```

### Lifecycles

Stored state `agent_chat_sessions.wa_state` is unchanged; the new pending options are a stored
flag inside `wa_metadata`.

```mermaid
stateDiagram-v2
    [*] --> none
    none --> offered: answer has<br/>2-10 options
    offered --> none: next message<br/>(matched or not)
    offered --> offered: next answer<br/>has options
    none --> none: answer without<br/>options
```

- `none` / `offered` are stored as the absence / presence of `wa_metadata["pending_options"]`.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| WhatsApp assistant menu | "1 - … Reply with the number." | 2 reply buttons | Investors with 2 assistants |
| WhatsApp fund menu | Numbered text | List "Choose fund" (≤10 funds) | Investors with 2+ funds |
| Assistant answers with choices | Choices inside the text | Text, then buttons or a list | Investors |

Mockups and messages: [proposal › What you see](proposal.md#what-you-see).

**Screen standards:** N/A — no CapHive screen is added or changed; WhatsApp renders the messages.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Assistant offers choices as a `## Options` answer section | Mirrors web Follow-ups; no new tool |
| D2 | 2–3 → buttons, 4–10 → list, else numbered text | WhatsApp's limits; nicest form per size |
| D3 | One `WhatsappOptions` for all menus | One matcher, one title rule |
| D4 | Match by title, number or full text | WATI rows carry no ID |
| D5 | Keep choice sets in `wa_metadata` | Existing JSON column; no migration |
| D6 | Fall back to numbered text when WATI refuses | Never leave the investor without choices |
| D7 | Pending options last one message | Avoids stale taps changing meaning |

#### D1. Options section, not a tool

- **Problem:** the assistant needs a way to say "these are choices", e.g. "Capital calls / Distributions".
- **Decision:** a WhatsApp-only prompt rule (`WhatsappOptions::INSTRUCTIONS`) asks for a trailing `## Options` bullet list; ⑤ parses it.
- **Why:**
  - Same idea as the web "Follow-ups" section the team already uses.
  - Plain text: testable without an LLM, harmless if the model ignores it.
  - Works with every provider `LlmService` supports.
- **Not chosen:** a `present_options` tool — needs tool plumbing per provider and a second send path inside the agent.
- **Where:** `GenericChatAgent#setup_ruby_llm_chat`, `WhatsappOptions.split_answer`.

#### D2. Form by size

- **Problem:** WhatsApp buttons allow 3, lists 10; e.g. 12 funds fit neither.
- **Decision:** 2–3 → `send_interactive_buttons`; 4–10 → `send_interactive_list`; else today's numbered text.
- **Why:**
  - Buttons are one tap; lists two.
  - Numbered text is the known-good path for anything else.
- **Not chosen:** paging lists ("More funds…") — extra state for a rare case.
- **Where:** `WhatsappChatDispatcher#offer`.

#### D3. One choice-set class

- **Problem:** agent menu and fund menu each build and match their own numbered hashes.
- **Decision:** `WhatsappOptions` builds, titles, matches and (de)serialises every set.
- **Why:**
  - Three callers (assistants, funds, pending options).
  - Tap and number can never disagree on order.
- **Not chosen:** adding titles inside each existing menu method — triplicates the 24/20-char rules.
- **Where:** `app/packs/ai/support_agents/services/whatsapp_options.rb`.

#### D4. Match by title, number or full text

- **Problem:** WATI list rows and buttons have no ID; e.g. two funds "Growth Fund Series A/B (INR)" both shorten to "Growth Fund Series A/B…".
- **Decision:** titles are made unique within a set (suffix " 2", " 3" inside the limit); a reply matches the first choice whose title, number or full text equals it, case-insensitively.
- **Why:**
  - Unique titles make a tap unambiguous.
  - Typed numbers and names keep today's behaviour.
- **Not chosen:** encoding an ID in the description — visible to investors and still not echoed reliably.
- **Where:** `WhatsappOptions#match`.

#### D5. Choice sets in `wa_metadata`

- **Problem:** the reply arrives in a later job; the set must survive between messages.
- **Decision:** store each set as an ordered array of `{text, title, value}` under its existing key (`agent_options`, `fund_options`) or `pending_options`.
- **Why:** the column already holds menus today; sessions expire after 30 minutes.
- **Not chosen:** a new table — nothing needs querying.
- **Where:** `AgentChatSession#wa_metadata`; `WhatsappOptions#to_metadata` / `.from_metadata` (which also reads today's numbered-hash shape so menus open during a deploy still work).

#### D6. Fallback to numbered text

- **Problem:** WATI can refuse an interactive message (window closed, bad length).
- **Decision:** a non-success response or an exception sends the same set as numbered text and logs a warning.
- **Why:** the investor always gets choices; typed numbers match the same set.
- **Not chosen:** raising — the dispatcher already swallows errors, leaving silence.
- **Where:** `WhatsappChatDispatcher#offer`.

#### D7. Pending options last one message

- **Problem:** a tap on an old message's button could arrive after a new question.
- **Decision:** the next inbound message clears `pending_options`; an unmatched message goes to the assistant as typed.
- **Why:** a stale tap then reads as a normal question, which the assistant can still answer.
- **Not chosen:** keeping a history of sets — ambiguity about which set a "2" means.
- **Where:** `WhatsappChatDispatcher#handle_active_session`.

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | Assistant menu choices are the short labels "Investment queries" / "Platform support"; their explanations ("view fund data, SOA, performance"…) moved into the message body | The old labels were longer than the 20-character button limit and would have been cut |
| 2 | An answer that fits 1,024 characters is itself the buttons/list message body; a longer one is sent first, followed by "Choose one:" with the choices | Keeps the buttons directly under the answer, as in the proposal mockup (see lld.md › External Integrations) |
| 3 | Shortened titles drop trailing spaces before "…" ("Domestic Opportunities…", not "Domestic Opportunities …") | ActiveSupport `truncate` kept the space |
| 4 | Pending options are cleared at the start of every active-chat message, including "thanks"/"bye" and feedback replies | D7 says "next message, matched or not"; clearing first covers every branch |
| 5 | Unmatched replies re-offer the same set: "Please choose one of these." (assistants) and "Please choose a fund." (funds) | Replaces "Please reply with a valid number.", which no longer fits a tap-first menu |
| 6 | Post-deploy steps gained `wa-qa-checklist` (staging_in) | The QA checklist is run on staging after deploy |

**FAQ**

| Question | Answer |
|---|---|
| What if the assistant writes "Options" mid-answer? | Only a trailing `## Options` section is parsed (⑤) |
| Do old in-flight menus break on deploy? | No; `from_metadata` reads the old numbered-hash shape (D5) |
| Why not page lists over 10? | Rare; numbered text already works (D2) |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① Reply reader

Turns an inbound WATI webhook into the text the router handles.

| Owns | Reads / receives | Produces |
|---|---|---|
| Choosing the message text | `params[:listReply]`, `[:buttonReply]`, `[:interactiveButtonReply]`, `[:text]` | `message_text:` for ② |

```mermaid
flowchart TD
    A["Webhook params"] --> B{"listReply /<br/>buttonReply /<br/>interactiveButtonReply?"}
    B -- "yes" --> C["title, else text,<br/>else payload"]
    C --> L["log raw reply"]
    L --> E["message_text = it"]
    B -- "no" --> F["message_text = text"]
```

- Each reply field may be a Hash or a JSON string; both are read.
- Blank result and blank `text` → nothing is dispatched (today's behaviour for empty messages).

**Worked examples:** H4, E10.

**FAQ**

| Question | Answer |
|---|---|
| Why log the raw reply? | WATI's reply shape is undocumented; the first live tap confirms it |
| Is the phone number logged? | No; message id and reply only |

### ② Router

The existing state machine; it now builds menus as choice sets, matches replies through them, and
owns pending options.

| Owns | Reads / receives | Produces |
|---|---|---|
| `wa_state`, `wa_metadata` keys | `message_text`, session | Agent/fund selection, `user_message` for ④ |

```mermaid
flowchart TD
    M["active message"] --> P{"pending_options<br/>match?"}
    P -- "yes" --> F["user_message =<br/>option full text"]
    P -- "no" --> T["user_message =<br/>message"]
    F --> C["clear pending"]
    T --> C
    C --> G["call agent ④"]
    G --> S["split answer ⑤"]
    S --> O{"2-10 options?"}
    O -- "yes" --> X["send text, offer ⑥,<br/>save pending"]
    O -- "no" --> Y["send text"]
```

- `menu`, goodbye and feedback handling keep their current order, before pending options.
- Fund selection reply text is unchanged.

**Worked examples:** H1, H5, E1, E2, E7, E8, X3.

**FAQ**

| Question | Answer |
|---|---|
| Does feedback YES/NO conflict with options? | Feedback flags are checked first, as today |
| Agent selection still rewrites the message? | Yes, "I'd like assistance with the platform." for support |

### ③ Choice set

A small PORO: ordered choices with full text, display title and an opaque value.

| Owns | Reads / receives | Produces |
|---|---|---|
| Title shortening, de-dup, matching | `[{text:, value:}]` | rows, buttons, numbered text, metadata |

- Row title ≤ 24, button title ≤ 20; shortened with "…"; description = full text cut to 72 when shortened.
- De-dup appends " 2", " 3"… within the limit.
- `match(reply)`: exact title, number `"1".."n"`, or full text — all case-insensitive, stripped.

**Worked examples:** E4, E5, E9.

**FAQ**

| Question | Answer |
|---|---|
| Why a PORO, not a model? | No persistence of its own (D5) |

### ④ Assistant and ⑤ Answer splitter

④ adds `WhatsappOptions::INSTRUCTIONS` to the prompt when `channel == "whatsapp"`; ⑤ splits a
trailing `## Options` (also `**Options**` / `Options:`) section into bullets.

| Owns | Reads / receives | Produces |
|---|---|---|
| The prompt rule; the section parser | `ai_response` | `[text_without_section, options]` |

- Fewer than 2 or more than 10 bullets → `[original_text, []]` (spec: options stay as text).
- Splitting happens before `WhatsappResponseFormatter.format`, which still formats the text.

**Worked examples:** H2, H3, E6, E11, X2.

**FAQ**

| Question | Answer |
|---|---|
| Is the web prompt changed? | No; only the WhatsApp channel (E11) |

### ⑥ Choice sender

Sends a choice set: buttons, list or numbered text, with fallback.

| Owns | Reads / receives | Produces |
|---|---|---|
| Form choice, fallback | `WhatsappOptions`, body text, button text | WATI calls |

```mermaid
sequenceDiagram
    participant D as Dispatcher
    participant N as WhatsappGeneralNotification
    participant W as WATI
    D->>N: send_interactive_list(rows)
    N->>W: POST sendInteractiveListMessage
    W-->>N: 400 / ok false
    N-->>D: false
    D->>N: send_session_message(numbered text)
    D->>D: log warning
```

- New class methods return `true` only on HTTP 2xx with `ok != false` / `"Success"`.
- Uses the same endpoint/token resolution as `send_message` today.

**Worked examples:** H1, H2, E3, X1.

**FAQ**

| Question | Answer |
|---|---|
| Header or footer? | Not used; body + button text only |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace SupportAgents {
        class WhatsappOptions {
            <<Service>>
            +INSTRUCTIONS
            +new(choices)
            +split_answer(text)$
            +from_metadata(data)$
            +match(reply)
            +rows()
            +buttons()
            +numbered_text()
            +to_metadata()
            +size()
        }
        class WhatsappChatDispatcher {
            <<Service>>
            -offer(body, options, button_text)
        }
        class WhatsappAgentJob {
            <<Job>>
            -message_text_from(params)
        }
        class GenericChatAgent {
            <<Operation>>
        }
    }
    namespace Users {
        class WhatsappGeneralNotification {
            <<Job>>
            +send_interactive_list(params)$
            +send_interactive_buttons(params)$
        }
    }
    WhatsappAgentJob --> WhatsappChatDispatcher
    WhatsappChatDispatcher --> WhatsappOptions
    WhatsappChatDispatcher --> GenericChatAgent
    WhatsappChatDispatcher --> WhatsappGeneralNotification
    GenericChatAgent --> WhatsappOptions : INSTRUCTIONS
```

### Data model and schema changes

N/A — no tables or columns change; choice sets live in the existing `agent_chat_sessions.wa_metadata` JSON (D5).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `WhatsappChatDispatcher.call(user_id:, message_text:, conversation_id:)` | Unchanged signature |
| ② → ③ | `WhatsappOptions.new([{text:, value:}])`, `.from_metadata`, `#match` → choice or nil | ③ never sends |
| ② → ④ | `GenericChatAgent.call(..., user_message:, channel: "whatsapp")` | Unchanged |
| ④ → ⑤ | `ai_response` String | ⑤ is pure |
| ⑤ → ③ | `[String, Array<String>]` | — |
| ③ → ⑥ | `rows` (`{title, description}`), `buttons` (`{text}`), `numbered_text` | ⑥ owns WATI |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Assistant menu (buttons) | New WhatsApp chat with 2 assistants | The investor who messaged | WhatsApp session message | No | On | Once per inbound message |
| Fund menu (list) | LP assistant chosen, 2+ funds | The investor who messaged | WhatsApp session message | No | On | Once per inbound message |
| Assistant choices (buttons/list) | Answer with 2–10 options | The investor who messaged | WhatsApp session message | No | On | Once per answer |

- Internal users: none; nothing new is sent to staff.
- These replace text messages sent today; no template (paid) messages are added.
- Retries: `WhatsappAgentJob` has `retry: 0`, so no duplicate sends.

### Cross-cutting concerns

#### Transactions and queries

- Same reads as today (`Fund.for_investor`, eligible agents); one `update!` of `wa_metadata` per message.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| WATI refuses interactive message | Nobody (logged) | Rails log warn | Fallback text sent |
| Unexpected error in dispatcher | Nobody (logged) | Rails log error | Existing rescue in `#call` |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All code in `ai/support_agents`, plus the WATI client in `core/users` already used | `WhatsappGeneralNotification` | ③⑥ |
| 2 | Thin controllers | No controller change | `UsersController#whatsapp_webhook` | — |
| 3 | Single responsibility | ③ only models choices; ⑥ only sends | — | ③⑥ |
| 4 | Reuse before you add | WATI client, `wa_metadata`, answer-section idea | `AiChatAnswerLayout` | ③④⑥ |
| 5 | Configuration as data | Not needed — no per-entity setting | — | — |
| 6 | Explicit state machines | `wa_state` unchanged; pending flag drawn above | Dispatcher states | ② |
| 7 | Append-only audit | Not needed — no records written beyond chat messages (existing) | — | — |
| 8 | Background work | Already in `WhatsappAgentJob` | — | ① |
| 9 | Notifications | Session replies, not Noticed (as today) | — | ⑥ |
| 10 | UI | Not needed — no screen | — | — |
| 11 | Queries and data | No new queries | — | — |
| 12 | AI | Prompt rule + parsed output validated (2–10 bullets, lengths) | `AiChatAnswerLayout` | ④⑤ |
| 13 | Rollout | Ships on; fallback keeps old behaviour on refusal | — | ⑥ |
| 14 | YAGNI / DRY | One class for three menus; no paging | — | ③ |

#### Performance

- Per inbound message: unchanged query count plus at most two WATI calls (text + options).

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| `WhatsappAgentJob` with fund menu | up to 10 funds | ≤ 15 (unchanged) | `Fund.for_investor(...).to_a` once | No per-fund query when building rows |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | N/A — no controller action; webhook unchanged | — | — |
| 2 | Tenant isolation | Fund choices only from `Fund.for_investor(user)`; a matched fund id comes from the saved set, never from the reply | ②③ | H1, E2 |
| 3 | Mass assignment | N/A — no params permitted | — | — |
| 4 | No code from data | Reply and option text only compared as strings | ③ | E9 |
| 5 | Injection | WATI body built with `to_json`; number from `User` | ⑥ | H2 |
| 6 | Background jobs | Job reloads the user by phone (existing); no ids trusted from params | ① | — |
| 7 | Files and documents | N/A — no uploads | — | — |
| 8 | AI / LLM | Option text is model output: only sent back to the same investor and re-fed as their own message; it authorises nothing; lengths capped | ④⑤ | H3, X2 |
| 9 | Webhooks, tokens, links | Existing `webhook_token` check unchanged | — | — |
| 10 | Rate limiting and cost | No extra LLM calls; one extra WATI call per offered set | ⑥ | — |
| 11 | Audit and logging | Raw reply logged without phone number | ① | E10 |
| 12 | Verification | Brakeman + RuboCop on changed files | — | — |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | WATI endpoint from entity setting / credentials (existing) | ⑥ | — |
| 16 | Enforce at the endpoint | Fund access re-derived each menu build | ② | — |
| 17 | Impersonation | N/A — no web session | — | — |
| 18 | Second person on money | N/A — read-only chat | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — no role/credential change | — | — |
| 21 | PII and secrets | No new PII stored; fund names already in metadata today | ③ | — |
| 22 | Emails that carry access | N/A — no email | — | — |
| 23 | Front end | N/A — WhatsApp renders text | — | — |
| 24 | Inbound and switch-on | Webhook token unchanged; nothing behind a flag | — | — |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Demo Fund | `enable_whatsapp`, LP assistant (chat on), support agent |
| Investor user | Priya | phone 91 9876500001, approved access |
| Funds | 6 funds | "Fund 1 (INR)", "One (INR)", "Growth Fund (USD)", "Domestic Opportunities Fund (INR)", "Test Fund II (INR)", "New Test Fund (USD)" |
| WATI | stubbed | records every send; can be told to refuse |
| Assistant | stubbed | returns a canned answer; records `user_message` |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Tap a fund | LP assistant selected, 6 funds | list reply "One (INR)" | Fund One selected; "Great! … *One (INR)*…" | Investor taps a fund in the list; Six choices become a list | whatsapp_interactive_options |
| H2 | 3 options → buttons | Active, fund selected | assistant answers with 3 option bullets | text sent, then 3 buttons in order | Three choices become reply buttons | ″ |
| H3 | Options section stripped | Active | answer + 2 options | text without section, then 2 buttons | Assistant offers two options | ″ |
| H4 | Tap an option | 2 pending options | button reply "Show capital calls…" title | assistant receives full text | Investor taps an option; Button reply | ″ |
| H5 | Tap assistant | 2 assistants | button reply "Investment queries" | LP assistant selected; fund list sent | Investor taps the investment assistant | ″ |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Type fund number | Fund list open | text "2" | Second fund selected | Investor types a fund number | ″ |
| E2 | Type fund name | Fund list open | text "one (inr)" | "One (INR)" selected | Investor types a fund name | ″ |
| E3 | 11 funds | 11 funds | fund menu shown | numbered text 1–11 + "Reply with the number." | Eleven choices fall back to numbered text | ″ |
| E4 | Long fund name | 6 funds | fund list sent | row title ≤24 ending "…", description full name | Long fund name in a list | ″ |
| E5 | Colliding titles | 2 funds sharing 24 chars | fund list sent | distinct titles | Two choices shorten to the same title | ″ |
| E6 | One bullet | Active | answer with 1 option bullet | whole answer as text, no buttons | Options section with a single bullet | ″ |
| E7 | Type option number | 2 pending options | text "2" | assistant receives option 2 full text | Investor types the option number | ″ |
| E8 | Something else | 2 pending options | text "what is my IRR?", then "1" | assistant receives each as typed | Investor asks something else | ″ |
| E9 | Shortened title tapped | Pending option > 24 chars | list reply with its shortened title | assistant receives full text | Tapped title was shortened | ″ |
| E10 | List reply, empty text | Fund list open | listReply "One (INR)", text "" | handled as "One (INR)" | List reply without text | ″ |
| E11 | Web chat unchanged | Web channel | agent prompt built | no WhatsApp options rule | Web chat answer is unchanged | ″ |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | WATI refuses list | WATI refuses interactive | fund list sent | numbered text sent; warning logged | WhatsApp rejects the interactive message | ″ |
| X2 | 11 option bullets | Active | answer with 11 bullets | whole answer as text, no list | Options section with a single bullet | ″ |
| X3 | Stale tap | No pending options | button reply "Distributions" | assistant receives "Distributions" | Investor asks something else | ″ |

### Testing

- Cucumber only: `features/ai/whatsapp_interactive_options.feature`, steps in
  `features/step_definitions/whatsapp_interactive_options_steps.rb`.
- WATI stubbed by recording `WhatsappGeneralNotification` class methods; `GenericChatAgent.call`
  stubbed for dispatcher scenarios; E11 checks the prompt via a fake `LlmService.ruby_llm_chat`.
- Each scenario carries a comment with its H/E/X ID; code comments name the IDs they implement.

### Risks and open questions

- WATI's `listReply` / button reply shape is undocumented → ① reads `title`, `text`, `payload`, logs the raw value; typing still works.
- The model may ignore or misuse `## Options` → only 2–10 trailing bullets are used; otherwise text is sent as today.
- WATI may reject long body text in interactive messages → body is the short prompt line, the answer goes as its own text message.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Exact reply payload keys | Confirm on staging after deploy (post-deploy step) | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| wa-reply-shape | staging_in | Message the WATI number, tap a fund in the list, then `grep "interactive reply" log/staging.log` | Confirms the reply payload keys ① reads | Log shows the tapped title and the fund is selected |
| wa-qa-checklist | staging_in | Run qa-checklist.md and record the sign-off | Manual check on a real phone | Sign-off table filled |
| wa-smoke | production_in | Repeat with an internal test investor | Confirms list/buttons render on the live number | Buttons and list appear and work |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | ③ `WhatsappOptions`, then ② |
| What if WATI changes the reply format? | Typed numbers and names still work; logs show the new shape |
