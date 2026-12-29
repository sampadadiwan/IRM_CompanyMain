# Jarvis Wow (Phase 3) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/jarvis-voice/spec.md) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Builds on:** [add-jarvis-voice-spike design](../add-jarvis-voice-spike/design.md) (D1–D9, built) and [add-jarvis-console design](../add-jarvis-console/design.md) (D10–D24: result cache, screen builders, Jarvis read tools, house rules, being built). Decision numbers continue after the planned Phase 2 changes (D25–D51): this change uses **D60–D74**, risks **R30–R37**.
> **Background:** [docs/modules/ai/jarvis/jarvis_voice_design.md](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.3, §2.5, §4.1, §5 row 3, §6, §8.

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Real class, table and path names live in the diagrams and tables.

> **Kept proportionate (owner, 18/12/2026):** four bigger pieces get cards (briefings, IC deck, stage, ghost navigation); the speech-timed chart is one decision and a few rules inside the panel card.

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
  - [① Briefing sweep and ② briefing events](#①-briefing-sweep-and-②-briefing-events)
  - [③ Briefing inbox](#③-briefing-inbox)
  - [④ Panel](#④-panel)
  - [⑤ Lookup runner and screen tools](#⑤-lookup-runner-and-screen-tools)
  - [⑥ Result cache](#⑥-result-cache)
  - [⑦ IC deck](#⑦-ic-deck)
  - [⑧ Stage gate](#⑧-stage-gate)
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

- A **scheduled sweep** notes material events as bare references; an **inbox** turns them into a briefing card **as the user** when they open Jarvis, read through a new Jarvis read tool (console D15 pattern). No hooks in business models, no push audio.
- Three new **screen-side tools** on the Phase 0/1 lookup runner — `build_deck`, `navigate_to`, `highlight` — all following the Jarvis rule: **the model names things; Rails supplies figures, addresses and keys** from server state (result cache, route helpers, allowlists).
- Two thin views: a **deck page** that snapshots Phase 1 screen-builder output and exports with the app's existing PowerPoint builder, and a **stage page** that is the same panel in a full-screen mode behind a CapHive switch.

### The idea in one picture

```mermaid
flowchart LR
    W["① Briefing sweep<br/>every 15 min,<br/>notes what happened"]
    E["② Briefing events<br/>references only,<br/>7 days"]
    I["③ Briefing inbox<br/>as the user,<br/>figures read now"]
    P["④ Panel<br/>card, chart reveal,<br/>stays across pages"]
    R["⑤ Lookup runner<br/>brief, deck,<br/>open, ring"]
    C["⑥ Result cache<br/>this sitting's<br/>rows"]
    D["⑦ IC deck<br/>snapshot,<br/>review, export"]
    S["⑧ Stage gate<br/>allowed firms,<br/>full screen"]
    W -- "new events" --> E
    E -- "unheard, firm" --> I
    I -- "card, items" --> P
    P -- "tool calls" --> R
    R -- "reads rows" --> C
    R -- "builds" --> D
    R -- "path, key" --> P
    S -- "stage mode" --> P
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph FIRM["Per firm"]
        SW["Briefing switches<br/>+ large amount"]
        ST["Allowed on stage"]
    end
    subgraph BG["Background"]
        SWP["Sweep"] --> EV["Briefing event"]
    end
    subgraph USER["Per user"]
        HM["Heard marker"]
    end
    subgraph SIT["One session"]
        SF["Surface<br/>inline · floating · stage"]
        CE["Cache entry"] --> DK["Deck snapshot"]
        CE --> NAV["navigate_to id"]
        HK["Highlight key"]
    end
    SW --> SWP
    EV --> BRF["Briefing<br/>built as the user"]
    HM --> BRF
    BRF --> SIT
    ST --> SF
```

- The firm decides **what** is noticed and **whether** it may go on stage.
- The background only writes references; everything a user sees is rebuilt as that user.
- A session's surface and cache decide which tools work and which ids they may touch.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Briefing kind | One of four event types the sweep knows | `call_overdue` | Constant `JarvisBriefingKinds::ALL` |
| Briefing switches | Kinds the firm switched on + large-payment amount | overdue, KYC, payment ≥ ₹1,00,00,000 | `jarvis_house_rules.briefing_kinds`, `briefing_large_amount` |
| Sweep | 15-minute job that finds new events per enabled firm | 00:15 run | `jarvis_house_rules.briefing_swept_at` (cursor) |
| Briefing event | A reference to something that happened, no figures | call_overdue · CapitalCall 412 · 18/12 00:00 | `jarvis_briefing_events` |
| Dedupe key | What makes an event "the same" | `call_overdue:412` | `jarvis_briefing_events.dedupe_key` |
| Heard marker | Newest event time a user heard or dismissed | 17/12/2026 18:05 | `jarvis_sessions.briefed_through` (max per user) |
| Briefing | The user's unheard events, filtered by access, figures read now | "2 things since…" | Not stored (cache entry while the session lives) |
| Surface | Where the session was started | `floating` | `jarvis_sessions.surface` |
| Deck | Up to 3 slides copied from cache entries | "Fund II IC notes" | `jarvis_decks` |
| Slide | One table, comparison, chart or tile set with its header | Late on Call 4 | `jarvis_decks.slides` (JSON) |
| Reviewed | Owner confirmed the deck; downloads unlock | reviewed_at 10:41 | `jarvis_decks.status`, `reviewed_at` |
| Navigable type | Record kinds `navigate_to` accepts | capital_call | `JarvisNavigation::TYPES` |
| Highlight key | A named part of a page type | `call-outstanding` | `config/jarvis_highlights.yml` + `data-jarvis-key` |
| Allowed on stage | CapHive's per-firm switch for stage mode | Demo Capital: true | `entity_settings.jarvis_stage_allowed` |
| Resume offer | Button after a full reload, 2 min, reuses the session | "Resume Jarvis" | `sessionStorage` (session id, handle, time) |

#### Briefing events — noticed in the background, read as the user

- **What:** the sweep writes one row per new event; the inbox later decides, per user, what they may hear and reads the figures at that moment.
- **Why:** events happen when nobody is signed in; Pundit needs a user, and figures change between noticing and hearing (Anil pays at 08:12 after the 00:15 overdue note).

| Kind | Found by | Dedupe key | Example |
|---|---|---|---|
| `call_overdue` | `CapitalCall` due in [today − 7 d, today), collected < called | `call_overdue:<call id>` | Call 4 due 17/12 |
| `kyc_expired` | `InvestorKyc.expiry_date` in [today − 7 d, today) | `kyc_expired:<kyc id>:<expiry>` | Bhavna Shah KYC |
| `payment_large` | `CapitalRemittancePayment` created after the cursor, `amount_cents ≥ large × 100`, `payment_date ≥ created_at.to_date − 2` | `payment_large:<payment id>` | Anil ₹1,10,00,000 |
| `documents_added` | `Document` created after the cursor, owner type in the four allowed, not `template`, no `from_template_id` | `documents_added:<owner type>:<owner id>:<yyyymmddhh>` | 9 on Fund II, 10:00 |

**What it does NOT cover:** sound, emails or bell alerts; drafts (outbox) and ready deep answers (slow brain) — both are later inbox kinds, not sweep kinds.

```mermaid
sequenceDiagram
    participant J as JarvisBriefingSweepJob
    participant EV as jarvis_briefing_events
    actor M as Meera
    participant IN as JarvisBriefingInbox
    J->>EV: 00:15 call_overdue Call 4
    J->>EV: 08:15 payment_large Anil
    M->>IN: 08:30 opens panel
    IN->>IN: since = max(heard, now − 7 d)
    IN->>IN: policy_scope as Meera, figures now
    IN-->>M: card: 2 things
    M->>IN: Brief me → heard = 08:12
```

**Rules**
- An event is written once (unique `entity_id, dedupe_key`); a re-run inserts nothing.
- The sweep never writes figures or names; the inbox never trusts the event beyond its reference.
- Switching a kind off hides its stored events at once (filtered at read time); switching it on never back-fills beyond the 7-day window.
- Hearing (via `read_briefing`) or **Dismiss** moves the user's heard marker to the newest event shown; nothing is per-event per-user.

#### Ghost navigation — allowlists on the server

- **What:** `navigate_to(record_type, id)` returns a path the browser Turbo-visits; `highlight(key)` returns a key the browser looks up as `[data-jarvis-key="…"]`.
- **Why:** the model may be steered by injected text (R7); it must never pick a URL or a CSS selector.
- **Rules:** type in `JarvisNavigation::TYPES`; id present in one of this session's cache entries; `policy(record).show?` as the user; path from route helpers; key in the YAML list for the session's current page type; floating surface only.
- **Not covered:** index pages, settings, anything not in the six types; clicking or typing on the user's behalf.

### Walkthrough: one example, start to finish

Demo Capital, 18/12/2026. Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not yet.

```mermaid
timeline
    title Meera's morning
    00h15 : sweep notes Call 4 overdue
    08h15 : sweep notes Anil's ₹1.10 Cr
    08h30 : Meera opens Jarvis : card, silent
    08h31 : Brief me
    10h02 : three questions, charts reveal
    10h40 : three slides, review, download
    10h45 : open Call 4, ring outstanding
```

**Phase A — noticing**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 00:15 | Call 4 is a day past due with ₹4.20 Cr outstanding | the sweep (①) writes a `call_overdue` row to briefing events (②) | Notice&nbsp;events&nbsp;●<br>Brief&nbsp;Meera&nbsp;○ |
| 2 | 00:30 | Sweep runs again | the sweep (①) inserts the same dedupe key; ignored | Same as row 1 |
| 3 | 08:12 | Anil pays ₹1,10,00,000; Gita ₹10,00,000 | nothing yet | Same as row 1 |
| 4 | 08:15 | Sweep | the sweep (①) writes `payment_large` for Anil; Gita is below ₹1 Cr | **Notice&nbsp;events&nbsp;✓**<br>Brief&nbsp;Meera&nbsp;● |

**Phase B — briefing**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 5 | 08:30 | Meera presses Alt+J | the panel (④) asks the inbox (③); 2 events after her marker 17/12 18:05, both visible to her; outstanding now ₹3,00,00,000 | Card shown, silent |
| 6 | 08:31 | She presses **Brief me** | the panel (④) starts the session and sends "brief me"; the runner (⑤) runs `read_briefing`, caches it (⑥), sets `briefed_through` 08:12 | **Brief&nbsp;Meera&nbsp;✓** |
| 7 | 08:31 | Fund IX Call 1 is also overdue | the inbox (③) drops it: not in Meera's `policy_scope` | Not listed |

**Phase C — slides and navigation**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 8 | 10:02 | Three answers; the bar chart grows as Jarvis names calls | the runner (⑤) builds screens from the cache (⑥); the panel (④) reveals points on transcript matches | fc_1, fc_2, fc_3 cached |
| 9 | 10:40 | "Three slides for IC" | the runner (⑤) runs `build_deck`; the IC deck (⑦) snapshots fc_1–fc_3 | Build&nbsp;deck&nbsp;✓<br>**Review&nbsp;deck&nbsp;●** |
| 10 | 10:41 | Meera retitles slide 2, marks reviewed, downloads | the IC deck (⑦) saves title, status `reviewed`; the page exports | **Review&nbsp;deck&nbsp;✓** |
| 11 | 10:43 | She edits a title again (mistake) | the IC deck (⑦) returns to `draft` | Review&nbsp;deck&nbsp;● |
| 12 | 10:45 | "Open Call 4" | the runner (⑤) finds Call 4's id in fc_1, `show?` true, returns the path; the panel (④) stays mounted across the Turbo visit | Call 4 page, same session |
| 13 | 10:45 | "Open Call 9" (never looked up) | the runner (⑤) refuses: id not in the cache (⑥) | Nothing opens |
| 14 | 10:46 | "Show the outstanding" | the runner (⑤) checks `call-outstanding` for page type CapitalCall | Ring for 4 s |

```
┌ Jarvis ──────────────────────────────── ● Listening ── [End] ┐
│ ┌ 2 things since 17/12/2026 18:05 ────────────────────────┐ │
│ │ ⚠ Call 4 · Fund II overdue · ₹3.00 Cr owed by 6          │ │
│ │ ₹ Anil Kulkarni paid ₹1,10,00,000 · 08:12                │ │
│ │                              [Dismiss]  [▶ Brief me]     │ │
│ └──────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────┘
```

- ₹4,20,00,000 − ₹1,10,00,000 − ₹10,00,000 = ₹3,00,00,000 (read at 08:30, not stored at 00:15).

**What to notice**
- The background never decides who may hear what; the inbox does, as the user, at read time.
- Every figure (card, slide, chart) traces to a query made for this user; none comes from the model.
- Navigation and highlighting only accept things the server can look up in its own lists and cache.
- Undo is cheap: Dismiss, back to Draft, nothing sent anywhere.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Sweep, not hooks | One scheduled job notices events; business models are untouched | [①](#①-briefing-sweep-and-②-briefing-events) |
| 2 | References now, figures later | Events hold ids; the inbox reads figures as the user | [③](#③-briefing-inbox) |
| 3 | Snapshot slides | A deck copies Phase 1 builder output once; no re-query, no model figures | [⑦](#⑦-ic-deck) |
| 4 | Server lists for the browser | Paths from route helpers, keys from YAML, ids from the cache | [⑤](#⑤-lookup-runner-and-screen-tools) |
| 5 | One panel that survives Turbo | `data-turbo-permanent` + deferred teardown | [④](#④-panel) |
| 6 | Stage is a gated mode, not a product | Same panel, a firm switch, a label | [⑧](#⑧-stage-gate) |

**FAQ**

| Question | Answer |
|---|---|
| Why not speak the briefing as soon as the page loads? | Browsers block audio without a gesture, and uninvited audio in an office is unwelcome. Stage mode reads it at Start because Start is the gesture. |
| Why not write one row per user per event? | Fan-out at write time needs Pundit per user per event in the background. One per-user marker and a read-time filter is cheaper and always current. |
| Could a stale event mislead? | The figures are read at briefing time; a deleted record or a kind switched off is dropped. |
| Is ghost navigation safe against injection? | The model can only pick among ids it already received for this user and keys on a server list; the server builds the URL. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    W["① JarvisBriefingSweepJob<br/>JarvisBriefingSweep<br/><i>finds new events per firm</i>"]:::new
    E["② JarvisBriefingEvent<br/>jarvis_briefing_events<br/><i>one reference per event</i>"]:::new
    I["③ JarvisBriefingInbox<br/>JarvisBriefingsController<br/><i>unheard events as the user</i>"]:::new
    P["④ jarvis_controller.js<br/>jarvis/_panel, _briefing_card<br/><i>card, reveal, carry-over</i>"]:::mod
    R["⑤ JarvisToolRunner<br/>JarvisNavigation, JarvisHighlights<br/><i>runs Jarvis tools as the user</i>"]:::mod
    C["⑥ JarvisResultCache<br/><i>this session's rows</i>"]:::reuse
    D["⑦ JarvisDeck, JarvisDeckBuilder<br/>JarvisDecksController<br/><i>snapshot, review, export</i>"]:::new
    S["⑧ JarvisStageController<br/>entity_settings.jarvis_stage_allowed<br/><i>gate and full screen</i>"]:::new
    W -- "insert_all<br/>dedupe_key" --> E
    E -- "since marker,<br/>kinds on" --> I
    I -- "card html,<br/>items" --> P
    P -- "POST<br/>tool_calls" --> R
    R -- "fetch<br/>call_ref" --> C
    R -- "JarvisDeckBuilder<br/>.call" --> D
    R -- "navigate path,<br/>highlight key" --> P
    S -- "surface:<br/>stage" --> P
    click W "#①-briefing-sweep-and-②-briefing-events" "Open card ①②"
    click E "#①-briefing-sweep-and-②-briefing-events" "Open card ①②"
    click I "#③-briefing-inbox" "Open card ③"
    click P "#④-panel" "Open card ④"
    click R "#⑤-lookup-runner-and-screen-tools" "Open card ⑤"
    click C "#⑥-result-cache" "Open card ⑥"
    click D "#⑦-ic-deck" "Open card ⑦"
    click S "#⑧-stage-gate" "Open card ⑧"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Briefing sweep | `JarvisBriefingSweepJob`, `JarvisBriefingSweep`, `JarvisBriefingKinds` | Finds new events for each enabled firm | Every 15 min (schedule.rb) | Which records qualify; cursor | [card ①② →](#①-briefing-sweep-and-②-briefing-events) |
| ② | Briefing events | `JarvisBriefingEvent` | Stores references 7 days | Written by ①, read by ③, pruned by `JarvisRetentionJob` | Uniqueness | [card ①② →](#①-briefing-sweep-and-②-briefing-events) |
| ③ | Briefing inbox | `JarvisBriefingInbox`, `JarvisBriefingsController#show/#dismiss`, `read_briefing` | Builds the user's briefing | Panel open; tool call | What this user may hear; the figures | [card ③ →](#③-briefing-inbox) |
| ④ | Panel | `jarvis_controller.js`, `jarvis/_panel`, `_briefing_card`, `custom/jarvis.scss` | Card, Brief me, chart reveal, navigation, carry-over, stage layout | Browser | When to tear down; which point to reveal | [card ④ →](#④-panel) |
| ⑤ | Lookup runner and screen tools | `JarvisToolRunner`, `JarvisToolDeclarations`, `JarvisNavigation`, `JarvisHighlights`, `jarvis_tools.yml` | Runs `read_briefing`, `build_deck`, `navigate_to`, `highlight`, `current_page` | Per tool call | Allowed? which id, path, key | [card ⑤ →](#⑤-lookup-runner-and-screen-tools) |
| ⑥ | Result cache | `JarvisResultCache` (console D12) | Holds rows the deck and navigation read | Session lifetime | — | [card ⑥ →](#⑥-result-cache) |
| ⑦ | IC deck | `JarvisDeck`, `JarvisDeckBuilder`, `JarvisDecksController`, `jarvis_decks/show`, `ppt_export_controller.js` (reused) | Snapshot, edit titles, review, export | Tool call; page | Slide content; status | [card ⑦ →](#⑦-ic-deck) |
| ⑧ | Stage gate | `JarvisStageController#show`, `JarvisSessionPolicy#stage?`, `entity_settings.jarvis_stage_allowed`, `Admin::EntitiesController` | Gate and full-screen page | Page load; session create | Which firms may go on stage | [card ⑧ →](#⑧-stage-gate) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant P as ④ jarvis_controller
    participant BC as ③ JarvisBriefingsController
    participant G as Gemini Live
    participant TC as JarvisToolCallsController
    participant R as ⑤ JarvisToolRunner
    participant C as ⑥ JarvisResultCache
    participant D as ⑦ JarvisDeckBuilder
    M->>P: Alt+J
    P->>BC: GET /jarvis_briefing
    BC-->>P: card html (2 items)
    M->>P: Brief me
    P->>G: text "brief me"
    G->>P: toolCall read_briefing
    P->>TC: POST tool_calls
    TC->>R: read_briefing
    R->>C: store briefing rows
    R-->>P: for_model, screen_html
    P->>G: toolResponse
    G-->>M: spoken briefing
    M->>G: "three slides for IC"
    G->>P: toolCall build_deck
    P->>TC: POST tool_calls
    TC->>R: build_deck
    R->>C: fetch fc_1..fc_3
    R->>D: call(session, slides)
    D-->>R: deck id
    R-->>P: deck link
    M->>G: "open Call 4"
    G->>P: toolCall navigate_to
    P->>TC: POST tool_calls
    TC->>R: navigate_to
    R-->>P: navigate path
    P->>P: Turbo.visit, panel kept
```

### Lifecycles

```mermaid
stateDiagram-v2
    [*] --> draft: build_deck
    draft --> reviewed: Mark reviewed
    reviewed --> draft: title edited
    draft --> [*]: deleted or retention
    reviewed --> [*]: deleted or retention
```

- **Deck status:** stored (`jarvis_decks.status`); transitions only in `JarvisDeck#review!` and `#retitle!`, audited.
- **Briefing event:** no status; exists 7 days. "Heard" is derived per user from `max(jarvis_sessions.briefed_through)`.
- **Session surface:** stored once at create (`inline`, `floating`, `stage`); never changes.

### What users see

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Jarvis panel | Answers only | Briefing card, Brief me / Dismiss, deck-ready link, Resume offer, chart reveal | Jarvis users |
| Jarvis house rules | Phase 1 form | + Briefings section | Firm admins |
| `/jarvis_decks/:id` | — | Deck page | The deck's owner |
| `/jarvis/stage` | — | Full-screen Jarvis | Users of allowed firms |
| Admin › Entities › Jarvis allowances | Limits | + Allowed on stage | CapHive super admins |

The main everyday journey is the walkthrough above (card → Brief me → slides → open). Deck and stage journeys are in cards ⑦ and ⑧.

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Briefing card (panel) | panel card | Phase 1 `_kpi_tiles` card + `security_events/_grid_stats` badge | — | — | inserted as `screen_html` slot `briefing`; Dismiss = fetch, card removed | — | — | Brief me · Dismiss | line links; empty = no card | panel width |
| House rules › Briefings | form section | Phase 1 `jarvis_house_rules/edit` (FormCard) | Settings › Jarvis house rules | — | full submit (unchanged) | — | — | Save · Cancel | ⓘ per switch; amount tooltip | FormCard |
| Deck page | show | `capital_calls/show` + `_show` (container-fluid mw-100, `card shadow-sm border-0` per slide) | Jarvis › IC deck › title | — | title edit = Turbo frame per slide; review = stream replacing header + buttons | — | — | Mark reviewed · Download PowerPoint · Print / PDF · Actions ▾ Delete | ⓘ "Built by Jarvis from this sitting's answers…"; review confirmation = Immediate Actions modal (`users/api_tokens/_revoke_modal` style) mounted in `<body>` | mw-100 |
| Stage | full-screen page | `jarvis/_panel` in modernize layout, `.jarvis-stage` modifier | none (hidden) | — | none | — | — | Start · End · Exit stage · ⛶ | demo-firm label; refusal page = app's standard alert card | 100vw |

- Deck title edits answer `format.turbo_stream` (replace the slide frame and the header status); Delete redirects to the dashboard (whole page changes).
- No new colours or fonts: stage enlarges captions with theme variables (`custom/jarvis.scss`) (reuse the app's styles).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D60 | Events found by a 15-minute sweep, not model callbacks | No load on imports; business models untouched |
| D61 | Events store references only; figures read as the user at briefing time | Pundit needs a user; figures change |
| D62 | "Heard" is one marker per user on `jarvis_sessions` | No fan-out table |
| D63 | No push: card + Brief me; stage briefs at Start | Autoplay rules; courtesy |
| D64 | Switches live on `JarvisHouseRule` | Firm admin's existing form and history |
| D65 | `read_briefing` is a Jarvis read tool | Counted, cached, recorded like console D15 |
| D66 | Chart reveal in the browser, driven by the output transcript | No timing data from Gemini; small |
| D67 | Decks snapshot Phase 1 builder output into one JSON column | Figures fixed, no re-query, no model figures |
| D68 | PowerPoint via the existing `ppt_export_controller`; PDF via print | Reuse, no new gem |
| D69 | Review gate unlocks downloads in the UI; status audited | Honest nudge, not a security boundary |
| D70 | Stage needs `entity_settings.jarvis_stage_allowed` (super admin) | Real client data never on stage by accident |
| D71 | `navigate_to`: six types, ids from this session's cache, `show?`, route helpers | Model can't pick URLs |
| D72 | `highlight`: per-page key list in YAML, `data-jarvis-key` in markup | Model can't pick selectors |
| D73 | Carry-over by `data-turbo-permanent` + deferred teardown; full reload → click to resume | Keeps the socket without a new host |
| D74 | Session `surface` decides which of these tools are declared | Fewer tools per session; stage safe |

#### D60. Sweep, not callbacks

- **Problem:** "a large payment arrives" could be an `after_commit` on `CapitalRemittancePayment`; an import of 5,000 payments would then run 5,000 extra checks inside the import.
- **Decision:** `JarvisBriefingSweepJob` every 15 minutes loops over firms with Jarvis on and at least one kind on, and calls `JarvisBriefingSweep.call(entity)` with a cursor (`briefing_swept_at`); each kind is one bounded query; `insert_all` with a unique `(entity_id, dedupe_key)`.
- **Why:**
  - Zero change to payment, call, KYC and document models (no Packwerk edges from core into ai).
  - Two kinds (overdue, expired) are time-based and need a schedule anyway.
  - Idempotent by construction: re-runs and overlaps insert nothing.
- **Not chosen:** `IntegrationEventObserver`-style hooks (reuses a good pattern but needs a hook per model and runs inside every save; the integrations catalogue is for connectors, D5 there); ActionCable push (D63).
- **Where:** `JarvisBriefingSweepJob`, `JarvisBriefingSweep`, `JarvisBriefingKinds`, `config/schedule.rb`.

#### D61. References now, figures later

- **Problem:** at 00:15 Call 4 owed ₹4.20 Cr; at 08:30 it owes ₹3.00 Cr. And no user is signed in at 00:15 to check access.
- **Decision:** events hold `kind, subject_type, subject_id, fund_id, occurred_at, dedupe_key`; `JarvisBriefingInbox.for(user)` loads subjects through `Pundit.policy_scope(user, Model).where(id: ids)` per kind and reads figures then.
- **Why:** always current; access is the user's own; no PII in the events table.
- **Not chosen:** storing a rendered sentence (stale, PII, built without a user).
- **Where:** `JarvisBriefingEvent`, `JarvisBriefingInbox`.

#### D62. One heard marker per user

- **Problem:** Meera heard the briefing; Arjun didn't.
- **Decision:** `jarvis_sessions.briefed_through` set when `read_briefing` answers or Dismiss is posted; the user's marker is `max(briefed_through)` over their sessions, clamped to now − 7 d.
- **Why:** no new table; retention of sessions already exists.
- **Not chosen:** `jarvis_briefing_reads(user, event)` rows (fan-out; no extra value since events are ordered by time).
- **Where:** `jarvis_sessions`, `JarvisBriefingInbox.since_for(user)`.

#### D63. No push audio

- **Problem:** design note §4.1 said "ActionCable flags pending items; Jarvis speaks after the first click".
- **Decision:** the panel fetches the card when it opens (Alt+J or dashboard card render); speech only after Brief me or "brief me"; stage mode sends "brief me" on Start.
- **Why:** browsers block audio before a gesture anyway; a 15-minute sweep makes a live channel pointless; no per-page cable subscription for every GP.
- **Not chosen:** ActionCable badge on every page (a subscription and a Pundit-filtered count per GP page view, for a briefing that is not urgent).
- **Where:** `jarvis_controller.js`, `JarvisBriefingsController#show`.

#### D64. Switches on the house rules record

- **Problem:** firms decide which kinds they want and what "large" means.
- **Decision:** `jarvis_house_rules.briefing_kinds` (JSON array of kind names, validated against `JarvisBriefingKinds::ALL`), `briefing_large_amount` (decimal, major units, > 0, default 10,000,000); edited in the Phase 1 form; audited by `Trackable`.
- **Why:** same people (firm admins), same page, same history.
- **Not chosen:** `entity_settings` columns (super-admin territory); a new settings table.
- **Where:** `JarvisHouseRule`, `jarvis_house_rules/edit`.

#### D65. `read_briefing` is a Jarvis read tool

- **Problem:** the voice model must read the briefing with the same rules as any lookup.
- **Decision:** listed under `jarvis_tools:` in `jarvis_tools.yml`; runner dispatches to `JarvisBriefingInbox.for(user, limit: 20)`; result cached (so `show_table` can draw it) with `*_spoken` money; sets `briefed_through`.
- **Why:** counted against limits, recorded as a `JarvisLookup`, idempotent by call_ref (console D15).
- **Not chosen:** putting the briefing in the system instruction (stale for a 15-minute session; untrusted names in the instruction).
- **Where:** `JarvisToolRunner`, `JarvisToolDeclarations::READ_BRIEFING`.

#### D66. Chart reveal from the transcript

- **Problem:** the chart should grow as Jarvis speaks; Gemini Live gives no word timings, only incremental output transcription.
- **Decision:** `_answer_chart` adds `data-jarvis-reveal` (the x labels in order, from the server spec). When a chart lands, the panel sets all points after index 0 to hidden (`Chart.getChart(canvas)`, dataset data masked, `update("none")`), then on each `onSpoken` chunk reveals up to the highest x label matched (case-insensitive, whole words, month names and "Call N"); a timer reveals one more point every `6 s / n`; done at 6 s. Reduced motion or Speak answers off → no masking.
- **Why:** pure front end, no server change, no new library; figures are the server's spec untouched.
- **Not chosen:** server-side timing (no word timestamps); asking the model to call "reveal" tools per point (many tool calls, latency).
- **Where:** `jarvis_controller.js#revealChart`, `jarvis/_answer_chart.html.erb`.

#### D67. Deck = snapshot of Phase 1 builders

- **Problem:** the cache expires with the session (≤ 15 min); a deck must outlive it and still never show a model figure.
- **Decision:** `build_deck(slides: [{call_ref, show: table|chart|tiles, args}], caption?)` → `JarvisDeckBuilder` re-runs the same Phase 1 builder (`JarvisAnswerTable`/`JarvisPivot`, `JarvisAnswerChart`, `JarvisKpiTiles`) on the cache entry with the same arguments, and stores their **data** output (rows ≤ 12 per table slide, chart spec, tiles), the header from `JarvisFilterLabel`, the source tool and time, into `jarvis_decks.slides` (≤ 64 KB). The page renders from that JSON.
- **Why:** one source of layout rules (pivot order, totals, caps); figures fixed at build time (E421).
- **Not chosen:** re-running lookups when the page opens (figures move, cost, needs the session); storing HTML (escaping and restyling problems); letting the model write slide text (breaks the figure rule).
- **Where:** `JarvisDeckBuilder`, `JarvisDeck`, `jarvis_decks/show`.

#### D68. Export with what exists

- **Problem:** "PowerPoint and PDF" without a new dependency.
- **Decision:** the deck page renders slides in the markup `ppt_export_controller.js` already reads (heading per slide, tables, `chart-renderer` canvases) and wires its Export action; PDF = browser print with a print stylesheet, one slide per page.
- **Why:** `pptxgenjs` is already pinned and used by the Assistants thread export; the same output style users know.
- **Not chosen:** `PortfolioReportPptService` (raw OOXML tied to portfolio report drafts); a server PDF engine (new moving part, needs our host fetch rules).
- **Where:** `jarvis_decks/show.html.erb`, `ppt_export_controller.js` (reused, possibly a `title` hook — LLD).

#### D69. Review gate in the UI

- **Problem:** "review before sharing" — but a download is the user's own file.
- **Decision:** `status` draft/reviewed; the page enables Download and Print only when reviewed; any title edit returns to draft; review recorded (`reviewed_at`, `reviewed_by_id`, audited).
- **Why:** makes checking the figures a deliberate step; honest that it is not security (the user could screenshot).
- **Not chosen:** blocking print server-side (impossible); a second-person review (overkill for one person's notes).
- **Where:** `JarvisDeck#review!`, `#retitle!`, `JarvisDeckPolicy`.

#### D70. Stage gate

- **Problem:** a presenter must not open a real client's data full-screen in front of a room.
- **Decision:** `entity_settings.jarvis_stage_allowed` (boolean, default false), editable only by CapHive super admins in Admin › Entities (Jarvis allowances block); changing it records `SecurityEvents` kind `jarvis_stage_allowed`; `JarvisDemoSeed` sets it for Demo Capital. `JarvisSessionPolicy#stage?` = `new?` and the flag; stage page and `surface: stage` session create both check it.
- **Why:** same owner and place as the other Jarvis allowances; explicit for any real firm.
- **Not chosen:** a hard-coded firm name; masking names on real firms (leaks via figures and context anyway).
- **Where:** `EntitySetting`, `Admin::EntitiesController`, `JarvisSessionPolicy`, `JarvisStageController`.

#### D71. `navigate_to` built on server lists

- **Problem:** "open Call 4" must not become "open any URL the model was told about in a document".
- **Decision:** `JarvisNavigation::TYPES` maps `fund, capital_call, capital_commitment, capital_distribution, investor, investor_kyc` to model class and route helper; the runner requires the id to appear as an `id` (or `<type>_id`) value in one of the session's cache entries; loads with `policy_scope(...).find_by(id:)` and `show?`; answers `{navigate: path}`; surface must be `floating`.
- **Why:** three independent checks (type allowlist, session provenance, Pundit); no URL from the model or browser.
- **Not chosen:** accepting any id the user can see (lets injected text steer the screen to records never discussed); accepting paths.
- **Where:** `JarvisNavigation`, `JarvisToolRunner`.

#### D72. `highlight` by named keys

- **Problem:** ringing "the outstanding" needs a DOM target; a selector from the model is arbitrary DOM access.
- **Decision:** `config/jarvis_highlights.yml` lists keys per page type (`CapitalCall: [call-outstanding, call-remittances-tab, call-stats]`, `Fund: [fund-commitments-tab, fund-calls-tab, fund-stats]`, `Investor: [investor-commitments, investor-kycs-tab]`) with a spoken label each; the page markup gets `data-jarvis-key`; the runner checks the key against the session's current page type; the browser uses `querySelector('[data-jarvis-key="' + CSS.escape(key) + '"]')` and a ring class for 4 s.
- **Why:** list is reviewable and tiny; the browser never evaluates a model string as a selector.
- **Not chosen:** model-supplied selectors; scanning the page for text matches.
- **Where:** `JarvisHighlights`, the three show views, `jarvis_controller.js#ring`.

#### D73. Carry-over across navigation

- **Problem:** today `disconnect()` tears the session down on every Turbo visit; the floating panel is rendered again on the next page.
- **Decision:** the floating panel gets a stable `id="jarvis-floating"` and `data-turbo-permanent`, so Turbo moves the same element (and the same Stimulus controller instance) into the new body. `disconnect()` defers teardown to a macrotask and cancels it if `connect()` re-runs on the same element; on `turbo:load` the panel posts the new page ref to `PATCH /jarvis_sessions/:id/page` (re-checked by `JarvisPageContext`, stored in Redis `jarvis:page:<sid>`) which `current_page` reads. On a full load (`pagehide` without Turbo) the panel stores `{session id, resume handle, time}` in `sessionStorage` and does **not** end the session server-side; the next page shows **Resume Jarvis** for 2 minutes, which calls the existing `#reconnect` (counted against the reconnect cap) with the handle.
- **Why:** socket, mic and audio context survive a Turbo visit with no new host; resume reuses the spike's reconnect and cap; a click is needed anyway for audio.
- **Not chosen:** a SharedWorker or hidden iframe to host the socket (mic capture can't live in a worker; complexity); auto-resume without a click (autoplay rules; surprise mic).
- **Where:** `jarvis/_panel.html.erb`, `jarvis_controller.js`, `JarvisSessionsController#page`, `JarvisPageContext`.

#### D74. Surface decides the tools

- **Problem:** stage must not navigate; the inline dashboard card is not permanent across pages.
- **Decision:** `jarvis_sessions.surface` (`inline` default, `floating`, `stage`) is posted at create; `JarvisToolDeclarations.for` adds `navigate_to`/`highlight` only for `floating`, `read_briefing`/`build_deck`/`current_page` for all; the runner refuses navigation on any other surface (the browser could forge a call).
- **Why:** fewer tools per session (R3); stage safety enforced twice.
- **Not chosen:** one fixed tool list for all surfaces.
- **Where:** `JarvisSessionsController#create`, `JarvisToolDeclarations`, `JarvisToolRunner`.

**FAQ**

| Question | Answer |
|---|---|
| Why 15 minutes? | Cheap enough per firm, and briefings are for "next time you open Jarvis". Configurable in schedule.rb only. |
| Why is the deck a JSON snapshot and not a document in the firm's folders? | Folders are shared and long-lived; a deck is one person's working notes under Jarvis retention. Saving to a folder would be "sharing". |
| What if `ppt_export_controller` can't take the deck markup as is? | LLD allows a small option (a root selector and per-slide title); no fork of the controller. |
| Does stage mode change permissions? | No. It is the same user and the same tools minus navigation. |

---

## 3. One card per box

### ① Briefing sweep and ② briefing events

New to briefing events? Read [Briefing events](#briefing-events--noticed-in-the-background-read-as-the-user) first.

| Owns | Reads / receives | Produces |
|---|---|---|
| The sweep cursor, the kind queries, event rows | Firms with Jarvis on; house rule switches; calls, KYCs, payments, documents (ids and dates only) | `jarvis_briefing_events` rows |

```mermaid
flowchart TD
    A["Job: every 15 min"] --> B["Firms: enable_jarvis<br/>and kinds ≠ []"]
    B --> C{"For each firm"}
    C --> D["from = swept_at<br/>or now − 15 min"]
    D --> E["One query<br/>per kind on"]
    E --> F["insert_all,<br/>unique dedupe"]
    F --> G{"> 200?"}
    G -- "yes" --> H["Keep first 200,<br/>cursor = last kept"]
    G -- "no" --> I["cursor = run start"]
    C -- "error" --> J["Report, cursor<br/>unchanged, next"]
```

| Responsibility | Queue | Retry | Idempotency | Transaction |
|---|---|---|---|---|
| `JarvisBriefingSweepJob` | `:low` | none (next run retries) | unique `(entity_id, dedupe_key)` | one per firm: insert + cursor update |

- Each firm runs in its own `rescue`: one firm's error is reported (`ExceptionNotifier`-style, as `JarvisRetentionJob`) and the others continue (X401).
- `JarvisRetentionJob` deletes events older than 7 days (`in_batches`, E410).
- Documents: owner type in `Fund, CapitalCall, CapitalDistribution, InvestorKyc`; `template: false`, `from_template_id: nil` (E405); grouped per owner per hour in Ruby from `pluck(:owner_type, :owner_id, :created_at)` capped at 2,000 rows.

**Worked examples:** H401–H404, E401–E410, X401 ([business-rules § 1](business-rules.md#1-noticing-briefing-events--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why a cursor and a 7-day window both? | The cursor bounds "created since" kinds (payments, documents); the window bounds date kinds (overdue, expired) and first runs. |
| What if the job doesn't run for an hour? | The cursor catches up; payments are found by `created_at > cursor`. |
| Why not brief on every document? | Generated notices would flood the card; uploads to the four record types are what GPs ask about. |

### ③ Briefing inbox

| Owns | Reads / receives | Produces |
|---|---|---|
| The user's briefing: filter, figures, caps, marker update | Events since the marker; `policy_scope` per kind; current switches | Card HTML; `read_briefing` rows with `*_spoken` money |

```mermaid
flowchart LR
    A["since = max(briefed_through)<br/>clamped 7 d"] --> B["events after since,<br/>kinds on, ≤ 100"]
    B --> C["group by subject_type"]
    C --> D["policy_scope(user, Model)<br/>.where(id:) — 1 query each"]
    D --> E["figures: outstanding,<br/>amount, expiry, count"]
    E --> F["order: overdue, KYC,<br/>payment, documents"]
    F --> G["20 listed,<br/>5 for the model"]
```

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/jarvis_briefing` | `JarvisBriefingsController#show` | Card for the current user | HTML fragment (empty 204 when none) |
| POST `/jarvis_briefing/dismiss` | `#dismiss` | Sets `briefed_through` on the user's open session (or latest) to the newest event shown (`through` param verified ≤ now and ≥ marker) | 204 |

| Role | Card | Dismiss |
|---|---|---|
| GP user with Jarvis (`JarvisSessionPolicy#new?`) | own, filtered by access | own |
| Firm admin | same (no "whole firm" view) | own |
| Support "Login as", investors | refused (`AiSelfGpUser`) | refused |

**Worked examples:** H405–H408, E411–E417, X402–X404 ([business-rules § 2](business-rules.md#2-briefing-card-brief-me-and-switches--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why are firm admins not shown everything? | The briefing speaks figures; it follows the same access as every Jarvis lookup. |
| What is the "through" on Dismiss? | The newest event time the card showed; the server only accepts a value between the current marker and now, so a forged far-future value can't hide later events beyond the 7-day window. |

### ④ Panel

| Owns | Reads / receives | Produces |
|---|---|---|
| Card UI, Brief me, chart reveal, navigation and highlight in the page, carry-over, stage layout | Card HTML; tool responses with `navigate`/`highlight`; transcript chunks | Tool calls, page refs, turn reports |

- **Brief me:** if no session, starts one (the click is the gesture), then sends the text turn "brief me" (console D23 text input).
- **Chart reveal (D66):** rules — x order from `data-jarvis-reveal`; match on whole words; never hides a revealed point; done by 6 s; off under reduced motion or Speak answers off; the full spec is untouched so the PPTX/canvas picture is complete.
- **navigate:** `Turbo.visit(path)` only when `path` starts with `/` and not `//` (belt and braces; the server built it).
- **highlight:** `CSS.escape` the key, find `[data-jarvis-key]`, add `.jarvis-ring` (theme `$primary` outline) for 4 s, scroll into view.
- **Carry-over (D73):** permanent element on the floating panel only; inline card behaves as today (ends on leave).
- **Stage:** `.jarvis-stage` modifier: captions `font-size` from theme scale ×3, history hidden, only the newest slot shown (E423).

**Worked examples:** H411–H415, E423, E425–E428 ([§ 4](business-rules.md#4-stage-mode-and-speech-timed-charts--phase-4), [§ 5](business-rules.md#5-ghost-navigation-and-carry-over--phase-5)).

**FAQ**

| Question | Answer |
|---|---|
| What if a page uses another layout (no floating panel)? | Turbo does a full load; the resume offer appears on the next modernize page. |
| Does the mic stay on across pages? | Only while the user holds Space / the button, as today; the stream and socket stay open. |

### ⑤ Lookup runner and screen tools

| Owns | Reads / receives | Produces |
|---|---|---|
| Dispatch for `read_briefing`, `build_deck`, `navigate_to`, `highlight`, `current_page`; surface checks | Session (user, surface, page ref); cache entries | `for_model`, `screen_html`, `navigate`, `highlight` |

| Tool | Counted as a lookup | Recorded | Refusals (for_model) |
|---|---|---|---|
| `read_briefing` | yes | yes | — ("Nothing new since …") |
| `build_deck` | no (reads cache only) | yes (outcome, deck id) | no answers; >3 trimmed; missing call_ref |
| `navigate_to` | no | yes | not floating; type not allowed; id not from session; no access |
| `highlight` | no | no | unknown key for page; not floating |
| `current_page` | no | no | no page / not visible → "no record on this page" |

```mermaid
flowchart TD
    A["navigate_to(type, id)"] --> B{"surface<br/>floating?"}
    B -- "no" --> R1["refuse: Alt+J panel /<br/>off on stage"]
    B -- "yes" --> C{"type in<br/>TYPES?"}
    C -- "no" --> R2["refuse: kind"]
    C -- "yes" --> D{"id in a<br/>cache entry?"}
    D -- "no" --> R3["refuse: this<br/>conversation"]
    D -- "yes" --> E{"policy_scope +<br/>show?"}
    E -- "no" --> R4["refuse: can't open"]
    E -- "yes" --> F["path from<br/>route helper"]
```

**Worked examples:** H409, H413, H414, E418, E419, E428, E429, X405, X411, X413–X416.

**FAQ**

| Question | Answer |
|---|---|
| Why does the id have to come from the cache? | It ties navigation to what this user was just shown; injected text can't name an arbitrary record. |
| Why isn't `highlight` counted? | It reads nothing; it is a key check against a list. |

### ⑥ Result cache

Reused unchanged from console D12 (≤ 12 entries, ≤ 500 rows, TTL = session). Read by `build_deck` (entries by call_ref) and `navigate_to` (id provenance: scans the session's entries for the id in `id`/`<type>_id` columns, ≤ 12 × 500 values). `read_briefing` writes an entry like any lookup.

**Worked examples:** E419, X413.

**FAQ**

| Question | Answer |
|---|---|
| What if the cache is gone (Redis restart)? | Deck building and navigation refuse ("no longer held"); the user asks again. |

### ⑦ IC deck

| Owns | Reads / receives | Produces |
|---|---|---|
| `jarvis_decks` rows, slide snapshot, title edits, review | Cache entries + builder args; title edits | Deck page; PowerPoint (browser); print |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/jarvis_decks/:id` | `#show` | Owner's deck | HTML |
| PATCH `/jarvis_decks/:id` | `#update` | Slide titles only (`slide_titles: {index => text}`) | turbo_stream (slide frame + header); 422 with message |
| POST `/jarvis_decks/:id/review` | `#review` | draft → reviewed | turbo_stream |
| DELETE `/jarvis_decks/:id` | `#destroy` | Deletes | redirect to dashboard |

| Role | Show / update / review / delete |
|---|---|
| Owner (`user_id == current_user.id`, same `entity_id`) | yes |
| Anyone else, incl. firm admins and support "Login as" | refused (`JarvisDeckPolicy`, scope = own rows) |

- Deck journey: Jarvis link → deck page (Draft) → edit titles → Mark reviewed (Immediate Actions modal: "Downloads unlock", "Changing a title later returns it to Draft") → Download PowerPoint / Print.
- File name: `"<deck title> <yyyy-mm-dd>.pptx"` (machine date format, CLAUDE.md), title stripped to `[\w .-]`.

**Worked examples:** H409, H410, E418–E422, X405–X408 ([business-rules § 3](business-rules.md#3-ic-deck--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Can a firm admin see a colleague's deck? | No. Decks are personal notes; the activity screen (Phase 1) shows that a deck was built. |
| Why max 12 rows per table slide? | A slide must be readable; the header says "first 12 of 31" like the panel's caps. |

### ⑧ Stage gate

| Owns | Reads / receives | Produces |
|---|---|---|
| The allowed flag, the stage page, `surface: stage` | `entity_settings.jarvis_stage_allowed` | Full-screen panel; security event on change |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/jarvis/stage` | `JarvisStageController#show` | `authorize :jarvis_session, :stage?`; renders the panel with `surface: stage` in `content_for :jarvis_inline` | HTML; refusal page with the message |

- `JarvisSessionsController#create` with `surface: stage` checks `stage?` too (X410).
- Label "Demo firm · <entity name>" rendered server-side, always visible (fixed corner).
- `Admin::EntitiesController#update` permits `jarvis_stage_allowed` only inside the existing super-admin Jarvis allowances block (X412); change → `SecurityEvents.record("jarvis_stage_allowed", …)` with a catalogue entry (E424).

**Worked examples:** H411, E423, E424, X409–X412 ([business-rules § 4](business-rules.md#4-stage-mode-and-speech-timed-charts--phase-4)).

**FAQ**

| Question | Answer |
|---|---|
| Why not restrict stage to the demo users instead? | Demo users can belong to any firm; the firm is what holds the data. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Briefings {
        class JarvisBriefingSweepJob {
            <<Job>>
            +perform()
        }
        class JarvisBriefingSweep {
            <<Service>>
            +call(entity, now)
        }
        class JarvisBriefingKinds {
            <<Service>>
            +ALL
            +queries(entity, from, now, rule)
        }
        class JarvisBriefingEvent {
            <<Model>>
            +recent()
        }
        class JarvisBriefingInbox {
            <<Service>>
            +for(user, limit)
            +since_for(user)
            +mark_heard(session, through)
        }
        class JarvisBriefingsController {
            <<Controller>>
            +show()
            +dismiss()
        }
    }
    namespace Decks {
        class JarvisDeck {
            <<Model>>
            +review!(user)
            +retitle!(titles)
        }
        class JarvisDeckBuilder {
            <<Service>>
            +call(session, slides, caption)
        }
        class JarvisDecksController {
            <<Controller>>
            +show() update() review() destroy()
        }
        class JarvisDeckPolicy {
            <<Policy>>
        }
    }
    namespace Screen {
        class JarvisToolRunner {
            <<Service>>
            +call(session, name, args)
        }
        class JarvisNavigation {
            <<Service>>
            +TYPES
            +resolve(session, type, id)
        }
        class JarvisHighlights {
            <<Service>>
            +allowed?(page_type, key)
        }
        class JarvisStageController {
            <<Controller>>
            +show()
        }
        class JarvisSessionPolicy {
            <<Policy>>
            +stage?()
        }
    }
    JarvisBriefingSweepJob --> JarvisBriefingSweep
    JarvisBriefingSweep --> JarvisBriefingKinds
    JarvisBriefingSweep --> JarvisBriefingEvent
    JarvisBriefingInbox --> JarvisBriefingEvent
    JarvisBriefingsController --> JarvisBriefingInbox
    JarvisToolRunner --> JarvisBriefingInbox
    JarvisToolRunner --> JarvisDeckBuilder
    JarvisToolRunner --> JarvisNavigation
    JarvisToolRunner --> JarvisHighlights
    JarvisDeckBuilder --> JarvisDeck
    JarvisDecksController --> JarvisDeck
    JarvisStageController --> JarvisSessionPolicy
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o{ jarvis_briefing_events : "has"
    entities ||--o{ jarvis_decks : "has"
    users ||--o{ jarvis_decks : "owns"
    jarvis_sessions ||--o{ jarvis_decks : "built in"
    jarvis_briefing_events {
        bigint id PK
        bigint entity_id FK
        string kind "call_overdue | kyc_expired | payment_large | documents_added"
        string subject_type
        bigint subject_id
        bigint fund_id "nullable"
        datetime occurred_at
        string dedupe_key UK
        datetime created_at
    }
    jarvis_decks {
        bigint id PK
        bigint entity_id FK
        bigint user_id FK
        bigint jarvis_session_id FK
        string title
        string status "draft | reviewed"
        json slides
        datetime reviewed_at
        bigint reviewed_by_id FK
        datetime created_at
        datetime updated_at
    }
    jarvis_sessions {
        datetime briefed_through "NEW"
        string surface "NEW inline | floating | stage"
    }
    jarvis_house_rules {
        json briefing_kinds "NEW"
        decimal briefing_large_amount "NEW"
        datetime briefing_swept_at "NEW"
    }
    entity_settings {
        boolean jarvis_stage_allowed "NEW"
    }
```

**Indexes:** `jarvis_briefing_events (entity_id, dedupe_key)` unique · `(entity_id, occurred_at)` · `jarvis_decks (user_id, created_at)` · `jarvis_decks (entity_id)` · `jarvis_decks (created_at)` (retention).

**Schema changes**

**`jarvis_briefing_events`** (new): one row per noticed event, references only, 7 days.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added, bigint, FK | Tenant; every read is per firm |
| `kind` | Added, string(20) | Which query/figure applies; filtered by current switches |
| `subject_type`, `subject_id` | Added | The record to load through `policy_scope` |
| `fund_id` | Added, nullable | Line label and cheap ordering by fund; not used for access |
| `occurred_at` | Added, datetime | Ordering and the "since" comparison |
| `dedupe_key` | Added, string(80) | Makes re-runs idempotent |
| `(entity_id, dedupe_key)` unique | Added | `insert_all` skip on duplicate |
| `(entity_id, occurred_at)` | Added | Inbox read and retention |

**`jarvis_decks`** (new): a user's IC deck snapshot.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `user_id`, `jarvis_session_id` | Added, FKs | Tenant, owner, provenance |
| `title` | Added, string(120) | Deck title (Rails default: "<fund or firm> IC notes · <date>") |
| `status` | Added, string(10), default "draft" | Review gate |
| `slides` | Added, json, ≤ 64 KB (validated) | Snapshot of builder output |
| `reviewed_at`, `reviewed_by_id` | Added | Who reviewed, shown on page |
| `(user_id, created_at)`, `(created_at)` | Added | Owner list; retention |

**`jarvis_sessions`** (changed): `briefed_through` (datetime, null) — heard marker (D62); `surface` (string(10), default "inline") — D74.

**`jarvis_house_rules`** (changed): `briefing_kinds` (json, default []), `briefing_large_amount` (decimal(20,2), default 10,000,000), `briefing_swept_at` (datetime) — D64, D60 cursor.

**`entity_settings`** (changed): `jarvis_stage_allowed` (boolean, default false, null false) — D70.

**Changes to existing models:**
- `JarvisSession`: `surface` inclusion validation; `briefed_through` writer used only by the inbox.
- `JarvisHouseRule`: validations for the two new fields; `Trackable` already audits.
- `EntitySetting`: new boolean; `Admin::EntitiesController` permits it in the Jarvis allowances block; security event on change.
- `Entity`: `has_many :jarvis_briefing_events, :jarvis_decks, dependent: :delete_all`.
- `JarvisRetentionJob`: also deletes events > 7 days and decks past retention.
- `JarvisDemoSeed`: sets `jarvis_stage_allowed` and the briefing switches for Demo Capital; adds Fund IX and the Bhavna KYC expiry.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `insert_all(rows, unique_by: [:entity_id, :dedupe_key])` | Only the sweep writes events |
| ② → ③ | `JarvisBriefingEvent.where(entity_id:, kind: on).where(occurred_at > since).order(:occurred_at).limit(100)` | Inbox reads; never trusts subject without `policy_scope` |
| ③ → ④ | card HTML (escaped ERB); `read_briefing` → `{for_model, screen_html, slot: "briefing"}` | Panel renders server HTML only |
| ④ → ⑤ | `POST /jarvis_sessions/:id/tool_calls {call_ref, name, args}` (Phase 0) | Browser forwards; server decides |
| ⑤ → ⑥ | `JarvisResultCache.fetch(session, call_ref)` | Read-only for deck/navigation |
| ⑤ → ⑦ | `JarvisDeckBuilder.call(session:, slides:, caption:)` → deck or refusal list | Builder never queries business tables |
| ⑤ → ④ | `{navigate: "/capital_calls/412"}`, `{highlight: "call-outstanding"}` | Values only from route helpers / YAML |
| ⑧ → ④ | `surface: "stage"` at session create, after `stage?` | Server checks again at create |

### Notifications

- **Investors:** nothing. No email, WhatsApp or portal change; decks are never sent.
- **Internal users:** no email, bell or WhatsApp. The briefing is an in-panel card the user opens. Considered and rejected: a bell `UserAlert` per event (noise; the card is the channel).
- **Security events:** `jarvis_stage_allowed` on change (Security Events screen; no email), see Security row 20.

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Briefing card | User opens Jarvis with unheard events | That user | Jarvis panel (in-app, pull) | No (firm switches decide kinds) | Off per kind | Until heard or dismissed |
| Security event `jarvis_stage_allowed` | Super admin changes the flag | Firm admins viewing Security Events | In-app list | No | On | One row per change |

### Cross-cutting concerns

#### Transactions and queries

- Sweep: one transaction per firm (events insert + cursor update) so a failure retries the whole window.
- Inbox: ≤ 4 `policy_scope` queries (one per kind) + 1 grouped document count; never a per-event query.
- Deck: one insert; titles updated in one `update!` with an audit.

#### Exception handling and monitoring

| Failure | Who is alerted | Detail |
|---|---|---|
| Sweep raises for a firm | Dev error report (as `JarvisRetentionJob`) | Firm id; others continue; cursor unchanged |
| > 200 events in a run | Warning log | Firm id, count, kinds |
| Inbox subject class missing (renamed) | Error report | Kind skipped, card still renders |
| Deck slides > 64 KB | User: "That deck is too large — ask for fewer rows." | Validation; nothing saved |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/ai/jarvis`; reads core models through their public classes; no core → ai edge | Phase 0/1 pack | ①–⑧ |
| 2 | Thin controllers | Controllers authorize and render; logic in services | `JarvisHouseRulesController` | ③⑦⑧ |
| 3 | Single responsibility | Sweep, kinds, inbox, deck builder, navigation, highlights: one job each | console services | ①③⑤⑦ |
| 4 | Reuse before you add | Result cache, Phase 1 builders, `JarvisFilterLabel`, `ppt_export_controller`, `JarvisPageContext`, reconnect + cap, `Trackable`, `SecurityEvents`, Immediate Actions modal | named | ④⑤⑦⑧ |
| 5 | Configuration as data | Briefing switches on house rules; highlight keys in YAML; stage flag per firm | `ValidationRule` pattern (firm override only; no global row needed) | ①⑤⑧ |
| 6 | Explicit state machines | Deck draft ↔ reviewed in `JarvisDeck` only, audited | `AgentOutboxMessage#transition!` style | ⑦ |
| 7 | Append-only audit | Events written once; deck review audited | — | ②⑦ |
| 8 | Background work | One idempotent cron job; no AI | `JarvisRetentionJob` | ① |
| 9 | Notifications | None sent (see Notifications) | — | — |
| 10 | UI | Stimulus (existing controller), server partials, theme classes; small SCSS for ring and stage | Phase 1 panel | ④⑦⑧ |
| 11 | Queries and data | Indexed windows; ids only; `distinct.pluck`; no `account_entries`; `exists?` not `present?` | CLAUDE.md | ①③ |
| 12 | AI | No new model calls | Phase 0 D1 | — |
| 13 | Rollout | Briefings off per firm; stage off per firm; all behind `enable_jarvis` | Phase 0 | — |
| 14 | YAGNI / DRY | No event bus, no fan-out table, no new PPT engine, no socket host | — | — |

#### Performance

- Firms in the sweep: those with Jarvis on and a kind on (single digits today).
- Payments by `payment_date ≥ cursor date − 2` (indexed) then `created_at > cursor`, `entity_id`, amount; documents by the console's `(entity_id, created_at)` index; calls and KYCs by `entity_id` + date.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Sweep, one firm | up to 200 events | ≤ 8 | one query per kind; one `insert_all`; cursor update | no per-record checks (references only) |
| Panel open (card) | ≤ 20 lines | ≤ 10 | events 1; one `policy_scope` per kind with `includes(:fund)`; document counts `group(:owner_type, :owner_id).count` | no per-line `show?` |
| `read_briefing` | ≤ 20 | ≤ 11 | same as card + session update | same |
| `build_deck` | ≤ 3 slides | ≤ 3 | cache reads (Redis), one insert | builders work on cached rows |
| Deck page | 3 slides | ≤ 4 | deck by policy scope | none |
| Stage page | — | ≤ 4 | entity setting | — |
| `navigate_to` | 1 | ≤ 2 | `policy_scope.find_by` | — |
| `current_page` | 1 | ≤ 3 | `JarvisPageContext` (Phase 0) | — |
| Retention (events, decks) | thousands | batched | `in_batches(of: 1000).delete_all` | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize` on every action; decks via `policy_scope(JarvisDeck)`; briefing via `JarvisSessionPolicy#new?`; stage `#stage?`; navigation `policy(record).show?` | ③⑦⑧⑤ | X403, X407, X409, X414 |
| 2 | Tenant isolation | Events `entity_id` = firm; inbox subjects via `policy_scope` as the user; decks scoped to `user_id` and `entity_id`; navigation ids from this session's cache | ①③⑤⑦ | X404, X407, X413 |
| 3 | Mass assignment | Deck update permits `slide_titles` only; house rules +2 fields; entity settings flag only in the super-admin block; never `status`, `slides`, `entity_id` | ⑦⑧ | X408, X412 |
| 4 | No code from data | Tool dispatch by name lookup; types via `JarvisNavigation::TYPES` hash (no `constantize` of input); kinds via constant; subject class from the kinds constant, not `subject_type` string | ①③⑤ | X414 |
| 5 | Injection | No interpolation; keys matched against YAML; browser uses `CSS.escape` on a server key; no `html_safe` on names | ③⑤④ | X415 |
| 6 | Background jobs | Sweep takes no user input; per firm; writes references only; reads nothing on behalf of a user | ① | X401 |
| 7 | Files and documents | Only document owner/ids/created_at read; names shown via the inbox as the user; no file content | ①③ | H404, E405 |
| 8 | AI / LLM | R7: briefing lines (investor, fund, document names) reach the model as tool data; no tool writes data; `navigate_to`/`highlight` constrained by server lists so injected text can't steer to arbitrary pages or elements; deck figures never from the model; captions ≤ 80 chars, shown labelled as Jarvis's | ⑤⑦ | X413, X415, E419 |
| 9 | Webhooks, tokens, links | Resume handle in `sessionStorage` (tab-scoped), useless without a fresh server token; reconnect cap unchanged; navigation paths internal only | ④⑤ | E427, X416 |
| 10 | Rate limiting and cost | `read_briefing` counts against session/minute limits; deck/navigation/highlight read no data; resume counts against reconnect cap | ⑤ | X416 |
| 11 | Audit and logging | Deck review/retitle audited; house rules via `Trackable`; stage flag → security event; no transcripts in logs | ⑦⑧ | H410, E424 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/jarvis_wow_isolation.feature` | — | X403–X415 rows there |
| 13 | Stored paths and merge fields | N/A — no stored paths; slide data is rendered by fixed partials, not paths | — | — |
| 14 | File names from data | PPTX file name built in the browser from the deck title with `[\w .-]` only; no server file | ⑦ | H410 |
| 15 | Hosts and URLs | Paths from route helpers (relative); browser refuses anything not starting with a single `/` | ⑤④ | H413 |
| 16 | Enforce at the endpoint | Stage refused at page and at session create; navigation refused in the runner even if undeclared; review/update refused for non-owners | ⑤⑦⑧ | X410, X411, X407 |
| 17 | Impersonation | Support "Login as" refused (`AiSelfGpUser`) for briefing, decks, stage | policies | X407 |
| 18 | Second person on money | N/A — nothing changes money | — | — |
| 19 | Verification flags | Deck `status` changes only through `review` action by the owner; never from params | ⑦ | X408 |
| 20 | Security events | `jarvis_stage_allowed` recorded with catalogue entry ("Normal when CapHive prepares a demo firm; otherwise ask why"); no email | ⑧ | E424 |
| 21 | PII and secrets | `jarvis_decks.slides` holds investor names and amounts → `DevPiiScrubber` blanks it; retention deletes it; events hold no PII | ⑦② | E422 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Card and slides via ERB escaping; captions `textContent`; highlight key `CSS.escape`; chart labels in canvas; no new CDN script | ④⑦ | X415 |
| 24 | Inbound and switch-on | Briefings and stage off by default per firm; post-deploy step confirms no real firm is switched on | Post-deploy | — |

### Worked examples

Every H/E/X row — shared setup, happy path, edge and error cases, with their spec scenario and feature — lives in [business-rules.md](business-rules.md) (H401–H415, E401–E429, X401–X416; 60 rows, five groups). The cards above cite the IDs; the QA checklist and tasks reuse them.

### Testing

- Cucumber only. New features under `features/ai/jarvis/`: `jarvis_briefing_events`, `jarvis_briefing_card`, `jarvis_deck`, `jarvis_stage`, `jarvis_chart_reveal`, `jarvis_ghost_navigation`; plus `features/security/jarvis_wow_isolation.feature`.
- Gemini never called: Phase 0's token stub, text harness and fake Live client (extended with "speak text" chunks and `pagehide` simulation); time travel for the sweep; the query-budget step for the sweep and card.
- Traceability: every scenario has `# <ID> — …`; code comments name the IDs they implement. Phase 0/1 Jarvis features stay green.

### Risks and open questions

- **R30 — Generated documents not marked.** If some generation path leaves `from_template_id` nil, notices flood the card. → Task 1.3 checks the doc-generation paths; add an `owner_tag` exclusion if needed (decision, not a new rule).
- **R31 — One threshold for all currencies.** ₹1,00,00,000 vs a USD fund. → Compared in each payment's currency major units; firms with mixed currencies set the larger; revisit with a per-currency map if asked.
- **R32 — `data-turbo-permanent` and Stimulus.** Relies on Turbo moving the same element and Stimulus reusing the controller instance. → Phase 5 spike task first; fallback is resume-by-click on every navigation.
- **R33 — Resume handle validity.** Gemini's handle lifetime may be shorter than 2 min or tied to the token. → Resume falls back to a fresh connect on the same server session (context lost, session kept); measured on staging.
- **R34 — `ppt_export_controller` markup assumptions.** → LLD allows a small option; covered by H410 (@javascript).
- **R35 — Transcript matching for reveal.** Hindi or paraphrased labels won't match. → Timer guarantees completion in 6 s.
- **R7 (carried) — Prompt injection.** Names in briefings reach the model; navigation and highlight are constrained by server lists; no write tools.
- **R12 (carried) — Archive order.** This delta adds to `ai/jarvis-voice`; archive the spike (and console) first.

No open questions; decisions the owner may revisit are listed in tasks.md's header.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| jarvis-wow-seed | staging_in | `bundle exec rake jarvis:seed_demo` | Marks Demo Capital allowed on stage, switches briefings on, adds Fund IX and an expired KYC | "Demo Capital ready" |
| jarvis-wow-cron | production | After deploy: `crontab -l \| grep jarvis_briefing_sweep` on the primary app server | Sweep must be scheduled | Entry present in IN and US |
| jarvis-wow-stage-script | staging_in | Run the 3-minute stage script on Demo Capital in stage mode (briefing, who's late, Hindi, how do you know, three slides) | Phase 3 exit test | Script run end to end, recorded |
| jarvis-wow-qa | staging_in | Run `openspec/changes/add-jarvis-wow/qa-checklist.md` | Manual sign-off | Sign-off table filled |
| jarvis-wow-prod-off | production | Rails console: `EntitySetting.where(jarvis_stage_allowed: true).count` and `JarvisHouseRule.where.not(briefing_kinds: []).count` | Both off by default; only product-approved firms switched on | 0 and 0 (or the approved list) in IN and US |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D61 and card ③ (who may hear what), then D71–D73 (navigation trust and carry-over). |
| What is the smallest shippable slice? | Phases 1–2 (briefings) alone; the stretch (phase 5) can be dropped without touching the rest. |
| Is anything switched on in production? | No. |

## Decided by the owner (2026-12-18)
- **Stage mode does not mask investor names**, on the demo firm or on a real firm. Real firms still need CapHive's per-firm stage switch (with its security event), as designed.
- **Keeping the session across pages moves to the end** (owner, 2026-12-18). Staying connected through Turbo navigation, Resume after a reload, and "this" following the page now belong to a later Phase 4, "Conversations that last" (docs/modules/ai/jarvis/jarvis_voice_design.md §5), together with reopening an earlier conversation. This change keeps opening records by voice and highlighting. Until Phase 4 they work by ending the session on navigation: `navigate_to` tells the user that Jarvis will stop when the page opens, and the user starts it again there. Phase 5's "session survives navigation" test is dropped from this change.

## Changed during the build

- **A deck is the whole sitting (owner, Dec 19, 2026: "it creates the IC note only for the last chart, not for the entire session").** `build_deck` with no slides copies every table, chart and set of tiles drawn in the sitting, in order (JarvisDrawnScreens keeps a Redis list of screen call_refs beside its hash); naming slides is for "just these". MAX_SLIDES rose from 3 to 12. The instruction now tells Gemini to send no slides unless the user picks. E433, E418 updated.
- **Downloads no longer wait for the review (owner, Dec 19, 2026: "Download and Print should be enabled even if not approved").** D69's gate is gone: Download PowerPoint and Print / PDF are enabled on a draft. Mark reviewed stays as a record (who, when) shown on the deck page, and a title change after it returns the deck to Draft. jarvis_deck.feature / jarvis_deck_browser.feature now assert the downloads are available in both states.

### Phase 1 — noticing briefing events
- **Cron lives in `config/initializers/sidekiq.rb`, not `config/schedule.rb`.** That is where this app registers its Jarvis and outbox jobs (`Sidekiq::Cron::Job.create`, as `JarvisDeepRunSweepJob`); `schedule.rb` (whenever) only holds the server-side shell jobs. `JarvisBriefingSweepJob` is `*/15 * * * *` there. Task 1.4's `bundle exec whenever | grep jarvis_briefing_sweep` check does not apply.
- **`jarvis_house_rules.briefing_kinds` is nullable JSON** (model default `[]`, like `preferences`), not `null: false default []`: MySQL has no literal JSON default. `JarvisBriefingSweepJob` therefore filters "any kind on" in Ruby (a handful of rows), because the JSON length function differs between MySQL and the sqlite test database.
- **No SQL date arithmetic for the backdate test.** The lld query used `DATE(created_at) - INTERVAL 2 DAY`, which sqlite (the test database) cannot run. Payments are plucked with the cursor, the `payment_date` lower bound and the amount line in SQL (bounded by `PAYMENT_SCAN_LIMIT` 2,000, ids and dates only) and the 2-day test is applied in Ruby. Amount line uses a range (`amount_cents: line..`).
- **R30 checked.** Every template generation path sets `from_template_id` (`DocumentGeneratorBase`; signed copies and eSign supplementary files too). Files CapHive makes WITHOUT a template are `ModelDownload` / `DocumentDownloadJob` / CKYC consent forms (`owner_tag "Generated"`) and AML reports (`owner_tag "AML"`), so `JarvisBriefingKinds::SYSTEM_OWNER_TAGS` excludes those two tags as well (E405).
- **Cursor details** (not in the LLD): the normal cursor is run start minus a 1-minute overlap (rows committed just after the query are caught next run and dropped by the unique key); on the 200 cap or a scan limit it stops where it reached and never moves backwards; keys already noted are dropped BEFORE the cap so known rows cannot starve new ones; it is written with `update_column` so the house-rules history (and `updated_at`, which `JarvisHouseRule.for_session` compares) is untouched. Cap is 200 NEW events across kinds, oldest first; the warning is `entity <id> has <n> new events`.
- **`insert_all` without `unique_by`**: MySQL refuses the option (found on the dev run, which sqlite hid) and already skips duplicate keys.
- **One migration creates `jarvis_decks` too** (phase 3 uses it) so the schema changes once; `jarvis_decks.reviewed_by_id` and the FKs follow the lld.
- **Documents' fund id** is stored only for a Fund owner; calls, distributions and KYCs give `fund_id` nil (the inbox resolves it through the record), to keep the sweep to one document query.

### Phase 2 — briefing card, Brief me and switches
- **`read_briefing` is its own small tool class (`JarvisBriefingTool`), not a branch of `JarvisLookupTools`**, so it does not share a file with the other lookups; the allowlist merges it, the runner treats it as an own tool (counted, cached, recorded, repeated by call_ref). Its declaration is the plain `READ_BRIEFING` constant (no `parameters` key, as `explain_last_answer`).
- **Money speaks "3.0 crore rupees", not "3 crore rupees"** (business-rules H406): the firm's default is one fixed decimal (`JarvisSpokenMoney`), so Call 4's outstanding is read "3.0 crore rupees" and Anil's payment "1.1 crore rupees". The scenario asserts the real words.
- **`for_model` holds 5 lines plus `"more": "N more on screen"`**; the result cache holds every listed line (20) so `show_table` can draw them. Table columns are uniform (`kind, item, outstanding, owed_by, paid, when`) because the cache takes its columns from the first row.
- **`through` of Brief me is the newest event of the whole set (not only the listed 20):** hearing "21 more on screen" marks the rest heard, the same as Dismiss on the card. The panel offers them on screen in the same turn.
- **A call collected in full since the sweep, or a KYC renewed since, is dropped** (no longer news), in addition to the E413/E414 drops.
- **"Owed by N"** counts the call's remittances whose status is not Paid/Overpaid, read through the user's own `policy_scope(CapitalRemittance)`.
- **Documents:** the card shows one line per owning record (not per hour) with the count of the user's visible documents since the marker; `documents_added` lines cost one scope query per owner type plus one count.
- **Dismiss with no session** (the card was fetched before Jarvis ever started and the user has never used Jarvis) writes one ended placeholder sitting (`live_model: "briefing-marker"`) to carry the marker; later dismisses use the user's latest session. It counts once towards the daily session limit.
- **Soft-deleted house rules row:** `JarvisHouseRule` is paranoid; a deleted row still holds the unique `entity_id`, so `JarvisHouseRule.for` + save would collide. Not changed here (seen only on the dev DB for entity 157).
- **The card is fetched by the panel (`jarvis#loadBriefing`)** when the dashboard card connects or the floating panel opens, into a `briefing` target outside the live area; Brief me removes the card, starts the session if needed and sends a typed "Brief me" turn.
- **Business-rules X403/X404** are in `features/security/jarvis_wow_isolation.feature`; the "≤ 10 queries" budget is counted around `JarvisBriefingInbox.for` (26 events), not the whole request.
- **UI review (2.6):** card beside the headline area of the dashboard panel at 1280 px and 390 px, and the Briefings section at 1280 px and 390 px, were taken and read. Fixed after review: the "Briefings" heading is bold like the other labels and the amount shows as `10000000.00`.
- **N+1 (2.7):** Prosopite run of the card feature wrote nothing to `log/prosopite.log`.

### Phase 3 — IC deck
- **Decks store the Phase 1 builders' `snapshot` (kind + locals), not HTML.** `JarvisDeckBuilder` re-runs `JarvisAnswerTable` / `JarvisPivot` / `JarvisAnswerChart` / `JarvisKpiTiles` on the cache entry and keeps the `snapshot` each already returns for Jarvis activity; the deck page draws it with `JarvisScreenSnapshot.partial_for`, the same partials the panel used. `slides` = `[{kind, locals, title, call_ref, source_tool, built_at}]`. The model's own small title becomes the slide's editable `title` (default: the chart heading, "Headline figures", or the first part of the lookup header) and the partial's `title` local is emptied so it is not shown twice.
- **A table slide keeps its first 12 rows;** its Total row (computed from the up-to-50 rows the panel showed) is kept as drawn ("Total (50)") and the header gains "· first 12 of N". `more` grows by the dropped rows.
- **`JarvisDeck` uses `audited`, not `Trackable`:** `Trackable` adds `acts_as_paranoid` and `jarvis_decks` has no `deleted_at`. Decks are really deleted (owner, retention, `Entity has_many … dependent: :delete_all`).
- **Refusal wording:** the app's standard refusal for another user's deck is the redirect to the dashboard with the alert "Access Denied" (`WithAuthentication#deny_access`), not the sentence in business-rules X407 ("You are not authorized to perform this action."). The scenarios assert the standard one.
- **Deck title vs slide titles.** Only slide titles are editable (`slide_titles[index]`, X408); the deck title is the default "<fund or firm> IC notes · <date>" (or the model's caption ≤ 80). The fund comes from the first lookup's `fund_ids` / `fund_id_eq` read as the user (`McpRecordLookup`); else the firm name. File name: `<deck title with "/" → "-" and only [\w .-]> <yyyy-mm-dd>.pptx`.
- **`ppt_export_controller.js` got two small options, no fork:** `filename` value, a per-slide `data-ppt-export-title`, and a `compact` value (a chart shares its slide with the text above it when ≥ 2.5 in is left) so one deck slide is one PowerPoint slide. Without `compact` the Assistants export is unchanged.
- **Review modal's form is a plain (non-Turbo) POST that redirects,** so the modal needs no close handling; title edits answer `turbo_stream` (header + every slide frame) and `html` (redirect, used by rack_test).
- **Title field has `maxlength=80`;** X406's 81-character case is therefore posted directly in the scenario (the browser would cut it).
- **H410 lives in `features/ai/jarvis/jarvis_deck_browser.feature`** (`@javascript`), not in `jarvis_deck.feature`: the feature-level `@rack_test` tag and a scenario-level `@javascript` conflict. X403/X404 (phase 2) are not in `jarvis_wow_isolation.feature` yet; X407/X408 are.
- **`JarvisRetentionJob`** purges decks per firm before sessions, and a session that still has a deck is never purged as "empty". **`DevPiiScrubber`** gains a `:blank_text` kind (empty string for a NOT NULL text column) for `jarvis_decks.title`; `slides` uses `:empty_json` (`{}`).
- **UI review (3.7):** screenshots of the draft page (1280 px), the review modal, the reviewed page, a print-media render and 390 px were taken and read; nothing fixed after review. The "Hide chart" button of the panel's chart card also shows on the deck (harmless; it only collapses the chart).
- **N+1 (3.8):** Prosopite run of the deck and isolation features wrote nothing to `log/prosopite.log`.

### Wiring of the spoken `build_deck` (done 2026-12-18, after Outbox phase 6 freed the files)
Done as written below: declaration, dispatch and the instruction line; `jarvis_deck.feature` "Three slides from the spoken tool call" drives it through `/jarvis_sessions/:id/tool_calls`. The browser scenario (H410) no longer moves the clock: a real browser keeps the session cookie by the real clock, so a server clock set back to 10:00 sent the first save to the sign-in page; the file name is checked against the deck's own title instead.

#### As planned
`JarvisDeckBuilder` and the deck page are built and tested directly. The spoken `build_deck` tool needs these four additions once the files are free. `jarvis_tools.yml` needs NO entry: it lists MCP read tools; `build_deck` is a screen tool like `show_table`, declared in `JarvisToolDeclarations` and dispatched through `JarvisToolRunner::SCREEN_TOOLS`. Scenarios that need the spoken call (deck from a real `build_deck` tool call through `/jarvis_sessions/:id/tool_calls`) are therefore still to be added to `jarvis_deck.feature` after the wiring; everything else is covered.

1. **Declaration** (`JarvisToolDeclarations`, add to the screen-tool array next to `SHOW_KPIS`):
```ruby
BUILD_DECK = {
  name: "build_deck",
  description: "Turn up to three of the answers already shown in this sitting into an IC deck the person can review and download. " \
               "Each slide copies a table, comparison, chart or tiles you already drew, from the same lookup with the same arguments; " \
               "you never type a figure or slide text. Say 'three slides at most' if asked for more.",
  parameters: {
    type: "object",
    properties: {
      slides: {
        type: "array", description: "At most three slides",
        items: {
          type: "object",
          properties: {
            call_ref: { type: "string", description: "The call_ref of the lookup the slide is drawn from" },
            show: { type: "string", enum: %w[table chart tiles], description: "What to draw from it" },
            args: { type: "object", description: "The same arguments you gave show_table (columns, pivot, title), show_chart (x, y, series, kind, title) or show_kpis (items)" }
          },
          required: %w[call_ref show]
        }
      },
      caption: { type: "string", description: "A short title for the deck, at most 80 characters (optional)" }
    },
    required: %w[slides]
  }
}.freeze
```
and `... + [SHOW_TABLE, SHOW_CHART, SHOW_KPIS, BUILD_DECK, EXPLAIN_LAST_ANSWER, *DEEP_TOOLS]` in `.for`.
2. **Dispatch** (`JarvisToolRunner`): `SCREEN_TOOLS` gains `"build_deck" => :build_deck`, plus
```ruby
# add-jarvis-wow H409, E418, E419, X405 — copies up to three shown answers into a deck (JarvisDeckBuilder); the panel gets a link
def build_deck
  built = JarvisDeckBuilder.call(session: @session, slides: @args["slides"], caption: @args["caption"])
  return Result.new(for_model: built[:refusal]) if built[:refusal]

  deck = built[:deck]
  html = ApplicationController.render(partial: "jarvis_decks/ready_link", formats: [:html], locals: { deck: })
  Result.new(for_model: ["deck ready: #{deck.slides.size} slides, a draft for review", *built[:notes]].join("; "), screen_html: html, slot: "table")
end
```
(The `jarvis_decks/_ready_link` partial exists; the `screen` wrapper already reports a builder error to the developers. `slot: "table"` puts the link where an answer table goes.)
3. **Allowlist:** `JarvisToolAllowlist` needs no change for a screen tool (it only filters MCP tools); confirm that `JarvisToolDeclarations.for` is what decides what the model sees. D74's `surface:` rule: `build_deck` is offered on every surface.
4. **Instruction** (`jarvis_instruction.md.erb`, after the `show_kpis` sentence): "When the user asks for slides, a deck or notes for the investment committee, call build_deck with up to three of the answers you have already shown (call_ref, whether it is a table, chart or tiles, and the same arguments you used); then say the deck is ready for them to review on the page I link. Never read figures from a deck: say they are on the slides."

### Phase 5 — ghost navigation and carry-over
- **R32 spike (5.1): PASSED** (H415 in headless Chromium, fake client: the same `FakeLiveClient` object, the same session and state Listening after a Turbo visit; `PATCH page` stored Fund II). `data-turbo-permanent` on the floating window; `disconnect()` defers teardown one macrotask and `connect()` cancels it. The scenario "Link clicked mid-session" (H415) asserts the same fake client object, the same session id and state Listening after a Turbo visit. Fallback if it fails: resume-by-click on every visit (D73).
- **The panel keeps `id="jarvis-panel"`, not `jarvis-floating`.** Every existing step and scenario finds it by that id; Turbo only needs a stable id on the permanent element. The inline card is unchanged (`data-turbo-temporary`, never permanent). Turbo never connects the cached copy of a permanent element, so the floating one no longer needs `data-turbo-temporary`.
- **New page reference for a permanent element.** The window is not redrawn by a visit, so the layout also draws a hidden `[data-jarvis-page-ref]` sibling; on `turbo:load` the controller reads it and PATCHes `/jarvis_sessions/:id/page`.
- **`current_page` falls back to the page the session started on** (its `page_scope`) when no PATCH has arrived; the record is re-checked as the user at read time. `navigate_to` also stores its destination as the current page, so a `highlight` that follows at once is checked against the new page.
- **Highlight keys differ from D72 where a tab is not a good target.** Fund tabs sit in a shared dropdown, so the Fund keys are `fund-commitments-tab`, `fund-called` (the Called card) and `fund-stats`; the Investor keys are the Committed and KYC Verified cards (`investor-commitments`, `investor-kycs-tab`). Call 4: `call-outstanding` is the Due card, plus `call-remittances-tab`, `call-stats`. The ring is looked for up to 3 s so it can follow a navigation.
- **Resume stores `{id, model, expires_at, handle, at}` in `sessionStorage`; the instruction and tools are not stored.** `POST reconnect` with `resume: 1` returns them (it mints a fresh token with the new page, counted against the reconnect cap).
- **Provenance of ids (D71)** reads the session's result-cache entries: `<type>_id` in any row, and plain `id` only in rows of a lookup that lists that type (plus `resolve_fund`/`resolve_investor`).
- **The "This page" limit follows the user (E430).** `JarvisPageContext.remember` (called by `PATCH page` and by `navigate_to`) re-points `session.page_scope` at the new page record, keeping the pill's on/off choice, and clears it on a list page. `PATCH page` answers `{page_scope, chip}`; the controller redraws the pill text and sends a `[Scope]` note to the model. The pill is now always drawn in the floating window (hidden until a scope exists). Resuming after a full reload then reloading again legitimately offers Resume again (the session is still open).
- **Review.** Ring checked on Call 4, Fund and Investor in light and dark theme, and the Resume button at desktop and 390 px; Prosopite (PROSOPITE=1) reported nothing for the phase features.
### Phase 4 — stage mode and chart reveal (browser side)
- **Every panel posts its surface** (`inline` / `floating` / `stage`) in the session create; the server still falls back to `inline` for anything else (D74). A session's tools follow its stored surface (`JarvisTokenService.setup_for` passes `session.surface`, so a reconnect gets the same list).
- **`JarvisToolDeclarations.for(surface:)`** drops `navigate_to` / `highlight` for any surface but `floating` (nothing else differs yet; the tools arrive with phase 5). The stage keeps the outbox and deck tools; only the runner-side refusal "opening records is off on stage" is left to phase 5, so X411 is written but pending.
- **Stage Start sends "Brief me" as the typed turn** (`briefOnStart`), the same path as the card's Brief me button. The typed-question box is hidden on stage (`.jv-typed`) behind the keyboard button; the fullscreen button asks the `.jarvis-stage` element for fullscreen.
- **Latest screen only** (E423): any screen but the Outbox card empties tiles, table, chart and history first.
- **Chart reveal:** points past the first are set to `null` (not removed), so Chart.js grows the bars as they are filled back in; the reveal object is created before the canvas exists so words spoken in the meantime are not lost. The card carries `data-jarvis-revealed` (points drawn) so tests and the UI review can see the state; reduced motion or Speak answers off sets it to the total at once. Label matching: whole phrase, case-insensitive, plus a month name alone for labels that start with a real month ("Mar 2026"), never an arbitrary first word ("Call").

### Whole-change checks (phase 6, wave 3)

- **Coverage (6.1):** all 61 rows (H401–H415, E401–E430, X401–X416; E430 is a later addition) have exactly one `# <ID> —` comment across the change's feature files (`jarvis_deck_browser.feature` counts for H410); no comment lacks a row. Rows with two scenarios (H407, E412, E417, H409, E424) keep the ID on the first and say "(same rule as the scenario above)" on the second. Combined comments such as `# H401, H403` count for each ID listed.
- **Security checklist (6.2):** each of the 24 rows was read against the code: `authorize` or `policy_scope` on every deck, briefing and stage action (the stage page asks `JarvisSessionPolicy#stage?` directly and renders the refusal page, hence `skip_authorization`); `constantize` only over `JarvisBriefingKinds::DOC_OWNERS` and `JarvisNavigation::TYPES` (never input); `jarvis_stage_allowed` records a security event from `EntitySetting` and the form field sits in the super-admin block; `text` is in `filter_parameters`. Brakeman: one new warning of an existing class (`DevPiiScrubber` `:blank_text`, constant table and column, integer ids), none in the briefing, deck, stage or navigation code. bundler-audit not re-run (no Gemfile change).
