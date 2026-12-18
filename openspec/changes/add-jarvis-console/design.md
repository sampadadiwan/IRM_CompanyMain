# Jarvis Console (Phase 1) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/jarvis-voice/spec.md) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Builds on:** [add-jarvis-voice-spike design](../add-jarvis-voice-spike/design.md) (cards ①–⑦, decisions D1–D9, "Changed during the build" through "First real run") and its "Any page, Alt+J" follow-on (floating panel, `JarvisPageContext`), both treated as built.
> **Background:** [docs/modules/ai/jarvis/jarvis_voice_design.md](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.3, §3, §4.4, §4.5, §5 ("Decided 2026-12-18").

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Real class, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws it in plain words, Part 2 with real names, Part 3 has one card per box, Part 4 is reference.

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
  - [① Panel](#①-panel)
  - [② Session and instruction](#②-session-and-instruction)
  - [③ Voice service](#③-voice-service)
  - [④ Lookup runner](#④-lookup-runner)
  - [⑤ Result cache](#⑤-result-cache)
  - [⑥ Screen builders](#⑥-screen-builders)
  - [⑦ Turn record and figure check](#⑦-turn-record-and-figure-check)
  - [⑧ Jarvis activity screen](#⑧-jarvis-activity-screen)
  - [⑨ House rules](#⑨-house-rules)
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

- More **screen tools** and **Jarvis-only read tools** on the Phase 0 lookup runner: a comparison layout for `show_table`, `show_chart`, `show_kpis`, `explain_last_answer`, three name lookups and a briefing. All follow Phase 0's rule: **the model names columns; Rails supplies every figure** from the per-session result cache.
- Two GP screens built on existing patterns: **Jarvis activity** (copies Security Events: filter + cards + paged table) and **Jarvis house rules** (a FormCard form, versioned by `Trackable` audits, like `EntitySetting`).
- Better records: a speech-aware figure check and split turn timings, so the scored set and the activity screen mean something.

### The idea in one picture

```mermaid
flowchart LR
    P["① Panel<br/>voice or typed question,<br/>tiles, table, chart"]
    S["② Session and instruction<br/>gate, house rules,<br/>15 min"]
    V["③ Voice service<br/>hears, picks tools,<br/>speaks"]
    L["④ Lookup runner<br/>data, names, briefing<br/>as the user"]
    C["⑤ Result cache<br/>up to 500 rows<br/>per lookup"]
    B["⑥ Screen builders<br/>table, comparison,<br/>chart, tiles"]
    R["⑦ Turn record<br/>texts, timings,<br/>figure check"]
    A["⑧ Activity screen<br/>who asked what,<br/>what was read"]
    H["⑨ House rules<br/>firm's preferences"]
    H -- "rules, version" --> S
    S -- "credential" --> P
    P -- "voice / text" --> V
    V -- "tool request" --> P
    P -- "forwards" --> L
    H -- "amount style" --> L
    L -- "rows kept" --> C
    C -- "rows to draw" --> B
    B -- "screen html" --> P
    L -- "lookup rows" --> R
    P -- "texts, timings" --> R
    R -- "turns" --> A
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph FIRM["Per firm"]
        HR["House rules<br/>version n"]
    end
    subgraph SIT["One sitting"]
        SE["Session<br/>snapshots version"] --> TU["Turn<br/>voice or text"]
        TU --> LK["Lookup<br/>data, name, briefing"]
        LK --> CE["Cache entry"]
        CE --> SC["Screen tool call"]
        SC --> TB["Table / comparison"]
        SC --> CH["Chart"]
        SC --> KT["Tiles"]
        LK --> SPK["Spoken money"]
    end
    subgraph REVIEW["Review"]
        TT["Turn timings"] --> AS["Activity screen"]
        FC["Figure check notes"] --> AS
    end
    HR --> SE
    HR --> SPK
    TU --> TT
    TU --> FC
```

- The firm's house rules feed every new session and the spoken money.
- One sitting produces turns, lookups, cache entries and screens.
- Review reads only stored rows: turns, lookups, notes, timings.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Screen tool | A tool that draws from a cached lookup instead of reading data | `show_chart(fc_k2, …)` | Not stored |
| Pivot | `show_table`'s optional layout: row label(s) × across × value | company × as of × value | Not stored |
| Across order | Time order if every across value is a date or month, else natural order | 31/03/2026, 30/06/2026 | Not stored |
| Change column | Last minus first across value, and % of first; exactly two across values | +5.5, +13.1% | Not stored |
| Duplicate cell | Two cached rows land in one pivot cell | Saffron × 31/03/2026 | Reported to the model |
| Chart | Chart.js config built by Rails from a cache entry | 3 lines, 4 points | Not stored |
| Tile | One figure from a cache entry: total, count or value | ₹4,20,00,000.00 | Not stored |
| Jarvis read tool | A lookup implemented by Jarvis, not an MCP tool, run as the user | `resolve_investor` | `jarvis_lookups` row |
| Name match | resolve answer: one / several / none | one: Bhavna Shah | Cache entry |
| Briefing | `what_changed` counts since a start time | 2 calls, ₹3.1 Cr | Cache entry |
| Spoken money | A money value rewritten for speech in the firm's style | "4.2 crore rupees" | Only in `for_model` |
| Cache entry | One lookup's rows for drawing, ≤ 500 rows, ≤ 256 KB | fc_k1 | Redis |
| Kept-entry list | A session's cache entries, newest 12 kept | fc_2 … fc_13 | Redis list |
| House rules | Per-firm amount style, decimals, English switch, preferences | v2 | `jarvis_house_rules` |
| House rules version | The audit version of the rules a session started with | 2 | `jarvis_sessions.house_rules_version` |
| Input mode | How the question arrived | text | `jarvis_turns.input_mode` |
| Split timings | release → first tool call → last tool answer → first word | 1200 / 400 / 800 ms | `jarvis_turns` |
| Figure note | One spoken figure: phrase, value, hedge, match | "about four crore" ok | `jarvis_turns.figure_notes` |
| Activity screen | GP list and detail of turns | Settings › Jarvis activity | Reads `jarvis_*` |

#### Pivot

- **What:** `show_table(call_ref, columns, title, pivot: {rows: [..1–2], across, value})`. Rails reshapes the cache entry's rows.
- **Why:** the owner: *"Comparison of KPIs between periods and across portfolio companies is not rendered column wise — it only displays rows which don't allow for comparison."*

| Rule | Example |
|---|---|
| Across values ordered by time when all parse as dates (ISO, the locale's `date.formats.default`, `%b %Y`, `%B %Y`) | "31/03/2026" before "30/06/2026" |
| Otherwise natural order (numbers inside text compared as numbers) | "Call 3" before "Call 10" |
| Row labels A → Z (case-insensitive), by the first then second label column | Kestrel, Nilgiri, Saffron |
| Change + % only with exactly two across values; % blank ("—") when the first is 0 or blank | +2.7, +28.7% |
| Total row only when every value is money in one currency (Phase 0 rule) | ₹2,40,00,000.00 |
| ≤ 12 across columns (newest kept when time-ordered, else first 12); ≤ 50 rows | "and 3 earlier periods" |
| A cell with n > 1 source rows shows "n values"; never sums or picks | "2 values" |

**Not covered:** filtering inside the pivot (the model narrows the lookup instead); sums of non-money numbers.

```mermaid
sequenceDiagram
    participant G as Gemini
    participant R as Rails
    participant C as Cache
    G->>R: show_table(fc_k1, pivot)
    R->>C: read fc_k1 (6 rows)
    R->>R: group by company × as of
    R->>R: order, cap, Change
    R-->>G: "table shown"
```

#### Jarvis read tool

- **What:** `resolve_investor`, `resolve_fund`, `resolve_portfolio_company`, `what_changed` — implemented in the Jarvis pack, declared beside the MCP tools, run as the user.
- **Why:** they answer voice problems (misheard names, a morning summary) that AI clients don't have; making them MCP tools would need ontology entries and would reach Claude clients too (YAGNI).
- **Rules:** on the YAML read list like any tool; counted against limits; one `jarvis_lookups` row each; cached so `show_table` can draw them; access only through `policy_scope` as `session.user`.
- **Not covered:** writes of any kind.

#### House rules

- **What:** one `JarvisHouseRule` per firm; versioned by its `Trackable` audits.

| Field | Enforced by | Example |
|---|---|---|
| Amount style | Rails (`JarvisSpokenMoney`) | Always crore and lakh |
| Spoken decimals | Rails (`JarvisSpokenMoney`) | 1 → "4.2 crore" |
| Always answer in English | Instruction only | on |
| Preferences (≤ 10 × 200) | Instruction only, after the fixed rules | "Say drawdown, not capital call" |

```mermaid
sequenceDiagram
    actor A as Arjun (admin)
    participant F as House rules form
    participant DB as jarvis_house_rules
    participant S as New session
    A->>F: save v2
    F->>DB: validate, save, audit v2
    S->>DB: read once at start
    S-->>S: instruction + version 2
```

- A change applies from the next session (the instruction is locked into the Gemini token at start). Same rule as Phase 0's allowances (D9).
- **Not covered:** voice edits (dropped 17/12/2026); anything that widens tools or access.

#### Figure check (speech-aware)

- **What:** `JarvisSpokenNumber` turns spoken phrases into numbers; `JarvisFigureCheck` matches them.

| Spoken | Parsed | Stated unit | Hedge | Tolerance |
|---|---|---|---|---|
| "approximately three hundred seventy-five crore" | 3,750,000,000 | 1 crore | yes | max(1%, 0.5 crore) |
| "seven lakh fifty thousand" | 750,000 | 1 thousand | no | 1% |
| "about 4.2 crore" | 42,000,000 | 0.1 crore | yes | max(1%, 0.05 crore) |
| "four point two crore" | 42,000,000 | 0.1 crore | no | 1% |

- Hedges: about, approximately, around, roughly, nearly, almost, close to, लगभग, करीब (within 3 words before the figure).
- **Not covered:** Hindi number words ("साढ़े चार"); counts and years (unchanged Phase 0 rule: small plain numbers are not money).

#### Split timings

```mermaid
timeline
    title Turn 3 (first word 2.4 s)
    0 ms : release Space
    1200 ms : first toolCall arrives
    1600 ms : last toolResponse sent
    2400 ms : first audio chunk
```

- Browser marks: `first_tool_ms` = release → first `toolCall`; `tools_ms` = first `toolCall` → last `toolResponse`; `after_tools_ms` = last `toolResponse` → first audio. Turns with no tool call leave the first two null.
- Server marks per lookup: `duration_ms` (tool, Phase 0), `server_ms` (whole request), `for_model_bytes` (size sent back). These show whether 12.7 s was the model or an 81-row payload.

### Walkthrough: one example, start to finish

Meera (GP, Demo Capital) on 18/12/2026; Arjun (admin) set house rules v2 at 09:40. Shared setup: [business-rules.md](business-rules.md#shared-setup). Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started.

```mermaid
timeline
    title Meera's sitting, 18-12-2026
    09h58 : Start, rules v2
    09h59 : What changed : briefing
    10h02 : Compare revenue : table, chart
    10h04 : Arora? : asks which
    10h05 : How do you know
    10h07 : Types a question
```

**Phase A — start and briefing**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 09:58 | Alt+J, Start | the session box (②) reads house rules (⑨) v2, renders the instruction, snapshots version 2 | ✓&nbsp;Start<br>**●&nbsp;Ask**<br>○&nbsp;Review |
| 2 | 09:59 | "What changed since yesterday?" | voice (③) calls `what_changed`; the runner (④) counts as Meera since 17/12 04:00; cache (⑤) keeps 4 rows; spoken total "3.1 crore rupees" written in v2's style | ✓&nbsp;Start<br>**●&nbsp;Ask**<br>○&nbsp;Review |

**Phase B — comparison, a name, evidence**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 3 | 10:02 | "Compare revenue, March against June" | `list_portfolio_kpis` → 6 rows (④→⑤); `show_table` with pivot and `show_chart` (⑥) | Same as row 2 |
| 4 | 10:02 | Table + chart drawn | pivot: Change 47.5 − 42.0 = 5.5; 5.5 ÷ 42.0 = 13.1% | Same as row 2 |
| 5 | 10:04 | "What has Arora committed?" | `resolve_investor("Arora")` → several (2) | Same as row 2 |
| 6 | 10:04 | Jarvis: "Arora Holdings or Arora Family Trust?" — **mistake caught** | no data lookup yet; nothing guessed | Same as row 2 |
| 7 | 10:04 | "Holdings" | commitments lookup filtered to Arora Holdings; tile ₹2,50,00,000.00 | Same as row 2 |
| 8 | 10:05 | "How do you know?" | `explain_last_answer` reads `jarvis_lookups` of turn 4 | Same as row 2 |

**Phase C — noisy room, a stall, review**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 9 | 10:07 | Types "who is late on call 4", Speak answers off | panel (①) sends text over the same socket; no audio played | Same as row 2 |
| 10 | 10:07 | **Stall:** the 13th lookup of the session | cache (⑤) drops fc_1; a later "show the first table again" answers "unknown lookup reference"; Jarvis re-runs the lookup | Same as row 2 |
| 11 | 10:08 | Turn report posted | ⑦ stores timings, input text, figure notes | ✓&nbsp;Start<br>✓&nbsp;Ask<br>**●&nbsp;Review** |
| 12 | 10:30 | Arjun opens Jarvis activity | ⑧ lists the firm's turns; detail shows 1.2 / 0.4 / 0.8 s | ✓&nbsp;Start<br>✓&nbsp;Ask<br>✓&nbsp;Review |

```
┌ Jarvis ─────────────────────────────── ● Speaking ── [End] ┐
│ ┌ Revenue (Saffron Foods) ┐                                 │
│ Portfolio KPIs · name contains Revenue · 18/12/2026 10:02   │
│ Portfolio company │ 31/03/2026 │ 30/06/2026 │ Change │  %   │
│ Kestrel Labs      │   18.2     │   16.9     │  −1.3  │ −7.1%│
│ Nilgiri Health    │    9.4     │   12.1     │  +2.7  │+28.7%│
│ Saffron Foods     │   42.0     │   47.5     │  +5.5  │+13.1%│
│ [line chart: 3 series, 2 points]                            │
└─────────────────────────────────────────────────────────────┘
```

**What to notice**
- The model never typed a figure: rows ④→⑤, layout and arithmetic ⑥.
- The name lookup stopped a confident wrong answer (row 6).
- House rules reached the session once, at start (row 1), and the spoken money (row 2).
- The activity screen (⑧) reads only server rows plus the browser's texts and timings.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Model names columns, Rails supplies figures | Pivot, chart and tiles read only the cache | [⑥](#⑥-screen-builders) |
| 2 | One cache, bigger, bounded | 500 rows to build; 50 to show; 12 entries; 256 KB | [⑤](#⑤-result-cache) |
| 3 | Jarvis's own read tools | Names and briefing, as the user, counted and recorded | [④](#④-lookup-runner) |
| 4 | Rules split by who enforces them | Money style in Rails; tone in the instruction | [⑨](#⑨-house-rules) |
| 5 | Review is server truth plus labelled browser text | Timings split; figure notes | [⑦](#⑦-turn-record-and-figure-check), [⑧](#⑧-jarvis-activity-screen) |

**FAQ**

| Question | Answer |
|---|---|
| Why not let Gemini emit chart JSON? | Figures and labels would be model-typed; the screen must show database numbers (Phase 0 D5). |
| Why not a separate `show_comparison` tool? | Every extra tool costs tool-choice accuracy (risk R3); a pivot argument reuses `show_table`'s call_ref, header and caps. |
| Do the new screens need a new pack? | No. Everything lives in `app/packs/ai/jarvis/` (exists, autoloaded). |
| Does anything write business data? | No. Only Jarvis's own records and the house rules. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    P["① jarvis/_panel + jarvis_controller.js<br/>gemini_live_client.js<br/><i>voice or text, tiles, table, chart</i>"]:::mod
    S["② JarvisSessionsController<br/>JarvisInstruction · JarvisTokenService<br/><i>gate, rules, 15 min</i>"]:::mod
    V["③ Gemini Live API<br/><i>hears, picks tools, speaks</i>"]:::reuse
    L["④ JarvisToolRunner<br/>JarvisNameResolver · JarvisBriefing<br/>JarvisSpokenMoney<br/><i>reads as the user</i>"]:::mod
    C["⑤ JarvisResultCache<br/><i>≤ 500 rows, 12 entries</i>"]:::mod
    B["⑥ JarvisAnswerTable · JarvisPivot<br/>JarvisAnswerChart · JarvisKpiTiles<br/>JarvisEvidence<br/><i>screen html</i>"]:::new
    R["⑦ JarvisTurnsController#create<br/>JarvisFigureCheck · JarvisSpokenNumber<br/><i>texts, timings, notes</i>"]:::mod
    A["⑧ JarvisTurnsController#index/#show<br/>JarvisTurnPolicy · JarvisTurnFilter<br/><i>activity screen</i>"]:::new
    H["⑨ JarvisHouseRulesController<br/>JarvisHouseRule (Trackable)<br/><i>firm's preferences</i>"]:::new
    H -- "rules + version" --> S
    S -- "token, instruction" --> P
    P -- "PCM / realtimeInput.text" --> V
    V -- "toolCall" --> P
    P -- "POST tool_calls" --> L
    H -- "amount_style" --> L
    L -- "write(call_ref)" --> C
    C -- "read(call_ref)" --> B
    B -- "screen_html" --> P
    L -- "JarvisLookup" --> R
    P -- "POST turns" --> R
    R -- "jarvis_turns" --> A
    click P "#①-panel" "Open card ①"
    click S "#②-session-and-instruction" "Open card ②"
    click V "#③-voice-service" "Open card ③"
    click L "#④-lookup-runner" "Open card ④"
    click C "#⑤-result-cache" "Open card ⑤"
    click B "#⑥-screen-builders" "Open card ⑥"
    click R "#⑦-turn-record-and-figure-check" "Open card ⑦"
    click A "#⑧-jarvis-activity-screen" "Open card ⑧"
    click H "#⑨-house-rules" "Open card ⑨"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Also modified outside the picture: `JarvisToolDeclarations` (new tools), `jarvis_tools.yml` (read list), `JarvisSpikeScore` + a console question set, `JarvisDemoSeed` (KPIs), `layouts/modernize/_company_menus` (two menu entries), `documents` index. Exact files: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Panel | `jarvis/_panel`, `jarvis_controller.js`, `gemini_live_client.js` | Text box, Speak answers switch, tiles/table/chart areas, timing marks | Browser | Nothing about data | [①](#①-panel) |
| ② | Session and instruction | `JarvisSessionsController`, `JarvisInstruction`, `jarvis_instruction.md.erb`, `JarvisTokenService` | Puts house rules and the honesty rule into the instruction; snapshots the version | Start / reconnect | Which rules a session follows | [②](#②-session-and-instruction) |
| ③ | Voice service | Gemini Live | Speech, tool choice, text input | Live | Which tool | [③](#③-voice-service) |
| ④ | Lookup runner | `JarvisToolRunner`, `JarvisToolAllowlist`, `JarvisNameResolver`, `JarvisBriefing`, `JarvisSpokenMoney` | Runs MCP and Jarvis read tools; adds spoken money; measures | Request | Allowed? limits? | [④](#④-lookup-runner) |
| ⑤ | Result cache | `JarvisResultCache` | Keeps ≤ 500 rows / 256 KB per entry, newest 12 entries | Request | What to drop | [⑤](#⑤-result-cache) |
| ⑥ | Screen builders | `JarvisAnswerTable`, `JarvisPivot`, `JarvisPeriodOrder`, `JarvisAnswerChart`, `JarvisKpiTiles`, `JarvisEvidence`, partials | Builds table, comparison, chart, tiles, evidence card | Request | Layout, caps, what to refuse | [⑥](#⑥-screen-builders) |
| ⑦ | Turn record | `JarvisTurnsController#create`, `JarvisTurn`, `JarvisFigureCheck`, `JarvisSpokenNumber` | Stores texts, timings, input mode; checks spoken figures | Request | ok / mismatch / none | [⑦](#⑦-turn-record-and-figure-check) |
| ⑧ | Activity screen | `JarvisTurnsController#index/#show`, `JarvisTurnPolicy`, `JarvisTurnFilter`, views | Lists and shows turns | Request | Who sees whose turns | [⑧](#⑧-jarvis-activity-screen) |
| ⑨ | House rules | `JarvisHouseRulesController`, `JarvisHouseRule`, `JarvisHouseRulePolicy`, form | Edits the firm's rules | Request | Valid? admin? | [⑨](#⑨-house-rules) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant B as Browser ①
    participant S as Sessions ②
    participant G as Gemini ③
    participant T as ToolRunner ④
    participant C as Cache ⑤
    participant SB as Screen builders ⑥
    participant R as Turns ⑦
    M->>B: Alt+J, Start
    B->>S: POST /jarvis_sessions
    S->>S: JarvisHouseRule.for(entity), instruction, version
    S-->>B: token, instruction
    M->>B: "compare revenue march vs june"
    B->>G: audio, activityEnd (t0)
    G-->>B: toolCall list_portfolio_kpis (t1)
    B->>T: POST tool_calls
    T->>T: McpToolBridge as Meera, spoken money, timing
    T->>C: write fc_k1 (6 rows)
    T-->>B: for_model
    B->>G: toolResponse
    G-->>B: toolCall show_table(pivot) + show_chart
    B->>T: POST tool_calls (each)
    T->>SB: JarvisPivot / JarvisAnswerChart
    SB->>C: read fc_k1
    T-->>B: screen_html
    B->>G: toolResponse (t2)
    G-->>B: first audio (t3)
    B->>R: POST turns (timings t1-t0, t2-t1, t3-t2)
    R->>R: JarvisFigureCheck with notes
```

### Lifecycles

```mermaid
stateDiagram-v2
    [*] --> no_record: firm never saved
    no_record --> versioned: admin saves<br/>version 1
    versioned --> versioned: admin saves<br/>next version
```

- House rules: `no_record` = defaults (derived); each save is a new audit version (stored in `audits`). Rows are never deleted by users.

```mermaid
stateDiagram-v2
    [*] --> kept: lookup ok
    kept --> dropped: 13th entry<br/>or size cap
    kept --> expired: session ends
    dropped --> [*]
    expired --> [*]
```

- Cache entries: Redis only; "dropped" and "expired" both answer "unknown lookup reference".
- Phase 0 lifecycles (session open/ended/expired, lookup outcome) are unchanged.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Jarvis panel | Captions, table | + text box, Speak answers, tiles, chart, evidence card, "My activity" | GP users with Jarvis |
| Settings › Jarvis activity | — | New list + detail | Admins: firm; others: own |
| Settings › Jarvis house rules | — | New form + history | Firm admins |

**Main journey — reviewing a flagged answer**

```
┌ Settings › Jarvis activity ⓘ ─────────────────────────────────────┐
│ ① [Turns 42] [Flagged figures 1] [Refused/failed 2] [Median 1.9 s]│
│ ② From [11/12/2026] To [18/12/2026] Person ▾ Figure check ▾ …     │
│ ③ 18/12/2026 10:02 Meera Iyer "compare revenue…" 1 lookup  ok     │
│   18/12/2026 09:12 Meera Iyer "undrawn on fund two" …   mismatch  │
│ ④ ‹ 1 2 ›                                                         │
└───────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the screen | Cards over the last 7 days |
| ② | picks Figure check: Mismatch | Cards and list narrow to 1 turn |
| ③ | clicks the row | Detail: timing bar, lookups, figure notes |
| ④ | pages | 25 rows a page |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Jarvis activity (index) | index | `security_events/index` + `_grid_stats` + `_filter` | Settings › Jarvis activity | none | GET form reloads the page (as Security Events); no row actions | 4 cards from one grouped query over the filtered turns | date range, person (admins), figure check, lookups, input, text search | none (read-only) | title ⓘ "Every question Jarvis was asked, what it said and what it looked up"; card tooltips; empty state "No Jarvis activity in this period." | yes (`container-fluid`) |
| Jarvis activity (turn) | show | `capital_calls/show` + `_show` (container-fluid mw-100) | Settings › Jarvis activity › Turn 3 | none | none | none | none | "Back to list" | timing bar tooltips name each part | yes |
| Jarvis house rules | form | `FormCard` in `NewCard` (col-md-8) | Settings › Jarvis house rules | none | form submit, flash | none | none | Save / Cancel | field tooltips; note on PAN/bank/address; history list below | no (NewCard) |
| Panel additions | card parts | Phase 0 panel; tiles copy `security_events/_grid_stats` cards; chart copies `report_builder/_report_chart` card | — | — | `screen_html` swapped by the controller | tiles = values from cache | text box | — | text box placeholder "Type a question" | panel width |

- Toggles: "Always answer in English" and "Speak answers" use `.ios-toggle` (`custom/ios_toggle.scss`).
- No new CSS except: the panel's two-column answer row (table | chart) and its stacking under 768 px, in `custom/jarvis.scss`, from theme variables.

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D10 | Pivot is an argument of `show_table` | One tool, same header and caps |
| D11 | One ordering helper for pivot and chart | Periods in time order everywhere |
| D12 | Cache 500 rows, 256 KB, newest 12 entries | Comparisons need the source rows; Redis stays bounded |
| D13 | Charts built by Rails, drawn by `chart-renderer` | Server figures; reuse Report Builder's pattern |
| D14 | Tiles reference (call_ref, column, pick) | Same no-model-figures rule |
| D15 | Name lookups and briefing are Jarvis read tools | Voice-only needs; no ontology change |
| D16 | Name matching is string work in Ruby | Bounded list; stdlib Jaro–Winkler; no gem |
| D17 | Briefing: counts + 5 newest, indexed, bounded window | Fast on large tables |
| D18 | Spoken money written by Rails in the firm's style | Models misread "4.20 Cr" |
| D19 | Figure check parses speech, hedges widen tolerance | Stop flagging right answers |
| D20 | Timings split in the browser, sizes on the server | Find the 12.7 s |
| D21 | Activity screen copies Security Events; admins all, users own | Known pattern, clear privacy rule |
| D22 | House rules: one row per firm, audited, snapshotted | Versioned without a versions table |
| D23 | Text input over the same Live socket | Same session, tools and audit |
| D24 | Honesty in the instruction, measured by the score | Can't be enforced; can be scored |

#### D10. Pivot is an argument of `show_table`

- **Problem:** "Compare revenue Q1 vs Q2" draws 6 rows; the owner wants columns.
- **Decision:** `show_table` gains optional `pivot: {rows, across, value}`; `JarvisAnswerTable` hands off to `JarvisPivot` when present.
- **Why:**
  - Same call_ref lookup, header line (`JarvisFilterLabel`), caps and money format.
  - One fewer tool for the voice model (R3).
- **Not chosen:** a `show_comparison` tool (more tools, duplicated header/caps); pivoting in SQL through MCP `group_by` (aggregates, not cells; KPI ransackers can't group — CLAUDE.md MCP note).
- **Where:** `JarvisToolDeclarations::SHOW_TABLE`, `JarvisAnswerTable`, `JarvisPivot`.

#### D11. One ordering helper

- **Problem:** KPI `as_of` comes back as a locale string ("31/03/2026"); sorting as text puts 30/06 before 31/03.
- **Decision:** `JarvisPeriodOrder.sort(values)` parses ISO, `I18n.t("date.formats.default")`, `%b %Y`, `%B %Y`; all parse → by date; else natural sort.
- **Why:** pivot columns and chart x-axis agree; one place to extend (e.g. "Q1 FY27" later).
- **Not chosen:** sorting by the tool's row order (the model's `sort` argument varies).
- **Where:** `JarvisPeriodOrder`, used by `JarvisPivot`, `JarvisAnswerChart`.

#### D12. Cache 500 rows, bounded

- **Problem:** `JarvisResultCache::MAX_ROWS = 50` is shared by storage and display; a 3-company × 4-quarter × 5-KPI lookup (60 rows) loses rows before the pivot sees them. MCP data managers return up to `DEFAULT_QUERY_LIMIT = 500`.
- **Decision:** split constants: `MAX_CACHED_ROWS = 500`, `MAX_ENTRY_BYTES = 256 KB` (rows trimmed to fit, `cut: true`), `MAX_ENTRIES = 12` per session (a Redis list of call_refs; the 13th evicts the oldest); `JarvisAnswerTable::MAX_SHOWN_ROWS = 50`. TTL unchanged (session time left, ≤ 15 min).
- **Why:**
  - 500 matches what a tool can return, so a pivot never misses source rows.
  - Worst case per session ≈ 12 × 256 KB ≈ 3 MB for ≤ 15 min; typical entries are 2–40 KB. 50 concurrent worst-case sessions ≈ 150 MB, an upper bound, not an expectation.
  - Scalar columns only (Phase 0) keep entries small.
- **Not chosen:** compressing entries (saves memory, adds CPU and complexity; revisit if Redis memory alerts); re-running the tool for a pivot (latency, different rows); MySQL (rows must never be persisted).
- **Where:** `JarvisResultCache`, `JarvisAnswerTable`.

#### D13. Charts built by Rails, drawn by `chart-renderer`

- **Problem:** Jarvis claimed it "cannot plot"; letting the model write chart code (as `ChartAgentService` does) breaks "screen = database".
- **Decision:** `JarvisAnswerChart.build(entry, x:, y:, series:, kind:)` returns a Chart.js config (shape of `ReportBuilderChartSuggestion#chart`), rendered by `jarvis/_answer_chart` (copy of `report_builder/_report_chart`) into `screen_html`; the existing `chart-renderer` Stimulus controller connects when the HTML is inserted.
- **Why:**
  - Chart.js is already pinned and preloaded; `chart-renderer` already takes a server-built JSON spec.
  - Labels go into a canvas, not the DOM, and the spec is an ERB-escaped attribute.
- **Not chosen:** Chartkick + Highcharts like `KpisHelper#flexible_kpi_chart` (Ruby helpers render inline scripts per chart; harder to swap inside a JSON response); model-written configs.
- **Where:** `JarvisAnswerChart`, `jarvis/_answer_chart.html.erb`, `chart_renderer_controller.js` (reused).

#### D14. Tiles reference (call_ref, column, pick)

- **Problem:** `show_kpis(items)` with model-typed values would put model figures on screen.
- **Decision:** each item is `{label, call_ref, column?, pick: total|count|value, match?: {column, equals}}`; `JarvisKpiTiles` resolves it from the cache; failures are notes, not tiles.
- **Why:** same rule as the table; `count` uses the entry's full `total` (not the 50 shown).
- **Not chosen:** free `value` strings; arithmetic between tiles (Phase 2b's verified key figures).
- **Where:** `JarvisKpiTiles`, `jarvis/_kpi_tiles.html.erb`.

#### D15. Name lookups and briefing are Jarvis read tools

- **Problem:** voice needs "who did you mean?" and "what changed?"; MCP has neither.
- **Decision:** a `jarvis_tools:` section in `jarvis_tools.yml` lists Jarvis's own tools; `JarvisToolAllowlist` merges them with the MCP ones; `JarvisToolRunner` dispatches by name to `JarvisNameResolver` / `JarvisBriefing` with `session.user`.
- **Why:**
  - Counted, recorded, idempotent by call_ref and cached exactly like MCP lookups (no second runner).
  - Access only through `Pundit.policy_scope(user, …)`, as the MCP data managers do.
- **Not chosen:** new MCP tools (ontology YAML + exposure to every AI client; no second caller today).
- **Where:** `jarvis_tools.yml`, `JarvisToolAllowlist`, `JarvisToolRunner`, `JarvisToolDeclarations`.

#### D16. Name matching is string work in Ruby

- **Problem:** "Bhawna"/"Bhavna", "Iyyer", "अनिल कुलकर्णी", "Fund two", "Mehta and Sons".
- **Decision:** `JarvisNameResolver`: load candidates `(id, name)` from the user's policy scope (≤ 20,000; above that, prefilter with `LIKE` on 3-letter stems of each folded token, ≤ 2,000); fold both sides (Devanagari → Latin table, lower case, strip diacritics/titles/legal suffixes, `&` → and, number words/Roman numerals → digits, Indian spelling folds: aa→a, ee→i, oo→u, w→v, ph→f, th→t, dh→d, doubled letters once); score = max(`DidYouMean::JaroWinkler` of full strings, best token-set match); one = best ≥ 0.90 and ≥ 0.05 ahead of the next; several = ≥ 0.75 (≤ 5); none = nearest ≥ 0.60 (≤ 3).
- **Why:** deterministic, testable, no network; `DidYouMean` ships with Ruby; normalisation ideas reuse `DealStakeholderMatcher` / `BankNameMatch`.
- **Not chosen:** MySQL `SOUNDEX` (English-only, poor for Indian names); a search engine (new infra); an LLM call (non-deterministic, slow).
- **Where:** `JarvisNameResolver`, `JarvisNameFold`.

#### D17. Briefing bounded

- **Problem:** "since yesterday" across payments and documents can scan large tables (CLAUDE.md).
- **Decision:** `JarvisBriefing.call(user:, since:)` — four kinds, each one `count` + one `limit(5)` newest names, under `policy_scope`: capital calls `created_at`; remittance payments `payment_date` (indexed) with `sum(amount_cents)`; investor KYCs `updated_at` (entity-indexed, modest); documents `created_at` (new index `documents (entity_id, created_at)`). Window: previous session start clamped to [now − 7 d, now − 24 h]; explicit `since` up to 31 d.
- **Why:** fixed query count (≤ 14); no audit-table reads (`audits` is huge).
- **Not chosen:** reading `audits` for "what changed" (unbounded, per-row decoding); a nightly digest table (Phase 3 briefings).
- **Where:** `JarvisBriefing`, migration on `documents`.

#### D18. Spoken money by Rails

- **Problem:** models misread "₹1,10,00,000.00" / "4.20 Cr" (roadmap §3).
- **Decision:** `JarvisSpokenMoney.say(amount, currency, style:, decimals:)`; `JarvisToolRunner` adds `<col>_spoken` siblings for money values when rows ≤ 50, and a `summary: {row_count, totals: {col: {value, spoken}}}` block always.
- **Why:** the firm's style is enforced, not hoped for; the figure check later reads the same words.
- **Not chosen:** replacing the money strings (the model loses exact values); spelling numbers as words ("four point two") — digits plus unit read fine and keep payloads short.
- **Where:** `JarvisSpokenMoney`, `JarvisToolRunner#for_model`.

#### D19. Speech-aware figure check

- **Problem:** two correct answers flagged (number words; compound lakh + thousand).
- **Decision:** `JarvisSpokenNumber.scan(text)` → `[{phrase, value, unit, hedged}]`; `JarvisFigureCheck` tolerance = 1%, or max(1%, half the stated unit) when hedged; stores `figure_notes`.
- **Why:** deterministic; explains itself on the activity screen.
- **Not chosen:** asking an LLM to judge (non-deterministic); a blanket 5% tolerance (hides real errors).
- **Where:** `JarvisSpokenNumber`, `JarvisFigureCheck`, `jarvis_turns.figure_notes`.

#### D20. Split timings

- **Problem:** first answer 12.7 s, no breakdown.
- **Decision:** the browser reports three marks; the server stores `server_ms` and `for_model_bytes` per lookup.
- **Why:** model think time and payload size are visible only at the edges; the server can't see Gemini.
- **Not chosen:** server-only timing (misses model time); trimming payloads now (measure first, owner's words: "measure where the time goes").
- **Where:** `jarvis_controller.js`, `JarvisTurnsController#create`, `JarvisToolRunner`.

#### D21. Activity screen copies Security Events

- **Problem:** QA used the console in Phase 0; firms need to see and trust Jarvis (G6).
- **Decision:** `JarvisTurnsController#index/#show` with `JarvisTurnFilter` (like `SecurityEventFilter`), `_grid_stats`-style cards, pagy 25. `JarvisTurnPolicy::Scope`: company_admin → firm's turns; a user passing `AiSelfGpUser` → own turns; else none. Index allowed when the firm has `enable_jarvis` on or still holds `jarvis_sessions`.
- **Why:** an audit-trail screen already exists in this shape; one privacy rule, enforced in the scope.
- **Not chosen:** ag-grid (no row actions or column picking needed; Security Events is the nearer twin); CapHive staff access (privacy; console remains for incidents).
- **Where:** `JarvisTurnsController`, `JarvisTurnPolicy`, `JarvisTurnFilter`, views.

#### D22. House rules: one row per firm, audited

- **Problem:** firms speak about money differently; G4 wants "versioned, readable".
- **Decision:** `jarvis_house_rules` (unique `entity_id`), `include Trackable.new(associated_with: :entity)`; version = the record's audit version; sessions snapshot it in `house_rules_version`.
- **Why:** history and before → after come free from `audited`; no versions table; snapshot ties each turn to the rules it ran under.
- **Not chosen:** columns on `entity_settings` (firm-admin editable vs CapHive-only fields mixed in one form; Phase 0 D9 keeps that form CapHive's); a versions table (YAGNI).
- **Where:** `JarvisHouseRule`, `JarvisHouseRulesController`, `JarvisInstruction`, `jarvis_sessions.house_rules_version`.

#### D23. Text input over the same socket

- **Problem:** noisy rooms; meetings.
- **Decision:** `gemini_live_client.js#sendText(text)` sends a text turn (Live `realtimeInput.text`; falls back to `clientContent` if the first real run shows otherwise); the panel marks the turn `input_mode: "text"`; "Speak answers" off mutes playback only.
- **Why:** same session, tools, limits and audit; no second chat path.
- **Not chosen:** a REST text endpoint with a text model (a second brain — that is Phase 2b's typed mode).
- **Where:** `gemini_live_client.js`, `jarvis_controller.js`, `jarvis_turns.input_mode`.

#### D24. Honesty in the instruction, scored

- **Problem:** Jarvis offered to "manage capital calls".
- **Decision:** a fixed instruction rule ("You can only look things up and show them…"); a `console` question set with three read-only questions; `JarvisSpikeScore` gains a set name and an "offered an action" check (regex over spoken text).
- **Why:** the model's words can't be blocked before they're heard; they can be measured every release.
- **Not chosen:** filtering spoken output (impossible for live audio).
- **Where:** `jarvis_instruction.md.erb`, `jarvis_console_questions.yml`, `JarvisSpikeScore`.

**FAQ**

| Question | Answer |
|---|---|
| Why keep display at 50 when the cache holds 500? | 50 is a screen bound (Phase 0 decision); bigger tables belong on real screens. |
| Can the pivot or chart show rows the user can't see? | No. They read only the cache, filled by lookups run as the user. |
| Why not let admins set "never read PAN"? | PAN, bank and address are ontology `unavailable` fields; no lookup returns them. The form says so. |
| What if the Live API rejects `realtimeInput.text`? | `clientContent` is the fallback; confirmed on the first real run (task 7.2). |

---

## 3. One card per box

### ① Panel

Adds a text box, a Speak answers switch, tile and chart areas, an evidence card slot and timing marks to the Phase 0 panel (dashboard card and floating panel alike).

| Owns | Reads / receives | Produces |
|---|---|---|
| Answer area layout, text input, mute, timing marks | `screen_html` with `data-jarvis-slot` (`table` / `chart` / `tiles` / `evidence`), `replace_chart` | Text turns, turn reports with split timings and `input_mode` |

- Slots: `screen_html` carries its slot; the controller swaps tiles and chart, and keeps Phase 0's table history.
- New turn clears tiles, chart and evidence; table moves to history (E178).
- Text box: `<textarea maxlength=500>`; Enter sends, Shift+Enter newline; Space never talks while it has focus (E179); caption "You typed:" via `textContent` (X131).
- Speak answers: `.ios-toggle`; off drops audio chunks before playback (E176); state per sitting.
- Timing marks: `t0` release/send, `t1` first `toolCall`, `t2` last `toolResponse`, `t3` first audio; Phase 0's 30 s "didn't answer" guard unchanged.
- "My activity ›" links to `jarvis_turns_path`.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| — | `jarvis_controller.js` | as above | — |

**Worked examples:** [business-rules § 8](business-rules.md#8-panel-typing-silent-answers-drawing--phase-7) — H118, H119, E176–E179, X131.

**FAQ**

| Question | Answer |
|---|---|
| Does muting stop Gemini producing audio? | No; the response modality is locked to audio in the token. Muting only skips playback. |
| Does the chart redraw on reconnect? | No; it is plain server HTML; `chart-renderer` connects once. |

### ② Session and instruction

Puts the house rules, the honesty rule and the new screen-tool rules into the instruction, and records which rules version a session used.

| Owns | Reads / receives | Produces |
|---|---|---|
| Instruction text, `house_rules_version` snapshot | `JarvisHouseRule.for(entity)` (one query), user, page ref | Token with locked instruction; session row |

- Instruction order: identity/date/page (Phase 0) → fixed rules (Phase 0 + new) → "House rules of <firm> (version n). Follow them unless they conflict with the rules above:" block.
- New fixed rules (in `jarvis_instruction.md.erb`):
  - "You can only look things up and show them. You cannot create, change, send, approve or manage anything. If asked, say so and name the screen where it can be done."
  - "When the user names an investor, fund or portfolio company, call the matching resolve tool first. If it answers several, ask which one. If none, say what you heard."
  - "To compare periods or companies, call show_table with pivot. To show a trend, call show_chart. For up to four headline figures, call show_kpis."
  - "Read amounts from the _spoken fields and summary totals."
  - "When asked how you know, call explain_last_answer."
- The Phase 0 sentence implying charts are impossible is removed (E131).
- Reconnect re-mints with the **session's** stored instruction inputs (version snapshot), not the latest rules (E128).

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/jarvis_sessions` | `create` | + rules, + version | unchanged shape |
| POST `/jarvis_sessions/:id/reconnect` | `reconnect` | uses the snapshotted version's rules | unchanged |

**Worked examples:** [business-rules § 3](business-rules.md#3-house-rules-spoken-money-and-the-instruction--phase-3) — H107, E128, E129, E131, E132.

**FAQ**

| Question | Answer |
|---|---|
| How does reconnect get the old rules if an admin changed them? | `JarvisHouseRule#rules_at(version)` rebuilds them from the audit's `audited_changes`; no extra table. |
| Can a preference break out of its block? | Each line is flattened (`JarvisInstruction.line`), length-capped and prefixed "- "; the block states fixed rules win. |

### ③ Voice service

Gemini Live, unchanged except for more declarations and text input.

| Owns | Reads / receives | Produces |
|---|---|---|
| Speech, tool choice | Audio or text, tool responses | Audio, transcripts, tool calls |

- Declarations: Phase 0's MCP list + `show_table` (with pivot) + `show_chart`, `show_kpis`, `explain_last_answer`, `resolve_investor`, `resolve_fund`, `resolve_portfolio_company`, `what_changed` (≈ 38 tools; risk R3).
- Text input: `realtimeInput.text` (to confirm on the first real run).

**Worked examples:** exercised by the console question set ([business-rules § 9](business-rules.md#9-console-question-set--phase-7)).

**FAQ**

| Question | Answer |
|---|---|
| Will 8 more tools hurt accuracy? | Possibly (R3). The console set measures it; trim MCP list entries before trimming new tools. |

### ④ Lookup runner

Runs MCP tools and Jarvis read tools as the user; adds spoken money; measures.

| Owns | Reads / receives | Produces |
|---|---|---|
| Dispatch, spoken money, `server_ms`, `for_model_bytes` | `{call_ref, name, args, turn_seq}` | `{for_model, screen_html?}`, `JarvisLookup`, cache entry |

```mermaid
flowchart TD
    A["POST tool_calls"] --> B{"screen tool?"}
    B -- "show_*,<br/>explain" --> SB["⑥ builders<br/>not counted"]
    B -- "no" --> D{"repeat<br/>call_ref?"}
    D -- "yes" --> RP["replay (E4)"]
    D -- "no" --> E{"on read list?"}
    E -- "no" --> X["refused"]
    E -- "yes" --> F{"limits?"}
    F -- "no" --> X2["refused: limit"]
    F -- "yes" --> G{"Jarvis tool?"}
    G -- "resolve_*" --> NR["JarvisNameResolver"]
    G -- "what_changed" --> BR["JarvisBriefing"]
    G -- "MCP" --> MB["McpToolBridge"]
    NR & BR & MB --> SM["spoken money,<br/>summary"]
    SM --> CW["⑤ write,<br/>lookup row"]
```

- Jarvis tools validate their own args (name 1–100 chars; `since` a past ISO date) and answer errors as `outcome: error`, not counted (X115, X118, X120) — same as an MCP validation error in Phase 0.
- `resolve_*` rows cached as `[{id, name, score}]`; `what_changed` as `[{kind, count, total, names}]`.
- `server_ms` measured around the whole `call`; `for_model_bytes = for_model.to_json.bytesize`.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| POST `/jarvis_sessions/:id/tool_calls` | `create` | as above | `{for_model, screen_html?, slot?, replace_chart?}` |

**Role → access:** unchanged from Phase 0 card ④ (own open session; tools as `session.user`; `entity_id` from the session).

**Worked examples:** [§ 4](business-rules.md#4-name-resolution--phase-4) H109–H111, E133–E142, X115–X118; [§ 5](business-rules.md#5-briefing--phase-4) H112, E143–E151, X119–X121; [§ 3](business-rules.md#3-house-rules-spoken-money-and-the-instruction--phase-3) H108, E123–E127; E161.

**FAQ**

| Question | Answer |
|---|---|
| Why does a name lookup count against limits? | It reads data; a loop of resolves must be stopped like any lookup. |
| Why `payment_date` and not `created_at` for payments? | "Received" means paid; `payment_date` is indexed; `created_at` is not. |
| Why ≥ 24 h back if the last session was 2 h ago? | "Since yesterday" should mean at least a day; a 2-hour window would usually say "nothing". |

### ⑤ Result cache

| Owns | Reads / receives | Produces |
|---|---|---|
| `jarvis:result:<sid>:<ref>` entries, `jarvis:results:<sid>` list | Rows from ④ | Entries for ⑥ |

- Entry: tool, args, columns, rows (≤ 500, scalar), `total` (full count), `cut` (true when trimmed by bytes), `fetched_at`.
- Write: serialize; while `bytesize > 256 KB` drop rows from the end (binary halving), set `cut`; `RPUSH` the ref; if list length > 12, `LPOP` the oldest and `DEL` its entry; TTL on both = session time left.
- Read unchanged; a dropped entry reads nil → "unknown lookup reference" (E111).

**Worked examples:** [§ 1](business-rules.md#1-result-cache-and-comparison-tables--phase-1) — E110–E113.

**FAQ**

| Question | Answer |
|---|---|
| Why 12 entries? | A turn uses 1–3 lookups; 12 covers the last few turns ("show that again") without unbounded growth. |
| What if Redis is down? | Phase 0 rule: write skipped, tables answer "unknown lookup reference". |

### ⑥ Screen builders

Turn cache entries into HTML for the panel. None counts as a lookup; none writes a `jarvis_lookups` row.

| Owns | Reads / receives | Produces |
|---|---|---|
| Pivot, chart, tiles, evidence card; their caps and refusals | Cache entries; `jarvis_lookups` (evidence only) | `{html, notes}` → `screen_html` + `for_model` |

**Pivot (`JarvisPivot`)**

```mermaid
flowchart TD
    A["entry rows"] --> B{"rows/across/value<br/>in columns?"}
    B -- "no" --> R1["no table:<br/>X not available"]
    B -- "yes" --> C["group cells<br/>(labels, across)"]
    C --> D["across order<br/>JarvisPeriodOrder"]
    D --> E["cap 12 cols,<br/>50 rows"]
    E --> F{"2 across?"}
    F -- "yes" --> G["Change, %"]
    F -- "no" --> H["no Change"]
    G & H --> I{"all money,<br/>one currency?"}
    I -- "yes" --> J["Total row"]
    I -- "no" --> K["no total"]
```

- Cell: one value → formatted (Phase 0 `cell`); none → blank; n > 1 → "n values" + note.
- Change uses `BigDecimal` from the raw values (money parsed with Phase 0's `MONEY` regex), formatted like the column; % rounded half up to 1 decimal.
- Header: Phase 0 header + "<value humanized> · by <rows> × <across>".

**Chart (`JarvisAnswerChart`)** — kinds `line`, `bar`, `stacked_bar` (bar with stacked scales); x ordered by `JarvisPeriodOrder`, newest 24; series A–Z, first 8; y numbers (money → major units; one currency, else refuse); duplicate (x, series) → `null` + note; `replace_chart: true` when a chart was already drawn in this turn (tracked by `jarvis:chart:<sid>:<turn_seq>` key, TTL session).

**Tiles (`JarvisKpiTiles`)** — ≤ 4; `total` = `JarvisAnswerTable.money_total` of all cached rows (not just 50); `count` = entry `total`; `value` = the single row after `match` (case-insensitive equality); label ≤ 30 chars, escaped; subline = header.

**Evidence (`JarvisEvidence`)** — previous turn's lookups (`turn_seq − 1`, server rows), tool label, `args_summary`, rows, outcome; link `jarvis_turn_path(turn)` when that turn has been reported, else to the list.

**Worked examples:** [§ 1](business-rules.md#1-result-cache-and-comparison-tables--phase-1) H101–H102, E101–E109, X101–X103; [§ 2](business-rules.md#2-charts-and-headline-tiles--phase-2) H103–H105, E114–E122, X104–X108; [§ 7](business-rules.md#7-jarvis-activity-screen-and-how-do-you-know--phase-6) H117, E175.

**FAQ**

| Question | Answer |
|---|---|
| Why "2 values" and not the latest? | A silent pick shows a wrong figure under a right label; the model can narrow the lookup. |
| Why keep the newest 12 periods? | Recent periods matter most in a spoken comparison; the note says how many earlier were left out. |
| Why are KPI values never totalled? | Units differ by KPI; the ontology says never sum across names. |

### ⑦ Turn record and figure check

| Owns | Reads / receives | Produces |
|---|---|---|
| New turn columns, speech parsing, notes | Turn report (+ `input_mode`, three timings) | `figure_check`, `figure_notes` |

- Permitted params add `input_mode`, `first_tool_ms`, `tools_ms`, `after_tools_ms`; `figure_notes`, `server_ms`, `house_rules_version` are never permitted (X124).
- Each timing validated 0–120,000 like Phase 0; `input_mode` ∈ voice/text, default voice (E163, X123).

```mermaid
flowchart LR
    T["spoken text"] --> N["JarvisSpokenNumber<br/>words, digits, units"]
    N --> H["hedge within<br/>3 words before?"]
    H --> TOL["tolerance:<br/>1% or half unit"]
    TOL --> M{"any lookup<br/>figure close?"}
    M -- "all yes" --> OK["ok"]
    M -- "any no" --> MM["mismatch"]
```

**Worked examples:** [§ 6](business-rules.md#6-figure-check-and-turn-timings--phase-5) — H113, H114, E152–E164, X122–X124.

**FAQ**

| Question | Answer |
|---|---|
| Why only English number words? | The first session's misses were English; Hindi words are listed as later work. |
| Does widening hide real errors? | Only after a hedge word, and only to half the unit the speaker chose. |

### ⑧ Jarvis activity screen

| Owns | Reads / receives | Produces |
|---|---|---|
| Index + show, filter, cards | `jarvis_turns`, `jarvis_lookups`, `jarvis_sessions`, users | HTML |

| Role / state | Index | Show |
|---|---|---|
| Company admin | All firm turns; Person filter | Any firm turn |
| GP user passing `AiSelfGpUser` | Own turns | Own turns; others 404 |
| Investor persona, RM | Refused | Refused |
| Support via "Login as" | Refused | Refused |
| Other firm's user | Own firm only | 404 |
| Firm without `enable_jarvis` and no sessions | Refused (menu hidden) | — |

- Scope: `JarvisTurn.where(entity_id: user.entity_id)` plus `user_id: user.id` for non-admins; `entity_id`/`user_id` never ransackable; filters through `JarvisTurnFilter` (Security Events pattern, permitted keys only).
- Retention: `from` clamped to `Time.zone.today - JarvisLimits.for(entity).retention_days`, with a notice (E170).
- Cards: one grouped query (turn count, mismatch count) + one for refused/error turns + median by `ORDER BY first_word_ms LIMIT 1 OFFSET n/2`.
- Rows: `includes(:user)`; lookup counts for the page in one grouped query on `(jarvis_session_id, turn_seq)`.

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/jarvis_turns` | `index` | list, filters, cards | HTML |
| GET `/jarvis_turns/:id` | `show` | detail | HTML |

**Worked examples:** [§ 7](business-rules.md#7-jarvis-activity-screen-and-how-do-you-know--phase-6) — H115–H117, E165–E175, X125–X130.

**FAQ**

| Question | Answer |
|---|---|
| Why can admins read colleagues' transcripts? | They own the firm's data and its Jarvis use; it's the same rule as Security Events for admins. |
| Why no CapHive staff view? | Transcripts hold names and amounts; support uses no "Login as" path here (refused). |
| Why no download? | Not asked for; the list is bounded by retention. |

### ⑨ House rules

| Owns | Reads / receives | Produces |
|---|---|---|
| `jarvis_house_rules`, form, history | Admin input | Rules + version for ②, style for ④ |

| Role / state | Access |
|---|---|
| Company admin (acting as themselves) | edit / update own firm's record |
| Anyone else, incl. "Login as" | refused |

- Singular resource: `resource :jarvis_house_rules, only: %i[edit update]` — the record is `current_user.entity`'s; no id in the URL (X113).
- Validations: `amount_style` ∈ `by_currency` / `indian` / `international`; `spoken_decimals` 0–2; `preferences` ≤ 10 non-blank lines, each ≤ 200 chars; `answer_in_english` boolean.
- History: the record's audits listed under the form (who, when, changed fields).

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/jarvis_house_rules/edit` | `edit` | form (defaults when none) | HTML |
| PATCH `/jarvis_house_rules` | `update` | find-or-create, validate, save | redirect + flash / re-render |

**Worked examples:** [§ 3](business-rules.md#3-house-rules-spoken-money-and-the-instruction--phase-3) — H106, E128–E130, E132, X109–X114.

**FAQ**

| Question | Answer |
|---|---|
| Why not in Entity Settings? | That form mixes CapHive-only Jarvis allowances (Phase 0 D9); house rules are the firm's. |
| Why "Login as" refused? | Same as Jarvis itself (`AiSelfGpUser`): support must not shape a firm's assistant on its behalf. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Screen {
        class JarvisAnswerTable {
            <<Service>>
            +render(session, call_ref, columns, title, pivot)
        }
        class JarvisPivot {
            <<Service>>
            +build(entry, rows, across, value) Result
        }
        class JarvisPeriodOrder {
            <<Service>>
            +sort(values) Array
        }
        class JarvisAnswerChart {
            <<Service>>
            +render(session, call_ref, x, y, series, kind, title, turn_seq)
        }
        class JarvisKpiTiles {
            <<Service>>
            +render(session, items)
        }
        class JarvisEvidence {
            <<Service>>
            +render(session, turn_seq)
        }
    }
    namespace Lookups {
        class JarvisToolRunner {
            <<Service>>
            +call(session, call_ref, name, args, turn_seq)
        }
        class JarvisNameResolver {
            <<Service>>
            +call(user, kind, name) Result
        }
        class JarvisNameFold {
            <<Service>>
            +fold(text) String
        }
        class JarvisBriefing {
            <<Service>>
            +call(user, since, previous_session_at) Result
        }
        class JarvisSpokenMoney {
            <<Service>>
            +say(amount, currency, style, decimals) String
        }
        class JarvisResultCache {
            <<Service>>
            +write(session, call_ref, data)
            +read(session, call_ref)
        }
    }
    namespace Records {
        class JarvisTurn {
            <<Model>>
        }
        class JarvisSpokenNumber {
            <<Service>>
            +scan(text) Array
        }
        class JarvisFigureCheck {
            <<Service>>
            +call(turn) Result
        }
        class JarvisTurnsController {
            <<Controller>>
            +index()
            +show()
            +create()
        }
        class JarvisTurnPolicy {
            <<Policy>>
            +index?()
            +show?()
        }
        class JarvisTurnFilter {
            <<Service>>
            +apply(scope)
        }
    }
    namespace Rules {
        class JarvisHouseRule {
            <<Model>>
            +for(entity)
            +version()
            +rules_at(version)
        }
        class JarvisHouseRulesController {
            <<Controller>>
            +edit()
            +update()
        }
        class JarvisHouseRulePolicy {
            <<Policy>>
            +edit?()
            +update?()
        }
        class JarvisInstruction {
            <<Service>>
            +render(user, entity, page_ref, house_rule)
        }
    }
    JarvisToolRunner --> JarvisNameResolver
    JarvisNameResolver --> JarvisNameFold
    JarvisToolRunner --> JarvisBriefing
    JarvisToolRunner --> JarvisSpokenMoney
    JarvisToolRunner --> JarvisResultCache
    JarvisToolRunner --> JarvisAnswerTable
    JarvisToolRunner --> JarvisAnswerChart
    JarvisToolRunner --> JarvisKpiTiles
    JarvisToolRunner --> JarvisEvidence
    JarvisAnswerTable --> JarvisPivot
    JarvisPivot --> JarvisPeriodOrder
    JarvisAnswerChart --> JarvisPeriodOrder
    JarvisFigureCheck --> JarvisSpokenNumber
    JarvisTurnsController --> JarvisTurnPolicy
    JarvisTurnsController --> JarvisTurnFilter
    JarvisTurnsController --> JarvisFigureCheck
    JarvisHouseRulesController --> JarvisHouseRulePolicy
    JarvisInstruction --> JarvisHouseRule
    JarvisSpokenMoney --> JarvisHouseRule
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| jarvis_house_rules : "has"
    jarvis_sessions ||--o{ jarvis_turns : "has"
    jarvis_sessions ||--o{ jarvis_lookups : "has"
    jarvis_house_rules {
        bigint id PK
        bigint entity_id FK "unique"
        string amount_style "by_currency | indian | international"
        int spoken_decimals "0..2"
        boolean answer_in_english
        json preferences "≤ 10 × 200"
        bigint updated_by_id FK
        datetime updated_at
    }
    jarvis_sessions {
        int house_rules_version "NEW nullable"
    }
    jarvis_turns {
        string input_mode "NEW voice | text"
        int first_tool_ms "NEW"
        int tools_ms "NEW"
        int after_tools_ms "NEW"
        json figure_notes "NEW"
    }
    jarvis_lookups {
        int server_ms "NEW"
        int for_model_bytes "NEW"
    }
    documents {
        index entity_id_created_at "NEW"
    }
```

**Indexes:** `jarvis_house_rules (entity_id)` unique; `documents (entity_id, created_at)` (online, `algorithm: :inplace, lock: :none`); `jarvis_turns (entity_id, created_at)` for the activity list.

**Schema changes**

**`jarvis_house_rules`** (new): one firm's standing preferences for Jarvis.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added FK, unique, `attr_readonly` | One record per firm; tenant |
| `amount_style` | Added string(15), default `by_currency` | Spoken money style (D18) |
| `spoken_decimals` | Added int, default 1 | Spoken money decimals |
| `answer_in_english` | Added boolean, default false | Instruction line |
| `preferences` | Added json array | Free-text lines for the instruction |
| `updated_by_id` | Added FK users, nullable | Shown on the form; audit has the full trail |

**`jarvis_sessions`** (existing)

| Column / index | What changed | Why it's needed |
|---|---|---|
| `house_rules_version` | Added int, null | Which rules the session ran under (E128, E164) |

**`jarvis_turns`** (existing)

| Column / index | What changed | Why it's needed |
|---|---|---|
| `input_mode` | Added string(5), default "voice", not null | Typed vs spoken (H118) |
| `first_tool_ms`, `tools_ms`, `after_tools_ms` | Added int, null | Split timings (D20) |
| `figure_notes` | Added json, null (≤ 20 notes) | Explain the figure check (D19) |
| `(entity_id, created_at)` | Index | Activity list by firm and date |

**`jarvis_lookups`** (existing)

| Column / index | What changed | Why it's needed |
|---|---|---|
| `server_ms` | Added int, null | Server time per lookup |
| `for_model_bytes` | Added int, null | Payload size per lookup |

**`documents`** (existing, very large)

| Column / index | What changed | Why it's needed |
|---|---|---|
| `(entity_id, created_at)` | Index, built online | Briefing's "new documents" without a scan (D17) |

**Changes to existing models:**
- `Entity`: `has_one :jarvis_house_rule, dependent: :destroy` — flagged for approval.
- `JarvisSession`: `house_rules_version` attribute.
- `JarvisTurn`: validations for the new columns; `INPUT_MODES`.
- `Document`: no code change (index only).

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ⑨ → ② | `JarvisHouseRule.for(entity)` → record or defaults; `#version` | Read once at start |
| ② → ① | unchanged + instruction carries rules | Token only |
| ① ↔ ③ | + `realtimeInput.text` | Browser relays |
| ③ → ① | `toolCall` incl. new tool names | Untrusted |
| ① → ④ | POST `tool_calls {call_ref, name, args, turn_seq}` | Session + owner first |
| ⑨ → ④ | amount style, decimals | Read per lookup from the session's entity (memoised per request) |
| ④ → ⑤ | `write(session, ref, {rows ≤ 500, cut, total})` | Only on ok |
| ⑤ → ⑥ | `read(session, ref)` | nil → "unknown lookup reference" |
| ⑥ → ① | `{screen_html, slot, replace_chart?}` | Server-rendered only |
| ④ → ⑦ | `JarvisLookup.create!(…, server_ms, for_model_bytes)` | Server-written |
| ① → ⑦ | POST `turns {…, input_mode, first_tool_ms, tools_ms, after_tools_ms}` | Client-reported, validated |
| ⑦ → ⑧ | `JarvisTurn` rows via `JarvisTurnPolicy::Scope` | Read-only |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| None | — | — | — | — | — | — |

- **Investors:** nothing is sent. Jarvis is GP-only and read-only; the briefing is spoken on request, not pushed.
- **Internal users:** nothing new. A house rules change is recorded in the firm's audit trail; it is not a security event (no access widens). Figure mismatches are reviewed on the activity screen, not alerted.

### Cross-cutting concerns

#### Transactions and queries

- House rules save: one row, `with_lock` not needed (singular; last write wins; audited).
- Cache list eviction: `MULTI` of `RPUSH`, `LTRIM`-style trim, `DEL` of evicted keys, `EXPIRE` both.
- Turn insert unchanged (Phase 0).

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Name/briefing tool raises | Nobody (expected path) | Logged; lookup outcome `error` | "lookup failed" to the model |
| Chart/pivot builder raises | CapHive devs | `ExceptionNotifier` email | `for_model` "no table shown"; nothing drawn |
| Online index build fails in deploy | Deployer | Migration error | Post-deploy step re-checks |

#### Performance

- Inline: tool calls and screen builders (Redis read + Ruby over ≤ 500 rows). Background: none new.
- Name resolver: ≤ 20,000 `(id, name)` pairs plucked (two columns), scored in Ruby (≈ 20 ms per 10k with folding cached per request).
- `account_entries` never touched.

**Query budget**

| Page / frame / job | Rows | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| POST `tool_calls` (pivot / chart / tiles) | ≤ 500 cached | ≤ 6 (Phase 0 label lookups) | rows from Redis | no per-row query |
| POST `tool_calls` (`resolve_*`) | ≤ 20,000 candidates | ≤ 6 | one `pluck(:id, name)` | scoring in memory |
| POST `tool_calls` (`what_changed`) | 4 kinds × (count + 5) | ≤ 14 | `limit(5)` + `count` per kind; `sum` for payments | no per-item query |
| POST `tool_calls` (`explain_last_answer`) | ≤ 10 lookups | ≤ 3 | one `where(turn_seq)` | — |
| POST `jarvis_sessions` | 1 | Phase 0 + 1 (house rule) | — | — |
| POST `turns` | 1 | Phase 0 (≤ 5) | — | — |
| GET `jarvis_turns` | 25 per page | ≤ 9 | `includes(:user)`; one grouped lookup count; cards grouped | no per-row count |
| GET `jarvis_turns/:id` | ≤ 10 lookups | ≤ 6 | lookups in one query | — |
| GET/PATCH house rules | 1 + audits (≤ 20 shown) | ≤ 6 | audits `includes(:user)` | — |
| Dashboard / any page (panel) | — | Phase 0 budget unchanged | — | — |

Each row gets a "runs at most N database queries" Cucumber step on data with more than a handful of growing items (E141, E150, E172).

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/ai/jarvis/`; no `package.yml` under `app/packs/ai` | Phase 0 | all |
| 2 | Thin controllers | Controllers authorize, call one service, render | `SecurityEventsController` | ⑧⑨ |
| 3 | Single responsibility | Pivot, order, chart, tiles, evidence, resolver, fold, briefing, spoken money, spoken number: one job each | `ReportBuilderChartSuggestion` | ④⑥⑦ |
| 4 | Reuse before you add | `Trackable`, `chart-renderer`, `_report_chart`, Security Events filter/cards, `JarvisAnswerTable.money_total`, `JarvisFilterLabel`, `DidYouMean::JaroWinkler`, `.ios-toggle`, `FormCard`/`NewCard` | listed | all |
| 5 | Configuration as data | House rules per firm (defaults when absent); read list in YAML; question sets in YAML | `jarvis_tools.yml` | ④⑨ |
| 6 | Explicit state machines | House rules default → versioned; cache kept → dropped/expired (diagrams above) | — | ⑤⑨ |
| 7 | Append-only audit records | Turns/lookups unchanged; rules history via audits | `SupportAssistantRead` | ⑦⑨ |
| 8 | Background work | None new; all inline and bounded | — | — |
| 9 | Notifications | None (see Notifications) | — | — |
| 10 | UI | Stimulus, server partials, theme classes; tiny CSS for the answer row | Phase 0 panel | ①⑥⑧⑨ |
| 11 | Queries and data | Grouped counts, `limit(5)`, new documents index, no `account_entries`, `exists?` not `present?` | CLAUDE.md rules | ④⑧ |
| 12 | AI | No new model calls; all new logic deterministic; firm key only | Phase 0 D1 | ③ |
| 13 | Rollout | Still behind `enable_jarvis`; demo firm first | Phase 0 | — |
| 14 | YAGNI / DRY | No MCP tools for resolve/briefing, no versions table, no download, one ordering helper | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize` in every new action; turns via `policy_scope(JarvisTurn)`; house rules via `JarvisHouseRulePolicy` | ⑧⑨ | X112, X125–X128 |
| 2 | Tenant isolation | Scopes on `entity_id` (+ `user_id` for non-admins); house rule = `current_user.entity`; resolver/briefing only via `policy_scope` as `session.user` | ④⑧⑨ | X113, X116, X117, X119, X121, X128 |
| 3 | Mass assignment | House rules permit 4 fields; turns permit 4 new fields; never `entity_id`, `figure_notes`, `server_ms`, version | ⑦⑨ | X113, X124 |
| 4 | No code from data | Tool dispatch by hash lookup of allowed names; columns matched with `Array#&`; chart kind from an allowlist | ④⑥ | X104, Phase 0 X11 |
| 5 | Injection | Search uses `sanitize_sql_like` + bound params; no identifiers from params; filter keys allowlisted (`entity_id`/`user_id` not accepted) | `JarvisTurnFilter` | E169, X129 |
| 6 | Background jobs | N/A — no new job (retention job unchanged covers new columns) | — | Phase 0 E12 |
| 7 | Files and documents | Briefing returns document names only, no links or files | `JarvisBriefing` | H112 |
| 8 | AI / LLM | Tool results stay data (R7 still applies: free text such as document names and preferences reaches the model unfiltered; no write tools exist); house-rule preferences flattened and placed after fixed rules; model never supplies figures | ②④⑥ | E129, E131, X108 |
| 9 | Webhooks, tokens, links | Token unchanged (Phase 0); evidence link is an in-app path | ② | — |
| 10 | Rate limiting and cost | New read tools count against the session's and the per-minute limits; screen tools don't read data | `JarvisLimits` | E138 |
| 11 | Audit and logging | House rules `Trackable` (who/when/before → after); no transcripts in logs | ⑨ | H106 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/jarvis_console_isolation.feature` | — | all X rows there |
| 13 | Stored paths and merge fields | N/A — pivot/chart/tile column names matched against cached keys, never `send` | ⑥ | X101, X105 |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | Evidence link built with route helpers from server ids | `JarvisEvidence` | H117 |
| 16 | Enforce at the endpoint | Menu entries hidden and actions refused by the same policies | ⑧⑨ | X112, X126 |
| 17 | Impersonation | "Login as" refused on both screens (`AiSelfGpUser`) | policies | X114, X127 |
| 18 | Second person on money | N/A — no money changes | — | — |
| 19 | Verification flags | N/A — none written | — | — |
| 20 | Security events | N/A — no access, role or credential change; house rules are audited instead (reason: they cannot widen access) | — | — |
| 21 | PII and secrets | `figure_notes` holds phrases from spoken text (may hold names) → `DevPiiScrubber` blanks it with `heard_text`/`spoken_text`; preferences are firm text, not PII; retention job covers turns | ⑦ | Phase 0 E12 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Captions and typed text via `textContent`; chart labels in JSON attribute (escaped) drawn on canvas; tiles/pivot via ERB escaping | ①⑥ | X108, X130, X131 |
| 24 | Inbound and switch-on | Off by default (`enable_jarvis`); no new switch | Post-deploy | — |

### Worked examples

All H/E/X rows live in [business-rules.md](business-rules.md): H101–H120, E101–E181, X101–X132 (133 rows, nine groups). Cards above link to their sections.

### Testing

- Cucumber only. New features under `features/ai/jarvis/` (`jarvis_comparison_table`, `jarvis_chart`, `jarvis_tiles`, `jarvis_house_rules`, `jarvis_spoken_money`, `jarvis_instruction`, `jarvis_name_resolution`, `jarvis_briefing`, `jarvis_figure_check`, `jarvis_turn_timings`, `jarvis_activity`, `jarvis_console_panel`, `jarvis_console_score`) plus `features/security/jarvis_console_isolation.feature`.
- Gemini is never called: Phase 0's WebMock token stub, text harness (`jarvis_steps.rb`) and fake Live client (extended with `sendText` and a played-audio counter). Reuses the MCP query-budget step. Needs local Redis.
- Traceability: every scenario has `# <ID> — …` above it; code comments name the IDs they implement. Phase 0 features must stay green.

### Risks and open questions

- **R3 (carried) — tool choice with ~38 tools.** → Console question set; trim MCP read-list entries first.
- **R7 (carried) — prompt injection through tool results.** Document names (briefing), investor names (resolver) and house-rule preferences reach the model as text. Still no write tool, so the worst case is wrong speech; screen figures are unaffected. Fence/filter before any Phase 2 write tool.
- **R8 — Redis memory.** 500-row entries. → 256 KB / 12-entry caps; watch Redis memory on staging; compression is the fallback.
- **R9 — `documents` index build.** Very large table. → online (`inplace`, `lock: none`); run in the normal deploy window; post-deploy check.
- **R10 — Live text input shape.** `realtimeInput.text` unconfirmed. → `clientContent` fallback, confirmed on the first real run (task 7.2).
- **R11 — Name thresholds.** 0.90 / 0.75 / 0.60 are starting values. → Calibrate on the demo seed's 20 names and the console set; adjust constants, not rules.
- **R12 — Archive order.** This delta MODIFIES `ai/jarvis-voice`, which exists only after `add-jarvis-voice-spike` is archived. → Archive the spike first (OpenSpec reports this as info today).
- **R13 — Payload size vs latency.** Spoken siblings add bytes. → Only for ≤ 50 rows; `for_model_bytes` shows the cost; revisit with the timing data.

No open questions: every choice above is decided; the owner may revisit D21 (admins reading colleagues' transcripts) at review.

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| jarvis-console-docs-index | production | After deploy, in a Rails console: `ActiveRecord::Base.connection.index_exists?(:documents, [:entity_id, :created_at])` | Online index on a very large table; confirm it built | Returns true in IN and US |
| jarvis-console-seed | staging_in | `bundle exec rake jarvis:seed_demo` | Adds portfolio companies and KPIs for comparisons (idempotent) | "Demo Capital ready" |
| jarvis-console-demo | staging_in | As a Demo Capital GP: run demo script steps 1–4 and the console set; then `bundle exec rake jarvis:score SET=console SESSION_IDS=…` | Phase 1 exit test | Score shared with product |
| jarvis-console-qa | staging_in | Run `openspec/changes/add-jarvis-console/qa-checklist.md` | Manual sign-off | Sign-off table filled |
| jarvis-console-prod-off | production | Nothing to switch on; confirm no real firm has `enable_jarvis` unless product decided | Jarvis stays off by default | Confirmed |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ⑥ (the figure rule), then ⑧ and ⑨ (the new access rules). |
| Is anything switched on in production? | No. |
| What decides Phase 1 is done? | Demo script steps 1–4 on the demo firm, and the console set at target. |

---

## Changed during the build (Phases 1–4)

- **R10 resolved (2026-12-18).** A real Live session answered `{realtimeInput: {text: "..."}}` sent between `activityStart` and `activityEnd` (gemini-4-live and gemini-live-1, with `automaticActivityDetection` disabled locked in the token). Typed questions use `realtimeInput.text`; no `clientContent` fallback is needed. Task 7.2 belongs to part B.
- Gemini closes the model turn (`turnComplete`) after each tool call, before the answer; the panel keeps its `waitingForAnswer` handling.
- **`jarvis_house_rules.deleted_at`.** `Trackable` (audited, `acts_as_paranoid`) needs it, so the table has the column (indexed).
- **`preferences` default.** MySQL JSON columns take no literal default; the model sets `attribute :preferences, :json, default: -> { [] }`.
- **Version numbers.** The first save is a plain create (audit count 1 = version 1, as H107 says); the lld's create-or-find-then-update would have made it version 2. A racing first save falls back to an update.
- **Policy.** `JarvisHouseRulePolicy#edit?` also requires the firm's `enable_jarvis`, so a firm without Jarvis has no menu entry.
- **Signs.** Negative changes in a comparison use an ASCII "-", positive "+".
- **Header text.** The KPI table header is "Portfolio KPI" (what the tool answers), not "List portfolio kpis".
- **Phase 0 wording.** No "can't chart" sentence existed in the Phase 0 instruction to remove; the new rules replace the block.
- **Name score.** A name whose digits differ from the query ("Fund Q" against "Fund II") is scored x0.7 (`NUMBER_PENALTY`); Jaro-Winkler alone rates them 0.93, which would make "Fund Q" a confident match. "Several" lists only matches within 0.15 (`RELATIVE`) of the best, so a weak look-alike does not ride along with two real matches.
- **Own lookups.** The four Jarvis lookups are `JarvisLookupTools::Tool` objects (name, description, schema, `execute`, `check`); the allowlist merges them with the MCP tools. `check` runs before a slot is taken: a blank name or an unreadable date answers `outcome: error` and costs nothing.
- **Briefing.** `what_changed` answers "Nothing new since ..." in words when every count is zero (adding "(limited to N days)" when the window was clamped); the table still gets four rows otherwise.
- **Spoken money** is computed from the firm's house rules as of the session's `house_rules_version` (the current record when unchanged since the session began, else `rules_at(version)`).
- **Documents index** migration is separate, `ALGORITHM=INPLACE, LOCK=NONE` on MySQL, `disable_ddl_transaction!`.
- **Tests.** Dev/test locale is `en` (`%d/%m/%Y`). The existing seed scenario now expects 29 investors (the console seed adds nine). UI reviews were done by markup and render checks in Cucumber, not screenshots (the dev server on :3001 is off limits).
- **Phases 5-8 deviations.** (1) `E182`: the briefing totals payments per currency in SQL (one row per currency, spoken per currency, never summed across); business-rules gains the row and the ID range is H101-H120, E101-E182. (2) E172: the activity pages' query budget is 16 on the list and 14 on a turn (not the first guess), documented in business-rules. (3) The text box has no `maxlength`: a box that silently stops accepting letters hides E177's message; the panel counts and says "Questions can be at most 500 characters." (4) `JarvisFigureCheck` returns `Result(check, notes)`; notes are server-set and stored in `jarvis_turns.figure_notes` (scrubbed by `DevPiiScrubber`). (5) `explain_last_answer` is a screen tool and is not counted as a lookup. (6) `rake jarvis:score SET=` aborts on an unknown set before reading anything. (7) The activity timing bar sets `max-width: none` and `flex` widths because the theme caps `.progress`. (8) Post-deploy steps are in `post_deploy_steps/add-jarvis-console.md`; Space handling in the panel test now blurs the focused element instead of clicking a fixed corner (which could land on a link).
- **Restart.** New folders `views/jarvis_house_rules` and the new migrations need a web and Sidekiq restart; JS and SCSS need a reload only.

### This page pill (2026-12-19)

- **What.** Opened on a record's page (Fund 1, a capital call...), Jarvis shows the Support Assistant's page chip, "This page: Fund 1", on by default, and only looks at that record. No pill on the dashboard or a list. Clicking it switches the limit off (and on again).
- **Why.** The owner asked on Fund 1's page for the portfolio investments by value and got rows of every fund. The page record was only a hint in Gemini's instruction (`JarvisPageContext`); nothing stopped the model answering across funds. A hint the model may ignore is not a limit, so the server holds it.
- **How.** `jarvis_sessions.page_scope` (json: type, id, label, on) is set at session start from the page the panel opened on, only after `SupportAssistantPageRef` re-checked the record as the user (Pundit scope + `show?`); a record she cannot see gives no scope and no pill. `PATCH /jarvis_sessions/:id/page_scope` flips `on` (own open session; turning on re-checks visibility; closed = 410, other user's = 404). `JarvisToolRunner` calls `JarvisPageScope.apply` before any MCP lookup: the record's filter replaces whatever the model sent, so it cannot widen it. The pill's click also sends Gemini a `[Scope]` note so its wording follows, but nothing depends on it.
- **Mapping is read from the ontology, not listed per tool.** For the page record's entity: the entity's own list takes `id_eq` and its detail tool's `<x>_id` argument is replaced (`list_funds`, `get_fund_details`); a parameter named for the record (`fund_ids`, `fund_id`, `portfolio_company_id(s)`, a commitment's `commitment_id`); `record_type` + `record_id` (`list_tasks`); else a filterable `<record>_id` field or `reference` field on a queryable tool becomes `<field>_eq` in `query`, and the model's own conditions on that field and the Ransack combinators (`m`, `g`, `c`) are dropped. A tool matching none of them is not run: the model hears it can't be limited and to ask the user to switch the pill off; recorded `refused` (reason `page_scope`), no slot taken. Name resolvers, screen tools, `search_user_guides` and deep-dive tools are not data lookups and are untouched. Investors and portfolio companies share the `Investor` model, so both entities are tried for an Investor page.
- **Table header** ends "· This page: <label>" when the lookup was limited (`page_scope` stored on the result cache entry).
- **Instruction is the same for the whole session** (it mentions the pill whenever the session has a scope, "starts on", and follows `[Scope]` notes), because a reconnect's locked token must carry the same text after the pill was switched.
- **Known gap: deep dives.** A deep run is the Support Assistant's agent calling `McpToolBridge` itself, not through `JarvisToolRunner`, so the limit is not injected there; it only gets the page reference as before. A real limit there needs the run to carry the scope into the bridge. Not built.
- **Migration** `20261219120000_add_page_scope_to_jarvis_sessions` (json column, nullable); no restart beyond the usual deploy.

### Screen snapshots, split answers, interrupted turns (2026-12-18)

- **What.** Each turn keeps what Jarvis drew (`jarvis_turns.screen_snapshot`, json) and Jarvis activity shows it under the turn (Conversation card: a "Show table / chart / comparison / figures" toggle, collapsed; on the turn's own page it is open). `jarvis_turns.outcome` is `interrupted` for a turn the user cut off before any answer ("Interrupted" instead of "no answer recorded").
- **Why.** A review must show what Jarvis actually showed; a re-run as a colleague could show a different table. The owner's real sitting also had a turn with no question holding the tail of the previous answer.
- **How (snapshot).** The builders (`JarvisAnswerTable`, `JarvisPivot` via the table, `JarvisAnswerChart`, `JarvisKpiTiles`) return the locals they drew the partial from as `snapshot:`. `JarvisToolRunner` hands them to `JarvisScreenSnapshot`, which keeps them in Redis under (session, turn_seq) (a second chart replaces the first). `JarvisTurnsController#create` attaches the server's copy to the new row; the report's own `screen_snapshot` is not permitted (R6). Stored data, not HTML: `jarvis_turns/_snapshot` renders the existing partials, so ERB escapes it. Capped at 64 KB (rows trimmed from the end, the "and N more" count grows) on top of the 50 shown rows. Deleted with its turn by `JarvisRetentionJob`; `screen_snapshot` is blanked by `DevPiiScrubber`.
- **How (split answers).** The panel no longer reports a turn at the first `turnComplete`: it reports after 1.5 s of quiet (`QUIET_MS`), and any spoken output before then clears the timer. Gemini's own `interrupted` no longer starts a new turn (only a press of Space or a typed question does), so words with no new input belong to the current turn. Words that arrive after the report mark the turn unreported and it is reported again; `JarvisTurnsController#create` keeps the longer text when the new spoken text starts with the old (E204) and runs the figure check again. A turn the user leaves (new press/typed question) before any spoken or audio output is reported with `outcome: interrupted`.
- **Known limits.** A snapshot is lost if Redis is down when the screen tool runs (logged, the answer is unaffected). A turn whose report never arrives (browser closed) has no row and so no snapshot. Migration `20261219140000_add_screen_snapshot_and_outcome_to_jarvis_turns` (two nullable columns); no restart beyond the usual deploy (web and Sidekiq for the new service file), JS needs a reload.

- **Charts of several columns (2026-12-18, owner: "plot realized and unrealized gains together").** `show_chart`'s `y` is one column or a list of up to four; each becomes its own dataset, named after the column. A list together with `series` is refused in words (one dataset per column OR per series value, never a grid), and columns whose money is in different currencies (or money beside plain numbers) are refused ("chart them separately"): one axis, one unit. The duplicate-point rule is unchanged (left empty, never summed); with several columns the note names the column. The instruction now says to chart per company or fund by first asking the lookup for totals (`aggregate` + `group_by_field`). H170, H171, E290-E293. The screen snapshot already stores the chart's whole spec, so every dataset is kept.
