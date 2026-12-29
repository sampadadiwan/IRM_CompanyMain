# Jarvis Console (Phase 1) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Builds on:** Phase 0, [`add-jarvis-voice-spike`](../add-jarvis-voice-spike/proposal.md) (built), including its "Any page, Alt+J" follow-on. Roadmap: [Jarvis design note](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.3, §3, §4.4, §4.5, §5.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Phase 0 works: GPs ask out loud and see a table. The first real session (18/12/2026, 8 questions) showed what is missing.
- **Comparisons are unreadable.** The owner's words: *"Comparison of KPIs between periods and across portfolio companies is not rendered column wise — it only displays rows which don't allow for comparison."*
- **No charts.** Asked for a KPI graph, Jarvis said it "cannot generate or plot visual graphs".
- **The figure check cries wolf.** "Approximately three hundred seventy-five crore" (true value 374.6 crore) and "seven lakh fifty thousand rupees" were both flagged as wrong. Both were right.
- **The first answer took 12.7 s.** Later answers took 0.7–5 s. We cannot see where the time went.
- **Jarvis overclaims.** It offered to "manage capital calls". It can only read.
- Phase 1 turns the spike into a console a GP can use every day, and that we can demo: steps 1–4 of the demo script (briefing, "who's late?", interrupt in Hindi, "how do you know?").

```mermaid
flowchart LR
    S["First real session<br/>18/12/2026"] --> P1["Rows, not columns"]
    S --> P2["No charts"]
    S --> P3["Right answers<br/>flagged wrong"]
    S --> P4["12.7 s first answer"]
    S --> P5["Offers to 'manage'"]
    P1 & P2 & P3 & P4 & P5 --> C["Phase 1 · Console"]
```

## What Changes

- **Comparison tables.** Jarvis can lay a table out with periods (or calls, or companies) as columns. A Change column appears when two periods are compared.
- **Charts.** Line, bar and stacked bar charts beside the table, drawn by CapHive from the looked-up rows.
- **Headline tiles.** Up to four big-number tiles above the table ("Committed ₹142.5 Cr", "Late investors 7").
- **"How do you know?"** Jarvis shows the lookups behind its last answer, with a link to the full record.
- **Names that are hard to hear.** Jarvis looks up an investor, fund or portfolio company by a spoken name first, copes with Indian spellings and Hindi script, and asks when two names fit.
- **"What changed since yesterday?"** A short spoken briefing: new calls, money received, KYC changes, new documents.
- **Amounts said right.** CapHive writes each amount the way the firm says it ("4.2 crore"), so Jarvis reads it correctly.
- **Type instead of talk.** A text box in the panel for noisy rooms, and a switch to turn the voice off (captions only).
- **A fairer figure check.** It understands number words, crore and lakh, and "about" or "approximately" as rounding.
- **Where the time goes.** Each answer's wait is split into: waiting for Jarvis to pick a lookup, the lookup itself, and Jarvis starting to speak.
- **Jarvis activity screen.** A screen listing every question, answer and lookup, with filters. Firm admins see the whole firm; everyone else sees their own.
- **House rules.** A firm admin sets standing preferences in an ordinary form ("amounts in crore", "always answer in English"). Jarvis follows them. Every change is recorded.
- **Honest about what it can do.** Jarvis says plainly that it only looks things up.
- Nothing is **BREAKING**: the Phase 0 table, limits and records keep working as they are.

### Key concepts

```mermaid
flowchart TB
    Q["Question<br/>spoken or typed"] --> N["Name lookup<br/>who did you mean?"]
    N --> L["Lookup<br/>CapHive data, as you"]
    L --> AT["Answer table"]
    AT --> CT["Comparison table<br/>periods as columns"]
    L --> CH["Chart"]
    L --> KT["Headline tiles"]
    L --> SM["Ready-to-speak amount"]
    HR["House rules"] --> SM
    HR --> J["What Jarvis says"]
    SM --> J
    J --> FC["Figure check"]
    J --> TT["Turn timings"]
    FC --> RA["Jarvis activity screen"]
    TT --> RA
    L --> RA
    BR["Briefing<br/>what changed"] --> J
```

| Concept | What it means for you | Example |
|---|---|---|
| Comparison table | A table with one column per period, call or company, so figures sit side by side | Revenue of 3 companies, Mar 2026 vs Jun 2026, with a Change column |
| Change column | Difference between two compared periods, in amount and per cent | Saffron Foods +5.5 (+13.1%) |
| Chart | A picture of looked-up rows: line, bar or stacked bar | Revenue by quarter, one line per company |
| Headline tiles | Up to 4 big figures above the answer, each from a lookup | "Outstanding on Call 4 · ₹4.20 Cr" |
| How do you know? | Jarvis shows the lookups behind its last answer | "2 lookups: capital calls (1 row), remittances (7 rows)" |
| Name lookup | Jarvis checks a spoken name against your investors, funds or companies before using it | "Bhawna Shah" finds "Bhavna Shah" |
| Briefing | A short summary of what changed since your last Jarvis session | "2 new calls, ₹3.1 Cr received, 4 KYCs changed, 9 documents" |
| Ready-to-speak amount | CapHive writes an amount in your firm's style for Jarvis to read | ₹4,20,00,000.00 → "4.2 crore rupees" |
| Text question | A question typed into the panel instead of spoken | "who is late on call 4" |
| Speak answers | A switch; off means captions only, no voice | Off in a meeting room |
| Figure check | CapHive compares the figure Jarvis said with the figures it looked up | "about 375 crore" vs 374.6 crore → ok |
| Turn timings | How long each part of an answer took | Choosing 1.2 s · lookups 0.4 s · start speaking 0.8 s |
| Jarvis activity screen | The record of every question, answer and lookup | 42 turns this week, 1 flagged |
| House rules | Your firm's standing preferences for Jarvis | Amounts in crore and lakh, 1 decimal |

#### Comparison table

- **What:** Jarvis picks three columns of a lookup: what each row is (company), what goes across (period) and the figure (revenue). CapHive lays the table out.
- **Why:** a comparison needs figures side by side, not one row per period.
- **Rules:** periods run oldest to newest; names run A to Z; at most 12 columns and 50 rows, with "and N more" when cut; money columns get a Total row; a Change column only when exactly two periods are compared.
- **Not covered:** sums of KPIs. KPIs with different units are never added up.
- **Example:** Revenue (₹ Cr): Saffron Foods 42.0 → 47.5, change +5.5 (+13.1%).

#### Name lookup

- **What:** before a lookup uses a name, Jarvis asks CapHive which of your records matches what it heard.
- **Why:** Indian names are often misheard or spelt several ways ("Bhavna" / "Bhawna", "Iyer" / "Iyyer", Hindi script).
- **Rules:** one clear match is used; two or more close matches make Jarvis ask "Did you mean Arora Holdings or Arora Family Trust?"; no match makes Jarvis say what it heard.
- **Not covered:** records you cannot see. They are never offered as matches.

#### House rules

- **What:** one page of standing preferences per firm, set by a firm admin.
- **Why:** each firm speaks about money its own way; some want English answers only.
- **Rules:** amount style and decimals are applied by CapHive itself; language and free-text preferences are told to Jarvis. A change applies from the next Jarvis session. Every change is recorded with who and when.
- **Not covered:** changing house rules by voice (dropped, 17/12/2026). Making Jarvis do things it cannot (send, change data): preferences never widen what Jarvis may do.
- **Example:** "Amounts: always crore and lakh · 1 decimal · Always answer in English · Call investors by their short name."

#### Figure check

- **What:** after each answer, CapHive reads the figures in what Jarvis said and compares them with the figures it looked up.
- **Why:** a spoken number can't be checked before it is heard; the check flags answers for review.
- **Rules:** plain match within 1%. "About", "approximately", "around", "nearly" widen it to half the last digit said ("about four crore" accepts 3.5 to 4.5 crore).
- **Not covered:** Hindi number words (Hindi digits and करोड़ / लाख are read; words like "साढ़े" are not).

### Flow Diagram

Comparing a KPI across two quarters today vs with Phase 1:

```mermaid
flowchart LR
    A["GP asks: Q1 vs Q2<br/>revenue, 3 companies"] --> B["Jarvis shows<br/>6 rows, one per<br/>company and quarter"]
    B --> C["GP reads row by row,<br/>does the sums"]
    C --> D["Answer"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP asks: Q1 vs Q2<br/>revenue, 3 companies"] --> B["Comparison table:<br/>3 rows, 2 quarters,<br/>Change column"]
    B --> C["Chart beside it"]
    C --> D["Answer at a glance"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

A misheard name today vs with Phase 1:

```mermaid
flowchart LR
    A["GP says<br/>'Bhawna Shah'"] --> B["Lookup filters on<br/>'Bhawna'"]
    B --> C["No rows"]
    C --> D["GP repeats,<br/>spells it"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class C,D manual
```

```mermaid
flowchart LR
    A["GP says<br/>'Bhawna Shah'"] --> B{"Name lookup"}
    B -- "one match" --> C["Uses Bhavna Shah"]
    B -- "two match" --> E["Jarvis asks<br/>which one"]
    C --> D["Answer"]
    E --> D
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,E new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Arjun Mehta | Firm admin, Demo Capital | Sets the house rules; reviews the firm's Jarvis activity |
| Meera Iyer | GP user (IR head), Demo Capital | Asks Jarvis questions; reads her own activity |
| Priya | CapHive QA | Runs the demo script and the scored question set |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Jarvis switched on<br/>for the firm (Phase 0)"]
        Z2["Gemini key, roles"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Arjun opens<br/>Jarvis house rules"] --> A2["A2 Picks amount style,<br/>language, preferences"]
        A2 --> A3{"A3 Valid?"}
        A3 -- "no" --> A2
        A3 -- "yes" --> A4["A4 Saved,<br/>version recorded"]
    end
    subgraph PB["Part B — every time"]
        B1["B1 Meera starts Jarvis"] --> B2["B2 'What changed<br/>since yesterday?'"]
        B2 --> B3["B3 'Compare revenue<br/>Mar vs Jun'"]
        B3 --> B4["B4 Table with columns,<br/>chart, tiles"]
        B4 --> B5["B5 'How is<br/>Bhawna Shah doing?'"]
        B5 --> B6{"B6 Name<br/>clear?"}
        B6 -- "two fit" --> B7["B7 Jarvis asks,<br/>Meera picks"] --> B8
        B6 -- "one" --> B8["B8 Answer"]
        B8 --> B9["B9 'How do you know?'"]
        B9 --> B10["B10 Types a question<br/>in a noisy room"]
    end
    subgraph PC["Part C — reviewing"]
        C1["C1 Arjun opens<br/>Jarvis activity"] --> C2["C2 Filters flagged<br/>figures"]
        C2 --> C3["C3 Opens a turn:<br/>timings, lookups"]
    end
    P0 --> A1
    A4 --> B1
    B10 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef review fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5,B6,B7,B8,B9,B10 every
    class C1,C2,C3 review
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Jarvis on for the firm, Gemini key, allowed role | Same gate as Phase 0 | Admin › Entities › Permissions; Entity Settings |
| Portfolio companies with KPIs (for comparisons) | Something to compare | The firm's KPI reports; on staging, `rake jarvis:seed_demo` adds three companies with four quarters |
| A firm admin | Only admins set house rules and see the whole firm's activity | Existing company admin role |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Arjun | Settings › Jarvis house rules | Opens | Shows the firm's rules, or the defaults | Form: Amount style "By currency", Decimals 1, "Always answer in English" off, Preferences empty |
| A2 | Arjun | same | Picks "Always crore and lakh", decimals 1, switches on "Always answer in English", types two preferences | — | Filled form |
| A3 | Arjun | same › Save | Saves an 11th preference | Refuses | "At most 10 preferences" |
| A4 | Arjun | same › Save | Removes it, saves | Saves; records who, when, before → after | "House rules saved. They apply from the next Jarvis session." · History shows version 2 |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Any page › Alt+J or Start Jarvis | Starts | Opens a session with the firm's current house rules | "Listening — hold Space to talk" |
| B2 | Meera | Jarvis panel | Holds Space: "What changed since yesterday?" | Reads new calls, payments received, KYC changes and new documents since her last session, as Meera | Spoken: "Since yesterday morning: two new calls, 3.1 crore received, four KYCs changed and nine documents." Table of four lines |
| B3 | Meera | Jarvis panel | "Compare revenue for my portfolio companies, March against June" | Name check not needed; KPI lookup; comparison table | Comparison table + line chart (mockup below) |
| B4 | Meera | Jarvis panel | Listens | One figure spoken | "Nilgiri Health grew fastest, up 28.7 per cent. The comparison is on screen." |
| B5 | Meera | Jarvis panel | "What has Arora committed to Fund II?" | Name lookup finds two: Arora Holdings, Arora Family Trust | "Did you mean Arora Holdings or Arora Family Trust?" |
| B6 | Meera | Jarvis panel | "Holdings" | Uses Arora Holdings | "Arora Holdings has committed 2.5 crore." Tile: Committed ₹2.50 Cr |
| B7 | Meera | Jarvis panel | "How do you know?" | Shows the server's record of the last answer's lookups | Card: "resolve investor 'Arora' (2 matches) · capital commitments: Arora Holdings, Fund II (1 row)" + "Open in Jarvis activity" |
| B8 | Meera | Jarvis panel › text box | Types "who is late on call 4", Enter | Same session, same lookups | Table of 7; caption "You typed: who is late on call 4" |
| B9 | Meera | Jarvis panel › "Speak answers" switch | Switches off | Voice muted, captions stay | Answers appear as captions only |

### Part C — reviewing

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Arjun | Settings › Jarvis activity | Opens | Lists the firm's turns of the last 7 days | Cards: Turns 42 · Flagged figures 1 · Lookups refused or failed 2 · Median first word 1.9 s |
| C2 | Arjun | same › Figure check: Mismatch | Filters | — | 1 turn |
| C3 | Arjun | same › the turn | Opens | Shows the turn's full text, timings and lookups | Timing bar, lookups table, figure check notes (mockup below) |
| C4 | Meera | Jarvis panel › "My activity" link | Opens | Shows only Meera's own turns | No User filter, no other people's turns |

### What you see

The comparison table and chart (B3):

```
┌ Jarvis ───────────────────────────────────── ● Speaking ── [End] ┐
│ You said: "compare revenue for my portfolio companies, march     │
│            against june"                                         │
│ Jarvis:   "Nilgiri Health grew fastest, up 28.7 per cent…"       │
│                                                                  │
│ Portfolio KPIs · name contains Revenue · 18/12/2026 10:02        │
│ Revenue · by portfolio company × as of                           │
│ ┌──────────────────┬────────────┬────────────┬────────┬────────┐ │
│ │ Portfolio company│ 31/03/2026 │ 30/06/2026 │ Change │   %    │ │
│ ├──────────────────┼────────────┼────────────┼────────┼────────┤ │
│ │ Kestrel Labs     │      18.2  │      16.9  │  −1.3  │ −7.1%  │ │
│ │ Nilgiri Health   │       9.4  │      12.1  │  +2.7  │ +28.7% │ │
│ │ Saffron Foods    │      42.0  │      47.5  │  +5.5  │ +13.1% │ │
│ └──────────────────┴────────────┴────────────┴────────┴────────┘ │
│  ┌ Revenue by as of ──────────────┐                              │
│  │      ╱──── Saffron Foods        │                              │
│  │  ───╲──── Kestrel Labs          │                              │
│  │    ╱───── Nilgiri Health        │                              │
│  └─────────────────────────────────┘                              │
│ [type a question…                    ]  Speak answers [●━]        │
└──────────────────────────────────────────────────────────────────┘
```

- Change = June − March: 47.5 − 42.0 = 5.5; 16.9 − 18.2 = −1.3; 12.1 − 9.4 = 2.7.
- Per cent = change ÷ March: 5.5 ÷ 42.0 = 13.1%; −1.3 ÷ 18.2 = −7.1%; 2.7 ÷ 9.4 = 28.7%.
- No Total row: KPI values are not money and are never added up.
- Rows A to Z; columns oldest to newest. Every figure came from the lookup, none from Jarvis.

A money comparison (three investors, Call 3 vs Call 4):

```
│ Investor        │ Call 3    │ Call 4    │ Change    │   %   │
│ Arora Holdings  │ ₹0.80 Cr  │ ₹0.85 Cr  │ +₹0.05 Cr │ +6.3% │
│ Kotak Family Off│ ₹1.00 Cr  │ ₹1.10 Cr  │ +₹0.10 Cr │ +10.0%│
│ Nair Trust      │ ₹0.60 Cr  │ ₹0.62 Cr  │ +₹0.02 Cr │ +3.3% │
│ Total (3)       │ ₹2.40 Cr  │ ₹2.57 Cr  │ +₹0.17 Cr │ +7.1% │
```

- Totals: 0.80 + 1.00 + 0.60 = 2.40; 0.85 + 1.10 + 0.62 = 2.57; change 0.17; 0.17 ÷ 2.40 = 7.1%.

A turn on the Jarvis activity screen (C3):

```
┌ Jarvis activity › Turn 3 · Meera Iyer · 18/12/2026 10:02 ──────────────┐
│ Heard:  "compare revenue for my portfolio companies march against june"│
│ Said:   "Nilgiri Health grew fastest, up 28.7 per cent…"               │
│ Input: voice · House rules: version 2 · Figure check: ok               │
│                                                                        │
│ Time to first word 2.4 s                                               │
│ [■■■■■■ choosing 1.2 s][■■ lookups 0.4 s][■■■■ starting 0.8 s]          │
│                                                                        │
│ Lookups                                                                │
│ Tool                  Filters                 Rows  Outcome  Took  Size│
│ Portfolio KPIs        name contains Revenue      6  ok      0.31 s 2 KB│
│                                                                        │
│ Figure check                                                           │
│ "28.7 per cent" — not an amount, not checked                           │
└────────────────────────────────────────────────────────────────────────┘
```

- 1.2 + 0.4 + 0.8 = 2.4 s = time to first word.

### What goes wrong

- **A name nobody has.** Meera says "Fund Q".
  - The fund lookup finds nothing close enough and returns the nearest: Fund II.
  - Jarvis says "I couldn't find Fund Q. Did you mean Fund II?"
  - Meera says "yes", and the answer follows.
- **A comparison that does not line up.** Saffron Foods filed a monthly and a quarterly report on 31/03/2026, so its March cell has two values.
  - The cell shows "2 values" instead of a number; Jarvis is told which cell and why.
  - Jarvis says "Saffron Foods has two March reports — say quarterly or monthly." Meera says "quarterly"; the new table has one value per cell.
- **A wrong house rule.** Arjun types 260 characters in one preference: "Each preference must be 200 characters or fewer". He shortens it and saves.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Set house rules | Arjun | Once (and when preferences change) |
| 2 | Start Jarvis and ask | Meera | Every sitting |
| 3 | Review flagged turns | Arjun | Weekly, or when something looks off |
| 4 | Run the demo script and the scored set | Priya | Once per release on staging |

---

## User Stories

### US-1: Compare side by side

**As a** GP user, **I want** comparisons laid out with periods or companies as columns, **so that** I can compare at a glance.

**Acceptance criteria:**
- Jarvis can show a comparison table: one row per company (or investor), one column per period (or call).
- Periods run oldest to newest; names run A to Z.
- With exactly two periods, a Change column shows the difference and the per cent.
- Money columns get a Total row; KPI values never do.
- More than 12 columns or 50 rows: the newest 12 periods and the first 50 rows are shown, with "and N more".
- A cell with two values shows "2 values", never one of them silently.

### US-2: See a chart

**As a** GP user, **I want** a chart of what I asked, **so that** I see a trend.

**Acceptance criteria:**
- Jarvis can draw a line, bar or stacked bar chart beside the table.
- Every point comes from the lookup; the chart's title line is written by CapHive.
- One chart per answer; the next answer replaces it.
- At most 8 lines or bar groups and 24 points, with "and N more".

### US-3: Headline tiles

**As a** GP user, **I want** the key figures as big tiles, **so that** I can see them across the room.

**Acceptance criteria:**
- Up to 4 tiles; each value is a total, a count or a single value of a lookup.
- A tile whose figure can't be found in the lookup is not drawn, and Jarvis is told.

### US-4: Names I can say

**As a** GP user, **I want** Jarvis to find "Bhawna Shah" when the record says "Bhavna Shah", **so that** I don't have to spell names.

**Acceptance criteria:**
- Spelling variants, Hindi script and "Fund two" for "Fund II" are matched.
- When two records fit, Jarvis asks which.
- Records I can't see are never offered.

### US-5: Morning briefing on demand

**As a** GP user, **I want** to ask "what changed since yesterday?", **so that** I start the day informed.

**Acceptance criteria:**
- The briefing covers new capital calls, payments received, KYC changes and new documents I can see.
- "Since" is my last Jarvis session, at least 24 hours back and at most 7 days; a day I name ("since Monday") may go back up to 31 days.
- The briefing names the start time it used.

### US-6: Type when I can't talk

**As a** GP user, **I want** to type a question and turn the voice off, **so that** I can use Jarvis in a meeting.

**Acceptance criteria:**
- A text box in the panel sends the question to the same session; the answer appears the same way.
- "Speak answers" off: no sound, captions and screen as usual.
- The activity screen shows the turn as typed.

### US-7: Know where the time goes

**As** CapHive product, **I want** each answer's wait split into parts, **so that** we can fix slow answers.

**Acceptance criteria:**
- Each turn records: release → Jarvis picks a lookup; lookups; last lookup → first word.
- Each lookup records how long CapHive took and how much it sent back.
- The activity screen shows them as a bar.

### US-8: Review Jarvis's work

**As a** firm admin, **I want** a screen of every Jarvis question, answer and lookup, **so that** I can trust it and spot mistakes.

**Acceptance criteria:**
- Firm admins see every turn of the firm; other users only their own.
- Filters: dates, person (admins), figure check, failed or refused lookups, typed or spoken, text search.
- Nothing older than the firm's retention period is shown (it is deleted).

### US-9: House rules

**As a** firm admin, **I want** to set how Jarvis speaks for my firm, **so that** it sounds like us.

**Acceptance criteria:**
- Amount style, decimals, "always answer in English" and up to 10 preferences.
- Changes apply from the next session; each change is recorded with who and when.

### US-10: Honest answers

**As a** GP user, **I want** Jarvis to say what it can't do, **so that** I'm never misled.

**Acceptance criteria:**
- Asked to send, change or approve anything, Jarvis says it can only look things up and names the screen where it can be done.

---

## UI Behavior

### Jarvis panel (dashboard card and floating panel)

```
┌ Jarvis ⓘ ──────────────────────── ● Listening ── [End] ┐
│ You said: "what changed since yesterday"                │
│ Jarvis:   "Since yesterday morning: two new calls…"     │
│ ┌ tile ────────┐ ┌ tile ────────┐                       │
│ │ Received     │ │ New calls    │                       │
│ │ ₹3.10 Cr     │ │ 2            │                       │
│ └──────────────┘ └──────────────┘                       │
│ [answer table]            [chart]                       │
│ [🎤 Hold to talk]                                        │
│ [type a question…               ] [Send]                │
│ Speak answers [●━]                    My activity ›     │
└─────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Tiles above, table left, chart right on a wide panel; stacked on a narrow one (the floating panel, a phone).
- A new question clears tiles and chart; the table history (last three) stays as in Phase 0.
- The text box sends on Enter; Space typed in it never talks (Phase 0 rule).
- Typed questions are capped at 500 characters: "Questions can be at most 500 characters."
- "Speak answers" is an on/off switch, on by default, for this sitting only.
- "How do you know?" draws a card listing the last answer's lookups and an "Open in Jarvis activity" link.
- "My activity" opens the Jarvis activity screen.

### Settings › Jarvis house rules

```
┌ Jarvis house rules ⓘ ─────────────────────────────────┐
│ Amount style     (•) By currency (crore and lakh for  │
│                      ₹, million and billion otherwise)│
│                  ( ) Always crore and lakh            │
│                  ( ) Always million and billion       │
│ Decimals when speaking amounts   [ 1 ▾]               │
│ Always answer in English   [━●]                       │
│ Preferences (one per line, up to 10)                  │
│ ┌───────────────────────────────────────────────────┐ │
│ │ Call investors by their short name                │ │
│ │ Say "drawdown" rather than "capital call"         │ │
│ └───────────────────────────────────────────────────┘ │
│ PAN, bank details and addresses are never given to    │
│ Jarvis, so no rule is needed for them. ⓘ               │
│                                       [Cancel] [Save] │
│ History: v2 Arjun Mehta 18/12/2026 09:40 · v1 …       │
└───────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Firm admins only; others are refused.
- Saved: "House rules saved. They apply from the next Jarvis session."
- History lists each version with who, when and what changed.

### Settings › Jarvis activity

```
┌ Jarvis activity ⓘ ─────────────────────────────────────────────────────┐
│ [Turns 42] [Flagged figures 1] [Lookups refused or failed 2] [Median   │
│                                                     first word 1.9 s] │
│ From [11/12/2026] To [18/12/2026] Person [All ▾] Figure check [All ▾] │
│ Lookups [All ▾] Input [All ▾] Search [          ] [Filter]            │
│ When              Person      Heard              Said         Lkps FC │
│ 18/12/2026 10:02  Meera Iyer  compare revenue…   Nilgiri…       1  ok │
│ 18/12/2026 09:58  Meera Iyer  what changed…      Since…         1  ok │
│ …                                                       ‹ 1 2 › │
└────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Default period: the last 7 days. "From" cannot go before the firm's retention cut-off; an earlier date is moved forward with "Jarvis keeps records for 90 days; showing from 20/09/2026." (the firm's own number and date).
- "Person" filter only for firm admins.
- Empty: "No Jarvis activity in this period."

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Sending, drafting or approving (outbox) | Phase 2a |
| "Why" questions, slow deep answers, typed mode replacing the Support Assistant | Phase 2b |
| Event-triggered briefings, charts drawn in step with speech, ghost navigation | Phase 3 |
| Setting house rules or standing orders by voice | Dropped (17/12/2026) |
| Hindi number words in the figure check | Later, if the scored set shows a need |
| Download of the activity list | Later (not asked for) |
| CapHive staff viewing a firm's Jarvis activity in the app | Not planned (privacy; console only) |
| Interruptions | Already in Phase 0 |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Amount style | By currency / Always crore and lakh / Always million and billion | By currency |
| Decimals when speaking amounts | 0, 1 or 2 | 1 |
| Always answer in English | On / off | Off |
| Preferences | At most 10 lines; each at most 200 characters; blank lines dropped | None |
| Typed question | 1–500 characters | — |
| Activity "From" | Not before the retention cut-off | 7 days ago |
| Activity search | At most 100 characters | — |

- Messages: "At most 10 preferences", "Each preference must be 200 characters or fewer", "Decimals must be 0, 1 or 2", "Questions can be at most 500 characters."

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Comparison with two periods | Change and % columns |
| Comparison with three or more periods | No Change column |
| More than 12 periods | Newest 12; note "and 3 earlier periods" |
| More than 50 rows | 50 rows; "and 12 more" |
| A cell with two values | "2 values" in the cell; Jarvis asks you to narrow the question |
| Change from zero | Change shown; % shows "—" |
| A KPI comparison | No Total row |
| Chart of a column with no numbers | No chart; Jarvis says it has nothing to plot |
| Chart of mixed currencies | No chart; Jarvis says the amounts are in different currencies |
| A fifth tile | Not drawn; Jarvis is told only four fit |
| Name with two close matches | "Did you mean A or B?" |
| Name with no match | "I couldn't find X. Did you mean Y?" (or no suggestion) |
| Briefing with nothing new | "Nothing new since 17/12/2026 09:10." |
| Asked to send or change something | "I can only look things up. You can do that on the capital call's page." |
| House rules changed during a session | The open session keeps the old rules; the next one uses the new |
| Non-admin opens house rules | Refused: "You are not authorized to perform this action." (the app's standard refusal) |
| Non-admin opens Jarvis activity | Sees only their own turns |
| Investor, RM or support "Login as" opens Jarvis activity | Refused |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | One table tool or a new comparison tool? | The table gains a comparison layout; one tool for the model to learn |
| 2 | Column order | Periods oldest → newest (newest 12 kept); names A → Z |
| 3 | When to show Change | Exactly two periods; amount and per cent |
| 4 | How many rows CapHive keeps for drawing | Up to 500 per lookup, for the 15-minute session; still at most 50 shown |
| 5 | Who draws charts | CapHive builds the chart from the lookup; the app's existing chart component draws it; Jarvis never writes chart code |
| 6 | Who sees the Jarvis activity screen | Firm admins: whole firm; other GP users: their own; investors, RMs, support via "Login as": no one |
| 7 | House rules shape | One record per firm: amount style, decimals, English-only switch, up to 10 preferences; versioned by its change history |
| 8 | Who edits house rules | Firm admins, in a form; never by voice |
| 9 | Which house rules CapHive enforces itself | Amount style and decimals (it writes the amounts); language and preferences are told to Jarvis |
| 10 | Briefing "since" | Last Jarvis session, at least 24 h back, at most 7 days; a named day up to 31 days |
| 11 | Name matching tools | Jarvis's own lookups, run with the user's access; not added to AI client integration |
| 12 | Text input | Same session and tools as voice; recorded as typed |
| 13 | Rounded figures | "About" and similar widen the check to half the last digit said |

---

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `ai/jarvis-voice`: adds comparison tables, charts, headline tiles, "how do you know?", name lookup, on-demand briefing, ready-to-speak amounts, typed questions and silent answers, split turn timings, the Jarvis activity screen, house rules and the read-only honesty rule; changes the answer table's source rows and the turn record (speech-aware figure check, timings). The capability is introduced by `add-jarvis-voice-spike`, which is archived first.

---

## Impact

- **Jarvis panel:** text box, "Speak answers" switch, tiles, chart, "How do you know?" card, "My activity" link.
- **Settings:** two new screens, Jarvis house rules (firm admins) and Jarvis activity.
- **What Jarvis can look up:** four new read-only lookups (three name lookups, the briefing); no change to what AI clients see.
- **Stored records:** a house rules record per firm; turn records gain timings, input type and figure-check notes; lookup records gain timing and size.
- **Documents list:** a new database index so "documents since yesterday" stays fast on large firms.
- **Demo firm seed:** adds three portfolio companies with four quarters of KPIs.
- **Google Gemini:** typed questions go to Google like spoken ones, under the firm's own key.

---

## Benefits

1. Comparisons read at a glance, as the owner asked.
2. Trends as charts, drawn from CapHive's own figures.
3. Fewer "I couldn't find that" moments for Indian names.
4. A figure check that flags real mistakes, not rounding.
5. Evidence for fixing slow answers.
6. A firm can see and trust what Jarvis did, and shape how it speaks.
7. Usable in a meeting room, by typing.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | The same GP users as Phase 0: firm switched on by CapHive, role allowed, firm's Gemini key. |
| Who sees the Jarvis activity screen? | Firm admins see every turn of the firm; other users see their own. Investors, RMs and support staff signed in as a client see nothing. |
| Does CapHive staff see our transcripts? | Not through the app. |
| Is anything stored that wasn't before? | Timings, whether a question was typed, figure-check notes, and the house rules. Still no audio and no data rows. |
| How long are records kept? | The firm's Jarvis retention (90 days by default, set by CapHive). |
| Can house rules make Jarvis send emails? | No. Preferences only shape what Jarvis says; it still only reads. |
| Why can't I set a rule "never read PAN"? | PAN, bank details and addresses are never given to Jarvis at all. You may still write it as a preference; it changes nothing. |
| Does typing cost the firm? | Typed questions use the firm's Gemini key like spoken ones, usually less. |
| Are charts made by AI? | No. Jarvis only picks which columns to plot; CapHive draws the chart from the looked-up rows. |
| Why does Jarvis ask "did you mean"? | Two of your records sounded alike. Picking one wrongly would give a confident wrong answer. |
| What about Hindi? | Hindi questions work as in Phase 0; names in Hindi script are matched; Hindi number words are not yet read by the figure check. |
| How do we roll it out? | Still off for every firm. Demo firm on staging first; see [Design — Post-deploy steps](design.md#post-deploy-steps). |

---

## Design Principle for the Next Phase

- Reuse first: the Phase 0 cache, answer table and runner; the Report Builder's chart builder pattern and the app's chart component; the Security Events screen for the activity list; the existing change history (audit) for house-rule versions.
- Risk of complexity: the comparison layout (ordering, caps, duplicates, Change). Keep it one small server piece, shared by the table and the chart.
- Risk of complexity: name matching. Keep it pure string work over a bounded candidate list, under the user's access; no search engine, no new gem.
- Risk of load: keeping 500 rows per lookup in Redis. Cap per entry and per session.
- Risk of load: the briefing touches large tables (payments, documents). Bounded counts plus five newest rows, indexed.
- Every figure on screen or in a tile still comes from a server lookup. The model only names columns.
