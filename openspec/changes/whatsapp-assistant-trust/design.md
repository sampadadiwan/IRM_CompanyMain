# WhatsApp Assistant — Trust and Oversight (Phase 2) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** Part 1 draws the picture in plain words, Part 2 with real names, Part 3 has
> one card per box (same numbers), Part 4 is reference. ①②③ mean the same box everywhere.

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
  - [① Webhook](#-webhook)
  - [② Who is writing](#-who-is-writing)
  - [③ Assistants on offer](#-assistants-on-offer)
  - [④ Conversation](#-conversation)
  - [⑤ Transcript](#-transcript)
  - [⑥ Conversations screen](#-conversations-screen)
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

- Builds on the Phase 1 WhatsApp chat (`fix/whatsapp-assistant-flow`): the webhook job, the inbox and the
  dispatcher stay. This change adds:
  - the user's own WhatsApp switch as the gate;
  - every login on a number;
  - one conversation per fund manager and login;
  - limits and a STOP reply;
  - complete transcripts and a read-only fund-manager screen.
- Follows existing patterns: Support Assistant limits (`SupportAssistantLimits`), the chat message table
  for transcripts, the LP Assistant page's nav-pill tabs, the capital calls index/show layouts.
- No new column. One new index on `users (call_code, phone)`.

### The idea in one picture

```mermaid
flowchart LR
    W["① Webhook<br/>a WhatsApp message arrives"]
    U["② Who is writing<br/>every login on the number<br/>with WhatsApp on"]
    A["③ Assistants on offer<br/>one choice per<br/>assistant and login"]
    C["④ Conversation<br/>limits, menus, answers"]
    T["⑤ Transcript<br/>every message, both sides"]
    S["⑥ Conversations screen<br/>fund manager reads"]
    W -- "number" --> U
    U -- "logins" --> A
    A -- "choices" --> C
    C -- "each message" --> T
    T -- "one fund manager's<br/>conversations" --> S
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph WHO["Who is writing"]
        N["WhatsApp number"] --> L["Logins on the number"]
        L --> LE["Logins with WhatsApp on<br/>(user's own switch)"]
    end
    subgraph OFFER["What is offered"]
        CH["Choice = assistant + login"]
    end
    subgraph TALK["One conversation = one assistant + one login"]
        Q["Question"] --> LIM["Daily limit"]
        LIM --> AN["Answer"]
        M["Bot message<br/>menu, welcome, refusal"]
        IN["Inbound note<br/>tap, goodbye"]
    end
    LE --> CH
    CH --> Q
    AN --> SCR["Conversations screen<br/>(that fund manager only)"]
    M --> SCR
    IN --> SCR
```

- Top: a number can sit on several logins; only those with WhatsApp switched on count.
- Middle: each offered choice is an assistant *and* the login that has access to it.
- Bottom: one conversation per choice; four kinds of message; only questions and answers reach the model.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Login | One CapHive user | priya@kumarfo.com | `users` |
| Logins on the number | Every user with this call code + phone | Priya's two logins on +91 9876543210 | `users.call_code`, `users.phone` |
| User's WhatsApp switch | The user's own *WhatsApp* profile setting | On for both of Priya's logins | `users.whatsapp_enabled` (existing) |
| Choice | An assistant offered together with the login that may use it | Alpha Capital LP Assistant as priya@kumarfo.com | `wa_metadata["agent_options"]` |
| Conversation | One WhatsApp `AgentChatSession`: one assistant, one login | Alpha, priya@kumarfo.com, Dec 6 | `agent_chat_sessions` |
| Question | A message that reaches the assistant | "What is my unfunded commitment?" | `agent_chat_messages.role = "user"` |
| Answer | The assistant's reply | "Your unfunded commitment in *Fund 1* is *₹45,00,000*." | `role = "assistant"` |
| Bot message | Anything else the bot sends | the fund-manager menu | `role = "whatsapp_out"` (new value) |
| Inbound note | A user message that does not reach the assistant | tap "Alpha Capital", "Thanks!" | `role = "whatsapp_in"` (new value) |
| Menu round | The rows from a menu being shown until a choice is made | question, menu, tap | `wa_metadata["menu_message_ids"]` |
| Daily limit | 50 questions per login per assistant per day; 2,000 characters each | 51st refused | Redis counter (`SupportAssistantLimits`) |

#### Logins on the number — the shared-number rule

- **What:** every login on the number with WhatsApp on is the same person; their assistants are pooled.
- **Why:** one person can have several logins with one phone (two emails, a family office and their own
  name). The user decided this is normal (2026-12-06). Phase 1 answered as the first login only.

| Logins on the number | With WhatsApp on | Result | Example |
|---|---|---|---|
| 0 | — | Phase 1 "not linked" reply (once a day) | Unknown number |
| 1+ | 0 | "WhatsApp is turned off in your CapHive profile…" | Priya's switch off |
| 1+ | 1+ | Pooled choices from every login that is on | Priya's two logins → Alpha and Beta |

**What it does NOT cover:** the investor access's WhatsApp setting (that governs notices, unchanged).

```mermaid
sequenceDiagram
    actor P as Phone +91 9876543210
    participant J as Webhook job
    participant R as Who is writing
    participant A as Assistants on offer
    P->>J: "What is my unfunded commitment?"
    J->>R: logins on the number
    R-->>J: priya@kumarfo.com, priya.sharma@gmail.com (both on)
    J->>A: choices for both logins
    A-->>J: Alpha as login 1, Beta as login 2
```

**Rules**
- Choices are worked out with one list (③) for all logins, never a second copy.
- Two logins with access at the same fund manager → two choices, labelled "<fund manager> · <investor name>".
- The Support Assistant is offered once, as the first login allowed to use it.

#### One conversation per assistant and login

- **What:** a WhatsApp conversation (session) never spans two assistants or two logins.
- **Why:** the fund manager's screen lists sessions by assistant; a session spanning Alpha and Beta would
  show Alpha what Priya asked Beta. `GenericChatAgent` also reuses a session only when its analyst matches.

| Moment | What happens | Example |
|---|---|---|
| First choice in a fresh session | The session is pointed at the choice (as Phase 1) | Priya taps Alpha → session is Alpha, login 1 |
| Same choice again after "menu" | Stays in the session | Alpha again |
| Different choice after questions were answered | New session; the menu round's rows move to it | Priya taps Beta → new Beta session holds "menu", the menu, the tap, the question |

**What it does NOT cover:** merging old sessions — each stays as it was.

```mermaid
sequenceDiagram
    actor P as Priya
    participant D as Conversation
    participant S1 as Session Alpha
    participant S2 as Session Beta
    P->>D: question 1, tap Alpha
    D->>S1: question 1, menu, tap, answer
    P->>D: "menu", tap Beta
    D->>S2: new session, menu round moved here
    D->>S2: answer
```

**Rules**
- "Questions were answered" = the session has a `user` or `assistant` row.
- A menu is shown in a transcript as "Fund-manager menu · <user> chose <this fund manager>" — never other names.

### Walkthrough: one example, start to finish

Setup: Alpha Capital and Beta Partners (WhatsApp on, LP Assistants chat on). Priya has two logins on
+91 98765 43210, both with WhatsApp on: priya@kumarfo.com (Kumar Family Office at Alpha) and
priya.sharma@gmail.com (Priya Sharma at Beta). Legend: ✓ done · ● we are here (waiting on this) · ○ not yet.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | Dec 6 17:22 | Priya: "What is my unfunded commitment?" | the webhook (①) asks who is writing (②): two logins, both on | Logins&nbsp;found&nbsp;✓ |
| 2 | 17:22 | Two choices | assistants on offer (③): Alpha as login 1, Beta as login 2; conversation (④) holds the question, sends the menu; transcript (⑤) saves the question (inbound note) and menu (bot message) | **Choose&nbsp;●** |
| 3 | 17:23 | Priya taps "Alpha Capital" | conversation (④) points the session at Alpha + login 1, relabels the held question, asks the assistant; count 1/50 | Choose&nbsp;✓<br>**Answer&nbsp;●** |
| 4 | 17:23 | Answer arrives | transcript (⑤) saves it in the Alpha session | Answer&nbsp;✓ |
| 5 | 17:30 | Priya: "menu", taps "Beta Partners", asks about Beta | conversation (④) starts a Beta session for login 2 and moves the menu round to it | Beta&nbsp;session&nbsp;✓ |
| 6 | 17:40 | Priya: "STOP" | the webhook (①) replies with the profile switch; nothing stored or counted | STOP&nbsp;reply&nbsp;✓ |
| 7 | Dec 8 11:00 | Meera opens Alpha's WhatsApp conversations | the screen (⑥) lists the Alpha session only; its menu shows "Priya chose Alpha Capital" | — |
| 8 | Dec 9 | **Mistake:** Priya turns WhatsApp off on login 1 by accident | ② drops that login; ③ offers only Beta; she turns it back on and Alpha is offered again | Same as row 5 |
| 9 | Dec 9 | **Stall:** Priya asks Alpha her 51st question today | conversation (④): limit reached → refusal, assistant not asked | Limit&nbsp;reached&nbsp;● |

```
17:22 Priya  What is my unfunded commitment?                    (Alpha session — inbound note → question at 17:23)
17:22 Bot    Hi Priya 👋 Which fund manager is your question about?  [Alpha Capital] [Beta Partners]
17:23 Priya  Alpha Capital                                      (inbound note)
17:23 Bot    Your unfunded commitment in *Fund 1* is *₹45,00,000*.
```

**What to notice**
- One list of choices (③) covers every login on the number.
- A held question is saved once, at the time it was sent, and moves with its menu round.
- Menus are in the transcript but never in the model's history, and never show other fund managers.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | The user's switch | Only logins with WhatsApp on are answered | [②](#-who-is-writing) |
| 2 | Pool the logins | Every login on the number offers its assistants | [③](#-assistants-on-offer) |
| 3 | One assistant per conversation | A different choice starts a new session | [④](#-conversation) |
| 4 | Four message roles | question, answer, bot message, inbound note; only two reach the model | [⑤](#-transcript) |
| 5 | Reuse the limits | `SupportAssistantLimits` for both assistants | [④](#-conversation) |

**FAQ**

| Question | Answer |
|---|---|
| Why not the investor access's WhatsApp setting? | It is for notices; the assistant is the user reaching their own data (user, 2026-12-06). |
| Will most investors be refused on day one? | Those who never switched WhatsApp on are told how; on the local dev database 1 of 73 investor users with a phone has it on. |
| Is the web chat affected? | No. Only the WhatsApp job, inbox and dispatcher change, plus `GenericChatAgent`'s history filter. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    W["① WhatsappAgentJob + WhatsappInbox<br/><i>de-dupes, STOP, queues per number</i>"]:::mod
    U["② WhatsappLogins<br/><i>logins on the number, switch on</i>"]:::new
    A["③ WhatsappAssistants<br/><i>choices: assistant + login</i>"]:::new
    C["④ WhatsappChatDispatcher<br/><i>limits, menus, sessions, answers</i>"]:::mod
    T["⑤ AgentChatMessage + GenericChatAgent<br/><i>roles; history = Q and A</i>"]:::mod
    S["⑥ WhatsappConversationsController<br/><i>list, transcript (read-only)</i>"]:::new
    W -- "number" --> U
    U -- "User[]" --> A
    A -- "Choice[]" --> C
    C -- "record(role, text)" --> T
    T -- "agent's sessions" --> S
    click W "#-webhook" "Open card ①"
    click U "#-who-is-writing" "Open card ②"
    click A "#-assistants-on-offer" "Open card ③"
    click C "#-conversation" "Open card ④"
    click T "#-transcript" "Open card ⑤"
    click S "#-conversations-screen" "Open card ⑥"
```

Colour = footprint: **green** new, **amber** modified. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Webhook | `WhatsappAgentJob`, `WhatsappInbox` | De-dupes, answers STOP, replies when no login is on, queues per number | Sidekiq, per message | Deliver / reply | [card ①](#-webhook) |
| ② | Who is writing | `WhatsappLogins` (service) | Loads logins on the number; keeps those with WhatsApp on | Inside ① and ④ | Which logins count | [card ②](#-who-is-writing) |
| ③ | Assistants on offer | `WhatsappAssistants` (service) | Phase 1 eligibility per login, pooled, labelled | Inside ④ | Choices | [card ③](#-assistants-on-offer) |
| ④ | Conversation | `WhatsappChatDispatcher`, `SupportAssistantLimits` | Menus, a session per choice, limits, answers | Inside the inbox drain | Refuse / answer / new session | [card ④](#-conversation) |
| ⑤ | Transcript | `AgentChatMessage` roles, `GenericChatAgent` | Saves every message; loads Q/A history | Every send / receive | What the model sees | [card ⑤](#-transcript) |
| ⑥ | Conversations screen | `WhatsappConversationsController`, views, `SupportAgentPolicy` | List and transcript | Web request | — | [card ⑥](#-conversations-screen) |

### One run, end to end

```mermaid
sequenceDiagram
    actor P as Priya
    participant J as WhatsappAgentJob
    participant I as WhatsappInbox
    participant D as WhatsappChatDispatcher
    participant L as WhatsappLogins
    participant A as WhatsappAssistants
    participant G as GenericChatAgent
    participant M as AgentChatMessage
    P->>J: webhook "What is my unfunded commitment?"
    J->>L: on_number(919876543210)
    L-->>J: 2 logins, both on
    J->>I: deliver(number, text)
    I->>D: call(number, text)
    D->>A: choices_for(logins)
    A-->>D: Alpha as login 1, Beta as login 2
    D->>M: question (whatsapp_in), menu (whatsapp_out)
    D-->>P: menu
    P->>J: tap "Alpha Capital"
    J->>I: deliver
    I->>D: call
    D->>M: tap (whatsapp_in), question relabelled user
    D->>G: call(analyst login 1, session_id, question_message)
    G->>M: answer
    D-->>P: "Your unfunded commitment in *Fund 1* is *₹45,00,000*."
```

### Lifecycles

A WhatsApp session (Phase 1 states; Phase 2 adds the split):

```mermaid
stateDiagram-v2
    [*] --> Fresh: first message
    Fresh --> Choosing: 2+ choices<br/>(menu sent)
    Fresh --> Active: 1 choice
    Choosing --> Active: same assistant and login,<br/>or nothing answered yet
    Choosing --> NewSession: different choice<br/>after answered questions
    NewSession --> Active: menu round moved
    Active --> Choosing: "menu"
    Active --> [*]: 30 minutes quiet
```

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Support Agents › LP Assistant | General / Schedule / History tabs | + *WhatsApp conversations* tab | Users who may edit the agent |
| Conversation transcript | — | New read-only page | Same |
| WhatsApp chat | First login only; no limits; STOP is a question; profile switch ignored | All logins; limits; STOP reply; switch respected | Investors |

```
Support Agents › Alpha Capital LP Assistant
 [ General ] [ Schedule ] [ Execution history ] [ WhatsApp conversations ① ]
  Search [Kumar____] ②   Period [ Last 30 days ▾ ] ③
  Investor ⓘ           User   Started ⓘ          Msgs ⓘ  Last message
  Kumar Family Office  Priya  Dec 6, 2026 17:22     6   Any payments pending…   ④
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the tab | the list, lazy-loaded |
| ② | searches "Kumar" | rows for Kumar Family Office only |
| ③ | changes the period | the list refreshed in its frame |
| ④ | clicks a row | the transcript |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| WhatsApp conversations | index (tab pane) | capital_calls/_index | Support Agents › agent › WhatsApp conversations | pill on support_agents/show, lazy turbo-frame like funds/_owner_fund_details | list in `whatsapp_conversations` frame; search/period reload the frame | Conversations, Messages, Investors (= grid totals) | period select + SearchComponent | none (read-only) | title ⓘ; tooltips on Investor, Started, Msgs; empty state "No WhatsApp conversations in this period" | mw-100 |
| Transcript | show | capital_calls/show + _show | … › WhatsApp conversations › Kumar Family Office | none | none (read-only) | none | none | none | title ⓘ; masked number tooltip; menu row tooltip "Other choices are not shown" | container-fluid mw-100 |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | The user's own `whatsapp_enabled` is the only new gate | The assistant is the user reaching their own data, like web login |
| D2 | Every login on the number is pooled | One phone, one person; several logins are normal |
| D3 | A choice is (assistant, login) | Tapping must say which login answers |
| D4 | One session per assistant and login | Each fund manager's transcript holds only its own messages; indexed list query |
| D5 | Inbox queued per number | Several logins share one phone's order |
| D6 | Two new message roles, history = user + assistant | Complete transcripts without polluting the model |
| D7 | Held question saved on arrival, relabelled when asked | Saved once, at the right time |
| D8 | STOP is a fixed reply, nothing stored | The profile switch already exists |
| D9 | Reuse `SupportAssistantLimits` for the LP Assistant | Same limits, same counters |
| D10 | Screen authorised by `SupportAgentPolicy#whatsapp_conversations?` | Same people who configure the agent |
| D11 | Index `users (call_code, phone)` | Every message looks up logins by number |

#### D1. The user's switch

- **Problem:** which setting allows WhatsApp to reach an investor's data?
- **Decision:** `users.whatsapp_enabled` only, on top of Phase 1's rules (approved access, fund manager's WhatsApp permission, assistant enabled and chat on).
- **Why:** like web login, the user decides; the investor access's flag (with the user's) governs notices.
- **Not chosen:** `investor_accesses.whatsapp_enabled` — a notice setting, off for most accesses.
- **Where:** `WhatsappLogins`.

#### D2. Pool the logins

- **Problem:** Phase 1 used `User.find_by(phone:, call_code:)` — the first login only.
- **Decision:** load every login on the number; keep those with WhatsApp on; offer the assistants of all.
- **Why:** the user said several logins on one number is acceptable (2026-12-06).
- **Not chosen:** refusing shared numbers — locks out legitimate investors.
- **Where:** `WhatsappAgentJob`, `WhatsappLogins`, `WhatsappAssistants`.

#### D3. A choice carries its login

- **Problem:** two logins can both have access at Alpha; which one answers?
- **Decision:** each choice's value holds `support_agent_id` and `user_id`; when an agent appears for 2+ logins, labels become "<fund manager> · <investor name>".
- **Why:** the investor sees which investor the answer is about.
- **Not chosen:** answer as both — mixes two investors' data in one answer.
- **Where:** `WhatsappAssistants`, `WhatsappChatDispatcher#present_agent_menu`.

#### D4. One session per assistant and login

- **Problem:** Phase 1 re-points one session when the investor changes fund manager, so a session spans fund managers.
- **Decision:** a different choice after answered questions starts a new session; the menu round's rows move to it (`update_all(agent_chat_session_id:)` on the ids in `wa_metadata["menu_message_ids"]`).
- **Why:** the list is `support_agent.agent_chat_sessions.where(channel: "whatsapp")` — indexed, exact; and `GenericChatAgent` needs the session's analyst to be the acting login.
- **Not chosen:** tag each message with `metadata["support_agent_id"]` and filter — an unindexed `JSON_EXTRACT` over messages, and a session's analyst would still be wrong for the other login.
- **Where:** `WhatsappChatDispatcher#select_choice`.

#### D5. Inbox per number

- **Problem:** Phase 1's inbox lock and queue are per user; two logins on one phone would be answered in parallel, out of order.
- **Decision:** key the queue and lock by the number (`call_code + phone`); the dispatcher receives the number and loads the logins.
- **Why:** order is a property of the phone.
- **Where:** `WhatsappInbox`, `WhatsappChatDispatcher.call(wa_id:, …)`.

#### D6. Message roles

- **Problem:** menus and taps must be in the transcript, but the model must not see a menu as an answer.
- **Decision:** `AgentChatMessage.role` gains `whatsapp_out` and `whatsapp_in`; `GenericChatAgent#load_conversation_history` loads only `user` and `assistant`.
- **Why:** no new table; one ordered query per transcript.
- **Not chosen:** a `metadata` flag — every history and feedback query would need a JSON filter.
- **Where:** `AgentChatMessage::ROLES`, `GenericChatAgent`.

#### D7. Held question

- **Problem:** a question sent before the menu is answered after the tap.
- **Decision:** saved as `whatsapp_in` when held; when asked, relabelled `user` and passed as `question_message:` so `GenericChatAgent` neither saves it again nor puts it in history twice.
- **Where:** `WhatsappChatDispatcher#hold_question`, `GenericChatAgent#persist_conversation`.

#### D8. STOP

- **Problem:** "STOP" goes to the assistant.
- **Decision:** whole-message "STOP" (any case) → "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile." Not counted, nothing stored. Answered in ① before the switch check.
- **Not chosen:** a stored opt-out — the profile switch already exists (user, 2026-12-06).
- **Where:** `WhatsappAgentJob`.

#### D9. Limits

- **Decision:** `limits_refused?` applies `SupportAssistantLimits.too_long?` / `daily_limit_reached?` / `count_question` for both agent types (the gate check stays Support-Assistant-only), counting against the acting login.
- **Where:** `WhatsappChatDispatcher`.

#### D10. Screen access

- **Decision:** `SupportAgentPolicy#whatsapp_conversations?` = `update?` (company admin of the agent's entity) and `record.agent_type == "LpAssistantAgent"`.
- **Not chosen:** `show?` — investors pass `show?` for the LP Assistant.
- **Where:** `SupportAgentPolicy`.

#### D11. Index on the number

- **Problem:** `users` has no index on phone; every inbound message (and every inbox drain) loads all logins by number.
- **Decision:** non-unique index `index_users_on_call_code_and_phone` (approved by the user, 2026-12-06).
- **Why:** shared numbers are allowed, so not unique; turns a full scan into an index lookup.
- **Where:** one migration.

**FAQ**

| Question | Answer |
|---|---|
| Why not a table per WhatsApp message? | `agent_chat_messages` already holds the conversation; two roles are enough. |
| Do existing sessions break? | No. Old rows are user/assistant; an old session that spanned fund managers shows under its last assistant. |
| How does a fund manager stop an investor using WhatsApp? | Revoke the investor access — the next message no longer offers that assistant (X5). |

---

## 3. One card per box

### ① Webhook

`WhatsappAgentJob` loads the logins on the number (②) and decides before anything is queued.

| Owns | Reads / receives | Produces |
|---|---|---|
| Dedupe, STOP reply, switch-off reply, per-number queue | WATI payload | A delivery to the inbox, or one reply |

```mermaid
flowchart TD
    A["message"] --> B{"logins on<br/>the number?"}
    B -- "none" --> X["Phase 1: not linked<br/>(once a day)"]
    B -- "some" --> S{"whole message<br/>STOP?"}
    S -- "yes" --> SR["STOP reply"]
    S -- "no" --> C{"any with<br/>WhatsApp on?"}
    C -- "no" --> OFF["Turn WhatsApp on reply"]
    C -- "yes" --> D["WhatsappInbox.deliver(number)"]
```

**Worked examples:** H1, E1, E6, E7, E13.

**FAQ**

| Question | Answer |
|---|---|
| Why answer STOP before the switch check? | It changes nothing and must always tell the user how to stop. |
| Which WhatsApp account sends these replies? | The platform's default account, as Phase 1's "not linked" reply — no fund manager is chosen yet. |

### ② Who is writing

`WhatsappLogins.on_number(wa_id)` → `Data(all:, enabled:)`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Number → logins; the switch rule | `users (call_code, phone)` | All logins; logins with WhatsApp on |

**Worked examples:** H1, H2, E1, E2.

**FAQ**

| Question | Answer |
|---|---|
| Cost? | One indexed query (D11); numbers are on a handful of logins at most. |

### ③ Assistants on offer

`WhatsappAssistants.choices_for(logins)` → `Array<Choice(agent, user, label)>`: Phase 1's eligibility per login (enabled, chat on, fund manager WhatsApp on, approved access / Support Assistant gate), pooled, LP first by fund manager name.

| Owns | Reads / receives | Produces |
|---|---|---|
| Eligibility per login, pooling, labels | `SupportAgent.for_user`, `InvestorAccess` (with investor name) | Ordered choices |

**Worked examples:** H2, H3, E2, X5.

**FAQ**

| Question | Answer |
|---|---|
| Support Assistant offered twice? | No — once, as the first login allowed. |
| Access revoked mid-conversation? | The next message re-checks; the choice is gone (X5). |

### ④ Conversation

`WhatsappChatDispatcher` gains: per-number entry, choices with logins, a session per choice (D4), limits for both assistants (D9), the welcome's notice line, and recording bot messages and inbound notes through ⑤.

| Owns | Reads / receives | Produces |
|---|---|---|
| Order: menu → session → limits → assistant | Message, current session, ③ | Replies; rows in ⑤; new sessions |

```mermaid
flowchart TD
    M["message"] --> K{"menu / goodbye /<br/>offered choice?"}
    K -- "goodbye" --> N["inbound note +<br/>bot goodbye"]
    K -- "choice" --> SC{"same assistant and login,<br/>or nothing answered yet?"}
    SC -- "yes" --> P["point the session at it"]
    SC -- "no" --> NS["new session,<br/>move the menu round"]
    K -- "question" --> L{"too long or<br/>51st today?"}
    L -- "yes" --> R["bot limit message"]
    L -- "no" --> Q["count, ask assistant"]
```

- Current session = newest active WhatsApp session whose analyst is one of the number's logins, updated in the last 30 minutes.

**Worked examples:** H3, H7, E3, E4, E5, E10, E11.

**FAQ**

| Question | Answer |
|---|---|
| Does a tapped starter question count? | Yes — it reaches the assistant. Menu taps don't. |
| Same counter as the web? | Yes — per login and assistant, as on the web. |

### ⑤ Transcript

`AgentChatMessage` roles `user`, `assistant`, `whatsapp_in`, `whatsapp_out`. `send_message` / `offer` record `whatsapp_out`; an agent menu stores `metadata["kind"] = "agent_menu"` and its choices; messages that don't reach the assistant record `whatsapp_in`.

| Owns | Reads / receives | Produces |
|---|---|---|
| The four roles; history filter | Every send and receive | Ordered rows; model history |

**Worked examples:** H4, E8, E9.

**FAQ**

| Question | Answer |
|---|---|
| Do web chats change? | No — web sessions never get the new roles. |
| Feedback (👍/👎)? | Still on the last `assistant` row. |

### ⑥ Conversations screen

| Owns | Reads / receives | Produces |
|---|---|---|
| List, transcript | This agent's WhatsApp sessions and messages, investor names | Pages (read-only) |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/support_agents/:support_agent_id/whatsapp_conversations` | index | Lists this agent's WhatsApp sessions | turbo-frame list |
| GET `/support_agents/:support_agent_id/whatsapp_conversations/:id` | show | Transcript | page |

**Access**

| Role | List / transcript |
|---|---|
| Company admin of Alpha (agent's entity) | yes |
| Other Alpha employee | no |
| Beta Partners user | no (other entity) |
| Investor (Priya) | no |

- Sessions load as `support_agent.agent_chat_sessions.where(channel: "whatsapp")` after `authorize(support_agent, :whatsapp_conversations?)`.
- `show` finds the session within that relation (never `AgentChatSession.find`).
- An `agent_menu` row renders "Fund-manager menu · <user> chose <this fund manager>", never its content.

**Worked examples:** H5, H6, E12, X1, X2, X3, X4.

**FAQ**

| Question | Answer |
|---|---|
| Is the number shown? | Masked to the last 4 digits. |
| Can Meera change anything here? | No — read-only. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace support_agents {
        class WhatsappAgentJob {
            <<Job>>
            +perform(params_json)
        }
        class WhatsappInbox {
            <<Service>>
            +deliver(wa_id, message_text, conversation_id)
            +drain(wa_id)
        }
        class WhatsappLogins {
            <<Service>>
            +on_number(wa_id) Result
        }
        class WhatsappAssistants {
            <<Service>>
            +choices_for(users) Choice[]
        }
        class WhatsappChatDispatcher {
            <<Service>>
            +call(wa_id, message_text, conversation_id)
        }
        class WhatsappConversationsController {
            <<Controller>>
            +index()
            +show()
        }
        class AgentChatMessage {
            <<Model>>
            +ROLES
            +model_history()
        }
        class GenericChatAgent {
            <<Operation>>
            +load_conversation_history()
        }
        class SupportAgentPolicy {
            <<Policy>>
            +whatsapp_conversations?()
        }
    }
    WhatsappAgentJob --> WhatsappLogins
    WhatsappAgentJob --> WhatsappInbox
    WhatsappInbox --> WhatsappChatDispatcher
    WhatsappChatDispatcher --> WhatsappLogins
    WhatsappChatDispatcher --> WhatsappAssistants
    WhatsappChatDispatcher --> AgentChatMessage
    WhatsappChatDispatcher --> GenericChatAgent
    WhatsappConversationsController --> SupportAgentPolicy
```

### Data model and schema changes

```mermaid
erDiagram
    users ||--o{ agent_chat_sessions : "analyst (acting login)"
    support_agents ||--o{ agent_chat_sessions : "one assistant per session"
    agent_chat_sessions ||--o{ agent_chat_messages : "has"
    users {
        bigint id PK
        string phone "index (call_code, phone) NEW"
        string call_code
        boolean whatsapp_enabled "the gate (existing)"
    }
    agent_chat_sessions {
        bigint id PK
        bigint support_agent_id FK
        bigint analyst_id FK
        json wa_metadata "agent_options, menu_message_ids"
    }
    agent_chat_messages {
        bigint id PK
        bigint agent_chat_session_id FK
        string role "user | assistant | whatsapp_in NEW | whatsapp_out NEW"
        json metadata "kind and choices for menus"
    }
```

**Schema changes**

**`users`** (changed): index only — no column.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `index_users_on_call_code_and_phone` | Added, non-unique | Every inbound message and inbox drain loads all logins by number (D11); shared numbers are allowed, so not unique |

**`agent_chat_messages`**: no schema change; `role` gains two values (D6); `metadata` carries menu kind and choices.

**`agent_chat_sessions`**: no schema change; `wa_metadata` gains `menu_message_ids`; choice values gain `user_id`.

**Changes to existing code (flagged for review):**
- `AgentChatMessage`: `ROLES` constant + inclusion validation + `model_history` scope.
- `GenericChatAgent`: history filter; skip the user row when `question_message` is given.
- `WhatsappInbox`: keyed by number instead of user.
- `WhatsappAgentJob`: loads all logins on the number; STOP and switch-off replies.
- `WhatsappChatDispatcher`: per-number entry, choices with logins, session split, limits for the LP Assistant.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `WhatsappLogins.on_number(wa_id)` → `Result(all:, enabled:)` | ② never sends messages |
| ① → ④ | `WhatsappInbox.deliver(wa_id:, message_text:, conversation_id:)` | one drain per number at a time |
| ④ → ③ | `WhatsappAssistants.choices_for(enabled)` → `Choice[]` | ③ is read-only |
| ④ → ⑤ | `record(session, role, content, metadata)` | ⑤ never decides |
| ⑤ → ⑥ | the agent's sessions and ordered messages | ⑥ read-only |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| STOP reply | "STOP" | the phone | WhatsApp session message | No | On | Per STOP (duplicate webhooks dropped by Phase 1 dedupe) |
| "WhatsApp is turned off in your CapHive profile…" | every login on the number has the switch off | the phone | WhatsApp | No | On | Per message |
| Limit messages | too long / 51st | the user | WhatsApp | No | On | Per message |
| Welcome notice line | welcome | the investor | WhatsApp | No | On | — |
| Internal (fund manager) | — | none | — | — | — | Considered: no alert on new conversations; the screen shows them |
| WhatsApp notices (capital calls etc.) | — | — | — | — | — | Unchanged: still need the user's and the investor access's switches |

### Cross-cutting concerns

#### Transactions and queries

- Session split: create the new session and move the menu round's rows in one transaction; the WATI send happens after it.
- Relabelling the held question is idempotent.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Recording a message fails | nobody | error log | session id; the answer is still sent |
| WATI refuses a reply | nobody | log | `[WhatsappChatDispatcher]` warn, last 4 digits |
| Anything else in the dispatcher | the investor | WhatsApp | Phase 1 apology (W15) |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new classes in `app/packs/ai/support_agents` | Phase 1 classes | ②③⑥ |
| 2 | Thin controllers | Controller authorizes, loads, renders | `SupportAgentChatsController` | ⑥ |
| 3 | Single responsibility | Logins finds people; Assistants lists choices; Dispatcher talks | — | ②③④ |
| 4 | Reuse before you add | `SupportAssistantLimits`, `AgentChatMessage`, the existing user switch, the session table | — | ④⑤ |
| 5 | Configuration as data | Not needed — no new setting | — | — |
| 6 | Explicit state machines | Session lifecycle drawn above; Phase 1 `wa_state` | Phase 1 | ④ |
| 7 | Append-only audit | Messages append-only; moving rows changes only their session | — | ⑤ |
| 8 | Background work | All WhatsApp work stays in the job and inbox | Phase 1 | ① |
| 9 | Notifications | Unchanged | — | — |
| 10 | UI | Turbo-frame tab, read-only show; no new CSS | capital_calls/_index, show | ⑥ |
| 11 | Queries and data | Grouped counts and plucks; one new index | — | ②⑥ |
| 12 | AI | No new AI call; history filter only | `GenericChatAgent` | ⑤ |
| 13 | Rollout | No flag; respects an existing switch | — | — |
| 14 | YAGNI / DRY | One choice list (③); no stored opt-out, no new switch | — | ③ |

#### Performance

- Webhook: one indexed lookup of logins; ③ once per login (≤ a handful).
- History load: one `where(role:)` added.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Conversations list frame | up to 25 per page | ≤ 8 | `includes(:analyst)`; messages `group(:agent_chat_session_id).count`; last message by grouped `MAX(id)` then one pluck; investor names by one `InvestorAccess` pluck | per-row count, last message, investor name |
| Transcript page | up to ~200 messages | ≤ 6 | messages ordered once; investor name once | — |
| `WhatsappAgentJob` + dispatcher per message | 1 | ≤ 15 + ③ per login | `SupportAgent.for_user.includes(:entity)`; approved accesses for all logins in one query | per-agent access lookups |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize(agent, :whatsapp_conversations?)` on both actions | ⑥ | X2, X3 |
| 2 | Tenant isolation | sessions only through the authorized agent; one assistant per session (D4) | ⑥④ | X1, X4 |
| 3 | Mass assignment | N/A — read-only screen; only `q`, `period`, `page` read | ⑥ | E12 |
| 4 | No code from data | N/A — no dynamic dispatch | — | — |
| 5 | Injection | search via `sanitize_sql_like` and bound params | ⑥ | E12 |
| 6 | Background jobs | job and dispatcher re-find logins and choices on every message; a revoked access takes effect at once | ①④ | X5 |
| 7 | Files and documents | N/A — no files | — | — |
| 8 | AI / LLM | menus kept out of history (D6); the assistant answers as the chosen login only (D3) | ④⑤ | E8, H3 |
| 9 | Webhooks, tokens, links | unchanged: Phase 1 webhook token | ① | existing webhook_auth |
| 10 | Rate limiting and cost | daily cap + length for the LP Assistant (D9) | ④ | E3, E4 |
| 11 | Audit and logging | every message saved; logs mask numbers to 4 digits | ⑤ | H4 |
| 12 | Verification | Brakeman/bundler-audit; X1–X5 in the features | — | X1–X5 |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — none | — | — |
| 15 | Hosts and URLs | N/A — no links built from stored values | — | — |
| 16 | Enforce at the endpoint | tab hidden AND actions refused by the same policy | ⑥ | X2 |
| 17 | Impersonation | N/A — read-only; support signed in as a client sees what the client may | ⑥ | — |
| 18 | Second person on money | N/A — no money | — | — |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | N/A — no credential or role change | — | — |
| 21 | PII and secrets | number masked; menus never show other fund managers (D4); the user's own switch gates WhatsApp (D1) | ⑥② | H6, X4, E1 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | transcript text escaped (no `html_safe`); WhatsApp `*bold*` shown as text | ⑥ | H6 |
| 24 | Inbound and switch-on | webhook token unchanged; respects the user's own switch | ① | E1 |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Fund manager | Alpha Capital | WhatsApp on, LP Assistant chat on |
| Fund manager | Beta Partners | WhatsApp on, LP Assistant chat on |
| Investor | Kumar Family Office | at Alpha |
| Investor | Priya Sharma | at Beta (and at Alpha where stated) |
| Login | priya@kumarfo.com ("login 1") | +91 9876543210, WhatsApp on, approved for Kumar Family Office at Alpha |
| Login | priya.sharma@gmail.com ("login 2") | same number, WhatsApp on, approved for Priya Sharma at Beta |
| User | Meera | Alpha company admin |
| User | Ravi | Beta company admin |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | One login, switch on | login 1 only | a question | answered by Alpha as login 1, no menu | — | whatsapp_assistant_trust |
| H2 | Two logins, two fund managers | logins 1 and 2 | a question, tap "Beta Partners" | answered by Beta as login 2 | Two logins at two fund managers | whatsapp_assistant_trust |
| H3 | Two logins, same fund manager | login 2 also approved for Priya Sharma at Alpha; Beta's assistant off | a question | menu "Alpha Capital · Kumar Family Office", "Alpha Capital · Priya Sharma"; tap the second → answered as login 2 | Two logins at the same fund manager | whatsapp_assistant_trust |
| H4 | Menu saved | logins 1 and 2 | question, tap "Alpha Capital" | Alpha session: question, menu, tap, answer, in order | Menu saved | whatsapp_assistant_trust |
| H5 | Conversations listed | H4 plus 2 more messages | Meera opens the tab | row: Kumar Family Office, Priya, 6 messages, last message | Conversations listed | whatsapp_conversations |
| H6 | Transcript | same | Meera opens it | both sides, times, "Fund-manager menu · Priya chose Alpha Capital", "+91 ••••••3210" | Transcript | whatsapp_conversations |
| H7 | Welcome notice | login 1 only | "hi" | welcome ends "Alpha Capital can see this conversation." | Welcome | whatsapp_assistant_trust |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Switch off | login 1 only, WhatsApp off | a question | "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the assistant here."; assistant not asked | WhatsApp off in the profile | whatsapp_assistant_trust |
| E2 | One of two logins off | logins 1 and 2; login 2 off | a question | no menu; Alpha answers as login 1 | — | whatsapp_assistant_trust |
| E3 | 50th and 51st | login 1, 49 questions today | two more | 50th answered; 51st "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." | Fifty-first question | whatsapp_assistant_trust |
| E4 | 2,000 / 2,001 characters | login 1 | 2,000 then 2,001 | first answered; second "Question is too long (2,000 characters at most)" | Question too long | whatsapp_assistant_trust |
| E5 | Not counted | 50 counted | tap a menu choice, "STOP", "Thanks!" | none gets the limit message | — | whatsapp_assistant_trust |
| E6 | STOP | login 1 | "stop" | "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile."; no setting changed; assistant not asked | STOP | whatsapp_assistant_trust |
| E7 | STOP in a sentence | login 1 | "stop the reminder for call 3" | assistant asked | STOP inside a sentence | whatsapp_assistant_trust |
| E8 | Menu not in history | H4 | the held question is asked | history has the question, not the menu or tap | Menu not in the assistant's history | whatsapp_assistant_trust |
| E9 | Held question saved once | H4 | transcript read | the question appears once, before the menu | — | whatsapp_assistant_trust |
| E10 | Limit per fund manager | 50 at Alpha today | "menu", Beta, a question | answered | — | whatsapp_assistant_trust |
| E11 | Switching fund manager | H4 answered | "menu", tap Beta, a question | Alpha session unchanged; a new Beta session (login 2) holds "menu", the menu, the tap, the question and answer | Switching fund manager | whatsapp_assistant_trust |
| E12 | Search and period | one 40-day-old and one new conversation | default period; search "Kumar" | old hidden; search keeps Kumar rows | — | whatsapp_conversations |
| E13 | Order across logins | logins 1 and 2; an earlier message still being answered | two more messages arrive | answered one at a time, in order | — | whatsapp_assistant_trust |
| E14 | Investor access WhatsApp off | login 1 on; its access at Alpha has WhatsApp off | a question | answered | Investor access WhatsApp off | whatsapp_assistant_trust |
| E15 | Switching back to the fund manager listed first | Beta answered (login 2) | "menu", tap Alpha, a question | Beta session unchanged (still login 2's); a new Alpha session holds "menu", the menu, the tap, the welcome, the question and answer | Switching fund manager | whatsapp_assistant_trust |
| E16 | Switching before any question | "hi", tap Alpha (welcome only) | "menu", tap Beta | Alpha keeps its welcome; a new Beta session holds only the second menu round and Beta's welcome | Switching fund manager | whatsapp_assistant_trust |
| E17 | An earlier menu's button | chatting with Alpha (login 1) | tap "Beta Partners" on the first menu, then a question | switched as "menu" + tap would: Beta answers as login 2; "Beta Partners" never reaches Alpha's assistant | Switching fund manager | whatsapp_assistant_trust |
| E18 | Other words for the menu | chatting with Alpha | "Main menu", "back" or "MENU" as the whole message | the fund-manager menu; nothing asked | Switching fund manager | whatsapp_assistant_trust |
| E19 | A bare number while chatting | chatting with Alpha | "2" | goes to Alpha (the offered choice 2, or as typed); no switch | Switching fund manager | whatsapp_assistant_trust |
| E20 | An earlier suggestion button | chatting with Alpha; an earlier answer offered "Show portfolio companies" (button "Show portfolio comp…"), or the welcome offered "My commitments" | tap the old button | the assistant is asked the full text ("Show portfolio companies" / "What are my commitments and unfunded amounts?"), never the cut title | Switching fund manager | whatsapp_assistant_trust |
| E21 | A linked document | chatting with Alpha; the answer links "SOA 2025" (a presigned S3 URL, ~800 characters, valid 15 minutes) | "Send me my latest statement" | SOA 2025 arrives as a WhatsApp attachment first; the answer says "📎 *SOA 2025* (attached above)"; no S3 URL in any message; a "📎 SOA 2025" row (document_id, attached) in the transcript, linked to the document's page | Documents in answers | whatsapp_assistant_trust, whatsapp_conversations |
| E22 | The attachment is refused | as E21; WATI refuses the file (or it is over 15 MB) | the same | no attachment; the answer says "📎 *SOA 2025*: https://<host>/documents/<id>" (log in to open, never expires); still no S3 URL | Documents in answers | whatsapp_assistant_trust |
| E23 | Many documents in one answer | the answer lists 4 statements ("List all my statements") | the same | no attachments; each statement is "📎 *name*: https://<host>/documents/<id>"; 3 documents are still attached | Documents in answers | whatsapp_assistant_trust |
| E24 | A fund manager's name starts a conversation | chatting with Alpha; the conversation went quiet (30 minutes) | tap "Beta Partners" on the old menu (or type it) | that is the choice: Beta's welcome; nothing held or asked (before: "Beta Partners" was held, the menu asked again, then Beta's assistant was asked "Beta Partners") | Switching fund manager | whatsapp_assistant_trust |
| E25 | A suggestion from a conversation that went quiet | Beta's answer offered "Show my latest Statement of Account" (button "Show my latest Stat…"); 30 minutes pass | tap the old button | no menu: Beta's assistant is asked "Show my latest Statement of Account" (the fund manager whose answer offered it; X5 — only while still offered). A title that is the whole suggestion ("Show portfolio companies") may just be typed: held, and the menu asks (W2) | Switching fund manager | whatsapp_assistant_trust |
| E26 | A tapped suggestion in the transcript | Priya tapped "Show my distributions r…"; the next row is the full question | Meera opens the transcript | "Priya picked “Show my distributions r…” · asked in full below"; a menu pick, "menu" or a goodbye still says "not sent to the assistant" | Transcript | whatsapp_conversations |
| E27 | A menu left without a choice | Priya typed "menu" in her Alpha conversation and did not pick | Meera opens the transcript | that menu says "Fund-manager menu · no fund manager chosen"; an answered one still says "Priya chose Alpha Capital" | Transcript | whatsapp_conversations |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Other fund manager | Ravi (Beta admin) | opens Alpha's transcript URL | refused | Another fund manager's conversations | whatsapp_conversations |
| X2 | Not an admin | Alpha employee, not company admin | opens the tab URL | tab hidden; URL refused | No access | whatsapp_conversations |
| X3 | Investor opens the screen | Priya | opens the conversations URL | refused | No access | whatsapp_conversations |
| X4 | What Priya asked Beta | E11 done | Meera opens Alpha's tab; then the Beta session's id under Alpha's agent URL | only the Alpha session listed, its menu shows only Alpha; the Beta id → not found | What the investor asked another fund manager | whatsapp_conversations |
| X5 | Access revoked mid-conversation | login 1 only, active Alpha session | Alpha revokes the access; Priya asks again | "Sorry, no assistant is available for your account on WhatsApp yet. Please contact your fund manager."; assistant not asked | — | whatsapp_assistant_trust |
| X6 | A linked document the investor may not open | the answer links another fund manager's document (the id comes from the answer text) | "Send me my latest statement" | DocumentUrlTool's own check refuses it: named only ("*Gamma SOA*"), never attached or linked | Documents in answers | whatsapp_assistant_trust |
| X7 | A conversation left at the fund-manager menu | Priya sent "What is my Beta commitment?", got the menu and picked no one; the dispatcher filed the session under Alpha (the menu's first choice) | Meera opens Alpha's tab; then its link | not listed (nor counted); the link → not found. Listed = the investor reached the assistant: a question, an answer or a welcome. Also drops the empty sessions older releases left | What the investor asked another fund manager | whatsapp_conversations |

### Testing

- Cucumber only: `features/ai/whatsapp_assistant_trust.feature` (WhatsApp side, reusing the Phase 1 helpers in `whatsapp_interactive_options_steps.rb`) and `features/ai/whatsapp_conversations.feature` (screens, Playwright, end to end through the UI).
- Each scenario carries a `# H1 — …` comment; code comments name the IDs they implement.
- New GROUP BY / DISTINCT queries are also run on the dev MySQL database (SQLite hides ordering errors).

### Risks and open questions

- Day one: the user switch defaults to off → most investors are told to turn it on; support should expect questions.
- Moving the menu round between sessions → one transaction; E11 covers it.
- Message roles unknown to other readers (support console, feedback review, escalations) → they read only `user`/`assistant` today; checked in the LLD.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Should other roles (IR, not company admin) see conversations? | Company admin only for now | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| migrate | production (IN, US) | runs with the deploy (`db:migrate`) | the users index | deploy log shows the migration |
| qa | staging_in | run qa-checklist.md | end-to-end check on WATI | checklist signed off |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D4 (sessions) and card ④, then ⑤ (roles). |
| What changes for existing users on day one? | Users with WhatsApp off in their profile are told to turn it on; users with several logins on one number see all their fund managers; limits apply. |
