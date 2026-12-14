# WhatsApp Interactive Options — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Investors chatting with the AI assistant on WhatsApp choose things by **typing a number**:
  "1 - Fund 1, 2 - One, 3 - Growth Fund… Reply with the number."
- Typing numbers is slow and error-prone on a phone; a mistyped number gets "Please reply with a
  valid number" and the investor starts again.
- When the **assistant itself** asks a question with choices ("Which quarter?", "Capital calls or
  distributions?"), the investor has to retype the answer in their own words.
- WhatsApp offers tap-to-choose menus and buttons; our WhatsApp provider (WATI) supports them and
  already tells us which item was tapped — we just ignore it today.

## What Changes

- The **assistant menu** and the **fund menu** become a WhatsApp **list**: one "Choose" button that
  opens the options; the investor taps one.
- When the **assistant asks the investor to choose**, its options arrive as a list too — or as up
  to three **buttons** when there are only two or three.
- Tapping an option sends the **full option** to the assistant, so it knows exactly what was picked.
- Typing still works: a number, or the option's name, is accepted as before.
- No setup is needed; nothing changes on the web chat.

### Key concepts

```mermaid
flowchart LR
    Q["Assistant needs a choice"] --> L{"How many options?"}
    L -- "2 or 3" --> B["Reply buttons"]
    L -- "4 to 10" --> M["List menu"]
    L -- "more than 10" --> T["Numbered text (as today)"]
    B --> P["Investor taps one"]
    M --> P
    T --> P2["Investor types a number"]
    P --> S["Selected option goes to the assistant"]
    P2 --> S
```

| Concept | What it means for you | Example |
|---|---|---|
| List menu | A "Choose" button that opens up to 10 options to tap | Tap *Choose fund* › *Fund 1 (INR)* |
| Reply buttons | Up to 3 buttons under the message | *Capital calls* · *Distributions* |
| Option | One choice: a short title, optionally a one-line description | Title *Domestic Opportunitie…*, description *Domestic Opportunities Fund (INR)* |
| Selected option | What the assistant receives when an option is tapped | "Show capital calls for Fund 1" |

**Option titles**
- What: WhatsApp shows at most 24 characters per title, so a long name is shortened and the full
  name appears underneath as the description.
- Why: WhatsApp's own limit; the full text still reaches the assistant.
- Does not cover: options longer than one line of description (72 characters) — shortened too.
- Example: *Domestic Opportunities Fund (INR)* shows as *Domestic Opportunities …* with the full
  name underneath.

**When the list cannot be used**
- More than 10 options, or WhatsApp refusing the list: the investor gets today's numbered text.
- The investor can always type a number or the option's name instead of tapping.

### Flow Diagram

Fund menu — before: the investor reads a numbered list and types a number.

```mermaid
flowchart LR
    A["Investor: 'show me my funds'"] --> B["Numbered text: 1 - Fund 1, 2 - One…"]
    B --> C["Investor types '2'"]
    C --> D{"Valid number?"}
    D -- "no" --> B
    D -- "yes" --> E["Assistant answers about One"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C manual
```

Fund menu — after: the investor taps a fund.

```mermaid
flowchart LR
    A["Investor: 'show me my funds'"] --> B["List: 'Choose fund' button"]
    B --> C["Investor taps 'One (INR)'"]
    C --> E["Assistant answers about One"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C new
```

Assistant asks a question — before: the investor retypes an answer.

```mermaid
flowchart LR
    A["Assistant: 'Capital calls or distributions?'"] --> B["Investor types 'capital calls for fund 1'"]
    B --> C["Assistant answers"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B manual
```

Assistant asks a question — after: the investor taps a button.

```mermaid
flowchart LR
    A["Assistant: 'What would you like to see?'"] --> B["Buttons: Capital calls · Distributions"]
    B --> C["Investor taps 'Capital calls'"]
    C --> D["Assistant receives the full option and answers"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Priya | Investor (LP) with WhatsApp access | Chats with the assistant and taps options |
| Rahul | Fund admin | Nothing new — the assistant is already set up for the fund |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund has WhatsApp + LP Assistant enabled; Priya has approved access"]
    end
    subgraph PB["Part B — every conversation"]
        B1["B1 Priya messages 'show me my funds'"] --> B2{"B2 More than one assistant?"}
        B2 -- "yes" --> B3["B3 Priya taps 'Investment queries'"]
        B2 -- "no" --> B4
        B3 --> B4{"B4 More than one fund?"}
        B4 -- "yes" --> B5["B5 Priya taps a fund in the list"]
        B4 -- "no" --> B6
        B5 --> B6["B6 Priya asks a question"]
        B6 --> B7{"B7 Assistant needs a choice?"}
        B7 -- "yes" --> B8["B8 Priya taps an option"]
        B8 --> B6b["Assistant answers using the option"]
        B7 -- "no" --> B9["B9 Assistant answers"]
    end
    subgraph PC["Part C — if something changes later"]
        C1["C1 Priya types 'menu'"] --> B2
        C2["C2 Priya types instead of tapping"] --> B6b
    end
    P0 --> B1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B6b every
    class C1,C2 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| WhatsApp enabled for the fund | Messages are only handled for such funds | Exists today (entity permission) |
| LP Assistant with chat on | Answers the questions | Exists today (Support Agents screen) |
| Priya's approved investor access | Gives her the fund list | Exists today (Investor Access) |

There is no Part A: nothing needs to be set up for this change.

### Part B — every conversation

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Priya | WhatsApp | Sends "show me my funds" | Finds Priya by phone, starts a chat | — |
| B2/B3 | Priya | WhatsApp › *Choose* | Taps *Investment queries* | Picks the LP Assistant | List with 2 options |
| B4/B5 | Priya | WhatsApp › *Choose fund* | Taps *Fund 1 (INR)* | Remembers the fund | "Great! I'll answer your questions about *Fund 1*…" |
| B6 | Priya | WhatsApp | Types "what can you show me?" | Asks the assistant | — |
| B7/B8 | Priya | WhatsApp › buttons | Taps *Capital calls* | Sends the full option to the assistant | The answer text, then the buttons |
| B9 | — | WhatsApp | — | Assistant answers | Answer about Fund 1's capital calls |

### Part C — if something changes later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | WhatsApp | Types "menu" | Starts over | The assistant list again |
| C2 | Priya | WhatsApp | Types "2" or "Distributions" instead of tapping | Matches it to the option | Same as tapping |
| C3 | Priya | WhatsApp | Ignores the buttons and asks something new | Treats it as a new question | A normal answer |

### What you see

```
┌──────────────────────────────────────┐
│ Which fund would you like to query?  │
│                                      │
│            ☰ Choose fund             │
└──────────────────────────────────────┘
        (tap) ▼
┌──────────────────────────────────────┐
│ Your funds                           │
│ ○ Fund 1 (INR)                       │
│ ○ One (INR)                          │
│ ○ Growth Fund (USD)                  │
│ ○ Domestic Opportunities …           │
│   Domestic Opportunities Fund (INR)  │
│ ○ Test Fund II (INR)                 │
│ ○ New Test Fund (USD)                │
│                         [ Send ]     │
└──────────────────────────────────────┘

┌──────────────────────────────────────┐
│ Fund 1 has 3 capital calls and 2     │
│ distributions so far. What would you │
│ like to see?                         │
├──────────────────────────────────────┤
│           Capital calls              │
│           Distributions              │
└──────────────────────────────────────┘
```

### What goes wrong

- Priya has 12 funds — more than the 10 a WhatsApp list can hold.
  - Shown: today's numbered text ("1 - … 12 - … Reply with the number").
  - Fix: none needed; she types the number as she does today.
- Priya taps a button from an **old** message after asking something else.
  - Shown: the assistant treats the tapped text as a normal question and answers it.
- WhatsApp rejects the list (for example, the 24-hour reply window has closed).
  - Shown: the same options as numbered text; the problem is logged for support.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Send a message | Priya | Every conversation |
| 2 | Tap an option when offered | Priya | When the assistant or a menu asks |

---

## User Stories

### US-1: Choose a fund by tapping

**As an** investor on WhatsApp,
**I want** to pick my fund from a list,
**So that** I don't have to read and type numbers.

**Acceptance criteria:**
- With 2–10 funds, the fund menu is a list with the button text "Choose fund".
- Each row title is the fund name, shortened to 24 characters; a shortened name shows in full as
  the row description.
- Tapping a row selects that fund; the reply is "Great! I'll answer your questions about *<fund>*.
  What would you like to know?"
- Typing the number or the fund's name still selects it.
- With more than 10 funds, the numbered text menu is sent as today.

### US-2: Choose an assistant by tapping

**As an** investor with more than one assistant,
**I want** to pick one from a list,
**So that** I reach the right assistant quickly.

**Acceptance criteria:**
- The assistant menu is a list ("Choose") with *Investment queries* and *Platform support*.
- Typing "1"/"2", or "menu" to restart, still works.

### US-3: Answer the assistant's question by tapping

**As an** investor,
**I want** the assistant's choices as buttons or a list,
**So that** I can reply with one tap.

**Acceptance criteria:**
- When the assistant offers 2–3 choices, they arrive as reply buttons under the answer.
- When it offers 4–10, they arrive as a list ("Choose").
- The answer text is sent first, without the raw list of options.
- Tapping a choice sends the full choice text to the assistant as Priya's message.
- Typing the choice's number or text works the same way.
- A different message is treated as a new question and the offered choices are forgotten.

---

## UI Behavior

### WhatsApp list message

```
┌──────────────────────────────────────┐
│ <message body>                       │
│            ☰ <button text>           │
└──────────────────────────────────────┘
```

**Behavior notes:**
- Button text is at most 20 characters ("Choose", "Choose fund").
- Up to 10 rows; titles up to 24 characters; descriptions up to 72.

### WhatsApp reply buttons

```
┌──────────────────────────────────────┐
│ <message body>                       │
├──────────────────────────────────────┤
│              <option 1>              │
│              <option 2>              │
│              <option 3>              │
└──────────────────────────────────────┘
```

**Behavior notes:**
- Used only for 2–3 options; each button text at most 20 characters.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Interactive options in the web chat | Web chat already has follow-up buttons |
| Notification messages (documents, capital calls) | Template messages; unchanged |
| More than 10 options in one menu | Numbered text, as today |
| Images, documents or location replies | Out of scope |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Options per message | 2–10 for list or buttons | Numbered text otherwise |
| Buttons | Used for 2–3 options | — |
| Row / button title | 24 / 20 characters, unique within the message | Shortened with "…" |
| Row description | 72 characters | Full option text when the title was shortened |
| List button text | 20 characters | "Choose" |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Fund menu with 2–10 funds | List "Choose fund" |
| Fund menu with more than 10 funds | Numbered text, as today |
| Assistant offers 3 choices | Answer text, then 3 buttons |
| Assistant offers 6 choices | Answer text, then a list "Choose" |
| Assistant offers 1 or more than 10 choices | Choices stay in the answer as text |
| Investor taps a choice | Assistant answers using the full choice |
| Investor types "2" after a choice prompt | Same as tapping the 2nd choice |
| Investor types an unrelated question | Normal answer; old choices forgotten |
| WhatsApp rejects the list | Same options as numbered text |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How does the assistant say it is offering choices? | It ends its answer with an "Options" section; the system turns it into buttons/list |
| 2 | Buttons or list? | Buttons for 2–3 options, list for 4–10 |
| 3 | What reaches the assistant on a tap? | The full option text, as if the investor typed it |
| 4 | Keep typing numbers? | Yes — always accepted, so nothing breaks |
| 5 | How is a tap matched? | By the option's title (WATI rows carry no ID); titles are made unique |
| 6 | Web chat? | Unchanged |

---

## Capabilities

### New Capabilities

- `ai/whatsapp-agent-chat`: how investors choose assistants, funds and assistant-offered options in
  the WhatsApp chat, including interactive lists and buttons.

### Modified Capabilities

None.

---

## Impact

- The WhatsApp chat with the AI assistant (menus and replies).
- The connection to WATI, our WhatsApp provider (two new message types: list and buttons).
- The assistant's instructions for WhatsApp only (how to offer choices).
- No change to the web chat, notifications, data or settings.

---

## Benefits

1. Choosing a fund or assistant is one tap instead of reading and typing a number.
2. Fewer "Please reply with a valid number" dead-ends.
3. The assistant's questions can be answered with one tap, and it receives exactly what was chosen.
4. Long fund names stay readable (full name under the shortened title).

---

## FAQ

| Question | Answer |
|---|---|
| Who gets this? | Every investor using the WhatsApp assistant |
| Does anyone need to set it up? | No |
| Can investors still type numbers? | Yes, always |
| What if someone has more than 10 funds? | They get the numbered list, as today |
| Does it cost more on WhatsApp? | No — these are replies within an open conversation, like today's |
| Does the web chat change? | No |

---

## Design Principle for the Next Phase

- Reuse the existing WATI client and the dispatcher's existing option storage (the session's
  saved menu) for all three menus; one helper should send any set of options.
- Reuse the web chat's idea of an answer section for choices instead of a new tool call.
- Risk: matching a tap back to an option — WATI's reply shape is not documented; log it and match
  on the title.
- Risk: the numbered-text fallback must stay the single source of the option order, so typing "2"
  and tapping row 2 always mean the same thing.
