# WhatsApp Assistant — Trust and Oversight (Phase 2) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **WhatsApp ignores the user's own WhatsApp setting.** Asking the assistant on WhatsApp is the investor
  reaching their own data, like logging in on the web. The user's *WhatsApp* switch on their CapHive
  profile should decide it; today it is not checked at all.
- **A number on several logins answers as whichever comes first.** One person can have several logins
  with the same phone (a personal and an office email, access through a family office and in their own
  name). That is normal. Today WhatsApp picks the first login and the investor can't reach the others'
  fund managers.
- **No limits on the LP Assistant.** The Support Assistant on WhatsApp has a length limit and a daily cap;
  the LP Assistant has neither, so one number can run up the fund manager's LLM bill.
- **"STOP" is sent to the assistant as a question.** The investor gets an answer about stopping, not
  the way to stop.
- **The fund manager is blind.** The bot's own messages (menus, welcome, errors) are not saved, and there is
  no screen where the fund manager can read what investors asked on WhatsApp.
- **One conversation can span fund managers.** After "menu", the same conversation carries on with another
  fund manager, so a transcript for Alpha Capital would show what the investor asked Beta Partners.

```mermaid
flowchart LR
    N["+91 98xxxx5878"] --> Q{"Which login?"}
    Q -- "today: first match" --> U1["priya@kumarfo.com<br/>Alpha Capital"]
    Q -. "never reached" .-> U2["priya.sharma@gmail.com<br/>Beta Partners"]
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    class U2 bad
```

## What Changes

- **The user's WhatsApp switch decides.** Only logins with WhatsApp switched on in their profile are
  answered; a login with it off is told how to turn it on. The investor access's WhatsApp setting is
  for notices and is not checked for the assistant.
- **Every login on the number is the same person.** The fund-manager menu lists every fund manager across
  all of them; tapping one answers as the login that has that access. If two logins have access at the
  same fund manager, each is its own choice, named by the investor.
- **One conversation per fund manager.** Choosing another fund manager starts a new conversation, so each
  fund manager's transcript holds only what was said to it.
- **Limits.** The LP Assistant on WhatsApp gets the Support Assistant's limits: 2,000 characters a
  question, 50 questions a day per login and fund manager.
- **"STOP" gets the way to stop.** A message that is only "STOP" is answered with where to turn WhatsApp
  off in the profile. Nothing is stored.
- **Complete transcripts.** Every message the bot sends — menus, welcome, apologies, limit messages — is
  saved in the conversation, next to the questions and answers.
- **Conversations screen.** On the LP Assistant's page, a new *WhatsApp conversations* tab lists every
  investor conversation and opens the full transcript. It is read-only.
- **Investors are told.** The welcome says the fund manager can see the conversation.
- **Not included:**
  - a verification step before answering — the number on the profile is enough (decided 2026-12-06);
  - a STOP/START opt-out stored by the bot — the user turns WhatsApp off in their profile;
  - a per-investor switch for the fund manager — as on the web, the fund manager removes an investor
    access, which also removes it from WhatsApp.

### Key concepts

```mermaid
flowchart TD
    NUM["WhatsApp number"] -->|"is on the profile of"| USR["Login(s)"]
    USR -->|"WhatsApp switch on"| ON["Logins that count"]
    ON -->|"approved investor access"| AST["Assistant (one per fund manager)"]
    AST -->|"talks in"| CONV["Conversation (one fund manager, one login)"]
    CONV -->|"read on"| SCR["WhatsApp conversations tab"]
    AST -->|"limits"| LIM["2,000 chars · 50 a day"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Login | One CapHive user account (one email) | priya@kumarfo.com |
| Logins on a number | Every login whose profile carries that WhatsApp number | priya@kumarfo.com and priya.sharma@gmail.com on +91 98xxxx5878 |
| User's WhatsApp switch | *WhatsApp* on the user's own profile | On for priya@kumarfo.com |
| Assistant on offer | An assistant a login may chat with on WhatsApp | Alpha Capital's LP Assistant |
| Conversation | One WhatsApp chat with one fund manager as one login, until 30 minutes of silence | 4 questions, 4 answers, 1 menu |
| Transcript | Every message of a conversation, both sides, in order | Menu → tap → answer → "Thanks" → goodbye |
| Daily limit | 50 questions a day per login per fund manager | The 51st gets the limit message |

**The user's WhatsApp switch**
- What: the *WhatsApp* setting on the user's own profile.
- Why: the assistant shows the user's own data; the user decides whether WhatsApp may reach it, as they
  decide to log in on the web.
- Not covered: the investor access's WhatsApp setting — that one is for notices.
- Example: Priya's switch is off → "WhatsApp is turned off in your CapHive profile. Turn it on under My
  profile to chat with the assistant here."

**Logins on a number**
- What: every login with this number and WhatsApp on is treated as the same person.
- Why: the phone belongs to one person; several logins are normal.
- Example: +91 98xxxx5878 on priya@kumarfo.com (Alpha Capital) and priya.sharma@gmail.com (Beta Partners)
  → the menu offers both fund managers.

### Flow Diagram

Who is answered, when a message arrives:

```mermaid
flowchart LR
    subgraph Before
        A1["Message from a number"] --> A2["First login with that number"] --> A3["Only that login's fund managers"]
    end
    subgraph After
        B1["Message from a number"] --> B2{"Any login on it<br/>with WhatsApp on?"}
        B2 -- "no" --> B3["How to turn WhatsApp on"]
        B2 -- "yes" --> B4["Fund managers of all those logins"]
        B4 --> B5["Tap one → answered as that login"]
    end
    classDef bad fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class A2 bad
    class B2,B4,B5 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | Investor: priya@kumarfo.com (Kumar Family Office at Alpha Capital) and priya.sharma@gmail.com (in her own name at Beta Partners), both on +91 98xxxx5878 | Chats on WhatsApp |
| Meera | Alpha Capital, company admin (can manage the LP Assistant) | Reads conversations |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Alpha Capital: WhatsApp on, LP Assistant with chat on"]
        Z2["Priya: phone on profile, approved access"]
        Z3["Priya: WhatsApp switched on in her profile"]
    end
    subgraph PB["Part B — every time Priya writes"]
        B1["B1 Priya sends a question"] --> B2{"B2 A login on the number<br/>with WhatsApp on?"}
        B2 -- "no" --> B2x["How to turn it on"]
        B2 -- "yes" --> B3["B3 Menu of fund managers,<br/>across her logins"]
        B3 --> B4{"B4 Within limits?"}
        B4 -- "no" --> B4x["Too long / today's limit"]
        B4 -- "yes" --> B5["B5 Answer — saved in<br/>that fund manager's conversation"]
    end
    subgraph PC["Part C — the fund manager reviews"]
        C1["C1 Meera opens WhatsApp conversations"] --> C2["C2 Opens Priya's transcript"]
    end
    P0 --> B1
    B5 --> C1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef review fill:#e3f2fd,stroke:#1565c0,color:#000
    class B1,B2,B3,B4,B5 every
    class C1,C2 review
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| WhatsApp switched on for Alpha Capital | Only those fund managers' assistants are offered | Admin › entity permissions |
| LP Assistant with *Chat enabled* | The assistant that answers | Support Agents › LP Assistant › Edit |
| Priya's number on her profile, with country code | How she is recognised | Her user profile / investor access import |
| *WhatsApp* switched on in Priya's profile | She allows WhatsApp to reach her data | My profile › Edit |
| Approved investor access for Priya | Which fund manager's data she may ask about | Investor Access |

### Part B — every time Priya writes

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | WhatsApp | "What is my unfunded commitment?" | Finds the logins on her number | — |
| B2 | System | — | — | Both logins have WhatsApp on | — |
| B3 | System | WhatsApp | — | Offers both fund managers | "Which fund manager is your question about?" [Alpha Capital] [Beta Partners] |
| B4 | Priya / System | WhatsApp | Taps "Alpha Capital" | Answers as priya@kumarfo.com; 12th question today, 31 characters → within limits | — |
| B5 | System | WhatsApp | — | Answers; saves question, menu, tap and answer in the Alpha Capital conversation | "Your unfunded commitment in *Fund 1* is *₹45,00,000*." |

### Part C — the fund manager reviews

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Support Agents › LP Assistant › *WhatsApp conversations* | Opens the tab | Lists Alpha Capital's conversations, newest first | Table: investor, user, started, messages, last message |
| C2 | Meera | the same tab › a row | Opens it | Shows the transcript | Both sides, with times; the menu shows Priya chose Alpha Capital |

### What you see

```
Support Agents › Alpha Capital LP Assistant
 [ General ] [ Schedule ] [ WhatsApp conversations ]
 ────────────────────────────────────────────────────────────────────────────────
  Investor              User    Started          Msgs  Last message
  Kumar Family Office   Priya   Dec 6, 2026 17:22   6  "Any payments pending from my side?"
  Mehta Trust           Rohan   Dec 5, 2026 10:04   4  "Thanks!"
 ────────────────────────────────────────────────────────────────────────────────

Kumar Family Office · Priya · +91 ••••••5878
  17:22  Priya   What is my unfunded commitment?
  17:22  Bot     Fund-manager menu · Priya chose Alpha Capital
  17:23  Priya   Alpha Capital
  17:23  Bot     Your unfunded commitment in *Fund 1* is *₹45,00,000*.
  17:25  Priya   Any payments pending from my side?
  17:25  Bot     Yes — *$20,000* is overdue on Macro Fund: called $550,000, paid $530,000.
```

- Messages: 6 = 3 from Priya + 3 from the bot, menu included (before this change the menu was not saved).
- The menu shows only Alpha Capital: Meera never sees which other fund managers Priya invests with.
- The overdue figure is the arithmetic the answer shows: $550,000 called − $530,000 paid = $20,000.

### What goes wrong

- **WhatsApp off in the profile.** Priya's switch is off.
  - Shown: "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the assistant here."
  - Fix: Priya turns *WhatsApp* on in her profile.
- **Access removed.** Alpha Capital revokes Priya's investor access.
  - Shown: the existing "no assistant available" message (or the menu without Alpha Capital).
  - Fix: none needed — this is how the fund manager stops an investor, as on the web.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Turn WhatsApp on in the profile | Priya | Once |
| 2 | Ask questions on WhatsApp | Priya | Every time |
| 3 | Read conversations | Meera | As needed |

---

## User Stories

### US-1: The user's WhatsApp switch decides
**As an** investor, **I want** WhatsApp to reach my data only when I have switched it on, **so that** I
control it as I control web login.

**Acceptance criteria:**
- Only logins with *WhatsApp* on in the profile are answered.
- All logins off → "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the assistant here."; nothing reaches the assistant.
- The investor access's WhatsApp setting does not matter for the assistant.

### US-2: All my logins on one number
**As an** investor with several logins on one number, **I want** to reach every fund manager from
WhatsApp, **so that** I don't have to change profiles.

**Acceptance criteria:**
- The menu lists the fund managers of every login on the number with WhatsApp on.
- Tapping one answers as the login with that access.
- Two logins at the same fund manager → two choices, e.g. "Alpha Capital · Kumar Family Office" and "Alpha Capital · Priya Sharma".
- Messages from the number are answered one at a time, in order, whichever login they are for.

### US-3: Limits on the LP Assistant
**As a** fund manager, **I want** the WhatsApp LP Assistant limited like the Support Assistant,
**so that** one number cannot run up the LLM bill.

**Acceptance criteria:**
- A question over 2,000 characters → "Question is too long (2,000 characters at most)".
- The 51st question in a day, for that login and fund manager → "You've reached today's limit of 50 questions. Please try again tomorrow or contact support."
- Menu taps, "STOP" and goodbyes do not count.

### US-4: STOP gets the way to stop
**As an** investor, **I want** "STOP" to tell me how to stop WhatsApp messages.

**Acceptance criteria:**
- "STOP" (any case, alone) → "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile."
- "stop the reminder for call 3" is a question.

### US-5: Complete transcripts, one per fund manager
**As a** fund manager, **I want** every bot message saved, and only what was said to me, **so that** a
transcript shows exactly what the investor saw with us.

**Acceptance criteria:**
- Menus, welcome, apologies and limit messages are saved as the bot's messages, in order.
- A choice the investor tapped is saved as their message.
- Choosing another fund manager starts a new conversation; the question and menu that led to it move with it.

### US-6: Read conversations
**As** Meera, **I want** a list of WhatsApp conversations with our LP Assistant, **so that** I can review them.

**Acceptance criteria:**
- Tab *WhatsApp conversations* on the LP Assistant's page, for users who may manage that assistant.
- Only this fund manager's conversations are listed; a menu shows only the choice of this fund manager.

### US-7: Investors are told
**As an** investor, **I want** to know who can see the chat.

**Acceptance criteria:**
- The welcome ends "Alpha Capital can see this conversation."

---

## UI Behavior

### WhatsApp conversations tab

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ [ General ] [ Schedule ] [ WhatsApp conversations ]                          │
│ Search investor or user [__________]   Period [ Last 30 days ▾ ]             │
│ ──────────────────────────────────────────────────────────────────────────── │
│ Investor ⓘ           User   Started ⓘ          Msgs ⓘ  Last message          │
│ Kumar Family Office  Priya  Dec 6, 2026 17:22     6   Any payments pending…  │
│ Mehta Trust          Rohan  Dec 5, 2026 10:04     4   Thanks!                │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Same index layout as the capital calls list; tooltips explain each column.
- Clicking a row opens the transcript. Nothing on either page changes data.

### Transcript

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ Kumar Family Office · Priya · +91 ••••••5878                                 │
│  17:22  Priya  What is my unfunded commitment?                               │
│  17:22  Bot    Fund-manager menu · Priya chose Alpha Capital                 │
│  17:23  Priya  Alpha Capital                                                 │
│  17:23  Bot    Your unfunded commitment in Fund 1 is ₹45,00,000.             │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Verifying the number before answering | Not planned (decided 2026-12-06) |
| A STOP/START opt-out stored by the bot | Not planned — the profile switch (decided 2026-12-06) |
| A per-investor assistant switch for the fund manager | Not planned — revoke the investor access (decided 2026-12-06) |
| Replying from the number that was messaged | Phase 3 |
| Remembering the chosen fund manager, 24-hour context | Phase 3 |
| PDFs as files, notice buttons, hand-off to a person | Phase 4 |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| User's WhatsApp switch | Must be on for the login to be answered | Off (existing default) |
| Question length (LP Assistant, WhatsApp) | At most 2,000 characters | — |
| Daily questions | At most 50 per login per fund manager | — |
| "STOP" | Whole message, any case | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Every login on the number has WhatsApp off | "WhatsApp is turned off in your CapHive profile. Turn it on under My profile to chat with the assistant here." |
| Two logins, two fund managers | Menu with both fund managers |
| Two logins at the same fund manager | "Alpha Capital · Kumar Family Office" and "Alpha Capital · Priya Sharma" |
| 2,001-character question | "Question is too long (2,000 characters at most)" |
| 51st question today | "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." |
| "STOP" | "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile." |
| "stop the capital call reminder" | A question (not the whole message) |
| Welcome | Ends "Alpha Capital can see this conversation." |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Verify the number before answering? | No — the number on the profile is enough (user, 2026-12-06) |
| 2 | Which WhatsApp setting decides the assistant? | The user's own profile switch only; the investor access's is for notices (user, 2026-12-06) |
| 3 | A number on several logins | Normal — all of them are the same person; the menu covers them all (user, 2026-12-06) |
| 4 | STOP | No stored opt-out; reply with the profile switch (user, 2026-12-06) |
| 5 | Per-investor switch | Not built — revoking the investor access already removes WhatsApp (user, 2026-12-06) |
| 6 | Should investors know the fund manager sees the chat? | Yes, one line in the welcome |
| 7 | Limits | Reuse the Support Assistant's (2,000 characters, 50 a day) |
| 8 | Conversations that span fund managers | One conversation per fund manager and login |

---

## Capabilities

### New Capabilities
- `ai/whatsapp-conversations-review`: the fund manager's read-only WhatsApp conversations tab and transcripts.

### Modified Capabilities
- `ai/whatsapp-agent-chat`: the user's WhatsApp switch, every login on a number, one conversation per fund manager, LP Assistant limits, the STOP reply, saved bot messages, the welcome's notice.

---

## Impact

- WhatsApp chat (the bot): who is answered, which fund managers are offered, limits, the STOP reply, what is saved.
- Support Agents › LP Assistant page: new read-only tab and transcript.
- No change to WhatsApp notices, the web chat, emails or login codes.
- Day one: the user's WhatsApp switch defaults to off, so investors who never turned it on are told to
  (on the local dev database, 1 of 73 investor users with a phone has it on).

---

## Benefits

1. WhatsApp reaches an investor's data only when the investor allowed it.
2. One phone reaches every fund manager of every login it belongs to.
3. Fund managers see exactly what investors asked them and were told — and nothing said to others.
4. Predictable cost: a daily cap per login and fund manager.

---

## FAQ

| Question | Answer |
|---|---|
| Who can see the conversations tab? | Company admins of the fund manager that owns the LP Assistant. |
| Can a fund manager see what an investor asked another fund manager? | No — each fund manager has its own conversations, and the menu shows only its own name. |
| How does a fund manager stop an investor using WhatsApp? | Revoke the investor access, as for the web. |
| Does STOP stop notices? | It tells the user how: turn off WhatsApp in the profile. |
| What happens to existing conversations? | They show, but menus sent before this change were not saved. |
| Cost? | Lower or equal — the daily cap only removes questions. |

---

## Design Principle for the Next Phase

- Reuse: `SupportAssistantLimits` for limits; the existing chat message table for bot messages; the
  existing index/show layouts and nav-pill tabs; Phase 1's eligibility check, extended to several logins.
- Risk — **saving bot messages** must not change what the assistant sees as conversation history (a menu is
  not an answer).
- Risk — **several logins on one number** must still be answered one message at a time, in order: the
  per-user queue becomes per number.
- Risk — **a menu lists other fund managers**: the transcript must not show those names to another fund manager.
