# Quick Capture — add a Task, Note or Event to any record in seconds — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Capturing a follow-up today takes too many steps.** To log "chase Meera for the side letter" against a fund, a user leaves the fund page, opens Tasks › New, picks the record again, fills a long form, saves, and navigates back.
- **The three things people jot down live in three different places**, each with its own form and its own way of picking the record:
  - Tasks — full-page form (details, due date, assignee, category, tags, reminders).
  - Notes — full-page form, and only for an Investor, a Deal investor, or "me".
  - Events — the only one with a popup ("Add an event" in the record's top bar).
- **The record is already known.** When you are on a fund, a commitment or a KYC, the app knows which record you mean — but the forms still ask you to choose it.
- **Result:** people skip logging, or keep follow-ups in email and notebooks, so the fund's history in CapHive is incomplete.

```mermaid
flowchart LR
    A["On fund page<br/>thinks of a follow-up"] --> B["Leaves page<br/>Tasks › New"] --> C["Re-picks the fund"] --> D["Fills long form"] --> E["Saves"] --> F["Navigates back"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D,F manual
```

---

## What Changes

- **One keystroke opens a small Quick Capture window** on any page: `T` for a task, `N` for a note, `E` for an event.
- **The window already knows the record** you are looking at ("Linked to: Fund · 383 Alpha AIF I") — you only type what to do.
- **Short form, sensible defaults:** one text box, a due date chip (Today / Tomorrow / Next week), assignee defaults to you. "More options" opens the full form if you need it.
- **Save with `Ctrl+Enter`** (⌘+Enter on Mac). The window closes, a small confirmation appears ("Task added to 383 Alpha AIF I · View"), and you are still on the same page, same scroll position.
- **Same window, three tabs** — switch between Task / Note / Event without losing what you typed.
- **A Quick menu (`+`) on the breadcrumb bar of every page** — Add task / Add note / Add event (each showing its key), plus "View tasks / notes / calendar" for the record. It replaces today's calendar button there. The mouse path and the keyboard path open the same window.
- **Also in the `Ctrl+K` command palette:** "Add task / note / event" under "On this page".
- **Notes can be attached to any record**, not just Investors and Deal investors (today's limit).
- Nothing is removed — the existing full Task, Note and Event forms stay as they are.

> **Why not `Ctrl+T`?** Every browser (Chrome, Edge, Firefox, Safari) reserves `Ctrl+T` for "open a new tab" and never passes it to the web page — the same is true of `Ctrl+N` and `Ctrl+W`. A web app cannot take it over. Single letters (`T`, `N`, `E`) are the pattern Gmail, GitHub and Linear use for "create", and they only fire when you are not typing in a box.

### Key concepts

```mermaid
flowchart LR
    K["Shortcut key<br/>T / N / E"] --> W["Quick Capture window"]
    P["Quick menu (+) on breadcrumbs<br/>/ Ctrl+K palette"] --> W
    R["Current record<br/>(the page you are on)"] -->|"pre-fills"| L["Linked record"]
    W --> L
    W -->|"saves a"| I["Task / Note / Event"]
    I -->|"attached to"| L
    L -->|"no record on page"| M["Just for me<br/>(personal)"]
```

| Concept | What it means for you | Example |
|---|---|---|
| Quick Capture window | Small popup to add a task, note or event without leaving the page | Press `T` on a fund page |
| Shortcut key | A single letter that opens the window when you are not typing | `T` task · `N` note · `E` event |
| Quick menu | The `+` button on the breadcrumb bar of every page; same window, by mouse | `+` › Add task |
| Current record | The fund, investor, commitment, KYC… whose page you are on | 383 Alpha AIF I |
| Linked record | What the new item is attached to; shown as a chip you can switch to a record in the page's breadcrumb trail, or clear | "Fund · 383 Alpha AIF I ✕" |
| Personal item | An item with no record — on the dashboard or a list page | "Review Q3 pack" on your own task list |
| More options | Opens the existing full form with what you typed carried over | Add tags, category, reminders |

**Current record — how it is picked**
- What: the record whose page you are on (a fund, investor, capital call, commitment, KYC, deal…).
- Why: so you never re-pick what you are already looking at.
- Can be switched to another record in the page's breadcrumb trail (e.g. from a capital call to its fund), or cleared ("Just for me").
- Does NOT cover: list pages and dashboards — there is no single record, so the item is personal. There is no free search for other records in phase 1; open that record's page and press the key there.
- Example: on the Capital Call "Q3 2026 Drawdown" page, `T` links the task to that capital call, not to its fund.

**Shortcut keys — when they fire**
- What: `T`, `N`, `E` open the window; `Ctrl+Enter` saves; `Esc` closes.
- Why: single letters are fast and are not taken by the browser.
- Does NOT fire while your cursor is in a text box, dropdown or editor, or while another popup is open — so typing the word "Tet" in a form never opens anything.
- Example: cursor in the search box, type "t" → it types "t". Click on the page background, press `T` → Quick Capture opens.

### Flow Diagram

Adding a follow-up task while looking at a fund:

```mermaid
flowchart LR
    subgraph Before
        A1["On fund page"] --> A2["Leave page: Tasks › New"] --> A3["Pick the fund again"] --> A4["Fill full form"] --> A5["Save"] --> A6["Navigate back to fund"]
    end
    subgraph After
        B1["On fund page"] --> B2["Press T"] --> B3["Type the task, pick 'Tomorrow'"] --> B4["Ctrl+Enter"] --> B5["Still on fund page,<br/>confirmation shown"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class A2,A3,A4,A6 manual
    class B2,B3,B4,B5 new
```

Adding a note against a fund (not possible today):

```mermaid
flowchart LR
    subgraph Before
        C1["On fund page"] --> C2{"Note on a fund?"} -- "not supported" --> C3["Writes it in email / notebook"]
    end
    subgraph After
        D1["On fund page"] --> D2["Press N"] --> D3["Type note, Ctrl+Enter"] --> D4["Note saved on the fund"]
    end
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class C3 manual
    class D2,D3,D4 new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Meera | Fund manager (employee) at the GP | Captures tasks, notes and an event while working on 383 Alpha AIF I |
| Arjun | Operations (employee), same firm | Receives a task Meera assigns to him |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Meera can open 383 Alpha AIF I"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Open any record page"] --> B2["B2 Press T / N / E<br/>(or Quick menu +, or Ctrl+K)"]
        B2 --> B3["B3 Window opens, linked to the record"]
        B3 --> B4{"B4 Right record?"}
        B4 -- "no" --> B5["B5 Change chip: a breadcrumb record<br/>or clear it (personal)"] --> B6
        B4 -- "yes" --> B6["B6 Type text, pick date / assignee"]
        B6 --> B7{"B7 Need more fields?"}
        B7 -- "yes" --> B8["B8 More options → full form"]
        B7 -- "no" --> B9["B9 Ctrl+Enter"]
        B9 --> B10{"B10 Valid?"}
        B10 -- "no" --> B11["B11 Error shown in window<br/>text kept"] --> B6
        B10 -- "yes" --> B12["B12 Saved; confirmation;<br/>same page"]
    end
    subgraph PC["Part C — later"]
        C1["C1 Arjun gets the usual 'task assigned' email"] --> C2["C2 Item appears in Tasks / Notes / Calendar for the record"]
    end
    Z1 --> B1
    B12 --> C1
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10,B11,B12 every
    class C1,C2 later
```

- There is **no Part A (setup)** — the feature works for every fund-side user from day one; nothing to configure.

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A fund-side login (employee / advisor staff) | Quick Capture is for GP-side users | Existing user access |
| Access to the record | You can only attach to records you can open | Existing permissions |
| Permission to add tasks / notes / events there | Same rules as the full forms today | Existing permissions |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Funds › 383 Alpha AIF I | Opens the fund | — | Fund page |
| B2 | Meera | Fund page | Presses `T` | Detects the current record | Quick Capture opens on the Task tab |
| B3 | — | Quick Capture | — | Pre-fills linked record, assignee = Meera, due = none | "Linked to: Fund · 383 Alpha AIF I" |
| B6 | Meera | Quick Capture › text | Types "Chase Kotak for signed side letter", clicks **Tomorrow**, picks Arjun | — | Chip "Sat 05/12/2026", assignee Arjun |
| B9 | Meera | Quick Capture | `Ctrl+Enter` | Checks permission, saves task on the fund, sends the existing "task assigned" email to Arjun | Window closes; toast "Task added to 383 Alpha AIF I · View" |
| B2' | Meera | Same fund page | Presses `N` | — | Window opens on Note tab, same linked fund |
| B9' | Meera | Quick Capture | Types "LPAC wants the Q3 valuation memo before the meeting", `Ctrl+Enter` | Saves note on the fund | Toast "Note added to 383 Alpha AIF I · View" |
| B2'' | Meera | Same fund page | Presses `E` | — | Event tab: title, date, start time, 30 / 60 / 120 min chips |
| B9'' | Meera | Quick Capture | "LPAC call", Thu 10/12/2026, 15:00, 60 min, `Ctrl+Enter` | Saves event on the fund (as "Add an event" does today) | Toast "Event added · View calendar" |
| B5 | Meera | Investors list page | Presses `T` | No single record on a list page | Chip reads "Just for me"; to link Kotak she opens Kotak's page and presses `T` there |
| B8 | Meera | Quick Capture › More options | Needs tags and a reminder | Opens the existing full Task form with her text, date, assignee and record carried over | Full Task form, pre-filled |

### Part C — later

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Arjun | Email | — | Existing task-assigned email | "Meera assigned you a task on 383 Alpha AIF I" |
| C2 | Meera | Quick menu `+` › View tasks (2 open) | Clicks | Opens the existing task list filtered to the fund | The new task in the list |

### What you see

Quick Capture on the fund page, Task tab:

```
┌──────────────────────────────────────────────────────────────┐
│  Quick add                                                ✕  │
│  [ Task ]  Note   Event                                      │
│                                                              │
│  Linked to:  [ Fund · 383 Alpha AIF I  ✕ ]   change          │
│                                                              │
│  ┌──────────────────────────────────────────────────────┐    │
│  │ Chase Kotak for signed side letter                   │    │
│  └──────────────────────────────────────────────────────┘    │
│                                                              │
│  Due     ( Today ) [ Tomorrow ] ( Next week ) ( Pick… )      │
│          → Sat 05/12/2026                                    │
│  Assign  [ Arjun Rao            ▾ ]   (default: you)         │
│                                                              │
│  More options ›                     [ Cancel ] [ Add task ]  │
│                                     Ctrl+Enter to save       │
└──────────────────────────────────────────────────────────────┘
```

- "Tomorrow" = today (Fri 04/12/2026) + 1 day = Sat 05/12/2026.
- "Next week" = Monday of next week = Mon 07/12/2026.

Event tab:

```
┌──────────────────────────────────────────────────────────────┐
│  Quick add                                                ✕  │
│   Task   Note  [ Event ]                                     │
│  Linked to:  [ Fund · 383 Alpha AIF I  ✕ ]                   │
│  Title   [ LPAC call                                     ]   │
│  Date    [ 10/12/2026 ]   Start [ 15:00 ]   ☐ All day        │
│  Length  ( 30 min ) [ 60 min ] ( 2 h )   → ends 16:00        │
│  More options ›                    [ Cancel ] [ Add event ]  │
└──────────────────────────────────────────────────────────────┘
```

- End = 15:00 + 60 min = 16:00.

The Quick menu (`+`) on the breadcrumb bar (replaces today's separate calendar button there). On a record page it is linked to the record; on a list page or dashboard the Add entries save personal items and the View entries are hidden:

```
   383 Alpha AIF I                         ♡  [+]  🔔  ⓘ
                                               ┌──────────────────────────┐
                                               │ Add task            T    │
                                               │ Add note            N    │
                                               │ Add event           E    │
                                               │ ──────────────────────── │
                                               │ View tasks (2 open)      │
                                               │ View notes (1)           │
                                               │ View calendar            │
                                               │ Coming up: LPAC call 10/12│
                                               └──────────────────────────┘
```

### What goes wrong

- **Empty text:** Meera presses `Ctrl+Enter` with an empty box → window stays open, box outlined red, "Please type the task." Nothing is lost.
- **No permission on the record:** Meera (view-only on this fund) presses `T` → window opens, linked record shown, but saving says "You can view 383 Alpha AIF I but can't add tasks to it. Clear the link to save it just for you." She clicks ✕ on the chip and saves it as a personal task.
- **Assignee outside the firm:** the assignee list only offers people of the fund's firm (same rule as the full form today), so this cannot be picked.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Press `T` / `N` / `E` on the record page | Meera | Every time |
| 2 | Type the text (pick a date chip if needed) | Meera | Every time |
| 3 | `Ctrl+Enter` | Meera | Every time |

---

## User Stories

### US-1: Add a task to the record I'm looking at

**As a** fund manager,
**I want** to press `T` on any record page and add a task linked to that record,
**So that** I capture follow-ups without leaving my work.

**Acceptance criteria:**
- `T` opens Quick Capture on the Task tab only when focus is not in a text box, dropdown or editor, and no other popup is open.
- The linked record chip shows the record type and name of the page.
- Due date chips: Today, Tomorrow, Next week (Monday), Pick…; default is no due date.
- Assignee defaults to me; list shows only staff of the record's firm.
- `Ctrl+Enter` / ⌘+Enter or **Add task** saves; the window closes; a toast "Task added to <record> · View" appears; the page does not reload.

### US-2: Add a note to any record

**As a** fund manager,
**I want** to press `N` and save a note on a fund, commitment, KYC or any record,
**So that** context lives next to the record, not in my inbox.

**Acceptance criteria:**
- Works on every record page that offers Quick Capture, not only Investors and Deal investors.
- Optional "Date" (defaults to today) — the date the conversation happened.
- Note appears in the record's notes list ("+ › View notes").

### US-3: Add an event to the record

**As a** fund manager,
**I want** to press `E` and create a calendar event linked to the record,
**So that** meetings show on the record's and the firm's calendar.

**Acceptance criteria:**
- Title, date, start time, length chips (30 / 60 / 120 min), All day.
- Saved exactly as today's "Add an event" popup saves it (same reminders, attendees via More options).

### US-4: Capture with no record

**As a** fund manager on a dashboard or list page,
**I want** Quick Capture to save a personal item,
**So that** I can jot something down from anywhere.

**Acceptance criteria:**
- Chip reads "Just for me".
- Personal task → my task list; personal note → my notes; event → the firm-wide calendar.

### US-5: Switch tabs without losing text

**As a** user who pressed the wrong key,
**I want** to switch from Task to Note and keep my text,
**So that** I don't retype.

**Acceptance criteria:**
- The text box content carries across the three tabs (task text ↔ note text ↔ event title).

### US-6: Need the full form

**As a** user who needs tags, category, reminders or attendees,
**I want** "More options" to open the full form pre-filled,
**So that** quick capture never blocks the detailed path.

### US-7: Discover the shortcuts

**As a** new user,
**I want** to see the shortcuts,
**So that** I learn them.

**Acceptance criteria:**
- `?` (existing Keyboard shortcuts help) lists `T`, `N`, `E`, `Ctrl+Enter`.
- The Quick menu shows the key next to each entry.
- `Ctrl+K` palette lists "Add task", "Add note", "Add event" under "On this page".

---

## UI Behavior

### Quick Capture window

See mockups in [What you see](#what-you-see).

**Behavior notes:**
- Bootstrap popup, same look as today's "Add an event" popup; focus lands in the text box.
- Tabs are Bootstrap pills; `Alt+1/2/3` not used (browser conflicts) — click the pill or reopen with the other letter.
- `Esc` or ✕ closes and discards what was typed (no drafts in phase 1).
- Errors show inside the window under the field; the window never closes on an error.
- After save: toast with a **View** link to the new item; the page underneath is not reloaded.

### Quick menu (`+`) on the breadcrumb bar

- Shown on every page that has breadcrumbs, to fund-side users — not only record pages.
- Record page: Add task / note / event linked to the record; View tasks (n open), View notes (n), View calendar; today's "Coming up" list for funds.
- List page / dashboard: Add task / note / event as personal items ("Just for me"); no View entries.
- Replaces the calendar button in the breadcrumb bar (its "Coming up" list and "View calendar" move into this menu).
- Each Add entry shows its shortcut key, so the mouse path teaches the keyboard path.
- Clicking an Add entry opens the same Quick Capture window as the key.

### Linked record chip

- Shows "<Type> · <name>". ✕ clears it → "Just for me".
- "change" lists the other records in the page's breadcrumb trail (e.g. on a capital call: the capital call, its fund) — no free search.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Investor (LP) portal users | Later phase, if wanted |
| Typing a sentence and having dates/people parsed ("call Meera tomorrow 3pm") | Possible later phase |
| A new combined "Activity" tab on every record | Later phase; phase 1 links to existing lists |
| Searching for any record from the chip | Later phase; phase 1 offers the page's breadcrumb records |
| Saving a half-typed draft after Esc | Not planned |
| Editing / completing items from the window | Existing task, note and event screens |
| Mobile app | LP mobile app is separate |
| Changing the full Task / Note / Event forms | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Task text | Required | — |
| Task due date | Optional, any date | None |
| Task assignee | Staff of the record's firm | Me |
| Note text | Required, max as today | — |
| Note date | Optional | Today |
| Event title | Required, ≤ 100 characters | — |
| Event start / end | End not before start | Today, next half hour, 60 min |
| Linked record | Must be a record I can open and add to | Current page's record, or none |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Press `T` with cursor in a text box | The letter is typed; nothing opens |
| Press `T` while a popup is open | Nothing opens |
| Press `T` on a list page or dashboard | Window opens, "Just for me" |
| Press `T` on a record page | Window opens, linked to that record |
| Record I can view but not add to | Save refused with a message; ✕ the chip to save it as personal |
| Task assigned to someone else | They get the existing "task assigned" email |
| Event created | Same reminders and calendar entries as today |
| Note saved | No email (as today) |
| Save succeeds | Toast with View link; page not reloaded |
| `Ctrl+T` pressed | Browser opens a new tab (cannot be changed by any web app) |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Shortcut key | `T` / `N` / `E` (single keys when not typing). `Ctrl+T` is impossible — browsers reserve it. **Approved 2026-12-04.** |
| 2 | One window or three? | One window, three tabs; text carries across |
| 3 | Which record is "current"? | The record whose page you are on; none on list pages / dashboards. The chip can switch to a record in the breadcrumb trail; no free search (the app has no cross-record search today) |
| 4 | Notes on any record | Yes — lift today's Investor / Deal investor / me limit. **Approved 2026-12-04.** Notes already store any record as their owner; only the notes list's allowed-types list and the note form's owner picker change — no data change |
| 5 | Who can use it | Fund-side users only in phase 1 |
| 6 | Permissions | Exactly the full forms' rules today; no new roles |
| 7 | Where new items are seen | Existing task list, notes list and calendar, filtered to the record — linked from the Quick menu |
| 8 | Quick menu on the breadcrumbs | Yes — a `+` Quick menu on every page's breadcrumb bar; replaces today's calendar button there (keeps "Coming up" and "View calendar") |

---

## Capabilities

### New Capabilities

- `quick-capture`: keyboard / breadcrumb Quick menu / palette entry points, the Quick Capture window, current-record detection, linked-record chip, save rules and confirmations.

### Modified Capabilities

- None at spec level (no existing spec covers tasks, notes or the events popup).

---

## Impact

- **Every page's breadcrumb bar** — new Quick menu (`+`); on record pages it replaces the calendar button.
- **Keyboard shortcuts / `Ctrl+K` palette** — new `T`, `N`, `E` keys and "Add …" entries; shortcuts help (`?`) updated.
- **Notes** — can be attached to any record; notes list can filter by any record.
- **Tasks, Events** — no rule changes; reached through the new window.
- **Emails** — none new; existing task-assigned and event emails reused.

---

## Benefits

1. A follow-up goes from ~6 steps and two page loads to 3 keystrokes and no page load.
2. Notes can finally sit on funds, commitments, KYCs, capital calls — where the context belongs.
3. One consistent way to add tasks, notes and events everywhere in the app.
4. More complete record history, because logging is no longer a chore.

---

## FAQ

| Question | Answer |
|---|---|
| Why not `Ctrl+T` as asked? | Browsers keep `Ctrl+T` for "new tab" and never let a web page use it. `T` alone works the same way with one less key. |
| Will `T` fire while I'm typing a word with "t"? | No — the shortcut is ignored whenever your cursor is in a text box, dropdown or editor. |
| Who can use it? | Fund-side users. Investors (LP portal) are not in phase 1. |
| Can I add a task to a record I only view? | Only where the full Task form would let you today; otherwise save it as personal. |
| Does anyone get an email? | Only the existing ones: an assignee gets the "task assigned" email; event attendees get event emails. Notes send nothing. |
| What happens to existing tasks/notes/events? | Nothing — no data changes. |
| Can I still use the full forms? | Yes; "More options" opens them pre-filled. |
| Where do I find what I captured? | Quick menu `+` › View tasks / View notes / View calendar on the record; or Tasks, Notes, Calendar in the sidebar. |
| Mac? | Same letters; save is ⌘+Enter. |
| Any setup or pricing change? | No setup, no billing change. |

---

## Design Principle for the Next Phase

- **Reuse, don't rebuild:** the Quick Capture window should render the existing Task / Note / Event create flows in a compact mode (the way "Add an event" already opens in a popup), not three new forms with their own save logic.
- **Reuse the existing keyboard layer:** the app-wide shortcut / `Ctrl+K` palette code already detects the current record and ignores keys while typing — extend it, don't add a second key listener.
- **Risk — "any model":** attaching to any record must stay safe. The design must define one allow-list of attachable record types (config-as-data) and check "can open the record" + "can add here" with the existing permission rules, never trusting the type/id sent by the browser.
- **Risk — notes on any record (approved):** notes already store any owner; the change is the notes list's allowed-types list (`Note::OWNER_TYPES`) and the note form's owner picker. Design must make both read the same attachable-types list Quick Capture uses, and keep it additive.
- **Risk — record detection on nested pages** (e.g. a capital call inside a fund): pick the page's own record, consistently, using the same rule the top bar's calendar button uses today.
