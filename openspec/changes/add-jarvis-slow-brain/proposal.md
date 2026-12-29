# Jarvis Slow Brain (Phase 2b) — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md) · [Business rules](business-rules.md) · [LLD](lld.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Builds on:** Phase 0 [`add-jarvis-voice-spike`](../add-jarvis-voice-spike/proposal.md) (built), Phase 1 [`add-jarvis-console`](../add-jarvis-console/proposal.md) (being built), and the Support Assistant [`add-support-assistant`](../add-support-assistant/proposal.md) (built). Roadmap: [Jarvis design note](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.4, §2.5, §5 row 2b, §7 (all of it, decided routing in §7.6).
> **Runs alongside:** [`add-jarvis-outbox`](../add-jarvis-outbox/) (Phase 2a). Nothing here depends on it.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Jarvis answers "what", not "why".** It looks up figures in about 2 s. Ask "why is Kotak's fee different?" and it either guesses from the data or says it can't tell.
- **The Support Assistant answers "why", but in a separate window.** GPs now have two assistants that each do half the job, with two histories and two sets of limits.
- **A confident wrong "why" costs trust.** The voice model is the worst judge of when its own answer is too shallow (design note §7.6, two independent reviews agree).
- **We can't yet prove a deep answer is better.** There is no fixed set of real support questions to score against. "Brilliant" can't be measured without one.

```mermaid
flowchart LR
    Q["GP: why is Kotak's<br/>fee different?"] --> J["Jarvis today:<br/>reads figures,<br/>guesses a cause"]
    Q --> S["Support Assistant<br/>today: right answer,<br/>other window, typed"]
    J --> T["Trust lost when<br/>the guess is wrong"]
    S --> D["Two assistants,<br/>two histories"]
```

## What Changes

- **One front door.** Jarvis decides, from the question itself, how deep to go. Lookups and how-tos stay fast; "why" and "this looks wrong" questions start a deeper check straight away, without asking.
- **How-to answers from the user guides.** "How do I reissue a call notice?" is answered in a few seconds with the steps and the guide section on screen.
- **Deep answers end the way people want them.** A two- or three-sentence spoken summary, three or four highlighted key points (each lit while it is spoken), and up to five key figures — each figure checked against the record it came from.
- **Figures that can't be checked say so.** A figure the deep check could not match to a record is shown greyed and marked "not verified", never silently.
- **Progress on screen.** While Jarvis digs, the panel shows what it is checking ("Reading the side letter", "Recomputing the fee").
- **Quick dig, then a ready answer.** Most answers land within 30 s. Longer ones keep going in the background (up to 5 minutes) and wait under **Ready answers**, so the voice session isn't held open.
- **Three built-in checklists** for the most common "why" questions: a notice an investor didn't get, a remittance status or amount, and a fee or ledger figure that looks wrong.
- **Rebuild, don't guess.** Two new read-only checks rebuild a figure from its stored inputs (a ledger entry, an investor's commitment balance) and show the arithmetic.
- **Type instead of the Support Assistant window.** The Support Assistant chat window becomes Jarvis with a text box, per firm, when CapHive switches it over. Same answers, same history, same audit.
- **Per-firm limits for deep answers**, set by CapHive like Jarvis's other allowances. The Support Assistant's fixed "50 questions a day" becomes a per-firm setting too (default still 50).
- **A scored question set from real support tickets, built first.** Every later change is scored against it. Until the tickets arrive, 30 written examples keep the build moving.
- **BREAKING (only for firms CapHive switches to "Jarvis"):** the Support Assistant window's launcher opens Jarvis instead. Nothing changes for any firm until CapHive switches it. WhatsApp questions keep the Support Assistant as they are.

### Key concepts

```mermaid
flowchart TB
    Q["Question<br/>spoken or typed"] --> T{"Question type"}
    T -- "A lookup" --> FB["Fast brain"]
    T -- "B how-to" --> FB
    T -- "C why / looks wrong" --> FB2["Fast brain:<br/>facts only"]
    FB2 --> DR["Deep check"]
    CP["Context pack"] --> DR
    PB["Checklist<br/>(playbook)"] --> DR
    RB["Rebuild a figure"] --> DR
    DR --> DA["Deep answer"]
    DA --> SP["Spoken summary"]
    DA --> KP["Key points"]
    DA --> KF["Key figures<br/>verified / not verified"]
    DA --> RA["Ready answers"]
    GS["Gold question set"] -. "scores" .-> DR
    FD["Front door setting"] --> TM["Typed mode"]
    TM --> Q
```

| Concept | What it means for you | Example |
|---|---|---|
| Question type | What kind of question you asked; Jarvis picks the depth from it | "Why…?" is a type C question |
| Fast brain | The voice side of Jarvis: quick lookups and guide answers | "Who's late on Call 4?" in 2 s |
| Deep check (slow brain) | A longer investigation by CapHive's strongest available AI model, reading records, guides and how CapHive works | "Why is Kotak's fee different?" in about a minute |
| Context pack | What Jarvis already knows, handed to the deep check: the page you're on, its history, what was just looked up | You're on Kotak's commitment page |
| Checklist (playbook) | A fixed sequence of checks for a common "why", ending in one verdict | Notice not received → approved? sent? bounced? subscribed? |
| Rebuild a figure | Re-doing a figure's arithmetic from its stored inputs and comparing | 2.25% × ₹56 Cr × 92/365 = ₹31.76 lakh |
| Spoken summary | The 2–3 sentences Jarvis reads out, word for word | "Kotak pays more because their side letter…" |
| Key points | 3–4 one-line findings, lit in turn as the summary is spoken | "Rate is 2.25%, not the fund's 2%" |
| Key figures | Up to 5 figures, each with where it came from | ₹31.50 lakh charged · from the ledger |
| Verified / not verified | Whether CapHive found that figure in the record it cites | "not verified" shown greyed |
| Ready answers | Deep answers that finished after you moved on | "1 answer ready" badge on the panel |
| Typed mode | Jarvis with a text box instead of a microphone | Replaces the Support Assistant window |
| Front door setting | CapHive's per-firm switch: Support Assistant / Both / Jarvis | Demo Capital: Both |
| Gold question set | A fixed list of real support questions with what a right answer must contain | "Why didn't Nair Trust get the Call 4 notice?" → "no subscribed contact" |

#### Question type

- **What:** every question is sorted into A (lookup), B (how-to) or C (why / looks wrong) by CapHive, not by the voice model.
- **Why:** a voice model answers a "why" confidently from data alone; a later correction costs more trust than a short wait.
- **Rules:** A and B are answered by the fast brain. C gets facts at once ("Kotak's Q3 fee is ₹31.50 lakh") with no causes, and the deep check starts without asking. Saying "dig into this" (or clicking **Dig deeper**) makes any question type C.
- **Not covered:** Jarvis never asks "do you want me to dig deeper?" (dropped 17/12/2026).
- **Example:** "How is the management fee worked out for Fund II?" is C (an explanation), not B.

#### Deep answer

- **What:** the deep check's result: spoken summary, key points, key figures, then the full answer (summary, verdict, checks, what to do, details).
- **Why:** a spoken answer can't be scanned; it has to be short and every figure has to be trustworthy.
- **Rules:** at most 2 figures in the spoken summary, each also a key figure, or the spoken part becomes "Here's what I found." and the screen carries the answer. Every key point must point to something the check actually read, or it is moved under "Could not check".
- **Not covered:** Jarvis never rewords a deep answer; it reads the summary as written.
- **Example:** see [What you see](#what-you-see).

#### Checklist (playbook)

- **What:** for three common "why" questions, CapHive runs a fixed list of checks before the AI writes anything, and the verdict must be one of the checklist's answers.
- **Why:** the same question always gets the same checks; no step is skipped.
- **Rules:** a checklist runs only when the question and the record (from your page, or a name Jarvis just looked up) are both clear; otherwise the deep check works freely.
- **Not covered:** checklists never change anything; other "why" questions have no checklist yet.
- **Example:** "Why didn't Nair Trust get the Call 4 notice?" → call approved ✓ · notice generated ✓ · emailed ✗ · reason: no subscribed contact.

#### Front door setting

- **What:** CapHive's per-firm choice of which assistant opens: **Support Assistant** (today), **Both**, **Jarvis**.
- **Why:** firms move over one at a time, after a period with both.
- **Rules:** Both and Jarvis need Jarvis switched on for the firm. In **Jarvis**, the Support Assistant window's launcher opens Jarvis in typed mode; earlier conversations stay readable.
- **Not covered:** WhatsApp (stays on the Support Assistant), removing the Support Assistant (a later change).

#### Gold question set

- **What:** about 30 questions from real support tickets, each with the facts a right answer must contain and the claims it must not make.
- **Why:** without it "better than the Support Assistant" is an opinion.
- **Rules:** tickets are made anonymous before they are added; each is recreated on the demo firm; the set is scored on every change, for both Jarvis and today's Support Assistant.
- **Not covered:** scoring on live client data.

### Flow Diagram

A "why" question today vs with Phase 2b:

```mermaid
flowchart LR
    A["GP asks Jarvis:<br/>why is Kotak's fee<br/>different?"] --> B["Jarvis reads the fee,<br/>guesses a cause"]
    B --> C["GP opens the Support<br/>Assistant window,<br/>types it again"]
    C --> D["Long written answer"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP asks Jarvis:<br/>why is Kotak's fee<br/>different?"] --> B{"Question type C"}
    B --> C["Jarvis says the fee,<br/>no cause yet"]
    B --> D["Deep check starts,<br/>progress on screen"]
    D --> E["Spoken summary,<br/>key points lit,<br/>figures verified"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D,E new
```

A how-to question today vs with Phase 2b:

```mermaid
flowchart LR
    A["GP asks Jarvis:<br/>how do I reissue<br/>a call notice?"] --> B["Jarvis: I can only<br/>look things up"]
    B --> C["GP searches<br/>the user guide"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class B,C manual
```

```mermaid
flowchart LR
    A["GP asks Jarvis:<br/>how do I reissue<br/>a call notice?"] --> B["Guide search"]
    B --> C["Spoken steps +<br/>guide section<br/>on screen"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C new
```

The Support Assistant window today vs for a firm switched to "Jarvis":

```mermaid
flowchart LR
    A["GP clicks the<br/>assistant icon"] --> B["Support Assistant<br/>window"]
    B --> C["Typed answer"]
```

```mermaid
flowchart LR
    A["GP clicks the<br/>assistant icon"] --> B["Jarvis panel,<br/>typed mode"]
    B --> C{"Question type"}
    C --> D["Fast or deep answer,<br/>same history"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| Sam | CapHive support (super admin) | Switches the front door to Both, later Jarvis; sets deep-answer allowances |
| Thimmaiah | Product owner | Supplies real support tickets for the gold set; signs off the score |
| Dev | CapHive developer | Imports tickets, recreates them on the demo firm, runs the score |
| Arjun Mehta | Firm admin, Demo Capital | Adds an Anthropic key in Entity Settings |
| Meera Iyer | GP user (IR head), Demo Capital | Asks "why" and "how" questions by voice and by typing |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Jarvis on for the firm<br/>(Phase 0)"]
        Z2["Support Assistant on<br/>for the firm"]
    end
    subgraph PA["Part A — once (gold set, CapHive)"]
        A1["A1 Owner exports<br/>real tickets"] --> A2["A2 Dev imports,<br/>anonymises"]
        A2 --> A3{"A3 Personal data<br/>found?"}
        A3 -- "yes" --> A2
        A3 -- "no" --> A4["A4 Dev recreates each<br/>on the demo firm"]
        A4 --> A5["A5 Score Support<br/>Assistant = baseline"]
    end
    subgraph PB["Part B — once per firm (setup)"]
        B1["B1 Arjun adds an<br/>AI key"] --> B2["B2 Sam sets front<br/>door to Both"]
        B2 --> B3{"B3 Jarvis on?"}
        B3 -- "no" --> B2
        B3 -- "yes" --> B4["B4 Saved"]
    end
    subgraph PC["Part C — every time"]
        C1["C1 Meera asks"] --> C2{"C2 Type?"}
        C2 -- "A" --> C3["C3 Figures, 2 s"]
        C2 -- "B" --> C4["C4 Guide steps, 5 s"]
        C2 -- "C" --> C5["C5 Facts + deep<br/>check starts"]
        C5 --> C6{"C6 Done in<br/>30 s?"}
        C6 -- "yes" --> C7["C7 Spoken summary,<br/>points lit, figures"]
        C6 -- "no" --> C8["C8 Ready answers,<br/>later"]
        C7 --> C9["C9 Follow-up or<br/>pass to support"]
    end
    subgraph PD["Part D — later (switch over)"]
        D1["D1 Score beats<br/>baseline"] --> D2["D2 Sam sets<br/>front door Jarvis"]
        D2 --> D3["D3 Assistant icon<br/>opens Jarvis typed"]
    end
    P0 --> A1
    A5 --> B1
    B4 --> C1
    C9 --> D1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4,A5,B1,B2,B3,B4 once
    class C1,C2,C3,C4,C5,C6,C7,C8,C9 every
    class D1,D2,D3 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| Jarvis switched on for the firm | The panel and its sessions | Phase 0: Admin › Entities › Permissions › Jarvis |
| Support Assistant switched on | The deep check is its engine | Admin › Entities › Permissions › Support Assistant |
| An AI key for Anthropic, OpenAI or Google | The deep check uses the strongest model the firm has a key for | Entity Settings › AI keys (firm admin) |
| A Google Gemini key | Voice only; not needed for typed mode when voice is off | Entity Settings (Phase 0) |
| Real support tickets (anonymous) | The gold set | Product owner (see [FAQ](#faq)) |

### Part A — once (gold set, CapHive)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Thimmaiah | Support inbox / escalations | Exports the last 3 months of "why" and "how" tickets to the ticket sheet (columns in [design.md › Gold set](design.md#gold-question-set)) | — | A sheet of ~60 tickets |
| A2 | Dev | Terminal | Imports the sheet | Checks every row for emails, phone numbers, PAN, account numbers and names from the firm's records | "Imported 52 · 8 need anonymising: rows 4, 9, …" |
| A3 | Dev | The sheet | Replaces real names with the demo firm's names; re-imports | Same check | "Imported 60 · 0 need anonymising" |
| A4 | Dev | Gold set files | For each ticket: writes the scenario on the demo firm and the facts a right answer must contain | — | Item marked "ready" |
| A5 | Dev | Terminal | Scores the Support Assistant on the ready items | Runs each question, scores facts, wrong claims, figures | "Support Assistant: 58 / 100 on 30 items" (baseline) |

### Part B — once per firm (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Arjun | Entity Settings › AI keys | Adds an Anthropic key | Stored encrypted (as today) | Key shown masked |
| B2 | Sam | Admin › Entities › Demo Capital › Jarvis | Front door: **Both**; deep answers a day 20 (default); lookups per deep answer 50 | Checks Jarvis is on | "Saved" |
| B3 | Sam | Same | (If Jarvis is off) | Refuses | "Jarvis must be switched on for this firm first." |
| B4 | — | — | — | Next Jarvis session offers deep answers and the guide search | Panel shows **Ready answers** (empty) |

### Part C — every time

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | Meera | Kotak's commitment page › Alt+J | "Why is Kotak's Q3 management fee different from the others?" | Sorts it: type C; checklist "fee looks wrong"; counts one deep answer | Card "Looking into why…" with an empty progress list |
| C2 | Jarvis | Voice | — | Fast brain states facts only | Hears: "Kotak's Q3 fee is thirty-one point five lakh. I'm checking why — about a minute." |
| C3 | Jarvis | Panel | — | Context pack: the page's commitment, its history, the fee lookup just made | Progress: "Reading this commitment" ✓ |
| C4 | Jarvis | Panel | — | Checklist runs: fee lines, fee rate, side letter, rebuild the entry | Progress: "Checking the fee lines" ✓ · "Reading the side letter" ✓ · "Recomputing the fee" ✓ |
| C5 | Jarvis | Panel | — | Deep check writes the answer; CapHive removes anything technical, checks each figure against its record, drops unsupported points | — |
| C6 | Jarvis | Voice + panel | — (28 s after C1) | Reads the spoken summary word for word; lights each key point as it is spoken | See [What you see](#what-you-see) |
| C7 | Meera | Panel | Clicks **How I know ▾** | Lists what was read, by kind | "Commitment · Fee lines · Side letter · Fee rebuilt" |
| C8 | Meera | Voice | "And Arora's?" | Follow-up goes to the same deep check, with this answer as context | New card |
| C9 | Meera | Panel | Clicks **Pass to CapHive support** | Escalates the question with the answer attached (as the Support Assistant does today) | "Sent to CapHive support." |

**A long one (the 30 s mark passes):**

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C10 | Meera | Voice | "Why did Fund II's IRR drop between March and June?" | Type C, no checklist | Progress card |
| C11 | Jarvis | Voice + panel | — (30 s) | Deep check keeps going in the background | Hears: "This needs longer. I'll keep working and put the answer under Ready answers." |
| C12 | Meera | Any page | Ends the session, carries on working | — | — |
| C13 | Jarvis | Panel badge | — (2 min later) | Answer finished and stored | "1 answer ready" on the Jarvis launcher |
| C14 | Meera | Panel › Ready answers | Opens it | Shows the stored answer; offers ▶ Play | The full deep answer card |

### What you see

Kotak's management fee, Q3 2026 (worked example from the design note §7.4):

- Fund II's fee rate is 2%; Kotak's side letter §4 sets 2.25%.
- Rebuilt: 2.25% × ₹56,00,00,000 committed × 92 days ÷ 365 = ₹31,75,890.41 (₹31.76 lakh).
- Late-close adjustment (Kotak closed 3 days late): −₹25,890.41 (−₹0.26 lakh).
- ₹31,75,890.41 − ₹25,890.41 = ₹31,50,000.00 = the ledger entry, to the rupee.

```
┌ Kotak Family Office · Q3 management fee ──────────────── type C · 28 s ┐
│ ₹31,50,000.00 charged │ 2.25% rate │ ₹56,00,00,000.00 │ −₹25,890.41 adj │
│      ✓ ledger         │ ✓ side letter│ ✓ commitment    │ ✓ fee lines     │
│ ▶ 1  Rate is 2.25%, not the fund's 2%: side letter §4    ← lit while spoken
│   2  Worked out on commitment, not called capital
│   3  3-day late-close adjustment: −₹25,890.41
│   4  Matches the ledger to the rupee
│   2.25% × ₹56 Cr × 92/365 = ₹31,75,890.41 − ₹25,890.41 = ₹31,50,000.00
│ Verdict: Matches — the fee follows Kotak's side letter.
└──────────── Full answer ▾ · How I know ▾ · Pass to CapHive support ┘
🔊 "Kotak pays more because their side letter sets the rate at two and a quarter
    percent, not two. With a small late-close adjustment that comes to thirty-one
    point five lakh, which matches the ledger."
```

A figure that could not be checked:

```
│ ₹31,50,000.00 charged │ ░ 1.98% effective ░ │
│      ✓ ledger         │ ░ not verified   ░  │
```

### What goes wrong

- **The firm has no key for a text model.** Meera asks "why…?". The fast brain states the facts; the card says "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings." Arjun adds a key (B1); the next "why" works.
- **Meera hits the day's deep-answer limit.** The card says "You've reached today's limit of 20 deep answers. Ask again tomorrow." Lookups and how-tos keep working. Sam can raise the firm's allowance (B2).
- **A spoken figure has no matching key figure.** Jarvis says "Here's what I found." and the screen carries the answer (nothing unchecked is spoken).
- **The deep check fails or runs past 5 minutes.** The card says "I couldn't finish looking into this. Please try again, or pass it to CapHive support." with the **Pass to CapHive support** button.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Supply real support tickets | Thimmaiah | Once, then each quarter |
| 2 | Import, anonymise, recreate, score | Dev | Once; score on every change |
| 3 | Add an AI key | Firm admin | Once per firm |
| 4 | Set the front door (Both, later Jarvis) | Sam | Twice per firm |
| 5 | Ask | GP user | Every time |

---

## User Stories

### US-1: Ask why and get the reason

**As a** GP user, **I want** to ask Jarvis why a figure is what it is, **so that** I get the cause without opening another window.

**Acceptance criteria:**
- A "why" or "looks wrong" question starts the deep check without Jarvis asking.
- Jarvis first says the facts it found, with no cause, and that it is checking.
- The deep answer ends with a spoken summary read word for word, 3–4 key points and up to 5 key figures.

### US-2: Know which figures to trust

**As a** GP user, **I want** every figure in a deep answer to show where it came from, **so that** I know what was checked.

**Acceptance criteria:**
- Each key figure names its source (ledger, side letter, commitment, fee lines, rebuilt).
- A figure CapHive could not find in that source is greyed with "not verified".
- No unverified figure is spoken.

### US-3: How-to by voice

**As a** GP user, **I want** "how do I…" answered from the user guides, **so that** I don't have to search them.

**Acceptance criteria:**
- Steps are spoken briefly; the guide section is shown with a link to the guide.
- When no guide matches, Jarvis says so and offers to pass the question to CapHive support.

### US-4: See progress

**As a** GP user, **I want** to see what the deep check is doing, **so that** a minute's wait doesn't feel broken.

**Acceptance criteria:**
- Steps appear in order, each ticked when done, in plain words (never file or table names).

### US-5: Don't hold me on a long answer

**As a** GP user, **I want** long answers to wait for me, **so that** I can carry on.

**Acceptance criteria:**
- After 30 s Jarvis says it will keep working; the answer appears under **Ready answers** when done.
- The panel's launcher shows "N answers ready"; opening one marks it read.

### US-6: Common "why" questions are always checked the same way

**As** CapHive support, **I want** the three most common "why" questions to follow fixed checks, **so that** answers are consistent.

**Acceptance criteria:**
- Notice not received, remittance status or amount, fee or entry looks wrong: each has a checklist.
- The verdict is one of the checklist's answers and names the check that decided it.

### US-7: Type instead of talk

**As a** GP user at a firm switched to "Jarvis", **I want** the assistant icon to open Jarvis with a text box, **so that** I have one assistant.

**Acceptance criteria:**
- Same answers as voice; questions up to 2,000 characters.
- Earlier Support Assistant conversations stay readable and downloadable.
- Works without a Gemini key when CapHive has switched voice off for the firm.

### US-8: Prove it's better

**As** the product owner, **I want** a scored set of real support questions, **so that** I can see Jarvis beat today's Support Assistant before switching firms.

**Acceptance criteria:**
- Tickets are imported only once anonymised.
- One command scores both assistants on the same items and prints both totals.

### US-9: Firm limits

**As** CapHive support, **I want** to set each firm's deep-answer allowance, **so that** higher-paying clients get more and our servers stay safe.

**Acceptance criteria:**
- Deep answers a day per user, lookups per deep answer, and Support Assistant questions a day are per-firm settings with defaults and ceilings.

---

## UI Behavior

### Jarvis panel — deep answer card

```
┌ Jarvis ───────────────────────────────── ● Listening   Ready answers (1) ┐
│ You: "Why is Kotak's Q3 management fee different from the others?"       │
│ ┌ Looking into why… ──────────────────────────────────── 0:12 ┐          │
│ │ ✓ Reading this commitment                                    │          │
│ │ ✓ Checking the fee lines                                     │          │
│ │ … Reading the side letter                                    │          │
│ └──────────────────────────────────────────────────────────────┘          │
│ [ Type a question…                                       ]  🔊 Speak ◉   │
└──────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- The progress card appears as soon as the question is sorted as type C; steps arrive live.
- When the answer lands, the progress card is replaced by the deep answer card ([What you see](#what-you-see)).
- Key points light one at a time while the summary is spoken; with **Speak answers** off, nothing is spoken and all points are shown unlit.
- **Dig deeper** appears under any type A or B answer; clicking it sends that question to the deep check.
- **Full answer ▾** opens Summary, Verdict, Checks, What to do and Details (the Support Assistant's layout).
- **How I know ▾** lists what was read under fixed labels (never files or tables).

### Jarvis panel — how-to answer

```
│ You: "How do I reissue a call notice?"                                   │
│ ┌ From the user guide: Capital Calls › Resending notices ──────────────┐ │
│ │ 1. Open Capital Calls › Call 4 › Remittances                         │ │
│ │ 2. Select the investors › Actions › Send Notification                │ │
│ │ 3. Confirm                                                            │ │
│ │                                        Open the guide ›              │ │
│ └──────────────────────────────────────────────────────────────────────┘ │
```

### Jarvis panel — Ready answers

```
┌ Ready answers ──────────────────────────────────────────────────────────┐
│ ● Why did Fund II's IRR drop between March and June?   18/12/2026 10:42 │
│   Why is Arora's Call 4 remittance still Pending?       18/12/2026 09:15 │
└─────────────────────────────────────────────────────── No answers waiting ┘
```

- ● marks unread. Opening one shows its card and marks it read. Kept 7 days, then removed from the list (the record stays for the audit).

### Admin › Entities › (firm) › Jarvis

```
┌ Jarvis ───────────────────────────────────────────────────────────────────┐
│ Front door              ( ) Support Assistant  (•) Both  ( ) Jarvis   ⓘ  │
│ Voice answers           [■■■□] on                                     ⓘ  │
│ Deep answers a day (per user)        [ 20 ]   default 20, at most 200  ⓘ │
│ Lookups per deep answer              [ 50 ]   default 50, 10 – 100     ⓘ │
│ Support Assistant questions a day    [ 50 ]   default 50, at most 500  ⓘ │
│ Deep answer model      [ Strongest available ▾ ]                       ⓘ  │
│                                                              [ Save ]     │
└───────────────────────────────────────────────────────────────────────────┘
```

- Only CapHive super admins see this tab (as Phase 0's allowances).
- "Deep answer model" lists only models the firm has a key for; "Strongest available" picks Claude Opus 5.5, then GPT-5.5, then Gemini 4 Carbon.

### Support Assistant launcher (front door = Jarvis)

- The same icon, same place. It opens the Jarvis panel in typed mode with the text box focused.
- A link "Earlier conversations" opens the user's Support Assistant transcripts (read-only, PDF download kept).

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Promoting verified deep answers into user-guide FAQs | Later, gated on the gold set (design note §7.6 rank 6) |
| A code knowledge graph | Later, gated on the gold set (§7.6) |
| Explaining by comparison with a typical record | Later, gated on the gold set (§7.3 #5) |
| Pushing ready answers as event briefings on arrival | Phase 3 (§4.1) |
| Precomputed "whys" overnight | Phase 3 |
| Removing the Support Assistant window and code | A later change, after every firm is on "Jarvis" |
| WhatsApp questions | Unchanged — the Support Assistant |
| Sending, approving or changing anything | Outbox (Phase 2a) |
| The LP portal | Out of scope for Jarvis |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Typed question | 1–2,000 characters; "Question is too long (2,000 characters at most)" | — |
| Front door | Support Assistant / Both / Jarvis; Both or Jarvis need Jarvis on: "Jarvis must be switched on for this firm first." | Support Assistant |
| Voice answers | On / off; off needs front door Both or Jarvis | On |
| Deep answers a day (per user) | Whole number 1–200; blank = default | 20 |
| Lookups per deep answer | Whole number 10–100; blank = default | 50 |
| Support Assistant questions a day | Whole number 1–500; blank = default | 50 |
| Deep answer model | A model the firm has a key for, or "Strongest available"; "The firm has no key for that model." | Strongest available |
| Gold ticket row | Question present; no email, phone, PAN, account number or known record name; "Row 4: anonymise before importing (email, name)" | — |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Type C question | Facts spoken, no cause; "Looking into why…" card |
| Deep answer within 30 s | Spoken summary read word for word; key points lit in turn; key figures with ✓ |
| Deep answer not done at 30 s | Spoken: "This needs longer. I'll keep working and put the answer under Ready answers." |
| Deep answer finishes later | "1 answer ready" on the launcher; card under Ready answers |
| Key figure not found in its source | Greyed, "not verified"; never in the spoken summary |
| Spoken summary names a figure that isn't a key figure | Spoken: "Here's what I found." |
| Key point with no evidence | Moved under "Could not check" in the full answer |
| Second "why" while one is running | "I'm still working on your last 'why' question — I'll tell you when it's ready." |
| Deep-answer limit reached | "You've reached today's limit of 20 deep answers. Ask again tomorrow." |
| Support Assistant question limit reached (shared) | "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." |
| No key for a text model | "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings." |
| Deep check fails or passes 5 minutes | "I couldn't finish looking into this. Please try again, or pass it to CapHive support." |
| Access question, either brain | "You don't have access to this, or it isn't available to you. Please contact support if you think you should." |
| How-to with no matching guide | "I couldn't find that in the user guides." + **Pass to CapHive support** |
| Ready answers empty | "No answers waiting." |
| Front door = Jarvis, assistant icon | Jarvis panel, typed mode |
| Front door = Both | Assistant icon opens the Support Assistant; Jarvis panel offers deep answers too |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Who decides how deep to go? | CapHive, from the question's wording (and a small classifier when unsure) — never the voice model, never by asking |
| 2 | Which model digs? | The strongest the firm has a key for: Claude Opus 5.5, then GPT-5.5, then Gemini 4 Carbon; CapHive may pin one per firm |
| 3 | Who writes the spoken part? | The deep check; Jarvis reads it word for word |
| 4 | How are figures trusted? | Each key figure cites the lookup it came from; CapHive checks the value is in that lookup's result |
| 5 | What happens after 30 s? | The check carries on up to 5 minutes; the answer waits under Ready answers |
| 6 | Which checklists first? | Notice not received; remittance status or amount; fee or entry looks wrong |
| 7 | What about the Support Assistant window? | Per-firm front door: Support Assistant → Both → Jarvis; nothing is removed in this change |
| 8 | Does a deep answer count against the Support Assistant's daily questions? | Yes, one shared count, plus its own deep-answer limit |
| 9 | What's built first? | The gold question set and its scorer |
| 10 | Text box length | 2,000 characters everywhere (was 500 in the console) |

---

## Capabilities

### New Capabilities

- `ai/jarvis-slow-brain`: question-type routing, guide answers, deep answers on the Support Assistant engine (context pack, checklists, rebuilt figures, evidence-bound key points, verified key figures, spoken summary), quick dig and ready answers, typed mode and the per-firm front door, per-firm deep-answer limits, and the gold question set.

### Modified Capabilities

- None at spec level. `ai/jarvis-voice` and the Support Assistant's capability are not yet archived; this change adds a separate capability and lists the console text-box change (500 → 2,000) as a design note ([design.md › D49](design.md#d49-one-text-box-limit-2000)).

---

## Impact

- **Jarvis panel** (dashboard card and Alt+J floating panel): progress card, deep answer card, Ready answers, Dig deeper.
- **Support Assistant**: its engine runs deep answers; its window's launcher follows the firm's front door; its daily limit becomes per firm.
- **Admin › Entities › Jarvis** tab: front door, voice answers, three allowances, model.
- **AI lookups over MCP**: two new read-only checks (rebuild a ledger entry, explain a commitment balance), also available to Claude.ai and the Support Assistant.
- **AI model list**: Claude Opus 5.5, Sonnet 5.5 and Haiku 5.5 added to the models firms can pick.
- **User guides**: the Jarvis guide gains deep answers, how-tos, Ready answers and typed mode.

---

## Benefits

1. One assistant for "what", "how" and "why".
2. "Why" answers start at once, without a question back.
3. A short spoken answer with the proof on screen.
4. No unchecked figure is presented as checked.
5. The commonest support questions are always checked the same way.
6. Measured: the switch happens only when the score beats today's Support Assistant.

---

## FAQ

| Question | Answer |
|---|---|
| Who can use deep answers? | GP users at firms with Jarvis and the Support Assistant switched on, same roles as today; never "Login as" |
| Who pays for the AI? | The firm, on its own keys, as for the Support Assistant; CapHive's own keys are never used |
| Roughly what does one deep answer cost the firm? | About $0.50–$1.50 on Claude Opus 5.5 (an estimate; the score run measures it) — [design.md › Cost](design.md#cost-and-limits-per-firm) |
| Does Jarvis's voice model see the code? | No. Only the deep check reads it, and its text is filtered before anything is shown or spoken |
| What happens to existing Support Assistant conversations? | Kept, readable and downloadable; follow-ups in Jarvis continue the same history |
| Does WhatsApp change? | No |
| What do you need from us? | Real support tickets, anonymised — [design.md › Inputs needed from the owner](design.md#inputs-needed-from-the-owner) |
| When does a firm switch to Jarvis? | When the gold score beats the Support Assistant and the firm has run on "Both" for at least 4 weeks |
| Is anything switched on at release? | No. Every firm stays on "Support Assistant" until CapHive changes it |
| Are deep answers spoken in a shared room? | Only with **Speak answers** on; turn it off and the screen carries everything |

---

## Design Principle for the Next Phase

- **Reuse the Support Assistant engine, don't fork it.** Its job, chat provider, guards, read log and answer filter run deep answers; Jarvis adds a front (routing, context pack) and a back (answer checks, delivery).
- **Risk: the router.** Keep it rules-first and measurable on the gold set; a classifier call only where rules are unsure.
- **Risk: figure verification.** Store only the cited values, keyed to the lookup that returned them — never whole results (large-table rules).
- **Risk: two windows during coexistence.** One conversation store (the Support Assistant's) for both, so "Both" never splits history.
- **Risk: checklists becoming a rules engine.** Three checklists as data (an ordered list of lookups and allowed verdicts); no conditions language.
