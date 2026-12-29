# Jarvis voice spike (Phase 0) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Background:** [Jarvis design note](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) (all phases) · mocks: design canvas "Jarvis for CapHive — voice concept", screen 0.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- GP staff ask the same fund questions every day ("who is late on Call 4?", "what is undrawn on Fund II?"). Today they open several screens or type into a chat window.
- We want **Jarvis**: ask out loud, hear the answer, see the figures on screen. It is also the centrepiece of stage and one-to-one demos.
- Voice is risky in ways chat is not: names and amounts can be misheard, spoken figures can't be checked before they are heard, and the speed has to feel instant.
- **Phase 0 is a one-week spike that measures those risks** on a seeded demo firm before we build the rest. It is shippable but switched off for every firm by default.

```mermaid
flowchart LR
    Q["GP asks a question"] --> S{"Spoken answer<br/>right and fast?"}
    S -- "unknown today" --> R["Phase 0 measures it<br/>on 30 scored questions"]
    R --> D["Go / adjust / stop<br/>before Phases 1–3"]
```

## What Changes

- A **Jarvis panel** on the dashboard for GP users of firms where CapHive has switched Jarvis on.
- **Hold Space (or the mic button) and speak.** Release to finish. Jarvis answers out loud.
- The answer's figures appear **on screen as a table**, with the fund, call and filters written by CapHive, not by the AI.
- **Live captions** show what Jarvis heard and what it is saying.
- Jarvis **only reads**. It cannot send, change or approve anything in this phase.
- Every exchange is **recorded** for review: what was heard, what was said, what was looked up, and how long it took.
- A **scored test of 30 questions** on a demo firm tells us whether voice is accurate enough to continue.

### Key concepts

```mermaid
flowchart LR
    P["Jarvis panel<br/>on the dashboard"] --> SE["Jarvis session<br/>one sitting, up to 15 min"]
    SE --> T["Turn<br/>one question + answer"]
    T --> L["Lookup<br/>CapHive data, as you"]
    L --> TB["Answer table<br/>figures from the lookup"]
    T --> C["Captions<br/>heard + spoken text"]
    T --> A["Turn record<br/>for review"]
    SQ["Scored question set"] -. "run against" .-> SE
```

| Concept | What it means for you | Example |
|---|---|---|
| Jarvis panel | The voice area on the dashboard | Orb, captions, mic button |
| Hold to talk | Press and hold Space or the mic button while you speak | Hold, say "Who is late on Call 4?", release |
| Jarvis session | One sitting with Jarvis; ends after 15 minutes or when you close it | 09:10–09:25 |
| Turn | One question and its spoken answer | "Who is late?" → "Seven investors, ₹4.2 crore…" |
| Lookup | Jarvis reading CapHive data with your own access | Capital remittances for Call 4 with money outstanding |
| Answer table | The figures behind the answer, shown on screen | 7 rows: investor, outstanding, days late |
| Headline figure | The one number Jarvis says out loud; the rest is on screen | "₹4.2 crore" |
| Captions | Text of what Jarvis heard and what it is saying | Heard: "who is late on call four" |
| Turn record | The saved review of a turn | Heard / said / 2 lookups / first word after 1.8 s |
| Scored question set | 30 fixed questions with expected answers, used to grade the spike | Q12: "Undrawn on Fund II?" expects ₹38.6 crore |
| Demo firm | A made-up firm with realistic funds and Indian investor names | "Demo Capital", Fund II, Call 4 |

#### Headline figure

- **What:** Jarvis says at most one figure per answer and points to the screen for the rest.
- **Why:** a spoken number can't be checked before it is heard; the table can.
- **Not covered:** guaranteeing the spoken figure is right. The turn record compares it with the lookup afterwards and flags a mismatch for review.
- **Example:** "Seven investors are late, ₹4.2 crore in total. The list is on screen."

#### Read only

- **What:** Jarvis can only look things up.
- **Why:** sending or approving by voice needs a confirmation step (Phase 2), and misheard words must never cause an action.
- **Not covered:** drafting reminders, emails or anything else that changes data.

### Flow Diagram

Asking a fund question today vs with Jarvis:

```mermaid
flowchart LR
    A["GP needs<br/>who is late"] --> B["Opens fund,<br/>call, remittances"]
    B --> C["Filters and<br/>reads the grid"]
    C --> D["Has the answer"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP needs<br/>who is late"] --> B["Holds Space,<br/>asks out loud"]
    B --> C["Jarvis looks it up<br/>with GP's access"]
    C --> D["Hears the answer,<br/>sees the table"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Ravi | CapHive admin | Switches Jarvis on for the demo firm |
| Arjun | Firm admin, Demo Capital | Adds the firm's Gemini key; allows roles for AI tools |
| Meera | GP user (IR head), Demo Capital | Asks Jarvis questions |
| Priya | CapHive QA | Runs the 30-question scored test and reads the results |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["AI client integration<br/>on for the firm"]
        Z2["Firm's Gemini key<br/>in Entity Settings"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Ravi switches<br/>Jarvis on"] --> A2{"A2 Meera's role<br/>allowed?"}
        A2 -- "no" --> A3["A3 Arjun adds<br/>the role"] --> A2
    end
    subgraph PB["Part B — every time"]
        B1["B1 Meera opens<br/>dashboard"] --> B2["B2 Clicks Start Jarvis"]
        B2 --> B3["B3 Holds Space,<br/>asks"]
        B3 --> B4["B4 Jarvis looks up,<br/>answers aloud"]
        B4 --> B5["B5 Table on screen,<br/>captions"]
        B5 --> B3
    end
    subgraph PC["Part C — grading the spike"]
        C1["C1 Priya seeds<br/>the demo firm"] --> C2["C2 Asks the<br/>30 questions"]
        C2 --> C3["C3 Runs the<br/>score report"]
        C3 --> C4{"C4 Meets the<br/>targets?"}
    end
    P0 --> A1
    A2 -- "yes" --> B1
    B5 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef grade fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3 once
    class B1,B2,B3,B4,B5 every
    class C1,C2,C3,C4 grade
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| AI client integration on | Jarvis uses the same data tools as AI clients | Admin › Entities › Permissions; Entity Settings › AI |
| Firm's Gemini key | The firm pays for its own voice usage | Entity Settings › AI keys |
| Meera's role on the allowed list | Same rule as AI clients | Entity Settings › AI › Allowed roles |
| A microphone and a modern browser | Voice in and out | Meera's laptop |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Ravi | Admin › Entities › Demo Capital › Permissions | Ticks "Jarvis" | Saves the switch | Jarvis ticked |
| A2 | Arjun | Entity Settings › AI | Checks allowed roles include Meera's | — | Role list |
| A3 | Arjun | Entity Settings › AI | Adds "employee" if missing | Saves | Role added |

### Part B — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Meera | Dashboard | Opens CapHive | Shows the Jarvis panel if every switch is on | Orb, "Start Jarvis" button |
| B2 | Meera | Dashboard › Start Jarvis | Clicks | Checks access again, opens a 15-minute session, browser asks for the mic once | "Listening — hold Space to talk" |
| B3 | Meera | Jarvis panel | Holds Space: "Who is late on Fund II's fourth call?" | Streams her voice to Gemini | Caption: what Jarvis heard |
| B4 | — | — | — | Gemini asks CapHive for capital calls, then remittances with money outstanding; CapHive answers with Meera's access | Orb pulses "Looking up…" |
| B5 | Meera | Jarvis panel | Listens | Jarvis speaks one headline figure; CapHive draws the table | Table of 7 investors, caption of the answer |
| B6 | Meera | Jarvis panel | Says "No, just the ones more than a week late" while it speaks | Jarvis stops and answers again | New table, 2 rows |
| B7 | Meera | Jarvis panel › End | Clicks End, or 15 minutes pass | Closes the session | "Jarvis is off" |

### Part C — grading the spike

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Priya | Staging, command line | Runs the demo-firm seed | Creates Demo Capital with Fund II, 42 investors, Call 4 | "Demo Capital ready" |
| C2 | Priya | Dashboard as a Demo Capital GP | Asks the 30 questions in order | Records each turn | Answers, tables |
| C3 | Priya | Command line | Runs the score report for her sessions | Compares each turn with the expected tool, filters and figure | Score table (below) |
| C4 | Priya, product | — | Reads the score | — | Go / adjust / stop decision |

### What you see

```
┌ Dashboard ──────────────────────────────────────────────────────────────┐
│  JARVIS  ● Listening · hold Space to talk                    [End]      │
│                                                                         │
│  You said:  "Who is late on Fund II's fourth call?"                     │
│  Jarvis:    "Seven investors are late, 4.2 crore in total. The list is  │
│              on screen."                                                │
│                                                                         │
│  Fund II · Call 4 · outstanding > 0 · as of 17/12/2026 09:12            │
│  ┌───────────────────────────┬──────────────┬───────────┐               │
│  │ Investor                  │ Outstanding  │ Due       │               │
│  ├───────────────────────────┼──────────────┼───────────┤               │
│  │ Kotak Family Office       │ ₹1.10 Cr     │ 06/12/2026│               │
│  │ Arora Holdings            │ ₹0.85 Cr     │ 06/12/2026│               │
│  │ Nair Trust                │ ₹0.62 Cr     │ 06/12/2026│               │
│  │ Bluepeak LLP              │ ₹0.55 Cr     │ 06/12/2026│               │
│  │ Iyer Ventures             │ ₹0.40 Cr     │ 06/12/2026│               │
│  │ Sen Capital               │ ₹0.38 Cr     │ 06/12/2026│               │
│  │ Mehta & Sons              │ ₹0.30 Cr     │ 06/12/2026│               │
│  ├───────────────────────────┼──────────────┼───────────┤               │
│  │ Total (7)                 │ ₹4.20 Cr     │           │               │
│  └───────────────────────────┴──────────────┴───────────┘               │
│  Looked up: capital calls (1) · capital remittances (7)                 │
└─────────────────────────────────────────────────────────────────────────┘
```

- Total: 1.10 + 0.85 + 0.62 + 0.55 + 0.40 + 0.38 + 0.30 = **₹4.20 Cr**, computed by CapHive, not by Jarvis.
- The grey line above the table ("Fund II · Call 4 · outstanding > 0") is what CapHive actually looked up, so a misheard fund is visible.

Score report (Part C):

```
Jarvis spike score — 30 questions, Demo Capital, 3 sessions
  Right lookup and filters ........ 27 / 30   (target ≥ 27)
  Investor names recognised ....... 18 / 20   (target ≥ 18)
  Crore / lakh amounts right ...... 9 / 10    (target ≥ 9)
  Spoken figure = lookup figure ... 28 / 30   (target 30; every miss reviewed)
  Hindi questions answered ........ 5 / 5
  First word, median / slowest .... 1.9 s / 3.4 s  (target ≤ 3 s median)
```

### What goes wrong

- **Misheard fund.** Meera says "Fund Two" and Jarvis hears "Fund Q".
  - Jarvis finds no fund and says "I couldn't find Fund Q. Did you mean Fund II?"
  - The grey filter line would have shown the wrong fund if one had matched, so Meera can see it.
  - Fix: Meera repeats "Fund two" or says "yes".
- **Switch off.** Ravi has not switched Jarvis on: Meera sees no panel. A direct request is refused with "Jarvis is not available for your firm."
- **No Gemini key.** "Start Jarvis" answers "Add your firm's Gemini key in Entity Settings to use Jarvis."

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch Jarvis on for the firm | Ravi | Once |
| 2 | Add Gemini key and allowed roles | Arjun | Once |
| 3 | Start Jarvis | Meera | Once per sitting |
| 4 | Hold Space and ask | Meera | Every question |
| 5 | Seed demo firm, ask 30 questions, read score | Priya | Once per spike run |

---

## User Stories

### US-1: Ask a fund question out loud

**As a** GP user, **I want** to ask a question by voice and hear the answer, **so that** I don't navigate screens for routine figures.

**Acceptance criteria:**
- Holding Space (outside a text field) or the mic button records; releasing ends the question.
- Jarvis speaks an answer with at most one figure and shows the figures in a table.
- The table header line names the fund, record and filters actually used, written by CapHive.
- Captions show what was heard and what is being said.

### US-2: Only my own data

**As a** firm admin, **I want** Jarvis to see only what the user can see, **so that** voice is no back door.

**Acceptance criteria:**
- Every lookup runs with the user's own access, exactly as AI client integration does today.
- A user without access to Fund III hears "I couldn't find that" — never figures from Fund III.

### US-3: Interrupt

**As a** GP user, **I want** to cut in mid-answer, **so that** I can correct or narrow the question.

**Acceptance criteria:**
- Speaking while Jarvis talks stops the speech within about half a second and starts a new turn.

### US-4: Review what happened

**As** CapHive QA, **I want** each turn recorded, **so that** I can grade accuracy and speed.

**Acceptance criteria:**
- Each turn shows: heard text, spoken text, lookups with filters and row counts, outcome, time to first word.
- No full data rows are stored, only counts and record references.

### US-5: Grade the spike

**As** product, **I want** a scored run of 30 questions, **so that** we decide go / adjust / stop on evidence.

**Acceptance criteria:**
- The score report lists each question with expected vs actual lookup, filters, headline figure and timing, and the totals against targets.

### US-6: Off by default

**As** CapHive, **I want** Jarvis off for every firm until switched on, **so that** no firm's data reaches a voice provider unasked.

**Acceptance criteria:**
- With the switch off, no panel is shown and every Jarvis request is refused.
- Support staff using "Login as" never see the panel and are refused.

---

## UI Behavior

### Jarvis panel (dashboard)

```
┌ Jarvis ────────────────────────────────────────────── [Start Jarvis] ┐
│   ◯  Ask about your funds out loud. Hold Space to talk.              │
└──────────────────────────────────────────────────────────────────────┘

┌ Jarvis ───────────────────────────────── ● Listening ───── [End] ────┐
│   ◉  You said: "undrawn on fund two"                                 │
│      Jarvis: "Fund II has 38.6 crore undrawn. Details on screen."    │
│   [answer table]                                                     │
│   [🎤 Hold to talk]                                                  │
└──────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The panel shows only when every switch is on (CapHive, firm, role, key) and the user is not support using "Login as" or an investor/RM persona.
- "Start Jarvis" is the click browsers require before playing audio; the browser asks for the microphone the first time.
- Space only talks when focus is not in a text field; the mic button works everywhere.
- States: Off → Connecting → Listening → Hearing (while held) → Looking up → Speaking → Listening.
- After 15 minutes the session ends: "Jarvis session ended — click Start Jarvis to continue."
- Losing the connection shows "Jarvis lost the connection — reconnecting…" and retries once; then "Jarvis is off".
- A new answer table replaces the previous one; the last three are kept below as collapsed history.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Sending, drafting or approving anything (outbox) | Phase 2 |
| Event briefings ("good morning, four things happened") | Phase 3 (on-demand briefing in Phase 1) |
| KPI tiles, charts, ghost navigation | Phases 1 and 3 |
| House rules (signatory, tone) | Phase 1 |
| Slow "why" questions via the Support Assistant | Phase 2 |
| Wake word "Jarvis" | Dropped |
| Setting standing orders or house rules by voice | Dropped |
| LP / investor portal | Out of scope (GP only) |
| Pages other than the dashboard | Phase 1 |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Jarvis switch (per firm) | CapHive admin only | Off |
| Gemini key | Must be present to start | — |
| Session length | Ends after 15 minutes | 15 min |
| Sessions per user per day | Firm's allowance; at least 1 | 100 |
| Lookups per session | Firm's allowance; at least 1 | 150 |
| Lookups per user per minute | Firm's allowance; 1 to 120 | 30 |
| Jarvis record retention | Firm's allowance; 30 to 3650 days | 90 days |
| Answer table rows | At most 50 shown; "and 12 more" line (fixed for every firm) | 50 |

- **Allowances are per firm.** CapHive super admins set them in Admin › Entity settings; blank means the default above.
- **Why per firm:** each firm pays for its own Gemini usage, so the limits protect CapHive's servers and stop runaway use; CapHive can sell higher allowances to higher-paying clients.
- **Out-of-range values are refused on save:** "Jarvis lookups per minute must be between 1 and 120", "Jarvis retention must be between 30 and 3650 days", "Jarvis sessions per day must be at least 1" (same for lookups per session).
- **A change applies from the next session**; an open session keeps the numbers it started with.
- Firm admins don't see these fields; CapHive support staff who aren't super admins get "Only super admins can change Jarvis limits."

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Firm switch off | No panel; direct request: "Jarvis is not available for your firm." |
| AI client integration off or role not allowed | No panel; direct request: the same message AI clients get today |
| No Gemini key | "Add your firm's Gemini key in Entity Settings to use Jarvis." |
| Support using "Login as" | No panel; direct request refused |
| Investor or RM persona | No panel; direct request refused |
| Session expired | "Jarvis session ended — click Start Jarvis to continue." |
| Too many lookups in a session | Jarvis says "I've hit this session's limit of 150 lookups — start a new one." (the firm's number) |
| Too many lookups in a minute | Jarvis says "I've hit the limit of 30 lookups a minute — try again in a moment." (the firm's number) |
| Too many sessions today | "You've reached today's Jarvis limit of 100 sessions. Try again tomorrow." (the firm's number) |
| Record not visible to the user | Jarvis says it couldn't find it; nothing is shown |
| Lookup fails | Jarvis says "That lookup failed — try again"; the turn record shows the error |
| Question matches nothing | Jarvis says what it searched for and found nothing; table shows the filter line and "No rows" |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Who can use it | GP users only; not investors, RMs or support via "Login as" |
| 2 | Whose voice provider key | The firm's own Gemini key; never CapHive's |
| 3 | Where in the app | Dashboard only for Phase 0 |
| 4 | How to start talking | Hold Space or the mic button; no wake word |
| 5 | Can it act | No — read only |
| 6 | Spoken figures | At most one per answer; the table is the record |
| 7 | Who writes the table's labels | CapHive, from the lookup actually made |
| 8 | What is stored | Turn summaries, not data rows; no audio |
| 9 | Data residency (Vertex AI) | To be answered by the spike (design risk R1) |
| 10 | Who sets usage limits | CapHive super admins, per firm; defaults otherwise; hard ceilings in code (owner's decision, 17/12/2026) |

---

## Capabilities

### New Capabilities

- `ai/jarvis-voice`: voice questions and spoken answers for GP users, with screen tables, captions, read-only lookups under the user's access, limits, turn records and the scored spike run.

### Modified Capabilities

None.

---

## Impact

- **Dashboard:** a new Jarvis panel, hidden unless switched on.
- **Admin › Entities › Permissions:** a new "Jarvis" switch.
- **Data tools for AI clients:** reused as they are; no change to what AI clients see.
- **Google Gemini:** voice audio and the firm's question text go to Google under the firm's own key.
- **New stored records:** Jarvis sessions, turns and lookups (summaries).
- **Admin › Entity settings (CapHive only):** four new Jarvis allowance fields.
- **Demo firm seed:** a command for staging and development only.

---

## Benefits

1. Routine fund figures in seconds, hands-free.
2. Every figure on screen comes straight from CapHive, labelled with what was looked up.
3. Same access rules as everywhere else; no new back door.
4. A measured go / adjust / stop decision before investing in Phases 1–3.
5. A credible stage demo built on real behaviour, not a mock.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use this? | GP users of firms where CapHive has switched Jarvis on, whose role is allowed for AI tools. |
| Does it cost the firm? | Yes, Gemini voice usage is billed to the firm's own Gemini key. Hold-to-talk avoids paying for silence. |
| Is audio stored? | Not by CapHive. Text of what was heard and said is kept for 90 days, or the firm's own retention period (30 days to 10 years). |
| Can a firm get higher limits? | Yes. CapHive super admins set the firm's allowances (sessions per day, lookups per session, lookups per minute, retention) in Admin › Entity settings; it is a commercial decision. Every change is recorded. |
| Can a firm admin change the limits? | No. The fields are not shown to firms and a direct attempt is ignored. |
| Why are there limits if the firm pays for Gemini? | To protect CapHive's servers and stop a runaway loop, not to save LLM cost. |
| Can Jarvis send emails or change data? | No. Read only in this phase. |
| What about data residency? | The spike checks whether Google's regional service supports this setup; until then firms needing residency should stay off. |
| Does it work in Hindi? | Phase 0 tests 5 Hindi questions; Jarvis answers in the language asked. |
| What if it mishears? | The table's grey line shows what was actually looked up; ask again or correct it out loud. |
| How do we roll it out? | Off everywhere. Demo firm on staging first; real firms only after Phase 1. See [Design — Post-deploy steps](design.md#post-deploy-steps). |

---

## Design Principle for the Next Phase

- Reuse the data tools, access checks and limits pattern the Support Assistant already uses; Jarvis must not get its own copy of who-may-see-what.
- Risk of complexity: the result cache that lets CapHive label tables. Keep it small (ids and shown columns), short-lived and per session.
- Risk of complexity: the browser sits between Gemini and CapHive. Design every record and check from the server side, never from what the browser reports.
- Keep Gemini-specific code to the browser client and the token step, so another voice provider can replace it.
