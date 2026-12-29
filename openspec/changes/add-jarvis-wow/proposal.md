# Jarvis Wow (Phase 3) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Builds on:** Phase 0 [`add-jarvis-voice-spike`](../add-jarvis-voice-spike/proposal.md) (built), Phase 1 [`add-jarvis-console`](../add-jarvis-console/proposal.md) (being built: charts, tiles, house rules, "what changed" briefing on request, activity screen). Independent of [`add-jarvis-outbox`](../add-jarvis-outbox/proposal.md) and [`add-jarvis-slow-brain`](../add-jarvis-slow-brain/proposal.md). Roadmap: [Jarvis design note](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.3, §4.1, §5 row 3, §6, §8.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Phase 1 makes Jarvis a console a GP **asks**. It still never tells you anything first: a ₹2 crore payment or an overdue call waits until someone thinks to ask.
- The 3-minute stage script (§8) opens with "walk in → briefing" and closes with "three slides for IC". Neither exists.
- Stage demos run on a laptop screen built for one person: small captions, history clutter, sidebar, and nothing that stops a presenter opening a real client's firm by mistake.
- Charts appear all at once, a beat before or after Jarvis talks about them; the strongest stage moment ("watch the line climb as it says it") is missing.
- "Show me Call 4" still means the GP clicks through menus while Jarvis waits; and moving to another page ends the session.

```mermaid
flowchart LR
    S["Stage script<br/>§8"] --> G1["No walk-in<br/>briefing"]
    S --> G2["No slides<br/>for IC"]
    S --> G3["Laptop screen<br/>on a stage"]
    S --> G4["Chart pops in<br/>unrelated to speech"]
    S --> G5["Page change<br/>ends Jarvis"]
    G1 & G2 & G3 & G4 & G5 --> W["Phase 3 · Wow"]
```

## What Changes

- **Overnight briefings.** When something material happens — a large payment arrives, a call goes overdue, a KYC expires, documents land on a fund or call — CapHive notes it. Next time a GP opens Jarvis, a short briefing card is waiting; Jarvis reads it out when asked ("brief me") or when the GP presses **Brief me**. Nothing plays by itself.
- **Firm switches for briefings.** A firm admin turns each kind of briefing on or off and sets what "large payment" means, on the existing Jarvis house rules page. All off by default.
- **Charts drawn as Jarvis speaks.** A chart draws point by point while Jarvis talks about it; a point lights up as its period or name is spoken.
- **"Three slides for IC."** By voice, Jarvis builds a deck of up to three slides from the answers it gave in this sitting. The GP reviews it on a deck page, edits slide titles, marks it reviewed, then downloads PowerPoint or prints PDF. Nothing is sent to anyone.
- **Stage mode.** A full-screen Jarvis view for demos: very large captions, only the latest table or chart, no sidebar. It opens only for firms CapHive has marked as allowed on stage (the demo firm is marked automatically).
- **Ghost navigation (stretch).** "Open Call 4" takes the GP to the capital call page; "show me the outstanding" rings that figure on the page. Jarvis keeps listening across the page change.
- Nothing is **BREAKING**. One behaviour change: on the floating Jarvis (Alt+J), clicking a link inside CapHive no longer ends the session — it carries over to the next page.

### Key concepts

```mermaid
flowchart TB
    subgraph FIRM["Firm (set once)"]
        SW["Briefing switches<br/>+ large payment"]
        ST["Allowed on stage<br/>(CapHive)"]
    end
    subgraph BG["In the background"]
        EV["Briefing event<br/>something happened"]
    end
    subgraph SIT["One sitting"]
        BC["Briefing card"] --> BM["Brief me<br/>spoken"]
        AN["Answers<br/>tables, charts, tiles"] --> DK["IC deck<br/>draft → reviewed"]
        AN --> CH["Chart drawn<br/>with speech"]
        NV["Open record<br/>+ ring a figure"]
    end
    SW --> EV
    EV --> BC
    ST --> SM["Stage mode"]
    SM --> SIT
```

| Concept | What it means for you | Example |
|---|---|---|
| Briefing event | Something material CapHive noticed, kept for 7 days | "Call 4 on Fund II passed its due date" |
| Briefing card | The events you haven't heard, waiting in the Jarvis panel | "4 things since you were last here" |
| Brief me | Jarvis reads the card out | "Six investors are now overdue on Call 4…" |
| Briefing switches | Which kinds the firm wants, and the large-payment amount | Payments ≥ ₹1 crore: on; documents: off |
| Speech-timed chart | The chart draws one point at a time as Jarvis speaks | The June point appears as Jarvis says "June" |
| IC deck | Up to 3 slides built from this sitting's answers | "Fund II · IC notes · 18/12/2026" |
| Reviewed | You checked the deck; downloads unlock | "Reviewed by Meera 18/12/2026 10:41" |
| Stage mode | Full-screen Jarvis for a demo | Captions 3× bigger, no sidebar |
| Allowed on stage | CapHive's switch for a firm; on for the demo firm only | Demo Capital: allowed |
| Open a record | Jarvis takes you to a page you could open yourself | "Open Call 4" → the capital call page |
| Ring a figure | A glow ring around a named part of the page | The Outstanding card on Call 4 |

#### Briefing events

- **What:** CapHive checks every 15 minutes for four kinds of event on firms that switched them on: a large payment received, a call past its due date with money outstanding, a KYC that expired, documents added to a fund, call, distribution or KYC.
- **Why:** the GP hears what matters without asking, the morning after.
- **Rules:** each event is noted once; you only hear events on records you can open; at most 5 are spoken and 20 listed; events older than 7 days are dropped; a backdated payment (dated more than 2 days before it was entered) is not briefed, so a history import does not flood the card.
- **Not covered:** sound or pop-ups without you opening Jarvis; emails or WhatsApp; drafting chasers (that is the outbox, Phase 2a).
- **Example:** Call 4 was due 17/12/2026; at 00:15 on 18/12 it is noted overdue with ₹4.20 Cr outstanding; at 08:12 Anil Kulkarni pays ₹1.10 Cr; at 08:30 Meera opens Jarvis and sees "2 things since 17/12/2026 18:05".

#### IC deck

- **What:** "Make three slides for IC" turns up to three answers from this sitting (a table, a chart or tiles each) into slides.
- **Why:** the GP walks into the IC meeting with what they just asked, without retyping figures.
- **Rules:** every figure comes from the looked-up rows, never from Jarvis; slide headers are written by CapHive; you may change slide titles, not figures; downloads unlock only after **Mark reviewed**; only you see your decks; they are deleted with your Jarvis records (90 days by default).
- **Not covered:** sending or sharing; charts or figures Jarvis never looked up in this sitting; editing numbers.
- **Example:** Meera asked about Call 4 late payers, Fund II called vs paid, and KPI revenue → three slides: table of 7 investors, bar chart of calls, comparison table of revenue.

#### Stage mode

- **What:** a full-screen view of Jarvis for presenting.
- **Why:** a room must read the captions and the figure from 10 metres; a presenter must not open a real client's data on stage.
- **Rules:** only for firms CapHive marked "allowed on stage"; a large "Demo firm" label with the firm's name is always visible; Jarvis reads the briefing at once when started; opening records is switched off.
- **Not covered:** recording the demo; hiding names on a real firm (not allowed on stage instead).

### Flow Diagram

Hearing about an overdue call today vs with Phase 3:

```mermaid
flowchart LR
    A["Call 4 due date<br/>passes"] --> B["Nobody notices<br/>until someone looks"]
    B --> C["GP asks Jarvis<br/>'what changed?'"]
    C --> D["Answer"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["Call 4 due date<br/>passes"] --> B["CapHive notes it<br/>within 15 min"]
    B --> C["Briefing card waits<br/>in Jarvis"]
    C --> D{"GP opens Jarvis"}
    D --> E["Brief me:<br/>Jarvis reads it"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,E new
```

Preparing IC slides today vs with Phase 3:

```mermaid
flowchart LR
    A["GP asks Jarvis<br/>3 questions"] --> B["Copies figures<br/>into PowerPoint"]
    B --> C["Checks each<br/>by hand"]
    C --> D["IC deck"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP asks Jarvis<br/>3 questions"] --> B["'Three slides<br/>for IC'"]
    B --> C["Deck page:<br/>review titles"]
    C --> D["Mark reviewed,<br/>download"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

Going to a record while talking, today vs with Phase 3:

```mermaid
flowchart LR
    A["'Show me Call 4'"] --> B["GP clicks<br/>Funds › Fund II › Calls"]
    B --> C["Session ends<br/>on page change"]
    C --> D["Start Jarvis again"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C,D manual
```

```mermaid
flowchart LR
    A["'Open Call 4'"] --> B{"Can you<br/>open it?"}
    B -- "yes" --> C["Page opens,<br/>Jarvis still on"]
    C --> D["'Show the<br/>outstanding' → ring"]
    B -- "no" --> E["Jarvis says it<br/>can't open it"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Arjun Mehta | Firm admin, Demo Capital | Switches briefings on, sets the large-payment amount |
| Meera Iyer | GP user (IR head), Demo Capital | Hears the briefing, asks, builds IC slides, opens records |
| Priya | CapHive QA / presenter | Marks the demo firm "allowed on stage", runs the stage script |
| Ravi | CapHive super admin | Owns the "allowed on stage" switch |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Jarvis on for the firm<br/>(Phase 0), house rules (Phase 1)"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Arjun opens<br/>Jarvis house rules"] --> A2["A2 Switches briefing<br/>kinds on, large ≥ ₹1 Cr"]
        A2 --> A3{"A3 Valid?"}
        A3 -- "no" --> A2
        A3 -- "yes" --> A4["A4 Saved"]
        A5["A5 Ravi marks Demo Capital<br/>allowed on stage"]
    end
    subgraph PB["Part B — every morning"]
        B1["B1 Overnight: call overdue,<br/>payment arrives"] --> B2["B2 Meera opens Jarvis:<br/>card '2 things'"]
        B2 --> B3["B3 Brief me"]
        B3 --> B4["B4 Asks 3 questions;<br/>charts draw as spoken"]
        B4 --> B5["B5 'Three slides for IC'"]
        B5 --> B6["B6 Deck page: edits a title,<br/>Mark reviewed"]
        B6 --> B7["B7 Download PowerPoint"]
        B4 --> B8{"B8 'Open Call 4'<br/>allowed?"}
        B8 -- "yes" --> B9["B9 Call 4 page,<br/>Jarvis still on"]
        B9 --> B10["B10 'Show the outstanding'<br/>→ ring"]
        B8 -- "no" --> B4
    end
    subgraph PC["Part C — on stage"]
        C1["C1 Priya opens<br/>Jarvis stage"] --> C2["C2 Start: briefing<br/>read at once"]
        C2 --> C3["C3 Script: who's late,<br/>Hindi, how do you know, slides"]
    end
    P0 --> A1
    P0 --> A5
    A4 --> B1
    A5 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef stage fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5 once
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10 every
    class C1,C2,C3 stage
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Jarvis on for the firm, Gemini key, allowed role | Same gate as Phase 0 | Admin › Entities › Permissions; Entity Settings |
| Phase 1 house rules page | Briefing switches live there | `add-jarvis-console` |
| A firm admin | Only admins change briefing switches | Existing company admin role |
| For stage: the demo firm | Stage mode refuses other firms unless CapHive allows them | `rake jarvis:seed_demo` (marks Demo Capital allowed on stage) |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Arjun | Settings › Jarvis house rules | Opens | Shows the Briefings section, all off | Four switches off; "Large payment from" ₹1,00,00,000 |
| A2 | Arjun | same › Briefings | Switches on overdue calls, expired KYCs, large payments; leaves documents off | — | Switches on |
| A3 | Arjun | same › Save | Types 0 in "Large payment from" | Refuses | "Large payment must be more than 0" |
| A4 | Arjun | same › Save | Types 1,00,00,000, saves | Saves; history records the change | "House rules saved. They apply from the next Jarvis session." |
| A5 | Ravi | Admin › Entities › Demo Capital › Jarvis allowances | Ticks "Allowed on stage" | Saves; security event "Jarvis stage allowed" | Tick shown; event on Security Events |

### Part B — every morning

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | — | Background, every 15 min | Call 4 (due 17/12/2026) still has ₹4.20 Cr outstanding on 18/12; at 08:12 Anil Kulkarni pays ₹1,10,00,000 and Gita Nair pays ₹10,00,000 of her ₹30,00,000 | Notes "Call 4 overdue" and "Anil Kulkarni payment ₹1.10 Cr"; Gita's payment is below the line | Nothing (no sound, no pop-up) |
| B2 | Meera | Any page › Alt+J | Opens Jarvis | Finds 2 events since her last briefing, both on records she can open | Card "2 things since 17/12/2026 18:05" with two lines and **Brief me** · **Dismiss** |
| B3 | Meera | Jarvis panel › Brief me | Clicks | Jarvis reads the briefing; the card is marked heard | "Call 4 on Fund II is overdue: six investors owe 3 crore. Anil Kulkarni paid 1.1 crore this morning." |
| B4 | Meera | Jarvis panel | "Show called versus paid by call for Fund II as a bar chart" | Lookup; chart built by CapHive; drawn as Jarvis names each call | Bars appear one by one: Call 1, 2, 3, 4 |
| B5 | Meera | Jarvis panel | "Make three slides for IC" | Builds a draft deck from her last three answers | Jarvis: "Your three slides are ready to review." Link **Open deck** |
| B6 | Meera | Deck page | Changes slide 2's title to "Fund II drawdowns"; clicks **Mark reviewed** | Saves the title; records who and when | "Reviewed by Meera Iyer · 18/12/2026 10:41"; downloads enabled |
| B7 | Meera | Deck page › Download PowerPoint | Clicks | Builds the file in the browser from the reviewed page | `Fund II IC notes 2026-12-18.pptx` |
| B8 | Meera | Jarvis panel | "Open Call 4" | Checks she can open it; it was in a lookup this sitting | Page changes to Call 4; panel stays, still listening |
| B9 | Meera | Call 4 page | "Show me the outstanding" | Checks "outstanding" is a named part of this page | A glow ring around the Outstanding card for 4 seconds |

### Part C — on stage

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | Jarvis panel › ⛶ Stage (or `/jarvis/stage`) | Opens | Checks Demo Capital is allowed on stage | Full-screen Jarvis, "Demo firm · Demo Capital" label |
| C2 | Priya | Stage › Start | Clicks | Starts the session and reads the briefing at once | Briefing spoken; captions 3× size |
| C3 | Priya | Stage | Runs the script | Only the latest table or chart is shown | One big figure at a time |

### What you see

The briefing card (B2):

```
┌ Jarvis ───────────────────────────────────────── ● Ready ── [End] ┐
│ ┌ 2 things since 17/12/2026 18:05 ──────────────────────────────┐ │
│ │ ⚠ Call 4 · Fund II overdue since 17/12/2026 · ₹3.00 Cr owed    │ │
│ │ ₹ Anil Kulkarni paid ₹1,10,00,000 · Call 4 · 08:12             │ │
│ │                                   [Dismiss]  [▶ Brief me]      │ │
│ └────────────────────────────────────────────────────────────────┘ │
│ [🎤 Hold to talk]                                                  │
└────────────────────────────────────────────────────────────────────┘
```

- Outstanding is read **when the briefing is built**, not when the event was noted:
  - 18/12 00:15 (noted): ₹4,20,00,000 owed by 7 investors.
  - 08:12: Anil Kulkarni pays ₹1,10,00,000 (his full amount) and Gita Nair ₹10,00,000 of ₹30,00,000.
  - 08:30 (card): ₹4,20,00,000 − ₹1,10,00,000 − ₹10,00,000 = ₹3,00,00,000, owed by 6 investors.
- Anil's ₹1.10 Cr is at or above the firm's ₹1,00,00,000 line, so it is its own line; Gita's ₹10 lakh is not.
- "Since" = the last time Meera heard or dismissed a briefing (17/12/2026 18:05), never more than 7 days back.

The deck page (B6):

```
┌ Jarvis › IC deck · Fund II IC notes · 18/12/2026 ⓘ ── Draft ──────┐
│ [Mark reviewed]   [Download PowerPoint] (locked)  [Print / PDF] (locked) [Delete] │
│ ┌ Slide 1 ───────────────────────────────────────────────────────┐ │
│ │ Title [Late on Call 4                                   ]  ✎    │ │
│ │ Capital remittances · Call 4 · outstanding > 0 · 18/12 10:02    │ │
│ │ Investor          Due          Paid      Outstanding            │ │
│ │ Bhavna Shah       ₹0.85 Cr     ₹0        ₹0.85 Cr               │ │
│ │ …  (6 rows)                                                     │ │
│ │ Total (6)         ₹3.10 Cr     ₹0.10 Cr  ₹3.00 Cr               │ │
│ └─────────────────────────────────────────────────────────────────┘ │
│ ┌ Slide 2 · bar chart · Called vs paid by call ┐  ┌ Slide 3 · … ┐ │
└────────────────────────────────────────────────────────────────────┘
```

- Due 3.10 Cr = 4.20 − 1.10 (Anil paid in full, so he is no longer late); paid 0.10 Cr (Gita); outstanding 3.10 − 0.10 = 3.00 Cr. Every cell came from the lookup made at 10:02.

### What goes wrong

- **Slides before any question.** Meera's first words are "three slides for IC".
  - Jarvis: "I make slides only from answers in this sitting — ask me the questions first."
  - She asks two questions, then "slides for IC": a 2-slide deck is built.
- **A record she cannot open.** "Open Fund IX" (a fund she has no access to): Jarvis says "I can't open that for you." Nothing changes on screen.
- **A real firm on stage.** Priya opens stage mode while signed in to a client firm: "Stage mode is for firms CapHive has allowed on stage." She switches to Demo Capital.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch briefing kinds on, set the large-payment amount | Arjun | Once |
| 2 | Mark the demo firm allowed on stage | Ravi (or the seed) | Once |
| 3 | Open Jarvis, Brief me | Meera | Every sitting |
| 4 | Build, review and download IC slides | Meera | Before an IC |
| 5 | Run the stage script | Priya | Per demo |

---

## User Stories

### US-1: Briefed on what happened

**As a** GP user, **I want** Jarvis to have a short briefing ready when I open it, **so that** I learn about overdue calls, large payments, expired KYCs and new documents without asking.

**Acceptance criteria:**
- Events are noted within 15 minutes of happening; only kinds the firm switched on.
- The card lists events since I last heard or dismissed a briefing (at most 7 days back), on records I can open.
- At most 20 listed, newest first within kind; at most 5 spoken, "and N more on screen".
- Nothing plays without me pressing **Brief me** or saying "brief me" (stage mode reads it at Start).
- **Dismiss** or hearing it clears the card for next time.

### US-2: Firm controls briefings

**As a** firm admin, **I want** to switch each briefing kind on or off and set the large-payment amount, **so that** Jarvis briefs on what my firm cares about.

**Acceptance criteria:**
- Four switches (overdue calls, expired KYCs, large payments, new documents), all off by default.
- "Large payment from" in major units, more than 0; default 1,00,00,000.
- Changes are recorded in the house-rules history.

### US-3: Charts drawn as spoken

**As a** GP user, **I want** the chart to draw as Jarvis speaks, **so that** I follow what it is saying.

**Acceptance criteria:**
- The chart starts empty and adds points in order; a point appears when its period or name is spoken, or on a steady beat when none is.
- Fully drawn within 6 seconds whatever is said; at once with reduced motion or Speak answers off.

### US-4: Three slides for IC

**As a** GP user, **I want** Jarvis to build up to three slides from this sitting's answers, **so that** I can take them to IC.

**Acceptance criteria:**
- Each slide is one table, chart or tile set Jarvis showed this sitting; figures from the lookups only.
- I can change slide titles (≤ 80 characters), not figures.
- Downloads unlock after **Mark reviewed**; changing a title after that returns the deck to Draft.
- No share or send button; only I can open my decks.

### US-5: Stage mode

**As a** CapHive presenter, **I want** a full-screen Jarvis for demos, **so that** a room can read it and no real client data appears.

**Acceptance criteria:**
- Opens only for firms marked "allowed on stage"; others see the refusal message.
- Captions large; only the latest table, chart or tiles; demo-firm label always visible.
- Opening records and ringing figures are off in stage mode.

### US-6: Open a record and point at a figure (stretch)

**As a** GP user, **I want** to say "open Call 4" and "show the outstanding", **so that** Jarvis takes me there.

**Acceptance criteria:**
- Only records that appeared in this sitting's lookups and that I can open.
- Only named parts of the page CapHive lists for that page.
- Jarvis keeps listening across the page change (floating panel).

---

## UI Behavior

### Jarvis panel — briefing card

- Shown when the panel opens and there are unheard events; hidden when there are none.
- **Brief me** sends "brief me" to Jarvis (starting the session if needed — the click is the user's gesture).
- **Dismiss** clears the card without speaking.
- Each line links to its record.

### Jarvis house rules — Briefings section

```
┌ Briefings ⓘ ──────────────────────────────────────────┐
│ Overdue capital calls            [━●]                 │
│ Expired KYCs                     [━●]                 │
│ Large payments received          [━●]                 │
│   Large payment from  [ 1,00,00,000 ]                 │
│ New documents on funds, calls,                        │
│ distributions and KYCs           [●━]                 │
└───────────────────────────────────────────────────────┘
```

- Switches are the app's `.ios-toggle`; the amount field shows only when large payments are on.

### Deck page

- See the mockup above. Title ⓘ tooltip: "Built by Jarvis from this sitting's answers. Figures can't be edited."
- **Mark reviewed** opens an Immediate Actions confirmation: "Downloads unlock · Changing a title later returns it to Draft".
- **Delete** asks for confirmation; deleting cannot be undone.
- Print / PDF uses the browser's print, one slide per page.

### Stage mode

```
┌──────────────────────────────────────────────────────── Demo firm · Demo Capital ┐
│                                                                                 │
│   "Six investors are now overdue on Call 4…"                                     │
│                                                                                 │
│   ┌ Late on Call 4 ───────────────────────────────┐                             │
│   │ Investor          Outstanding                 │                             │
│   │ Bhavna Shah       ₹0.85 Cr                    │                             │
│   └────────────────────────────────────────────────┘                             │
│                                      [🎤 Hold Space]  [Exit stage]  ⛶            │
└─────────────────────────────────────────────────────────────────────────────────┘
```

- Esc leaves full screen; End stops the session; Exit stage returns to the dashboard.
- A text box is available behind ⌨ for the quiet fallback.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Jarvis speaking or popping up without you opening it | Not planned (browsers block it; uninvited audio is rude) |
| Emails, WhatsApp or bell alerts for briefings | Not planned in Phase 3 |
| Drafting or sending chasers from a briefing | Outbox (Phase 2a) |
| "Deep answers ready" and "drafts waiting" in the briefing card | Follow-up once Phases 2a/2b ship |
| Sharing or emailing decks; decks from figures never looked up | Not planned |
| Hiding investor names in stage mode | Not planned — real firms are simply not allowed on stage |
| Opening any page by voice (settings, imports, reports) | Only the record types listed in design |
| Voice wake word | Dropped (17/12/2026) |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Briefing switches | On / off each | Off |
| Large payment from | Number > 0, at most 1,00,00,00,00,000 | 1,00,00,000 |
| Slide title | 1–80 characters | CapHive's header for the slide |
| Slides per deck | 1–3 | — |
| Allowed on stage | On / off, CapHive super admins only | Off (on for the demo firm via seed) |

- Messages: "Large payment must be more than 0", "Slide titles can be at most 80 characters", "Slide titles can't be blank".

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| No unheard events | No card |
| 26 unheard events | 20 listed, "and 6 more"; 5 spoken, "and 15 more on screen" |
| Event on a record I can't open | Not listed |
| Record deleted since the event | Not listed |
| Kind switched off after events were noted | Those events not listed |
| Brief me with Speak answers off | Briefing shown as captions |
| Same call overdue for 3 days | Noted once |
| Payment dated 5 days back, entered today | Not briefed |
| "Three slides" with no answers yet | "I make slides only from answers in this sitting — ask me the questions first." |
| "Five slides" | Three built; Jarvis says three is the most |
| Title changed after review | Deck back to Draft; downloads locked |
| Another user opens my deck link | "You are not authorized to perform this action." |
| Stage on a firm not allowed | "Stage mode is for firms CapHive has allowed on stage." |
| "Open Call 9" (not looked up this sitting) | "I can only open records from this conversation's answers." |
| "Open Fund IX" (no access) | "I can't open that for you." |
| "Highlight the delete button" | "There's nothing called that I can point to on this page." |
| Clicking a link with Jarvis on (floating) | Session continues on the next page |
| Page opens in a full reload | Session ends; "Resume Jarvis" offered for 2 minutes |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | How events are noticed | A 15-minute background check per enabled firm; no hooks in payments, calls, KYCs or documents |
| 2 | Who hears an event | Each user, checked as that user when they open Jarvis |
| 3 | Push audio? | Never; a card plus Brief me (stage reads at Start) |
| 4 | Where firms switch briefings | The Phase 1 house rules page |
| 5 | Deck figures | Copied from the lookups when the deck is built; the deck page never re-asks Jarvis |
| 6 | Deck export | PowerPoint with the app's existing "Export PowerPoint" builder; PDF by browser print |
| 7 | Review gate | Downloads unlock after Mark reviewed; editing reverts |
| 8 | Stage gate | CapHive "allowed on stage" switch per firm; demo seed sets it |
| 9 | Which records can be opened by voice | Six kinds (fund, capital call, commitment, distribution, investor, KYC), only ids from this sitting's lookups |
| 10 | What can be ringed | Named parts per page from a fixed list; never anything Jarvis makes up |
| 11 | Session across pages | Floating panel stays on the page across Turbo navigation; full reload offers Resume |

---

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `ai/jarvis-voice`: adds event briefings with firm switches, speech-timed chart drawing, IC decks, stage mode, and ghost navigation with session carry-over. The capability is introduced by `add-jarvis-voice-spike` (archived first); all requirements here are ADDED.

---

## Impact

- **Jarvis panel:** briefing card, Brief me / Dismiss, stage button, deck-ready link, resume offer.
- **Jarvis house rules page:** a Briefings section.
- **New screens:** IC deck page; Jarvis stage page.
- **Admin › Entities (CapHive):** "Allowed on stage" switch.
- **Background:** a 15-minute check per firm with briefings on.
- **Record pages:** capital call, fund and investor pages gain named parts Jarvis can ring (no visible change).
- **Stored records:** briefing events (7 days), decks (Jarvis retention), session page-surface.
- **Google Gemini:** unchanged; briefings and decks add no model calls beyond the spoken turn.

---

## Benefits

1. GPs learn about overdue calls and big payments the morning after, without asking.
2. IC slides in a minute, with figures nobody retyped.
3. A demo the back row can read, on the demo firm only.
4. Charts that tell the story as Jarvis speaks.
5. Jarvis can take you to the record it is talking about.

---

## FAQ

| Question | Answer |
|---|---|
| Who gets briefings? | Every Jarvis user of a firm that switched a kind on, for records they can open. |
| Will Jarvis talk without me? | No. You press Brief me or ask. Stage mode reads the briefing when the presenter presses Start. |
| Are briefings emailed? | No. They wait in Jarvis for 7 days. |
| Why not instant? | CapHive checks every 15 minutes; briefings are for the next time you open Jarvis, not alarms. |
| Can the deck have wrong numbers? | Figures are copied from the lookups Jarvis made; Jarvis never types them. Review before you share. |
| Who sees my decks? | Only you. They are deleted with your Jarvis records (90 days by default). |
| Can we use stage mode with our own firm? | Only if CapHive switches "allowed on stage" on for it. |
| Can Jarvis open any page? | Only six kinds of record, only ones from this sitting's answers, only if you could open them yourself. |
| Does this cost more? | No new model calls; briefings are read by the same voice session. |
| How is it rolled out? | Off by default; demo firm on staging first. See [Design — Post-deploy steps](design.md#post-deploy-steps). |

---

## Design Principle for the Next Phase

- Reuse first: Phase 1's result cache and screen builders for slides; the "Export PowerPoint" builder from the Assistants thread; the house rules form and history; `JarvisPageContext` for page refs; the reconnect endpoint and its cap for resume.
- Risk of complexity: noticing events. Keep it one scheduled sweep with a fixed catalogue; no hooks into business models, no event bus.
- Risk of complexity: session across page changes. Keep the panel element alive across Turbo visits; don't build a new socket host.
- Risk of load: the sweep touches payments and documents (large tables). Indexed windows, counts and ids only, capped per run.
- Risk of trust: ghost navigation is the first tool that changes what the user sees outside the panel. Allowlists on the server, ids from this sitting only, Pundit `show?`.
