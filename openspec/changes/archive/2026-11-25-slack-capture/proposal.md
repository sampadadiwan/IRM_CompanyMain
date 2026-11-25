# Capture from Slack (and other systems) into CapHive: Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)**: every action, in order, from start to the outcome.
> **Depends on:** [`integration-connections`](../integration-connections/proposal.md) (connections, health, activity, matched records, the Slack connector).

> **Planning phase: no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Deal and LP conversations happen in Slack, not in CapHive.** "Rhea called: wants to add 50L
  in Fund II" is posted in #fund-ops and never reaches Rhea Family Trust's notes. The investor's
  history, "last interaction" date and quarterly note summaries miss it.
- **Today the Slack connector only sends.** People can't save a Slack message into CapHive
  without copying and pasting it into the investor's Notes tab.
- **Notes are only the first thing.** The same request will come for **tasks** ("follow up with
  Rhea on KYC by Friday") and **calendar events** ("AGM call with Rhea, 25 Nov 3pm"). It will
  also come from other systems: Microsoft Teams, WhatsApp, email.
- So this change builds **capture** once, connector-neutral and record-type-neutral, and proves
  it with **Slack → investor notes**.

```mermaid
flowchart LR
    subgraph SRC["Where people talk"]
        S["Slack (this change)"]
        T["Teams (later)"]
        W["WhatsApp (later)"]
    end
    CAP["Capture foundation<br/>who is this? which investor?<br/>may they? save it once"]
    subgraph REC["What gets created in CapHive"]
        N["Note (this change)"]
        TK["Task (next)"]
        EV["Calendar event (next)"]
    end
    S --> CAP
    T -.-> CAP
    W -.-> CAP
    CAP --> N
    CAP -.-> TK
    CAP -.-> EV
```

## What Changes

- In Slack, every message gets a **Save to CapHive** option in its ⋯ menu. It opens a small form
  in Slack: pick the investor, check the date, edit the text, **Save**. The message becomes a
  note on that investor, with a link back to Slack.
- A **slash command** saves a note without leaving the chat box:
  `/caphive note Rhea Family Trust: met at the AGM, keen on Fund II`. If the investor name isn't
  exact, the same form opens with the matches to pick from.
- **The person saving it must be a CapHive user** (matched by their Slack email). They can only
  pick investors they can see in CapHive, and only save what CapHive would let them save there.
  Slack never grants extra access.
- **Saving the same message twice updates the same note**, unless someone has edited that note
  in CapHive since. Their edit is kept.
- A company admin switches capture on per connection: **Allow saving from Slack**, off by
  default. Existing Slack connections need one **Reconnect** to grant the extra Slack permissions.
- Every save, and every refusal, appears in the connection's **Activity** history.
- **Built in this change:** the capture foundation and Slack → notes. **Designed in, built
  next:** tasks and calendar events from Slack (same form and command), and capture from Teams
  and WhatsApp.

### Key concepts

```mermaid
flowchart TB
    SRC["Source message<br/>a Slack message or command"] -->|"sent by"| PER["Sender<br/>Slack user, matched to<br/>a CapHive user by email"]
    SRC -->|"saved as a"| KIND["Record type<br/>Note now, Task and Event next"]
    KIND -->|"about an"| OWN["Investor<br/>picked from those the<br/>sender can see"]
    KIND -->|"checked against"| RULES["CapHive's own rules<br/>may this user create this?"]
    SRC -->|"remembered as"| LINK["Matched record<br/>message ↔ note"]
```

| Concept | What it means for you | Example |
|---|---|---|
| **Capture** | Turning something said in another system into a CapHive record | Saving Asha's Slack message as a note on Rhea Family Trust |
| **Record type** | What the capture creates | Note (now). Task, Calendar event (next) |
| **Sender** | The person who saved it. They become the note's author | Raj Iyer (Slack email raj@alphacap.com = CapHive user Raj Iyer) |
| **Investor picker** | The list in the Slack form, showing only investors the sender can see in CapHive | Raj types "Rhea" and sees Rhea Family Trust, Rhea Capital LLP (not Nadia Holdings, which he can't see) |
| **Allow saving from Slack** | Per-connection admin switch | On for Alpha's Slack |
| **Source link** | The link back to the original Slack message, kept on the note | "Saved from Slack: #fund-ops, posted by Asha Menon, Nov 20, 2026 · Open in Slack" |
| **Matched record** | CapHive remembering which message became which note | Message 1732086000.123456 ↔ Note #4812 |

#### Capture: what it does and doesn't do

- **What:** a person explicitly saves one message, or types one command, and CapHive creates one record.
- **Why explicit:** CapHive never reads Slack channels on its own. It only sees the message a
  person chose to save. That keeps Slack's permission small and avoids an argument with the
  client's compliance team.

| Way to capture | Who | Example |
|---|---|---|
| Message ⋯ › **Save to CapHive** | Any matched CapHive user | Raj saves Asha's message about Rhea |
| `/caphive note <investor>: <text>` | Any matched CapHive user | `/caphive note Rhea Family Trust: met at the AGM` |
| `/caphive help` | Anyone | Shows how to use it |

**What it does NOT do:**
- Read channels automatically, or file messages by hashtag or emoji.
- Import files attached to the message.
- Save on behalf of someone without a CapHive login.
- Create tasks or events (next change).

```mermaid
sequenceDiagram
    actor Raj
    participant Slack
    participant CH as CapHive
    Raj->>Slack: ⋯ › Save to CapHive on Asha's message
    Slack->>CH: Raj (U0RAJ) wants to save message …123456
    CH->>CH: Raj's Slack email matches CapHive user Raj
    CH-->>Slack: open form: investor, date, text
    Raj->>Slack: picks Rhea Family Trust, Save
    Slack->>CH: submit
    CH->>CH: may Raj add a note to Rhea? yes
    CH-->>Slack: "Saved to Rhea Family Trust · Open in CapHive"
```

**Rules**
- The note's author is the sender. If the original Slack poster is someone else, the note says so ("posted by Asha Menon").
- Re-saving the same message updates the same note, unless the note was edited in CapHive since.
- A refusal is shown privately to the sender in Slack, and logged in Activity.

#### Beyond notes: tasks and calendar events (designed in, built next)

| Record type | Slack form fields | Slash command | CapHive rule checked | Example |
|---|---|---|---|---|
| **Note** (this change) | Investor, date, text | `/caphive note Rhea Family Trust: met at AGM` | May this user add a note to this investor? | Note on Rhea, dated Nov 20, 2026 |
| **Task** (next) | Investor or fund, task text, due date, assignee (CapHive users) | `/caphive task Rhea Family Trust: chase KYC documents due Nov 28 @Raj` | May this user create a task on it, and assign to that person? | Task for Raj, due Nov 28, on Rhea |
| **Calendar event** (next) | Investor or fund, title, start, end or all-day | `/caphive event Rhea Family Trust: AGM follow-up call Nov 25 15:00-15:30` | May this user add an event to it? | Event on Rhea's calendar, 25 Nov 15:00–15:30 |

- The form's first question becomes **Save as: Note / Task / Event** once those types ship. This
  change shows Note only.
- Each record type reuses the same sender matching, investor picker, permission check, "saved
  once" rule and Activity log.

#### Beyond Slack: other systems on the same foundation

| System | How a person captures | How CapHive knows it's genuine | Status |
|---|---|---|---|
| **Slack** | Message ⋯ › Save to CapHive; `/caphive` | Slack's signed requests | This change |
| **Microsoft Teams** | Message ⋯ › "Save to CapHive" (message extension); `@CapHive note …` | Microsoft's signed tokens | Later change |
| **WhatsApp** | Forward a message to CapHive's WhatsApp number with "note Rhea: …" | Meta's signed webhooks (CapHive already receives WhatsApp) | Later change |
| **Email** | Forward to a CapHive address (exists today for deals) | SPF/DKIM | Exists; could reuse the record types |

### Flow Diagram

**Getting a Slack conversation onto the investor's record**

```mermaid
flowchart LR
    A["Asha posts in #fund-ops:<br/>Rhea wants to add 50L"] --> B["Raj copies the text"]
    B --> C["Opens CapHive, finds Rhea,<br/>Notes tab, pastes, saves"]
    C --> D["Note on Rhea"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["Asha posts in #fund-ops:<br/>Rhea wants to add 50L"] --> B["Raj: ⋯ › Save to CapHive,<br/>picks Rhea, Save"]
    B --> D["Note on Rhea,<br/>linked to the Slack message"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera Shah | Company admin, Alpha Capital | Reconnects Slack, switches on **Allow saving from Slack** |
| Raj Iyer | Fund ops employee; can see Rhea Family Trust and Rhea Capital LLP, not Nadia Holdings | Saves messages and uses `/caphive` |
| Asha Menon | IR, posts in #fund-ops | Writes the message Raj saves |
| Sam | Contractor in the Slack workspace, no CapHive login | Tries to save, and is refused |
| Alpha's Slack admin | Approves the CapHive app's new permissions if Slack asks | |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start"]
        Z1["Slack connected via<br/>integration-connections"]
    end
    subgraph PA["Part A: once (setup)"]
        A1["A1 Meera sees: Reconnect Slack<br/>to allow saving from Slack"] --> A2["A2 Reconnect, approve<br/>new permissions"]
        A2 --> A3["A3 Switch on<br/>Allow saving from Slack"]
    end
    subgraph PB["Part B: every time"]
        B1["B1 Raj: ⋯ › Save to CapHive"] --> B2{"B2 Raj's Slack email<br/>matches a CapHive user?"}
        B2 -- "no" --> BX["Private refusal"]
        B2 -- "yes" --> B3["B3 Form: investor,<br/>date, text"]
        B3 --> B4{"B4 May Raj add a note<br/>to that investor?"}
        B4 -- "no" --> BY["Refusal in the form"]
        B4 -- "yes" --> B5["B5 Note saved,<br/>Saved to Rhea"]
        B6["B6 Or: /caphive note<br/>Rhea Family Trust: …"] --> B7{"B7 Exactly one<br/>investor matches?"}
        B7 -- "yes" --> B5
        B7 -- "no" --> B3
    end
    subgraph PC["Part C: later"]
        C1["C1 Raj saves the same<br/>message again"] --> C2{"C2 Note edited<br/>in CapHive since?"}
        C2 -- "no" --> C3["Note updated"]
        C2 -- "yes" --> C4["Kept as is,<br/>Raj told why"]
    end
    P0 --> A1
    A3 --> B1
    A3 --> B6
    B5 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2,C3,C4 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A Slack connection | Capture uses it | `integration-connections` |
| The CapHive Slack app updated with the "Save to CapHive" shortcut and `/caphive` command | Slack shows them only if the app declares them | CapHive, once per region (post-deploy step) |
| Senders have CapHive logins with the same email as in Slack | That's how CapHive knows who is saving | The firm's user setup |

### Part A: once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Settings › Integrations › Slack · #fund-ops | Opens it | Notices the connection lacks the new permissions | Info banner "Reconnect Slack to allow saving messages into CapHive." with **Reconnect** |
| A2 | Meera | Banner › **Reconnect** | Approves in Slack | Slack grants the extra permissions; settings and history kept | "Slack connected to #fund-ops" |
| A3 | Meera | Connection › **Capture** tab | Switches on **Allow saving from Slack** (notes) | Saves the setting; security event | "People in Alpha Capital's Slack can now save messages to CapHive." |

### Part B: every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Raj | Slack › Asha's message › ⋯ › **Save to CapHive** | Clicks | Checks Slack's signature; finds Alpha's connection; matches Raj by email | The CapHive form opens in Slack |
| B2 | (CapHive) | | | Sam (no CapHive login) would be refused here | Sam sees, privately: "Your Slack email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." |
| B3 | Raj | Form | Types "Rhea" in **Investor**, picks Rhea Family Trust; keeps the date (today) and text | Lists only investors Raj can see | Text prefilled with Asha's message; "Posted by Asha Menon in #fund-ops" |
| B4 | Raj | Form › **Save** | Clicks | Checks Raj may add a note to Rhea; creates the note with Raj as author, tag `slack`, the source link; remembers message ↔ note; logs Activity | Form changes to "Saved to Rhea Family Trust · Open in CapHive" |
| B6 | Raj | Slack message box | `/caphive note Rhea Family Trust: met at the AGM, keen on Fund II` | Exactly one investor matches → saves | Private reply "Saved to Rhea Family Trust as a note dated Nov 20, 2026. Open in CapHive" |
| B7 | Raj | | `/caphive note Rhea: called back` | Two investors match "Rhea" | The form opens with the text filled in and both Rheas to choose from |

### What you see

```
┌ Save to CapHive ──────────────────────────────────────── ✕ ┐
│ Posted by Asha Menon in #fund-ops                          │
│                                                            │
│ Investor  [ Rhea                                     ▾ ]   │
│            Rhea Family Trust                               │
│            Rhea Capital LLP                                │
│ Date      [ Nov 20, 2026 ]                                 │
│ Note      ┌──────────────────────────────────────────┐     │
│           │ Rhea called: wants to increase commitment│     │
│           │ by 50L in Fund II                        │     │
│           └──────────────────────────────────────────┘     │
│                                     [ Cancel ]  [ Save ]   │
└────────────────────────────────────────────────────────────┘

CapHive › Investors › Rhea Family Trust › Notes
 20/11/2026  Raj Iyer   slack
   Rhea called: wants to increase commitment by 50L in Fund II
   Saved from Slack: #fund-ops, posted by Asha Menon, Nov 20, 2026 · Open in Slack
```

### What goes wrong

- **Sam (no CapHive login) tries to save.** Private Slack message: "Your Slack email
  (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." Nothing is saved.
  Activity shows "Skipped: no CapHive user for sam@contractor.io". Fix: give Sam a CapHive login
  with that email, or don't.
- **Capture not switched on yet.** "Saving from Slack isn't switched on for this workspace. Ask a
  CapHive company admin to switch it on in Settings › Integrations."
- **The connection still has the old permissions.** "CapHive needs extra Slack permissions to save
  messages. Ask a CapHive company admin to reconnect Slack."
- **Raj saves a message again after Kiran edited the note in CapHive.** "That note was edited in
  CapHive, so it wasn't changed." Kiran's edit is kept.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Reconnect Slack once for the new permissions | Company admin | Once |
| 2 | Switch on Allow saving from Slack | Company admin | Once |
| 3 | Save a message or use `/caphive note` | Anyone with a CapHive login | Whenever needed |

---

## User Stories

### US-1: Save a Slack message as an investor note

**As a** fund team member, **I want** to save a Slack message onto an investor's notes from the
message's menu, **so that** the conversation is on the investor's record without copy-paste.

**Acceptance criteria:**
- ⋯ › **Save to CapHive** opens a form with Investor (search), Date (today) and Note (prefilled with the message, editable).
- The investor search shows only investors I can see in CapHive, at most 20 at a time.
- **Save** creates the note with me as author, the chosen date, tag `slack`, and a source line linking to the message.
- The form then shows "Saved to <investor> · Open in CapHive".

### US-2: Save with a slash command

**Acceptance criteria:**
- `/caphive note <investor>: <text>` saves directly when exactly one investor I can see has that name (case-insensitive).
- Otherwise the form opens with the text filled in and the matches (or none) to pick from.
- Without a colon: private reply "Use /caphive note <investor>: <text>".
- `/caphive help` explains both ways.

### US-3: Saving is safe

**Acceptance criteria:**
- Only senders whose Slack email matches an active CapHive user of the connected firm can save.
- The note is saved only if CapHive would let that user add a note to that investor.
- Messages longer than 10,000 characters are refused: "Notes saved from Slack are limited to 10,000 characters."
- Empty text is refused: "Add some text to save as a note."
- Text is saved as plain text. Formatting or HTML in Slack never becomes active content in CapHive.

### US-4: Saving again updates, never duplicates

**Acceptance criteria:**
- Saving the same message again shows "Already saved to <investor> on <date>. Saving again updates that note."
- If the note was edited in CapHive since: "That note was edited in CapHive, so it wasn't changed."

### US-5: Admin controls capture

**Acceptance criteria:**
- The Capture tab on a Slack connection has **Allow saving from Slack**, off by default, company admins only.
- If the connection lacks the new permissions, the tab shows "Reconnect Slack to allow saving messages into CapHive." instead of the switch.
- Switching it on or off is recorded on Security Events.

### US-6: See captures in Activity

**Acceptance criteria:**
- Each save: "Note saved · Rhea Family Trust · by Raj Iyer". Each refusal: "Skipped · <reason>".

---

## UI Behavior

### Connection › Capture tab (CapHive)

```
Slack · #fund-ops   ● Connected
 ( Events )  ( Capture )  ( Activity )
┌──────────────────────────────────────────────────────────────┐
│ Allow saving from Slack                         [ on ]        │
│   People in Alpha Capital's Slack can save messages as        │
│   notes on investors they can access in CapHive.              │
│ Save as:  ☑ Note    ☐ Task (coming soon)  ☐ Event (coming soon)│
└──────────────────────────────────────────────────────────────┘
```

- The ⓘ explains that only people with a CapHive login can save, and only to investors they can see.
- Task and Event are shown greyed with "coming soon" to signal the roadmap. They can't be ticked.

### Slack form

See [What you see](#what-you-see). The Investor field searches as you type. The date uses Slack's date picker.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Tasks and calendar events from Slack | Follow-up change `slack-capture-tasks-events` (designed here) |
| Teams, WhatsApp capture | Later changes on the same foundation |
| Reading channels automatically, hashtag or emoji filing | Not planned (needs channel-reading permission) |
| Files attached to Slack messages | Not planned; the note says how many weren't saved |
| Saving onto funds, deals or deal investors | Later; investors only now |
| Senders without a CapHive login | Not planned |

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Investor | One the sender can see in CapHive, in the connected firm | — |
| Date | Any date | Today (region's time zone) |
| Note text | 1–10,000 characters, plain text | The message text |
| Allow saving from Slack | Company admin; needs the reconnect for new permissions | Off |

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Saved from the form | "Saved to Rhea Family Trust · Open in CapHive" |
| Saved by command | "Saved to Rhea Family Trust as a note dated Nov 20, 2026. Open in CapHive" |
| Command without a colon | "Use /caphive note <investor>: <text>" |
| No investor match | Form opens with "No investor you can access matches “Zeta”." |
| Sender not a CapHive user | "Your Slack email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital." |
| Capture off | "Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations." |
| Old permissions | "CapHive needs extra Slack permissions to save messages. Ask a CapHive company admin to reconnect Slack." |
| Connection needs attention / paused | "CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations." |
| Firm's integrations off | "CapHive integrations are switched off for your firm." |
| Workspace not connected | "This Slack workspace isn't connected to CapHive." |
| Workspace connected to two firms | "This Slack workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support." |
| Investor not accessible (crafted) | "You don't have access to that investor in CapHive." |
| Too long | "Notes saved from Slack are limited to 10,000 characters." |
| Empty | "Add some text to save as a note." |
| Already saved | "Already saved to Rhea Family Trust on Nov 20, 2026. Saving again updates that note." |
| Edited in CapHive since | "That note was edited in CapHive, so it wasn't changed." |
| Capture switched on | "People in Alpha Capital's Slack can now save messages to CapHive." |
| Capture switched off | "Saving from Slack is switched off." |

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How people capture | Explicit only: message shortcut and slash command. No channel reading |
| 2 | Who may capture | Senders matched by email to an active CapHive user of the connected firm |
| 3 | What they may capture onto | Only investors they can see; CapHive's own note rule decides |
| 4 | Record types | Built so tasks and events plug in; notes only in this change |
| 5 | Re-saving | Updates the same note unless it was edited in CapHive |
| 6 | Dates in Slack replies | Outgoing-message format, e.g. Nov 20, 2026 (as emails) |
| 7 | Attachments | Not imported; the note records how many |
| 8 | Old Slack connections | One reconnect to grant the extra permissions |

## Capabilities

### New Capabilities

- `integrations/inbound-capture`: connector-neutral capture. It covers genuine-request checks,
  finding the connection, matching the sender, the investor picker, the permission check,
  saving once, the record-type catalogue (notes now) and Activity.
- `integrations/slack-capture`: Slack's message shortcut, `/caphive` command, form, extra
  permissions and reconnect, and the Capture tab switch.

### Modified Capabilities

<!-- None: integration-connections' capabilities are not yet archived; this change adds alongside them. -->

## Impact

- Slack: a new ⋯ menu item and `/caphive` command in workspaces using CapHive's app.
- Connection page: new **Capture** tab and a reconnect banner for old connections.
- Investor Notes: notes from Slack, tagged `slack`, with a source line.
- Security Events: capture switched on/off.
- CapHive's Slack app (each region): adds the shortcut, command, request URLs and permissions to read user emails.

## Benefits

1. Conversations reach the investor record in two clicks.
2. The investor's history and "last interaction" stop missing Slack conversations.
3. Safe by construction: same people, same access, same rules as in CapHive.
4. Tasks, events and other chat systems plug into the same foundation.

## FAQ

| Question | Answer |
|---|---|
| Does CapHive read our Slack channels? | No. It sees only the message a person chooses to save, or the command they type. |
| Who can save? | Anyone in the Slack workspace whose Slack email matches an active CapHive user at the firm. |
| Can someone save onto an investor they can't see? | No. The picker hides them and CapHive refuses a crafted request. |
| Who is the note's author? | The person who saved it. The original Slack poster is named in the source line. |
| What about DMs and private channels? | The shortcut works wherever the person can see the message. Saving is their choice. |
| Do existing connections keep working? | Yes. Sending keeps working; capture needs one reconnect. |
| When do tasks and events come? | Next change. The form and command are built to take them. |
| Pricing? | No change; part of Integrations. |

## Design Principle for the Next Phase

- **Two seams, both pluggable:** *where it came from* (Slack now, Teams/WhatsApp later) and *what
  it becomes* (Note now, Task/Event next). The middle is shared: find the connection, match the
  sender, pick the investor, check CapHive's rule, save once, log.
- **Never a second permission system.** Authorise as the matched CapHive user with the existing
  policies (`NotePolicy`, and later `TaskPolicy`, `EventPolicy`).
- **Reuse** the `integration-connections` foundation: connections, Activity, matched records,
  security events, the Slack connector.
- **Risk:** Slack's 3-second limit for opening the form. Keep the request path to a few indexed
  queries and at most one Slack call.
