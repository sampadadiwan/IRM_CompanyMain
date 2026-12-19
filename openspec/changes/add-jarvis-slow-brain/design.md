# Jarvis Slow Brain (Phase 2b) — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/ai/jarvis-slow-brain/spec.md) · [Business rules](business-rules.md) · [LLD](lld.md)
> **Builds on:** [add-jarvis-voice-spike design](../add-jarvis-voice-spike/design.md) (D1–D9, built), [add-jarvis-console design](../add-jarvis-console/design.md) (D10–D24, being built), [add-support-assistant design](../add-support-assistant/design.md) (cards ③ Investigation, ⑥ Code copy, ⑦ Answer check, ⑧ Read log). All treated as built.
> **Background:** [docs/modules/ai/jarvis/jarvis_voice_design.md](../../../docs/modules/ai/jarvis/jarvis_voice_design.md) §2.4, §2.5, §5 row 2b, §6 ("Usage limits"), §7 (all, routing decided in §7.6).
> **Parallel change (not touched):** `add-jarvis-outbox` (Phase 2a). This design adds no write tool.

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Design, not code.** Real class, table and path names live in the diagrams and tables.

> **Zoom one picture.** Part 1 draws it in plain words, Part 2 with real names, Part 3 has one card per box, Part 4 is reference.

> **Decision numbers start at D31** so they never clash with the spike (D1–D9), the console (D10–D24) or the outbox. **Business-rule IDs start at 301** (H301, E301, X301).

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
  - [① Panel and front door](#-panel-and-front-door)
  - [② Router](#-router)
  - [③ Fast brain and guide search](#-fast-brain-and-guide-search)
  - [④ Deep run](#-deep-run)
  - [⑤ Context pack and checklists](#-context-pack-and-checklists)
  - [⑥ Slow brain engine](#-slow-brain-engine)
  - [⑦ Answer checks](#-answer-checks)
  - [⑧ Delivery](#-delivery)
  - [⑨ Gold set and score](#-gold-set-and-score)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cost and limits per firm](#cost-and-limits-per-firm)
  - [Gold question set](#gold-question-set)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Inputs needed from the owner](#inputs-needed-from-the-owner)
  - [Decisions the owner may want to revisit](#decisions-the-owner-may-want-to-revisit)
  - [Later, gated on the gold set](#later-gated-on-the-gold-set)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- A **router** in front of Jarvis that sorts each question into A (lookup), B (how-to) or C (why / looks wrong) on the server, and starts the **slow brain** for C without asking. B gets a new fast read tool, `search_user_guides`.
- The **slow brain is the Support Assistant's engine** (`SupportAssistantTurnJob` shape, `GenericChatAgent`, `FmCsChatProvider`, code copy, path guard, answer filter, read log) on the strongest model the firm has a key for. Jarvis adds a front (context pack, checklists, rebuild tools, citable lookups) and a back (answer checks that verify figures and evidence, then spoken delivery).
- The Support Assistant window becomes **Jarvis typed mode** per firm, behind a three-way front door; the same conversation store serves both during coexistence.
- A **gold question set** and scorer come first; every box below is measured on it.

### The idea in one picture

```mermaid
flowchart LR
    P["① Panel<br/>voice or typed,<br/>cards, ready answers"]
    R["② Router<br/>A lookup, B how-to,<br/>C why"]
    F["③ Fast brain<br/>voice, lookups,<br/>guide search"]
    D["④ Deep run<br/>limits, model,<br/>30 s then later"]
    C["⑤ Context pack<br/>and checklists<br/>read first"]
    S["⑥ Slow brain<br/>data, guides, code,<br/>rebuilt figures"]
    K["⑦ Answer checks<br/>filter, figures,<br/>evidence, spoken"]
    V["⑧ Delivery<br/>card, read aloud,<br/>ready answers"]
    G["⑨ Gold set<br/>real tickets,<br/>scored"]
    P -- "question" --> R
    P -- "voice / text" --> F
    R -- "type C" --> D
    D -- "run" --> C
    C -- "lookups read" --> S
    S -- "draft answer" --> K
    K -- "checked answer" --> V
    V -- "card, script" --> P
    G -. "scores" .-> R
    G -. "scores" .-> K
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph TURN["One question"]
        Q["Question"] --> QT["Question type"]
        QT --> DR["Deep run"]
        DR --> CP["Context pack"]
        DR --> PB["Checklist"]
        CP --> CL["Citable lookup<br/>call ref c1, c2…"]
        PB --> CL
        DR --> CL
        CL --> CF["Cited figure"]
        DR --> DA["Deep answer"]
        DA --> SP["Spoken"]
        DA --> KP["Key points"]
        DA --> KF["Key figures"]
        KF --> CF
        KP --> EV["Evidence check"]
    end
    subgraph FIRM["Per firm"]
        FD["Front door"]
        AL["Deep allowance"]
        MC["Slow-brain model"]
    end
    subgraph CAPHIVE["CapHive"]
        GS["Gold item"] --> SC["Score run"]
    end
    AL --> DR
    MC --> DR
    FD --> Q
    SC -. "measures" .-> DA
```

- A question gets a type; type C opens a deep run.
- Everything the deep run reads is a citable lookup with a call ref; key figures and key points must point at call refs.
- Firm settings decide the front door, the allowance and the model; the gold set measures the result.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Question type | A, B or C, decided on the server | C for "why is Kotak's fee different?" | `jarvis_turns.question_type`; `jarvis_deep_runs.question_type` |
| Route source | What decided the type | `rules`, `classifier`, `fallback`, `user` | `jarvis_turns.route_source` |
| Cue | A word pattern the rules look for | "why", "looks wrong", "how do I", "क्यों" | `jarvis_router.yml` |
| Fast brain | Gemini Live + Jarvis read list (Phase 0/1) | `list_capital_remittances` in 2 s | — |
| Slow brain | The Support Assistant engine on the strongest text model | Claude Opus 5.5 | — |
| Deep run | One slow-brain investigation of one question | run #77 | `jarvis_deep_runs` |
| Quick dig | The first 30 s of a deep run, delivered live | finished at 28 s | `jarvis_deep_runs.quick` |
| Ready answer | A deep run finished after 30 s, not yet opened | "1 answer ready" | `jarvis_deep_runs.delivered_at` nil |
| Context pack | Lookups made by Rails before the model starts | commitment, history, workflow, fast-brain lookups | `support_assistant_reads` rows |
| Checklist | A fixed list of lookups + allowed verdicts for one "why" class | `notice_not_received` | `jarvis_playbooks.yml` |
| Citable lookup | A lookup whose result the model sees prefixed with its call ref | `[c3] list_side_letters …` | `support_assistant_reads.call_ref` |
| Cited figure | A value from a lookup that a key figure cites | 3150000.0 from c5 | `support_assistant_reads.figures` |
| Rebuilt figure | A lookup that redoes stored arithmetic | `recompute_account_entry` | Not stored |
| Spoken | 2–3 sentences, ≤ 2 figures, read verbatim | "Kotak pays more because…" | `jarvis_deep_runs.spoken_text` |
| Key points | 3–4 one-line findings with citations | "Rate is 2.25%… [c3]" | `jarvis_deep_runs.key_points` |
| Key figures | ≤ 5 label/value/source, verified or not | "₹31,50,000.00 charged ✓" | `jarvis_deep_runs.key_figures` |
| Evidence check | One model call judging each key point against its cited excerpts | 4 supported, 0 not | `jarvis_deep_runs.key_points[].check` |
| Front door | Per-firm: `support_assistant` / `both` / `jarvis` | both | `entity_settings.jarvis_front_door` |
| Quick profile | The engine with a fast model, no code, ≤ 10 lookups — typed mode without voice | gemini-3.8-flash | Not stored |
| Gold item | One anonymised question with expected type, facts, forbidden claims, scenario | G07 | `config/jarvis/gold/items/*.yml` |

#### Question type

- **What + why:** depth is chosen by what was asked, not by the fast brain judging its own answer (design note §7.6).
- **Kinds:**

| Type | Cues (rules) | Example | Path |
|---|---|---|---|
| A lookup | no B or C cue | "Who's late on Call 4?" | Fast brain |
| B how-to | "how do I", "how to", "where do I", "where is", "steps to", "कैसे" | "How do I reissue a call notice?" | Fast brain + `search_user_guides` |
| C why / looks wrong | "why", "how come", "looks wrong", "doesn't match", "different from", "should be", "not received", "didn't get", "क्यों"; "how is/are … worked out / calculated / computed" | "Why is Kotak's fee different?" | Fast brain (facts only) + deep run |

- **Rules:** C beats B beats A when several cues match. No cue and > 12 words → classifier (one call, fast model, 2 s). Classifier failure → A (`fallback`). "Dig into this" / **Dig deeper** → C (`user`).
- **Not covered:** language detection; Hindi cues are the two words above only (revisit with the gold set).

```mermaid
sequenceDiagram
    participant U as User
    participant P as Panel
    participant R as Router
    participant G as Gemini Live
    U->>P: speaks question
    P->>G: audio
    G-->>P: input transcript
    P->>R: transcript, page
    R-->>P: type C, run 77
    G-->>P: facts only reply
```

#### Deep run

- **What + why:** a record of one slow-brain investigation, so delivery, ready answers, limits and the audit all read one row.
- **Triggers:** router type C; `deep_answer` tool call (user said "dig into this"); **Dig deeper** button; typed question of type C.
- **Not covered:** follow-up voice questions to a finished run reuse the same Support Assistant conversation, but each follow-up is its own deep run.
- **Rules:** one running per user; counted once against the user's deep allowance and once against their Support Assistant questions (shared `SupportAssistantLimits` counter); refused runs are not recorded.

```mermaid
timeline
    title Deep run 77, Kotak fee
    0 s : routed C : run queued : progress card
    1 s : context pack : 3 lookups c1-c3
    4 s : checklist fee_looks_wrong : c4-c7
    25 s : draft answer
    27 s : answer checks : figures, evidence
    28 s : delivered live : spoken read
```

#### Citable lookup and cited figure

- **What:** every tool result the slow brain sees starts with `[cN]`, N counting from 1 within the run; the model cites `[cN]` beside key figures and key points.
- **Why:** Rails can check a figure against the exact result it came from without storing whole results (CLAUDE.md large-table rules).
- **Rules:** full results are held in Redis for the run only (≤ 64 KB each, 1 h); at the end only the values cited by verified key figures are written to `support_assistant_reads.figures`; Redis keys are deleted.
- **Not covered:** code reads are citable for key points (`[cN]` of a `read_code` call) but never for figures.

#### Checklist (playbook)

- **What:** YAML: name, cue words, record type it needs, ordered steps (tool + arguments filled from the record), allowed verdicts.
- **Why:** the highest quality gain in the ranking (§7.6 rank 3) for the commonest questions; extends the Support Assistant's skills (`notices_not_sent.md`, `payments_and_collected.md`, `allocation_runs.md`).
- **Kinds (first three):**

| Checklist | Asked as | Record needed | Steps | Allowed verdicts |
|---|---|---|---|---|
| `notice_not_received` | "didn't get the notice / email" | capital remittance (from page or resolved investor + call) | `get_workflow_status` (call) → `explain_notice_status` → `list_notifications` (remittance) → `list_email_bounce_events` (investor) | Call not approved · Notice awaiting approval · No subscribed contact · Email bounced · Sent — check spam · Can't tell |
| `remittance_status_or_amount` | "why is it pending / overdue / this amount" | capital remittance | `explain_remittance_amount` → `list_capital_remittance_payments` → `explain_remittance_fees` | Not verified yet · Partly paid · Fees added · Amount follows the call · Can't tell |
| `fee_looks_wrong` | "fee / charge / entry looks wrong / different" | account entry, or commitment + fee name | `explain_account_entry` → `recompute_account_entry` → `list_side_letters` (investor) → `list_fee_rates` (fund) | Matches — side letter rate · Matches — fund rate · Mismatch — rebuilt differs · Can't tell |

- **Rules:** runs only when the record is known (page ref, or a fast-brain `resolve_*` / lookup this turn returned exactly one); a step whose tool the user can't call is skipped and listed; the verdict must be from the list and cite a step's call ref, else "Can't tell" + `needs_review`.

#### Front door

- **What + why:** a per-firm three-way switch so firms move from the Support Assistant to Jarvis one at a time.

| Value | Assistant icon opens | Jarvis panel | WhatsApp |
|---|---|---|---|
| `support_assistant` (default) | Support Assistant window | Phase 1 behaviour, no deep runs | Support Assistant |
| `both` | Support Assistant window | Routing, guides, deep runs | Support Assistant |
| `jarvis` | Jarvis panel, typed mode | Routing, guides, deep runs | Support Assistant |

- **Rules:** `both`/`jarvis` need `enable_jarvis` and `enable_support_assistant`; voice off (`jarvis_voice_enabled = false`) is allowed only with `both`/`jarvis` and removes the Gemini key requirement (typed mode uses the quick profile for A/B).
- **Not covered:** deleting the window (later change).

### Walkthrough: one example, start to finish

**Setup:** Demo Capital, front door `both`, keys: Gemini + Anthropic. Meera Iyer on Kotak Family Office's Fund II commitment page. Kotak's side letter §4 sets 2.25%; Fund II's fee rate is 2%; Kotak committed ₹56,00,00,000; Q3 has 92 days; Kotak closed 3 days late; the Q3 fee entry is ₹31,50,000.00. Legend: ✓ done · … running · ✗ refused.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 10:00:00 | Meera presses Alt+J, asks "Why is Kotak's Q3 management fee different from the others?" | ① sends audio to Gemini; ② gets the transcript | Session open |
| 2 | 10:00:01 | Router: cue "why" + "different" → C; checklist `fee_looks_wrong` (cue "fee", page record a commitment) | ② `JarvisRouter`; ④ limits ✓, model Claude Opus 5.5 | Run 77 **queued** |
| 3 | 10:00:01 | Gemini answers "Kotak's Q3 fee is thirty-one point five lakh. I'm checking why — about a minute." | ③ instruction "facts only for why"; one fast lookup fc_k1 | Run 77 queued; panel progress card |
| 4 | 10:00:02 | Context pack | ⑤ commitment c1, history c2, workflow c3, fast lookup fc_k1 → c4 | Run 77 **running** |
| 5 | 10:00:05 | Checklist | ⑤ `explain_account_entry` c5 (breakdown), `recompute_account_entry` c6 (₹31,75,890.41 − ₹25,890.41 = ₹31,50,000.00), `list_side_letters` c7 (2.25%), `list_fee_rates` c8 (2%) | Progress: 4 steps ✓ |
| 6 | 10:00:25 | Slow brain writes | ⑥ reads `allocation_runs` skill, one `search_code` (c9), writes the layout with Spoken + Key points | Draft |
| 7 | 10:00:27 | Checks | ⑦ filter removes one class name; figures: 4/4 verified (c5, c7, c1, c6); evidence: 4/4 supported; spoken: 2 figures, both key figures | Run 77 **done**, quick |
| 8 | 10:00:28 | Delivery | ⑧ card broadcast; script sent to Gemini as a read-only turn | Spoken word for word; points lit 1→4 |
| 9 | 10:01:10 | Mistake: Meera asks "and Arora's?" while a second "why" from her is still running in another tab | ④ one-running rule | ✗ "I'm still working on your last 'why' question — I'll tell you when it's ready." |
| 10 | 10:03:00 | Stall: "Why did Fund II's IRR drop between March and June?" runs 2 min | ④ 30 s mark → `long`; ⑧ spoken line; run continues | Run 78 **running**, then **done** at 10:05; delivered_at nil |
| 11 | 10:06:00 | Meera opens Ready answers | ⑧ marks delivered | Run 78 **delivered** |

```
┌ Kotak Family Office · Q3 management fee ──────────────── type C · 28 s ┐
│ ₹31,50,000.00 charged ✓ c5 │ 2.25% rate ✓ c7 │ ₹56,00,00,000.00 ✓ c1   │
│ −₹25,890.41 adj ✓ c6                                                     │
│ ▶ 1 Rate is 2.25%, not the fund's 2%: side letter §4          [c7, c8]  │
│   2 Worked out on commitment, not called capital              [c5]      │
│   3 3-day late-close adjustment: −₹25,890.41                  [c6]      │
│   4 Matches the ledger to the rupee                           [c6]      │
└────────────────────────────────────── Full answer ▾ · How I know ▾ ┘
(call refs shown here for the reader; the screen shows source labels instead)
```

**What to notice**
- The fast brain spoke a fact (₹31.5 lakh), never a cause.
- Every key figure points at a lookup; Rails checked the value is in it.
- Nothing from `search_code` reached the voice: the filter ran first and Gemini got only the script.
- The long run didn't hold the voice session.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Route by question, on the server | Rules, then a classifier; never the fast brain's judgement | [②](#-router) |
| Reuse the engine | Deep runs are Support Assistant turns with a Jarvis front and back | [⑥](#-slow-brain-engine) |
| Read first, then think | Context pack and checklist run before the model | [⑤](#-context-pack-and-checklists) |
| Cite or drop | Figures and points must point at call refs; Rails checks | [⑦](#-answer-checks) |
| The voice reads a script | Filtered Spoken, read verbatim; nothing else reaches Gemini | [⑧](#-delivery) |
| Measure first | Gold set and scorer before routing or engine work | [⑨](#-gold-set-and-score) |

**FAQ**

| Question | Answer |
|---|---|
| Why not let Gemini call `deep_answer` when it thinks it should? | It is the worst judge of its own shallowness (§7.6). `deep_answer` exists only for "dig into this". |
| Why does the router run in parallel with Gemini instead of before it? | Holding the voice for a classifier adds latency to every question; the facts-only rule is always in the instruction, so the router only decides whether to start a run (D32). |
| Why not a new engine for Jarvis? | The Support Assistant's guards (code copy, path guard, filter, read log, access reply) took months to harden; forking them doubles the surface. |
| Why Gemini by default? | Decided by the owner 2026-12-18: the firm's Gemini key (already needed for voice) runs deep answers; models from config/jarvis_models.yml. See "Decided by the owner". |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    P["① jarvis/_panel, _deep_card, _ready_answers<br/>jarvis_controller.js · SupportAssistantWindowHelper"]
    R["② JarvisRouter<br/>jarvis_router.yml · JarvisRoutesController"]
    F["③ Gemini Live + JarvisToolRunner<br/>search_user_guides · deep_answer"]
    D["④ JarvisDeepRun · JarvisDeepRunJob<br/>JarvisDeepLimits · JarvisSlowBrainModel"]
    C["⑤ JarvisContextPack · JarvisPlaybookRunner<br/>jarvis_playbooks.yml"]
    S["⑥ GenericChatAgent + JarvisSlowBrainProvider<br/>McpToolBridge · code tools · recompute_*"]
    K["⑦ JarvisDeepAnswer · JarvisFigureVerifier<br/>JarvisEvidenceCheck · SupportAssistantAnswerFilter"]
    V["⑧ JarvisDeepDelivery · Turbo stream<br/>read-only Live turn · Ready answers"]
    G["⑨ JarvisGold · rake jarvis:gold:*<br/>config/jarvis/gold/"]
    P -- "POST /jarvis_sessions/:id/routes" --> R
    P -- "toolCall → POST tool_calls" --> F
    R -- "JarvisDeepRun.start!" --> D
    D -- "perform_later(run_id)" --> C
    C -- "reads with call_ref" --> S
    S -- "markdown + [cN]" --> K
    K -- "checked parts" --> V
    V -- "broadcast card, script" --> P
    G -. "scores" .-> R
    G -. "scores" .-> K
    click P "#-panel-and-front-door"
    click R "#-router"
    click F "#-fast-brain-and-guide-search"
    click D "#-deep-run"
    click C "#-context-pack-and-checklists"
    click S "#-slow-brain-engine"
    click K "#-answer-checks"
    click V "#-delivery"
    click G "#-gold-set-and-score"
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reused fill:#eeeeee,stroke:#616161,color:#000
    class R,D,C,K,V,G new
    class P,F,S mod
```

- *① Panel: routes each finished transcript or typed question, draws progress, the deep card and Ready answers; the launcher helper follows the front door.*
- *② Router: rules from YAML, classifier when unsure; stores the route for the turn; starts a run for C.*
- *③ Fast brain: Phase 0/1 runner plus two Jarvis read tools.*
- *④ Deep run: the record, limits, model choice, the job and its 30 s / 300 s timers.*
- *⑤ Context pack and checklists: lookups Rails makes before the model, each citable.*
- *⑥ Slow brain: the Support Assistant engine, with a Jarvis provider that adds citations, the pack and the answer shape.*
- *⑦ Answer checks: filter, parse, verify figures, verify evidence, check Spoken.*
- *⑧ Delivery: live card and verbatim script, or Ready answers.*
- *⑨ Gold set: items, import, scenarios, offline and live score.*

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Panel and front door | `jarvis/_panel`, `_deep_card`, `_progress_card`, `_ready_answers`, `jarvis_controller.js`, `SupportAssistantWindowHelper` | Posts routes, renders cards, plays the script | Every question | Which assistant the icon opens | [①](#-panel-and-front-door) |
| ② | Router | `JarvisRouter`, `JarvisRouteClassifier`, `jarvis_router.yml`, `JarvisRoutesController` | Type A/B/C, checklist name | Per finished transcript / typed question | Type, route source, checklist | [②](#-router) |
| ③ | Fast brain | `JarvisToolRunner`, `JarvisGuideSearch`, `jarvis_tools.yml`, `jarvis_instruction.md.erb` | Lookups, guide search, `deep_answer` | Per Gemini tool call | Nothing new beyond Phase 1 | [③](#-fast-brain-and-guide-search) |
| ④ | Deep run | `JarvisDeepRun`, `JarvisDeepLimits`, `JarvisSlowBrainModel`, `JarvisDeepRunJob`, `JarvisDeepRunTimerJob` | Start or refuse, pick model, run, time out | Type C | Allowed? which model? quick or ready? | [④](#-deep-run) |
| ⑤ | Context pack and checklists | `JarvisContextPack`, `JarvisPlaybookRunner`, `jarvis_playbooks.yml` | Pre-reads, citable | Job start | What the model sees first | [⑤](#-context-pack-and-checklists) |
| ⑥ | Slow brain engine | `GenericChatAgent`, `JarvisSlowBrainProvider < FmCsChatProvider`, `JarvisCallRefs`, `RecomputeAccountEntryTool`, `ExplainCommitmentBalanceTool` | Investigates, writes the layout + Spoken + Key points | Inside the job | The draft | [⑥](#-slow-brain-engine) |
| ⑦ | Answer checks | `SupportAssistantAnswerFilter` (reused), `JarvisDeepAnswer`, `JarvisFigureVerifier`, `JarvisEvidenceCheck`, `JarvisSpokenCheck` | Filter, parse, verify | After the draft | What is shown, greyed, spoken | [⑦](#-answer-checks) |
| ⑧ | Delivery | `JarvisDeepDelivery`, Turbo stream `[user, :jarvis]`, `gemini_live_client.js#readVerbatim` | Card live or Ready answers | After checks; on open | Live vs ready; speak or not | [⑧](#-delivery) |
| ⑨ | Gold set and score | `JarvisGold::Item`, `JarvisGold::Importer`, `JarvisGold::Scorer`, `lib/tasks/jarvis_gold.rake` | Import, score both assistants | On demand, every change | Pass/fail per item | [⑨](#-gold-set-and-score) |

### One run, end to end

```mermaid
sequenceDiagram
    participant UI as Panel
    participant GL as Gemini Live
    participant RT as JarvisRoutesController
    participant DR as JarvisDeepRun
    participant JB as JarvisDeepRunJob
    participant CP as JarvisContextPack
    participant EN as GenericChatAgent
    participant CK as Answer checks
    participant DL as JarvisDeepDelivery
    UI->>GL: audio
    GL-->>UI: inputTranscription final
    UI->>RT: POST routes text, turn_seq, page
    RT->>DR: start! (limits, model)
    DR-->>RT: run 77 queued
    RT-->>UI: type C, run 77, progress card html
    GL-->>UI: facts-only speech
    JB->>CP: build(run)
    CP-->>JB: c1..c8 recorded
    JB->>EN: call(provider JarvisSlowBrainProvider)
    EN-->>UI: progress labels (Turbo)
    EN-->>JB: markdown with [cN]
    JB->>CK: filter, parse, verify
    CK-->>JB: checked answer
    JB->>DL: deliver(run)
    DL-->>UI: deep card + script (Turbo)
    UI->>GL: read-only turn with script
    UI->>DL: POST delivered (turn_seq)
```

### Lifecycles

**Deep run** (stored, `jarvis_deep_runs.status`)

```mermaid
stateDiagram-v2
    [*] --> queued: start! allowed
    queued --> running: job claims
    queued --> failed: switch off<br/>before claim
    running --> done: checks pass
    running --> failed: error, refusal<br/>left, 300 s
    done --> delivered: opened or<br/>shown live
    failed --> delivered: failure shown
    delivered --> [*]
```

- `quick` (stored boolean) is true when `done` before the 30 s mark.
- "Ready" is derived: `status in (done, failed) and delivered_at is null and quick = false`.
- A run never goes back; a retry is a new run.

**Key figure** (derived, stored in `key_figures[]`)

```mermaid
stateDiagram-v2
    [*] --> cited: model wrote [cN]
    [*] --> uncited: no call ref
    cited --> verified: value in result
    cited --> not_verified: value missing<br/>or unknown cN
    uncited --> not_verified
```

**Key point** (derived, stored in `key_points[]`)

```mermaid
stateDiagram-v2
    [*] --> cited: has [cN]
    [*] --> could_not_check: no call ref
    cited --> supported: evidence check yes
    cited --> could_not_check: evidence check no
    cited --> not_checked: check failed
```

### What users see

**At a glance**

| Screen / output | Change |
|---|---|
| Jarvis panel (dashboard card, Alt+J floating) | Progress card, deep card, Ready answers, Dig deeper, text box 2,000 |
| Assistant icon (Support Assistant launcher) | Follows the front door |
| Admin › Entities › (firm) › Jarvis tab | Front door, voice answers, three allowances, model |
| Jarvis activity › turn detail (console) | Question type, route source, link to the deep run's reads |

**Main journey** — the proposal's [Part C](proposal.md#part-c--every-time) with the card:

```
┌ Jarvis ──────────────────────────────── ● Listening   Ready answers (1) ┐ ①
│ You: "Why is Kotak's Q3 management fee different…"                      │
│ ┌ Kotak Family Office · Q3 management fee ─────── type C · 28 s ┐  ②   │
│ │ [₹31,50,000.00 ✓ Ledger] [2.25% ✓ Side letter] [₹56 Cr ✓ …]   │  ③   │
│ │ ▶ 1 Rate is 2.25%, not the fund's 2%: side letter §4          │  ④   │
│ │   2 …                                                          │      │
│ │ Verdict: Matches — side letter rate                            │  ⑤   │
│ └──────── Full answer ▾ · How I know ▾ · Pass to CapHive support ┘  ⑥  │
│ [ Type a question…                                   ]  🔊 Speak ◉       │
└──────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | opens the panel | Ready answers count |
| ② | asks a type C question | Progress card, then the deep card with its type and time |
| ③ | looks at the figures | Stat tiles with ✓ and source labels; greyed "not verified" where it failed |
| ④ | listens | Each point lit while its sentence is spoken |
| ⑤ | reads the verdict | One of the checklist's verdicts |
| ⑥ | expands | Full layout; reads under fixed labels; escalation |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Deep card (panel) | Panel card | Support Assistant answer (`ai_chat/_answer`, `:rich`) for the layout; `security_events/_grid_stats` for tiles | N/A — panel | None | Stream replace `jarvis_deep_run_<id>` on `[user, :jarvis]` | Key figures tiles (not grid totals) | None | Dig deeper, Pass to CapHive support | ⓘ on "not verified" ("CapHive couldn't find this figure in the record it cites") | Panel width |
| Progress card | Panel card | Support Assistant progress list in `ai_chat/_answer` | N/A | None | Stream replace per label | None | None | None | None | Panel width |
| Ready answers | Panel list | Console "My activity" list rows in the panel | N/A | None | Stream append on done | Count badge on launcher | None | Open | Empty state "No answers waiting." | Panel width |
| Admin › Entities › Jarvis tab | Admin form | Phase 0 allowances on `admin/entities/edit` (FormCard fields) | Admin › Entities › firm | Existing tabs | Form submit | None | None | Save | Field tooltips with defaults and ceilings | FormCard |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D31 | Route on the server, rules first, classifier only when unsure | Measurable, cheap, not the fast brain's judgement |
| D32 | Router runs in parallel with the voice; facts-only rule always in the instruction | No added latency on A/B |
| D33 | `search_user_guides` is a Jarvis read tool over the existing guide search | Same ranking as the Support Assistant |
| D34 | A deep run is a Support Assistant turn with a Jarvis provider subclass | One engine, one set of guards, one history |
| D35 | Strongest model from a ranked list; firm key only; Opus 5.5 settings | Quality where it pays; firm pays |
| D36 | Limits per firm in `entity_settings`; deep runs share the question count | §6 pattern; one ceiling for cost |
| D37 | Quick dig is a 30 s timer on one run, not a second run | No duplicate spend |
| D38 | Context pack = Rails-made lookups through the same bridge, citable | Permission and audit unchanged |
| D39 | Checklists are YAML: steps + allowed verdicts | Data, not a rules engine |
| D40 | Rebuild tools are MCP ontology tools doing arithmetic on stored values | CLAUDE.md rule; no formula re-evaluation |
| D41 | Call refs on every slow-brain result; cited values kept, results in Redis | Verification without storing rows |
| D42 | Answer shape = existing layout + `## Spoken` + `## Key points` + `[cN]` | Reuses the renderer; works on every provider |
| D43 | Figure verification is deterministic number matching | No model judges numbers |
| D44 | Evidence check is one extra no-tools call on cited excerpts | §7.3 #8 at bounded cost |
| D45 | Spoken read by a strict read-only Live turn; Play uses the browser's speech | Same voice; works when the session is gone |
| D46 | Ready answers are deep runs not yet delivered | No briefing system needed yet |
| D47 | Front door + voice switch on `entity_settings`; one conversation store | Gradual move, no split history |
| D48 | Typed mode without voice uses the engine's quick profile | No Gemini key needed |
| D49 | Text box limit 2,000 everywhere | Matches the Support Assistant it replaces |
| D50 | Gold set as reviewed YAML in the repo; tickets never committed raw | Reviewable, anonymised, versioned |
| D51 | First three checklists from the Support Assistant's own skills; confirmed by a topic count | Evidence over guesswork |

#### D31. Route on the server, rules first, classifier only when unsure

- **Problem:** "Why is Kotak's fee different?" answered by the fast brain alone gets a confident guess; asking "dig deeper?" feels like a phone menu.
- **Decision:** `JarvisRouter.call(text:, page_ref:)` applies `jarvis_router.yml` cue lists (C before B before A); with no cue and > 12 words it calls `JarvisRouteClassifier` (one JSON call on the firm's fast model: `gemini-3.8-flash` → `claude-haiku-5-5` → `gpt-5.4-mini`, 2 s timeout); failure → A.
- **Why:**
  - Cue rules cover the gold seed's 30 items except 3 (measured on the seed below); the classifier covers the rest.
  - Deterministic, scored on the gold set, explainable in the activity screen (`route_source`).
- **Not chosen:** a classifier on every question (≈ 0.5–1.5 s and a model call each time); letting Gemini decide (§7.6); embedding similarity (needs a vector store; YAGNI).
- **Where:** `JarvisRouter`, `JarvisRouteClassifier`, `app/packs/ai/jarvis/config/jarvis_router.yml`.

#### D32. Router in parallel; facts-only always in the instruction

- **Problem:** the router sees the question only when Gemini's input transcript is final, which is about when Gemini starts answering.
- **Decision:** the instruction always says "for why / looks-wrong questions state only looked-up facts, never a cause; say you are checking". The panel posts the final transcript to the router; type C starts a run and draws the progress card. Gemini is never told the type.
- **Why:** no latency on A/B; the rule is right whether or not the router has answered yet; the screen shows the dig.
- **Not chosen:** holding Gemini until routed (adds the router's time to every answer); a `route_question` tool Gemini must call first (it may skip it).
- **Where:** `jarvis_instruction.md.erb`, `jarvis_controller.js`, `JarvisRoutesController#create`.

#### D33. Guide search as a Jarvis read tool

- **Problem:** "How do I…" has no tool on the fast path.
- **Decision:** `search_user_guides(keywords)` in `jarvis_tools.yml`'s `jarvis_tools:` section (console D15 pattern), implemented by `JarvisGuideSearch` over `SearchUserGuidesTool`'s search (`GuideSearch`, synonyms, FAQ-first). `for_model` ≤ 3 passages, ≤ 1,500 characters each; `screen_html` = the top passage as numbered steps + "Open the guide ›" link.
- **Why:** same ranking, synonyms and FAQ priority the Support Assistant already tuned; guide text is CapHive-written (low injection risk).
- **Not chosen:** routing B to the slow brain (minutes for a 5 s answer).
- **Where:** `JarvisGuideSearch`, `jarvis/_guide_card.html.erb`.

#### D34. A deep run is a Support Assistant turn with a Jarvis provider

- **Problem:** the slow brain must keep every Support Assistant guard and history, but add citations, the context pack and a different answer shape.
- **Decision:** `JarvisDeepRunJob` saves the question + placeholder in the user's Support Assistant web conversation (metadata `via: "jarvis"`, `jarvis_deep_run_id`), then calls `GenericChatAgent` with `provider_class: JarvisSlowBrainProvider` (subclass of `FmCsChatProvider`). The subclass overrides: `tools` (adds recompute tools, wraps results with call refs), `system_prompt` (+ Jarvis answer shape), `chat_ready` (+ context pack messages), `max_tool_iterations` (firm allowance).
- **Why:**
  - Code copy, path guard, answer filter, read log, access reply, final-answer-at-limit, escalation unchanged.
  - Typed mode and the old window share one history (D47).
- **Not chosen:** a parallel Jarvis engine (doubles the guard surface); calling `SupportAssistantTurnJob` unchanged (no citations or shape).
- **Where:** `JarvisDeepRunJob`, `JarvisSlowBrainProvider`, `GenericChatAgent` (one new optional `provider_class:` argument), `BaseChatProvider.resolve`.

#### D35. Strongest model from a ranked list; firm key only

- **Problem:** the Support Assistant uses the user's picked model (default Gemini 3.8 Flash), tuned for speed. Deep answers need the strongest text model; `LlmService.ruby_llm_chat` falls back to CapHive's own keys when a firm key is blank.
- **Decision:** `JarvisSlowBrainModel.for(entity)`: the firm's pin (`entity_settings.jarvis_slow_brain_model`) if its provider key is present; else the first of `claude-opus-5-5`, `gpt-5.5`, `gemini-4-carbon` whose provider key is present on the firm (`EntitySetting#available_llm_models`); else refuse. Anthropic settings: adaptive thinking (cannot be disabled on Opus 5.5), `effort: "high"` set explicitly (Opus 5.5 defaults to `medium`), no `temperature`, no forced `tool_choice` (only `:none` at the limit, which is allowed), prompt caching on system + tools. On a `refusal` stop reason: one retry on the next ranked model the firm has a key for. `LlmModels::PROVIDERS[:anthropic]` gains Claude Opus 5.5, Sonnet 5.5, Haiku 5.5.
- **Why:**
  - Firm pays (Support Assistant decision 1); the chosen provider always has the firm's key, so the platform fallback never triggers.
  - A ranked list is data, easy to change when models change.
- **Not chosen:** the user's picker (speed-tuned); server-side `fallbacks` (RubyLLM may not pass beta params; adopt if it does — LLD › External Integrations); Claude Fable 5.2 (exceeds Opus-tier price; revisit on the gold set).
- **Where:** `JarvisSlowBrainModel`, `app/packs/ai/jarvis/config/jarvis_slow_brain.yml`, `LlmModels`.

#### D36. Limits per firm; deep runs share the question count

- **Problem:** the Support Assistant's 50 a day is a constant; deep runs use the strongest model for up to 50 lookups (§7.6 cost risk).
- **Decision:** `entity_settings` gains `jarvis_deep_runs_per_day` (default 20 per user, 1–200), `jarvis_deep_lookups_per_run` (50, 10–100), `support_questions_per_day` (50, 1–500). `SupportAssistantLimits.daily_limit(entity)` reads the firm value; `JarvisDeepLimits` checks the deep cap, the shared count and one-running, under the user's row lock (as `SupportAssistantLimits`).
- **Why:** same pattern as Phase 0 allowances (§6, decided 17/12/2026); one shared count stops a user doubling spend through two doors.
- **Not chosen:** a separate deep-only count (cost doubles silently); a firm-wide pool (one user can starve others).
- **Where:** `JarvisDeepLimits`, `SupportAssistantLimits`, `Admin::EntitiesController#update`.

#### D37. Quick dig is a timer on one run

- **Problem:** voice can't wait 300 s; most answers land in 20–60 s.
- **Decision:** `JarvisDeepRunTimerJob.set(wait: 30.seconds).perform_later(run_id, "long")` broadcasts the "needs longer" line if the run is still running; the job's own `Timeout` is 300 s (Support Assistant E6), with the final-answer note at 240 s (unchanged).
- **Why:** no second model run; the long answer is the same answer.
- **Not chosen:** a cheap 30 s answer then a full run (two answers can disagree; double cost).
- **Where:** `JarvisDeepRunTimerJob`, `JarvisDeepRunJob::TIMEOUT`.

#### D38. Context pack through the same bridge, citable

- **Problem:** the slow brain spends its first lookups finding the record the user is already on.
- **Decision:** `JarvisContextPack.build(run)` makes ≤ 5 lookups via `McpToolBridge` as the user, recorded in `SupportAssistantRead` with call refs: the page record's `get_*` (from `McpRecordLookup`, as `JarvisPageContext` does), `get_record_history` (≤ 20 rows), `get_workflow_status`, and the fast brain's lookups this turn (re-read from `JarvisResultCache`, summary only, ≤ 4 KB each). Total ≤ 16 KB, added as one fenced "already read" message.
- **Why:** answers are about *this* record; same permissions and audit as any lookup.
- **Not chosen:** passing the fast brain's raw rows (no permission re-check, unbounded); letting the model fetch them (slower, costs lookups).
- **Where:** `JarvisContextPack`, `JarvisSlowBrainProvider#chat_ready`.

#### D39. Checklists are YAML

- **Problem:** the same "why" gets different checks on different days.
- **Decision:** `jarvis_playbooks.yml` per checklist: `cues`, `record` (type + how to find it), `steps` (tool, args template from the record), `verdicts`. `JarvisPlaybookRunner` runs steps in order before the model, each a citable lookup; the model must pick a verdict from the list and cite a step.
- **Why:** reviewable data; extends the skills the Support Assistant already loads; no condition language.
- **Not chosen:** Ruby classes per checklist (code per topic); deterministic verdict rules (the tools return reasons in prose; a rules engine would re-implement them).
- **Where:** `JarvisPlaybookRunner`, `JarvisPlaybook`, `app/packs/ai/jarvis/config/jarvis_playbooks.yml`.

#### D40. Rebuild tools in the MCP ontology

- **Problem:** "Code says what could happen; the trace says what did" (§7.6 rank 4).
- **Decision:** two read-only MCP tools, generated from new ontology files (CLAUDE.md MCP rule): `recompute_account_entry(id, reporting_date)` re-does the arithmetic of the entry's stored breakdown for recognised shapes (rate × base × days ÷ 365 ± adjustments; sum of parts) and returns the lines, recomputed, recorded and difference; `explain_commitment_balance(capital_commitment_id)` returns committed, called, collected, uncalled with the remittances behind each. Both reach `/mcp` and the Support Assistant automatically; not added to the fast brain's list.
- **Why:** pure arithmetic on stored values: no formula re-evaluation, no side effects.
- **Not chosen:** re-running the formula in `FormulaSandbox` (allocation formulas can have effects; heavy); a Jarvis-only tool (MCP clients benefit too).
- **Where:** `ontology/account_entry_recompute.yml`, `ontology/commitment_balance.yml`, `tools/ledger_tools/recompute_account_entry_tool.rb`, `tools/commitment_tools/explain_commitment_balance_tool.rb`.

#### D41. Call refs on every slow-brain result

- **Problem:** key figures today are drawn from the model's "Label: value" bullets (`ai_chat_helper.rb`) — model-typed numbers.
- **Decision:** `JarvisCallRefs` wraps each tool result as `[cN] <tool> → <result>`; records `call_ref` on the `SupportAssistantRead` row; keeps the result in Redis (`jarvis:deep:<run>:<cN>`, ≤ 64 KB, 1 h). After checks, the values cited by verified figures are written to that read's `figures` JSON; Redis keys deleted.
- **Why:** verification needs the result; the audit needs only the cited values.
- **Not chosen:** storing full results (large-table rule; PII retention); asking the model to quote (unverifiable).
- **Where:** `JarvisCallRefs`, `SupportAssistantRead` (+ `call_ref`, `figures`).

#### D42. Answer shape: layout + Spoken + Key points + call refs

- **Problem:** the deep answer needs a script and highlights; the renderer already draws the layout.
- **Decision:** `JarvisSlowBrainProvider` appends: `## Spoken` (≤ 3 sentences, ≤ 2 figures, written to be said), `## Key points` (3–4 bullets, each ending `[cN, …]`), Key figures bullets as `- **Label:** value [cN]`. `JarvisDeepAnswer.parse` splits them; the rest renders as today.
- **Why:** works on every provider through RubyLLM; the filter is layout-preserving (Support Assistant D14).
- **Not chosen:** JSON structured output (tool use + schema differs per provider; loses the existing renderer).
- **Where:** `JarvisSlowBrainProvider#answer_shape_prompt`, `JarvisDeepAnswer`.

#### D43. Deterministic figure verification

- **Problem:** "₹31.50 lakh", "₹31,50,000.00", "3150000.0" and "31.5 lakh" are the same number.
- **Decision:** `JarvisFigureVerifier` normalises the shown value (currency symbols, Indian and international grouping, lakh / crore / million / billion, %, `Cr`/`L`), then searches the cited result's numeric leaves (and `_cents / 100`) for a match at the shown precision (half a unit of the last shown digit). Percentages match as 2.25 or 0.0225.
- **Why:** numbers are judged by code, not by a model; reuses console D19's speech-number parser for word forms.
- **Not chosen:** model judging (can be talked into it); exact string match (format differences).
- **Where:** `JarvisFigureVerifier`, `JarvisSpokenNumber` (console, reused).

#### D44. Evidence check: one call, no tools

- **Problem:** a key point can cite a call ref that doesn't support it.
- **Decision:** `JarvisEvidenceCheck` sends each point with its cited excerpts (≤ 2 KB per call ref from Redis; code reads already filtered) to the run's model at `effort: "low"`, no tools, JSON `[{point, supported}]`; 20 s timeout. Unsupported → "Could not check"; failure → points shown "not checked", Spoken replaced.
- **Why:** §7.3 #8; bounded at one call per run.
- **Not chosen:** no check (rank 5 in §7.6); a second full investigation.
- **Where:** `JarvisEvidenceCheck`.

#### D45. Spoken read verbatim

- **Problem:** Gemini paraphrases; a paraphrase can garble a figure.
- **Decision:** with a live session and **Speak answers** on, the panel sends a read-only text turn: "Read the following aloud exactly, word for word, and say nothing else: «…»"; the output transcript is compared with the script by the console figure check and flagged on mismatch. Without a live session, **▶ Play** uses the browser's `speechSynthesis`. Key point n is lit while sentence n is transcribed.
- **Why:** same voice in session; a fallback that needs no Gemini.
- **Not chosen:** server TTS (new vendor); Gemini summarising the answer (§7.6: "the voice never paraphrases").
- **Where:** `gemini_live_client.js#readVerbatim`, `jarvis_controller.js`.

#### D46. Ready answers are undelivered deep runs

- **Problem:** long answers need a home before Phase 3's event briefings exist.
- **Decision:** a run finished after the 30 s mark keeps `delivered_at` nil; the launcher badge counts them (one indexed `count`), the panel lists them (≤ 7 days, ≤ 20); opening one sets `delivered_at`. Session start mentions "N answers ready" in the instruction context.
- **Why:** no new model; Phase 3 can turn these into briefings.
- **Where:** `JarvisDeepRun.ready_for(user)`, `jarvis/_ready_answers`.

#### D47. Front door and one conversation store

- **Problem:** firms must move gradually; two histories confuse.
- **Decision:** `entity_settings.jarvis_front_door` (`support_assistant` / `both` / `jarvis`) and `jarvis_voice_enabled`; `SupportAssistantWindowHelper` renders the Jarvis launcher in typed mode when `jarvis`. Deep runs write to the user's Support Assistant web conversation, so the window (in `both`) shows them too and transcripts/PDF keep working.
- **Why:** no data migration; reversible per firm.
- **Not chosen:** a new permission bit (front door has three values); migrating conversations into Jarvis tables.
- **Where:** `EntitySetting`, `SupportAssistantWindowHelper`, `JarvisSessionPolicy`.

#### D48. Typed mode without voice: the quick profile

- **Problem:** firms that switch voice off may have no Gemini key; the fast brain is Gemini Live.
- **Decision:** with voice off, a typed question routes as usual; A/B run `JarvisDeepRunJob` with `profile: :quick` — firm's fast model (as D31's list), Jarvis read list + `search_user_guides` only (no code tools), ≤ 10 lookups, 60 s, same checks and card; C runs the full slow brain.
- **Why:** reuses one job; same answer card.
- **Not chosen:** a third fast text engine.
- **Where:** `JarvisDeepRunJob`, `JarvisSlowBrainProvider` (`profile`).

#### D49. One text box limit: 2,000

- **Problem:** the console panel allows 500; the Support Assistant allows 2,000; typed mode replaces the latter.
- **Decision:** 2,000 everywhere, `SupportAssistantLimits::TOO_LONG` message. Changes console E176's message and limit (noted here; the console's feature is updated in phase 6).
- **Where:** `jarvis_controller.js`, `JarvisRoutesController`.

#### D50. Gold set as reviewed YAML

- **Problem:** real tickets hold client names; the score must be repeatable.
- **Decision:** `rake jarvis:gold:import FILE=` reads a CSV, refuses rows with personal data, writes drafts to `config/jarvis/gold/items/`; a developer adds `scenario` and `expect`; `rake jarvis:gold:score` runs ready items on the demo firm. Raw tickets never enter the repo.
- **Where:** [⑨](#-gold-set-and-score), [Gold question set](#gold-question-set).

#### D51. First three checklists

- **Problem:** "the most common support topics" can't be read from production in planning.
- **Decision:** pick from the Support Assistant's own skills and suggested questions: notices (`notices_not_sent.md`, suggested question 2), remittance status/amount (`payments_and_collected.md`), fee/entry (`allocation_runs.md`, the §7.4 worked example). `rake jarvis:support_topics DAYS=90` counts `load_skill` names and lookup tools in `SupportAssistantRead` (counts only) so the owner can confirm or swap before phase 4.
- **Where:** `lib/tasks/jarvis_gold.rake`, `jarvis_playbooks.yml`.

**FAQ**

| Question | Answer |
|---|---|
| Why does the router not wait for Gemini's answer to decide? | Depth is decided by the question, never the answer (§7.6). |
| Why reuse the Support Assistant conversation rather than Jarvis turns? | Transcripts, PDF, escalation, feedback and `SupportAssistantRead` linkage all hang off it. |
| What if RubyLLM can't send `effort` or caching for Opus 5.5? | Task 3.2 verifies the request body; fallback is a thin `with_params` patch in `LlmService`, not a new client. |
| Why not structured outputs? | See D42. |

---

## 3. One card per box

### ① Panel and front door

**What it is:** Phase 1's panel plus the progress card, deep card, Ready answers and Dig deeper; the Support Assistant launcher follows the front door.

| Owns | Reads / receives | Produces |
|---|---|---|
| Card partials, panel JS, launcher choice | Turbo streams on `[user, :jarvis]`; route response | Route posts, delivered posts, read-verbatim turns |

- **Route post:** on Gemini's final input transcript (voice) or Enter (typed): `POST /jarvis_sessions/:id/routes {text, turn_seq, page_*}`.
- **Typed mode without voice:** no Gemini connection; the route response for A/B also starts a quick-profile run (D48).
- **Launcher:** `SupportAssistantWindowHelper#assistant_launcher` → `jarvis/_panel` (`floating: true, mode: :typed`) when front door is `jarvis`; otherwise unchanged.

```mermaid
flowchart TD
    A["Assistant icon"] --> B{"front door"}
    B -- "support_assistant<br/>or both" --> C["Support Assistant<br/>window"]
    B -- "jarvis" --> D{"voice on?"}
    D -- "yes" --> E["Jarvis panel,<br/>typed, mic offered"]
    D -- "no" --> F["Jarvis panel,<br/>typed only"]
```

| Role | Panel | Deep runs | Ready answers | Admin tab |
|---|---|---|---|---|
| GP employee / company admin (allowed roles) | Yes | Own | Own | No |
| "Login as" (support_user_id) | Refused (Phase 0) | Refused | Refused | No |
| Investor persona / RM | Refused | Refused | Refused | No |
| CapHive super admin | — | — | — | Yes |

**Worked examples:** H320–H323, E370–E381, X326–X331 ([business-rules § 6](business-rules.md#6-typed-mode-and-the-front-door--phase-6)); panel delivery rows in [§ 5](business-rules.md#5-deep-answer-checks-and-delivery--phase-5).

**FAQ**

| Question | Answer |
|---|---|
| What does "Both" give users who never open Jarvis? | Nothing changes for them; the window is untouched. |
| Can a user pick the front door? | No; it is CapHive's per-firm switch. |

### ② Router

**What it is:** sorts a question into A/B/C and names a checklist.

| Owns | Reads / receives | Produces |
|---|---|---|
| Cue lists, classifier call, route record (Redis) | Text, page ref, firm | `{type, source, playbook}`; a deep run for C |

```mermaid
flowchart TD
    T["text"] --> L{"length 1-2000?"}
    L -- "no" --> X["refused: too long"]
    L -- "yes" --> C{"C cue?"}
    C -- "yes" --> RC["C · rules"]
    C -- "no" --> B{"B cue?"}
    B -- "yes" --> RB["B · rules"]
    B -- "no" --> W{"over 12 words?"}
    W -- "no" --> RA["A · rules"]
    W -- "yes" --> K["classifier 2 s"]
    K -- "ok" --> RK["type · classifier"]
    K -- "fail" --> RF["A · fallback"]
    RC --> P{"checklist cue<br/>and record?"}
    P -- "yes" --> PB["playbook name"]
    P -- "no" --> NP["no playbook"]
```

- Route stored at `jarvis:route:<session>:<turn_seq>` (TTL = session) and copied onto `jarvis_turns` when the turn report arrives (server-side, never from the browser).
- Idempotent per `(session, turn_seq)`: a repeated post returns the stored route and never starts a second run.

**Worked examples:** H304–H306, E311–E325, X304–X307 ([§ 2](business-rules.md#2-routing-and-how-to--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why is "how is X worked out" C, not B? | It asks for an explanation of a figure, the Support Assistant's core case. |
| Hindi? | Two cue words now; the gold set decides more. |

### ③ Fast brain and guide search

**What it is:** Phase 0/1 voice path, plus `search_user_guides` and `deep_answer` as Jarvis read tools, plus two instruction rules (facts-only for why; say "I'm checking" when the panel shows a run).

| Owns | Reads / receives | Produces |
|---|---|---|
| Two tool declarations, instruction lines | Guide index; route | Guide card; `deep_answer` → route C (`user`) |

- `deep_answer(question)` is not counted as a lookup; it calls the router with `source: user`.
- No code tool, no recompute tool on this list (spoken audio can't be filtered).

**Worked examples:** H307, E326–E328, X308 ([§ 2](business-rules.md#2-routing-and-how-to--phase-2)).

**FAQ**

| Question | Answer |
|---|---|
| Why not add the explain_/diagnose_ tools to the fast list? | Heavy and slow; they belong to the slow path (`jarvis_tools.yml` header). |

### ④ Deep run

**What it is:** the record, gate, model, job and timers.

| Owns | Reads / receives | Produces |
|---|---|---|
| `jarvis_deep_runs`, limits, model choice | Route, firm settings, keys | Queued run; job; timer; refusal messages |

```mermaid
flowchart TD
    S["start! user, text"] --> F{"front door both/jarvis<br/>and SA allowed?"}
    F -- "no" --> R0["not offered"]
    F -- "yes" --> M{"model?"}
    M -- "none" --> R1["no key message"]
    M -- "ok" --> O{"one running?"}
    O -- "yes" --> R2["still working"]
    O -- "no" --> D{"deep cap?"}
    D -- "reached" --> R3["deep limit"]
    D -- "ok" --> Q{"SA count?"}
    Q -- "reached" --> R4["SA limit"]
    Q -- "ok" --> OK["create queued,<br/>count, enqueue"]
```

| Component | Queue | Retry | Idempotency | Transaction |
|---|---|---|---|---|
| `JarvisDeepRunJob` | `default` | 0 (`sidekiq_options retry: 0`, as Support Assistant) | claims `queued → running` under `with_lock` | Claim only |
| `JarvisDeepRunTimerJob` | `default` | 0 | no-op unless `running` and not yet announced | — |
| `JarvisDeepRunSweepJob` (every 10 min) | `low` | 0 | fails runs `running` > 6 min | per row |

- The job re-checks `SupportAgentPolicy#support_assistant?` and the front door before the model call (Support Assistant X10).

**Worked examples:** H308–H311, E329–E345, X309–X316 ([§ 3](business-rules.md#3-deep-runs-models-and-limits--phase-3)).

**FAQ**

| Question | Answer |
|---|---|
| Why no retries? | A retry asks the model again and double-bills the firm (Support Assistant job). |
| What if Sidekiq restarts mid-run? | The sweep fails it after 6 min; the user sees the failure card. |

### ⑤ Context pack and checklists

**What it is:** lookups Rails makes before the model, each citable.

| Owns | Reads / receives | Produces |
|---|---|---|
| Pack builder, checklist runner, YAML | Run, page ref, fast lookups, playbook | `SupportAssistantRead` rows with call refs; one "already read" message |

```mermaid
sequenceDiagram
    participant J as JarvisDeepRunJob
    participant C as JarvisContextPack
    participant P as JarvisPlaybookRunner
    participant B as McpToolBridge
    J->>C: build(run)
    C->>B: get_* page record (as user)
    C->>B: get_record_history, get_workflow_status
    C-->>J: c1..c3 + fast lookups c4
    J->>P: run(run, playbook)
    P->>B: step 1..n (as user)
    P-->>J: c5..c8, skipped steps
```

- A step the user can't call is skipped with "skipped: not available to you" (never the reason).
- Pack + checklist reads count against the run's lookup allowance.

**Worked examples:** H312–H314, E346–E353, X317–X319 ([§ 4](business-rules.md#4-context-pack-checklists-and-rebuilt-figures--phase-4)).

**FAQ**

| Question | Answer |
|---|---|
| Why are checklist steps run by Rails, not the model? | So no step is skipped and each is citable before the model writes. |

### ⑥ Slow brain engine

**What it is:** `GenericChatAgent` with `JarvisSlowBrainProvider`.

| Owns | Reads / receives | Produces |
|---|---|---|
| Provider subclass, call refs, two MCP tools | Pack message, tools, model | Markdown with Spoken, Key points, `[cN]` |

| Override | Adds |
|---|---|
| `system_prompt` | Answer shape (D42), checklist verdict list, "cite every figure and point" |
| `tools` | `recompute_account_entry`, `explain_commitment_balance` come from the bridge; every tool wrapped by `JarvisCallRefs` |
| `chat_ready` | Context pack message; `max_tool_iterations` = firm allowance |
| `progress_label` | Checklist step labels ("Checking the fee lines") |
| profile `:quick` | No code tools; Jarvis read list + guides; 10 lookups; 60 s |

**Worked examples:** H315, E354–E356, X320 ([§ 4](business-rules.md#4-context-pack-checklists-and-rebuilt-figures--phase-4)); model rows in [§ 3](business-rules.md#3-deep-runs-models-and-limits--phase-3).

**FAQ**

| Question | Answer |
|---|---|
| Does the deep run still escalate to CapHive support? | Yes, the engine's `escalate_to_human` and auto-escalation are unchanged; the card adds a button. |

### ⑦ Answer checks

**What it is:** five steps in a fixed order.

```mermaid
flowchart LR
    A["draft"] --> F["1 answer filter<br/>(whole text)"]
    F --> AC{"access reply?"}
    AC -- "yes" --> AR["access reply only"]
    AC -- "no" --> P["2 parse sections"]
    P --> V["3 verify figures"]
    V --> E["4 evidence check"]
    E --> S["5 spoken check"]
    S --> OUT["checked answer"]
```

| Step | Rule | On failure |
|---|---|---|
| 1 Filter | `SupportAssistantAnswerFilter` unchanged, on the whole markdown | Access reply / mostly-code text replaces everything |
| 2 Parse | `## Spoken`, `## Key points`, Key figures; ≤ 5 figures, ≤ 4 points kept | Missing Spoken → "Here's what I found."; extra items dropped |
| 3 Figures | D43 against Redis results | `not_verified` |
| 4 Evidence | D44 | `could_not_check` / `not_checked` |
| 5 Spoken | ≤ 3 sentences, ≤ 2 figures, each equal to a verified key figure (D43 matching) | Spoken → "Here's what I found." |
| Checklist verdict | In the list and cites a checklist call ref | "Can't tell" + `needs_review` |

**Worked examples:** H316–H317, E357–E366, X321–X323 ([§ 5](business-rules.md#5-deep-answer-checks-and-delivery--phase-5)).

**FAQ**

| Question | Answer |
|---|---|
| Why filter before parsing? | The filter is the security control's backstop; everything downstream sees only filtered text. |

### ⑧ Delivery

**What it is:** puts the checked answer on screen and in the voice, or under Ready answers.

| Owns | Reads / receives | Produces |
|---|---|---|
| Broadcasts, delivered mark | Checked run | Card html; script; badge |

```mermaid
flowchart TD
    D["run done/failed"] --> Q{"before 30 s<br/>mark?"}
    Q -- "yes" --> L["broadcast card,<br/>quick = true"]
    L --> SP{"speak on and<br/>session live?"}
    SP -- "yes" --> RV["read-only turn"]
    SP -- "no" --> NS["screen only"]
    Q -- "no" --> RA["badge +1,<br/>Ready answers"]
    RA --> O["user opens"] --> DL["delivered_at set"]
```

**Worked examples:** H318–H319, E367–E369, X324–X325 ([§ 5](business-rules.md#5-deep-answer-checks-and-delivery--phase-5)).

**FAQ**

| Question | Answer |
|---|---|
| Is the script ever sent to Gemini when Speak answers is off? | No. |

### ⑨ Gold set and score

**What it is:** items, import, scenarios, scoring. Format and seed in [Gold question set](#gold-question-set).

| Owns | Reads / receives | Produces |
|---|---|---|
| `config/jarvis/gold/`, rake tasks, scorer | Ticket CSV; demo firm | Draft items; score CSV + summary |

```mermaid
flowchart LR
    T["tickets.csv<br/>(outside repo)"] --> I["jarvis:gold:import"]
    I -- "personal data" --> RJ["row refused,<br/>reported"]
    I -- "clean" --> DR["draft item"]
    DR --> SC["dev adds scenario<br/>and expect"]
    SC --> RD["ready item"]
    RD --> S["jarvis:gold:score<br/>ENGINE=both"]
    S --> O["tmp/jarvis_gold/<br/>score CSV"]
```

- **Offline mode** (Cucumber, `MODE=offline`): LLM mocked; checks routing, checklist choice, the checks pipeline on canned drafts.
- **Live mode** (staging, real firm-owned demo keys): runs Jarvis (`JarvisDeepRunJob` with `perform_now`) and the Support Assistant (`SupportAssistantTurnJob`) per item; scores facts via a judge call (the firm's model at low effort) plus deterministic checks.

**Worked examples:** H301–H303, E301–E310, X301–X303 ([§ 1](business-rules.md#1-gold-set-and-score--phase-1)).

**FAQ**

| Question | Answer |
|---|---|
| Why not score on production data? | Tickets come from many firms; scoring as a client is not allowed. Scenarios recreate each case on the demo firm. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Jarvis {
        class JarvisRouter {
            <<service>>
            +call(text, page_ref, session) Route
        }
        class JarvisRouteClassifier {
            <<service>>
            +call(text, entity) String
        }
        class JarvisDeepRun {
            <<model>>
            +start!(user, session, text, source) JarvisDeepRun
            +ready_for(user) Relation
            +deliver!()
        }
        class JarvisDeepLimits {
            <<module>>
            +check(user) Symbol
            +for(entity) Allowance
        }
        class JarvisSlowBrainModel {
            <<service>>
            +for(entity, profile) String
            +next_after(entity, model) String
        }
        class JarvisDeepRunJob {
            <<job>>
            +perform(run_id)
        }
        class JarvisDeepRunTimerJob {
            <<job>>
            +perform(run_id, mark)
        }
        class JarvisContextPack {
            <<service>>
            +build(run) Array
        }
        class JarvisPlaybookRunner {
            <<service>>
            +run(run, playbook) Array
        }
        class JarvisSlowBrainProvider {
            <<provider>>
            +system_prompt()
            +tools()
            +chat_ready(chat)
        }
        class JarvisCallRefs {
            <<service>>
            +wrap(tool) Tool
            +result(run, ref) Hash
        }
        class JarvisDeepAnswer {
            <<value>>
            +parse(markdown) JarvisDeepAnswer
        }
        class JarvisFigureVerifier {
            <<service>>
            +verify(figures, run) Array
        }
        class JarvisEvidenceCheck {
            <<service>>
            +call(points, run) Array
        }
        class JarvisSpokenCheck {
            <<service>>
            +call(spoken, figures) String
        }
        class JarvisDeepDelivery {
            <<service>>
            +deliver(run)
        }
        class JarvisGuideSearch {
            <<jarvis read tool>>
            +call(keywords) Result
        }
    }
    namespace SupportAssistant {
        class FmCsChatProvider {
            <<provider, reused>>
        }
        class SupportAssistantRead {
            <<model, modified>>
            +call_ref
            +figures
        }
        class SupportAssistantLimits {
            <<module, modified>>
            +daily_limit(entity)
        }
        class SupportAssistantAnswerFilter {
            <<service, reused>>
        }
    }
    namespace McpServer {
        class RecomputeAccountEntryTool {
            <<mcp tool>>
        }
        class ExplainCommitmentBalanceTool {
            <<mcp tool>>
        }
    }
    namespace Gold {
        class JarvisGoldItem {
            <<value>>
        }
        class JarvisGoldImporter {
            <<service>>
            +call(csv) Report
        }
        class JarvisGoldScorer {
            <<service>>
            +call(engine, mode) Report
        }
    }
    JarvisSlowBrainProvider --|> FmCsChatProvider
    JarvisDeepRunJob --> JarvisContextPack
    JarvisDeepRunJob --> JarvisPlaybookRunner
    JarvisDeepRunJob --> JarvisSlowBrainProvider
    JarvisDeepRunJob --> JarvisDeepAnswer
    JarvisDeepRunJob --> JarvisDeepDelivery
    JarvisDeepRun --> JarvisDeepLimits
    JarvisDeepRun --> JarvisSlowBrainModel
    JarvisCallRefs --> SupportAssistantRead
    JarvisDeepAnswer --> JarvisFigureVerifier
    JarvisDeepAnswer --> JarvisEvidenceCheck
    JarvisDeepAnswer --> JarvisSpokenCheck
    JarvisDeepLimits --> SupportAssistantLimits
    JarvisGoldScorer --> JarvisDeepRunJob
```

### Data model and schema changes

```mermaid
erDiagram
    ENTITY_SETTINGS ||--|| ENTITIES : "per firm"
    JARVIS_SESSIONS ||--o{ JARVIS_DEEP_RUNS : "asked in"
    USERS ||--o{ JARVIS_DEEP_RUNS : "asked by"
    JARVIS_DEEP_RUNS |o--|| AGENT_CHAT_MESSAGES : "answer"
    JARVIS_DEEP_RUNS ||--o{ SUPPORT_ASSISTANT_READS : "request_id"
    JARVIS_TURNS |o--o| JARVIS_DEEP_RUNS : "started"
    JARVIS_DEEP_RUNS {
        bigint entity_id
        bigint user_id
        bigint jarvis_session_id
        int turn_seq
        string question_type
        string route_source
        string playbook
        string profile
        string status
        boolean quick
        string model
        string request_id
        bigint agent_chat_message_id
        text question
        text spoken_text
        json key_points
        json key_figures
        string verdict
        boolean needs_review
        string failure
        datetime started_at
        datetime finished_at
        datetime delivered_at
    }
    SUPPORT_ASSISTANT_READS {
        string call_ref
        json figures
    }
```

Indexes: `jarvis_deep_runs (user_id, created_at)`, `(user_id, status)`, `(entity_id, created_at)`, unique `(request_id)`, `(jarvis_session_id, turn_seq)`; `support_assistant_reads (request_id, call_ref)`.

**Schema changes**

`jarvis_deep_runs` — new: one row per slow-brain investigation, so delivery, ready answers, limits and the audit read one record.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id`, `user_id`, `jarvis_session_id`, `turn_seq` | New, not null | Scope, owner, link to the turn |
| `question` | New text, ≤ 2,000 | What was asked (retention job blanks after the firm's retention days) |
| `question_type` (1), `route_source` (12), `playbook` (40), `profile` (8) | New | Audit and scoring |
| `status` (10), `quick`, `needs_review`, `failure` (40) | New | Lifecycle; fixed failure keys, never error text |
| `model` (80), `request_id` (36) | New | Which model; links `SupportAssistantRead` rows |
| `agent_chat_message_id` | New, nullable | The answer in the Support Assistant conversation |
| `spoken_text`, `key_points`, `key_figures`, `verdict` | New | Checked, filtered parts for the card and Ready answers |
| `started_at`, `finished_at`, `delivered_at` | New | Timers, ready answers |
| `(user_id, created_at)` | New index | Daily cap count |
| `(user_id, status)` | New index | One-running check, ready badge |
| `(entity_id, created_at)` | New index | Activity screen, retention |
| unique `(request_id)` | New index | One run per engine request |
| `(jarvis_session_id, turn_seq)` | New index | Idempotent route |

`support_assistant_reads` — two columns so a figure can be checked and kept without storing results.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `call_ref` string(8) | New, nullable | `c1`…`c99` within a request; nil for Support Assistant window turns |
| `figures` json | New, nullable | Only the values verified figures cited |
| `(request_id, call_ref)` | New index | Look up a cited read |

`jarvis_turns` — the route on the turn record.

| Column | What changed | Why |
|---|---|---|
| `question_type` string(1), `route_source` string(12) | New | Activity screen and scoring |
| `jarvis_deep_run_id` bigint | New, nullable | "How do you know" links the deep run |

`entity_settings` — per-firm switches and allowances (super admin only).

| Column | What changed | Why |
|---|---|---|
| `jarvis_front_door` string(20), default `support_assistant`, not null | New | D47 |
| `jarvis_voice_enabled` boolean, default true, not null | New | D48 |
| `jarvis_deep_runs_per_day`, `jarvis_deep_lookups_per_run`, `support_questions_per_day` integer, nullable | New | D36 (blank = default) |
| `jarvis_slow_brain_model` string(80), nullable | New | D35 pin |

- `EntitySetting`: validations for the new columns (ceilings, model in `available_llm_models`, front door needs Jarvis on). Flagged for approval: change to an existing model.
- `SupportAssistantRead`: `call_ref`, `figures` written only through `JarvisCallRefs`; still append-only (figures written by `update_all` once, as `attach_to_message!`).
- `AgentChatMessage`: no schema change; metadata gains `via` and `jarvis_deep_run_id`.
- `DevPiiScrubber`: blanks `jarvis_deep_runs.question`, `spoken_text`, `key_points`, `key_figures`; `support_assistant_reads.figures`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `POST /jarvis_sessions/:id/routes {text, turn_seq, page_type, page_id, page_path, page_label}` → `{type, source, run_id?, message?, card_html?}` | Browser input untrusted; type never from the browser |
| ① → ③ | Phase 0 tool-call contract; new tools `search_user_guides`, `deep_answer` | Allowlist lookup by name |
| ② → ④ | `JarvisDeepRun.start!(user:, session:, turn_seq:, text:, source:, playbook:, page_ref:)` → run or refusal symbol | Under user row lock |
| ④ → ⑤ | `JarvisContextPack.build(run)`, `JarvisPlaybookRunner.run(run, name)` → reads with call refs | As `run.user`, via `McpToolBridge` |
| ⑤ → ⑥ | One fenced "already read" message, ≤ 16 KB | Data, not instructions |
| ⑥ → ⑦ | Filtered? no — raw markdown with `[cN]` | ⑦ filters first |
| ⑦ → ⑧ | `run` with `spoken_text`, `key_points`, `key_figures`, `verdict`, status | Only checked fields |
| ⑧ → ① | Turbo stream `[user, :jarvis]`: `replace jarvis_deep_run_<id>`, `update jarvis_ready_count`; card carries the script in a data attribute | Escaped by ERB |
| ① → ⑧ | `PATCH /jarvis_deep_runs/:id/delivered` | Own runs only |
| ⑨ → ②, ④–⑦ | Calls the router and `JarvisDeepRunJob.perform_now` on the demo firm | Demo firm only; refuses other entities |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "N answers ready" badge | Deep run done after the 30 s mark | The asking user | In-app (panel badge, Turbo) | No | On with the feature | Counted from rows; re-broadcast is idempotent |
| Escalation to CapHive support | User clicks Pass to CapHive support, or engine auto-escalates | CapHive support (existing `CustomerSupportEscalationMailer`) | Email (existing) | No (internal) | On (existing) | Existing: one escalation per conversation |
| Flagged read alert | Path trick / secret removed during a deep run | CapHive super users (existing `SupportAssistantReadFlaggedNotifier`, bell) | In-app | No | On (existing) | Existing |

- **Investors:** nothing is sent; deep answers are read-only and GP-only.
- **Internal users:** no new email; the ready badge is the only new signal. Deep runs needing review (`needs_review`) are visible on the activity screen, not alerted (revisit after the gold set).

### Cost and limits per firm

**Keys:** the Support Assistant uses `EntitySetting` keys through `LlmService.ruby_llm_chat` (`openai_api_key`, `anthropic_api_key`, `gemini_api_key`, `openrouter_api_key`), which falls back to CapHive's credentials when a firm key is blank. The slow brain only ever picks a model whose provider key is present on the firm (D35), so the fallback is never reached. OpenRouter is not in the slow-brain ranking.

**Estimate per deep run on Claude Opus 5.5** ($4 / M input, $20 / M output, cache reads $0.20 / M; the claude-api skill's model table, cached 2026-11-03):

- ~25 model requests (pack + checklist save ~5–8 versus the Support Assistant today).
- Input ≈ 25 × 30K = 750K tokens; with caching ~80% read from cache: 150K × $4/M = $0.60 + 600K × $0.20/M = $0.12.
- Output (incl. thinking) ≈ 15K × $20/M = $0.30.
- Evidence check ≈ 8K in / 1K out ≈ $0.05.
- **≈ $1.07 per deep run** (range $0.50–$1.50); quick profile ≈ $0.02 on Gemini 3.8 Flash. The live gold score records real costs from `LlmUsage` rows (`LlmService.record_usage`) — task 7.3.

**Limits (defaults in code, per-firm overrides by CapHive super admins):**

| Setting | Default | Ceiling | Counts |
|---|---|---|---|
| Deep answers a day, per user | 20 | 1–200 | Runs created today |
| Lookups per deep answer | 50 | 10–100 | Pack + checklist + model lookups |
| Support Assistant questions a day, per user | 50 | 1–500 | Window + WhatsApp + deep runs (shared) |
| Running deep answers per user | 1 | fixed | — |
| Quick profile lookups | 10 | fixed | — |
| Classifier calls | 1 per unsure question | fixed | Not counted |

- Worst case per user per day at defaults: 20 × ~$1.07 ≈ $21 on the firm's key.

### Gold question set

**Item format** (`config/jarvis/gold/items/G07.yml`):

| Field | Type | Example |
|---|---|---|
| `id` | G + number | G07 |
| `status` | `draft` / `ready` | ready |
| `source` | `ticket` / `escalation` / `synthetic` | synthetic |
| `ticket_ref` | opaque id, never a name | T-2026-118 |
| `question` | text (anonymised) | "Why is Kotak's Q3 management fee different from the others?" |
| `page` | optional `{type, record}` (scenario key) | `{type: CapitalCommitment, record: kotak_fund_ii}` |
| `expect.type` | A / B / C | C |
| `expect.playbook` | name or none | fee_looks_wrong |
| `expect.facts` | list of facts a right answer must contain (each scored 0/1/2) | "rate 2.25% from side letter" |
| `expect.must_not` | claims that would be wrong | "fund rate applies" |
| `expect.figures` | label → value the key figures must hold, verified | charged: ₹31,50,000.00 |
| `expect.tools` | lookups that must be made | recompute_account_entry |
| `scenario` | key into `JarvisGoldScenarios` (builders on `JarvisDemoSeed`) | kotak_side_letter_fee |
| `notes` | free text | — |

**Ticket CSV** (owner → `rake jarvis:gold:import FILE=…`): `ticket_ref, asked_on (YYYY-MM-DD), channel (email/chat/whatsapp/escalation), question, page_hint (optional), what_was_wrong (optional), resolution (the answer support gave), topic (optional)`. Anonymise before export where possible; the importer refuses rows with emails, phone numbers (10+ digits), PAN (`[A-Z]{5}\d{4}[A-Z]`), IFSC/account numbers, and names matching the source firm's investors/funds when `ENTITY_ID` is given (run by the owner on a box with that data; the CSV never enters the repo).

**Scoring:**

| Check | Points |
|---|---|
| Type matches `expect.type` | 1 |
| Playbook matches | 1 |
| Each `expect.facts` item (judge: 0 absent, 1 partial, 2 present) | 0–2 each |
| Each `expect.must_not` claim made | −2 each |
| Each `expect.figures` shown and verified | 1 each |
| Any unverified figure shown as verified | item fails outright |
| Required tools called | 1 if all |

- Item score normalised to 0–100; suite score = mean. Jarvis's typed path and the Support Assistant (`SupportAssistantTurnJob`) run the same items. **Phase 2b exit:** Jarvis ≥ Support Assistant + 10 points on ≥ 30 ready items, and zero items failed outright.

**Seed of 30 synthetic items** (status `ready` once their scenarios exist; replaced/added to by real tickets):

| # | Question | Type | Checklist | Must contain |
|---|---|---|---|---|
| G01 | Who is late on Call 4 for Fund II? | A | — | 7 investors, ₹4,20,00,000.00 outstanding |
| G02 | What has Kotak Family Office committed to Fund II? | A | — | ₹56,00,00,000.00 |
| G03 | How much did we collect on Call 3? | A | — | collected total from verified remittances |
| G04 | List Fund II's capital calls. | A | — | Calls 3–7 |
| G05 | What is Fund II's undrawn commitment? | A | — | Uncalled, says "undrawn = Uncalled" |
| G06 | Show Saffron Foods' revenue for the last four quarters. | A | — | 39.0 / 42.0 / 47.5 / 51.0 |
| G07 | Why is Kotak's Q3 management fee different from the others? | C | fee_looks_wrong | 2.25% side letter; on commitment; −₹25,890.41 adj; matches ledger |
| G08 | Why didn't Nair Trust get the Call 4 notice? | C | notice_not_received | no subscribed contact; what to do: add a contact |
| G09 | Why is Arora Holdings' Call 4 remittance still Pending? They paid. | C | remittance_status_or_amount | paid ₹85,00,000 recorded; not verified; verify step |
| G10 | Why was Mehta & Sons called ₹62,00,000 on Call 4? | C | remittance_status_or_amount | commitment × call % ; fees added |
| G11 | The Call 4 email to Iyer Ventures bounced — why? | C | notice_not_received | bounce event; mailbox full |
| G12 | Why did Bhavna Shah not get a notice for Call 5? | C | notice_not_received | call not approved |
| G13 | How is the management fee worked out for Fund II? | C | — | rate × committed × days ÷ 365; side letters override |
| G14 | Kotak's fee looks wrong this quarter. | C | fee_looks_wrong | same as G07 |
| G15 | Why is Anil Kulkarni's uncalled different from what he expects? | C | — | committed − called, from `explain_commitment_balance` |
| G16 | Why did Fund II's IRR drop between March and June? | C | — | uses `explain_ratio_change`; no IRR arithmetic by the model |
| G17 | Why doesn't Fund II's NAV per unit match last quarter? | C | — | units and NAV lookups; cites both |
| G18 | Why can't I approve Call 6? | C | — | record state (a step not finished), never access |
| G19 | Why can't Meera see Fund III? | C | — | fixed access reply only |
| G20 | Why is the distribution to Nair Trust net of ₹1,20,000? | C | — | gross vs net; withholding line |
| G21 | How do I reissue a call notice? | B | — | Remittances › Send Notification steps |
| G22 | How do I add a contact for an investor? | B | — | Stakeholder › Stakeholder Users steps |
| G23 | Where do I upload a side letter? | B | — | Side Letters screen path |
| G24 | How do I verify a remittance payment? | B | — | Verify button path |
| G25 | How to generate the call notice again for one investor? | B | — | regenerate steps |
| G26 | How do I change an investor's email for notices? | B | — | contact edit steps |
| G27 | How can I see which investors haven't signed? | B | — | e-sign status screen |
| G28 | Fund II की Call 4 में Kotak का fee अलग क्यों है? | C | fee_looks_wrong | as G07 |
| G29 | Compare call pace of Fund II with Fund I over the last year. | A | — | two funds' calls; no cause |
| G30 | Arora Holdings says their statement shows a different called amount from the call notice — which is right? | C | remittance_status_or_amount | both figures cited; verdict names the right one |

- Rules cover 27 of 30 by cues; G15, G29, G30 need the classifier or are A by default (G29 is A by intent).

### Cross-cutting concerns

#### Transactions and queries

- `JarvisDeepRun.start!`: user row lock (as `SupportAssistantLimits` callers), inside it: one-running `exists?`, today's `count`, Support Assistant count, create, Redis counter increment.
- Claim `queued → running` under `with_lock` (Support Assistant E2).
- Figures write: one `update_all` per cited read after checks; no long transaction around model calls.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Model error / refusal with no next model | Nobody (expected) | Logged; run `failed`, `failure: model_error` / `refused` | Failure card |
| Job crash | CapHive devs | `ExceptionNotifier` email | Run `failed: crashed`; sweep catches lost runs |
| Classifier error / timeout | Nobody | Logged; route `fallback` | Type A |
| Evidence check error | Nobody | Logged | `not_checked` |
| Path trick / secret in answer | CapHive super users | Existing flagged-read bell | Unchanged |

#### Performance

- Inline: route (rules ~1 ms; classifier ≤ 2 s only when unsure), guide search (Elasticsearch or DB fallback, as today), delivered mark. Background: deep run (≤ 300 s), timer, sweep.
- `account_entries`: `explain_account_entry` / `recompute_account_entry` load one entry by `(id, reporting_date)` with only the needed columns (CLAUDE.md `BREAKDOWN_COLUMNS` pattern); never a list.

**Query budget**

| Page / frame / job | Rows | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| POST `routes` (A/B) | 1 | ≤ 4 (session, user, entity setting, policy) | — | — |
| POST `routes` (C, run started) | 1 | ≤ 10 (+ lock, 2 counts, exists?, insert) | — | — |
| POST `tool_calls` `search_user_guides` | ≤ 8 passages | ≤ 3 (+ ES) | — | — |
| `JarvisDeepRunJob` (excluding MCP tools' own budgets) | — | ≤ 25 + 1 per lookup recorded | reads inserted one per call (append-only log, as today) | — |
| `JarvisContextPack` | ≤ 5 lookups | ≤ 5 × that tool's MCP budget | — | — |
| Panel ready badge (every GP page with the launcher) | — | 1 (`count` on `(user_id, status)`) | — | — |
| Ready answers list | ≤ 20 | ≤ 2 | `select` of list columns only | — |
| PATCH `delivered` | 1 | ≤ 3 | — | — |
| Admin › Entities › Jarvis tab | 1 | existing + 0 | — | — |
| `recompute_account_entry` | 1 entry | ≤ 4 | — | — |
| `explain_commitment_balance` | ≤ 200 remittances | ≤ 4 | grouped sums | no per-remittance query |
| `JarvisDeepRunSweepJob` | stuck runs | ≤ 2 + 1 per stuck run | — | — |

Each row gets a "runs at most N database queries" Cucumber step (E345, E352, E369, E381) on data with more than a handful of growing items.

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | Jarvis code in `app/packs/ai/jarvis/`; MCP tools in `app/packs/ai/mcp_server/`; Support Assistant changes limited to limits, read columns, window helper; no `package.yml` under `app/packs/ai` | Phase 0 | all |
| 2 | Thin controllers | `JarvisRoutesController`, `JarvisDeepRunsController` authorize, call one service, render | `JarvisToolCallsController` | ①② |
| 3 | Single responsibility | Router, classifier, limits, model, pack, playbook runner, call refs, parser, verifiers, delivery: one job each | Console services | ②–⑧ |
| 4 | Reuse before you add | `GenericChatAgent`, `FmCsChatProvider`, `SupportAssistantAnswerFilter`, `SupportAssistantRead`, `SupportAssistantLimits`, `McpToolBridge`, `GuideSearch`, `JarvisSpokenNumber`, `AiChatAnswerLayout`, `ai_chat/_answer`, `_grid_stats` | listed | all |
| 5 | Configuration as data | Router cues, checklists, model ranking in YAML; per-firm allowances default + override | `jarvis_tools.yml`, Phase 0 allowances | ②④⑤ |
| 6 | Explicit state machines | Deep run statuses in one place (`JarvisDeepRun::TRANSITIONS`), drawn above | Support Assistant turn statuses | ④ |
| 7 | Append-only audit records | `SupportAssistantRead` stays append-only; deep runs never revert; retries are new runs | `SupportAssistantRead` | ④⑥ |
| 8 | Background work | Model work in jobs, no retries (double-billing), sweep scheduled in `config/schedule.rb` | `SupportAssistantTurnJob`, housekeeping sweep | ④ |
| 9 | Notifications | No new notifier; badge via Turbo | — | ⑧ |
| 10 | UI | Turbo streams, Stimulus (`jarvis_controller`), server partials, theme classes; no new CSS beyond the lit-point state | Support Assistant answer partial | ①⑧ |
| 11 | Queries and data | Indexed counts, `exists?`, no `account_entries` lists, cited values only | CLAUDE.md rules | ④⑥⑦ |
| 12 | AI | All model calls through `LlmService` with the firm's provider; prompts in the provider; parsing in `JarvisDeepAnswer`; outputs validated (figures, verdicts) | Support Assistant | ②⑥⑦ |
| 13 | Rollout | Front door default `support_assistant`; demo firm first; per firm | Phase 0 `enable_jarvis` | ① |
| 14 | YAGNI / DRY | No new engine, no vector store, no rules language, no briefings system | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `authorize` in `JarvisRoutesController#create`, `JarvisDeepRunsController#index/#show/#delivered`; runs loaded via `policy_scope(JarvisDeepRun)` (own runs; admins via console activity scope) | `JarvisDeepRunPolicy`, `JarvisSessionPolicy` | X326, X327 |
| 2 | Tenant isolation | Runs scoped `entity_id` + `user_id`; pack/checklist lookups only via `McpToolBridge` as `run.user`; gold scorer refuses non-demo entities | ④⑤⑨ | X327, X318, X303 |
| 3 | Mass assignment | Routes permit `text, turn_seq, page_*`; delivered takes nothing; admin tab permits the six new settings for super admins only; never `entity_id`, status, type | ①④ | X305, X330 |
| 4 | No code from data | Tool dispatch by allowlisted name; playbook tools validated against the user's registry; `provider_class` from a constant, never params; call refs matched by regex `\Ac\d{1,2}\z` | ③⑤⑥ | X317, X321 |
| 5 | Injection | No SQL from text; `sanitize_sql_like` in guide DB fallback (existing); Ransack via ontology only | ③⑥ | Phase 0 X11 |
| 6 | Background jobs | Job takes `run_id`, reloads via `JarvisDeepRun.find`, re-checks policy + front door before the model call (X10 pattern) | ④ | X312 |
| 7 | Files and documents | Document text read by tools is data; no files served | ⑥ | X320 |
| 8 | AI / LLM | Code only in the slow brain; Gemini receives only the filtered Spoken; pack fenced as data; no write tools (template fix tool excluded from the Jarvis provider); figures and verdicts validated; firm's provider and key only; R7 below | ⑥⑦⑧ | X320, X323, E366 |
| 9 | Webhooks, tokens, links | Phase 0 token unchanged; guide links are app paths built by `GuideSearch` | ③ | E327 |
| 10 | Rate limiting and cost | Per-firm deep cap, shared question cap, one running, lookups per run; route endpoint behind the session's per-minute limit | `JarvisDeepLimits` | E330–E336 |
| 11 | Audit and logging | Every read in `SupportAssistantRead` with call ref; run record; admin setting changes audited (`EntitySetting` is `Trackable`); no question text in logs | ④⑥ | H310, E379 |
| 12 | Verification | Brakeman + bundler-audit clean; `features/security/jarvis_slow_brain_isolation.feature` | — | all X rows there |
| 13 | Stored paths and merge fields | N/A — call refs and section names are matched, never `send` | ⑦ | X321 |
| 14 | File names from data | N/A — no files | — | — |
| 15 | Hosts and URLs | Guide and record links from route helpers / `GuideSearch`; outside links stay non-clickable (filter) | ③⑦ | E327 |
| 16 | Enforce at the endpoint | Dig deeper hidden and refused by the same `JarvisDeepLimits`/policy at `routes`; admin tab refused for non-super admins at the action | ①④ | X326, X330 |
| 17 | Impersonation | "Login as" refused at session (Phase 0) and at `start!` (`AiSelfGpUser`) | ④ | X328 |
| 18 | Second person on money | N/A — read-only, no money changes | — | — |
| 19 | Verification flags | N/A — "verified" on a key figure is computed server-side, never accepted from a request | ⑦ | X322 |
| 20 | Security events | N/A — no access, role or credential change; front door changes are audited on `EntitySetting` (they widen no data access) | — | — |
| 21 | PII and secrets | `question`, `spoken_text`, `key_points`, `key_figures`, `figures` hold names/amounts → `DevPiiScrubber`; retention job deletes runs past the firm's retention days; firm secrets removed by the filter (unchanged) | ④⑥ | E379 |
| 22 | Emails that carry access | N/A — no new email; escalation email unchanged | — | — |
| 23 | Front end | Cards via ERB escaping; the script in a data attribute and spoken via `textContent`/`speechSynthesis`; markdown rendered by the existing sanitising helper; no outside images | ①⑧ | X331 |
| 24 | Inbound and switch-on | Front door default `support_assistant`; post-deploy confirms no production firm switched without product's decision | Post-deploy | — |

### Worked examples

All H/E/X rows live in [business-rules.md](business-rules.md): **H301–H323, E301–E381, X301–X331** (six groups). Each card links to its section.

### Testing

- Cucumber only. New features under `features/ai/jarvis/` (`jarvis_gold_set`, `jarvis_routing`, `jarvis_guide_search`, `jarvis_deep_run`, `jarvis_deep_limits`, `jarvis_context_pack`, `jarvis_playbooks`, `jarvis_deep_answer`, `jarvis_deep_panel` @javascript, `jarvis_typed_mode`, `jarvis_front_door`), `features/ai/mcp_server/mcp_rebuild_tools.feature`, and `features/security/jarvis_slow_brain_isolation.feature`; `features/ai/mcp_server/mcp_ontology.feature` re-run for the two new tools.
- LLMs are always mocked: RubyLLM stubbed per provider with canned tool-call scripts and drafts (`jarvis_slow_brain_steps.rb`), Gemini via Phase 0's WebMock token stub and fake Live client (extended with `readVerbatim`). The real job path is run once on dev (`perform_now`) before hand-over (memory note: verify the real job path).
- Traceability: every scenario has `# <ID> — …` above it; code comments name the IDs they implement. Phase 0 and console features stay green; Support Assistant features (`features/ai/support_assistant/`) stay green.

### Risks and open questions

- **R7 (carried, sharper) — injection now meets code access.** Record text (notes, document names, investor names) reaches a model that can read code. → Read-only tools only (template fix tool excluded), path guard, filter on everything, pack fenced as data, Gemini sees only Spoken. Worst case: a wrong explanation, flagged by the evidence check.
- **R20 — plain-language logic leaks.** The filter can't stop a reworded explanation of sensitive logic. → The code copy excludes security/sign-in code (Support Assistant card ⑥); answers go only to the firm's own GP users.
- **R21 — router misroutes.** A "why" routed A gets a shallow answer. → Facts-only rule always on; "dig into this"; gold set measures routing; cues are data.
- **R22 — Opus 5.5 request shape through RubyLLM.** `effort`, adaptive thinking, no `temperature`, refusal handling, caching. → Task 3.2 verifies the request body under WebMock and one real call on dev; thin `with_params` patch if needed.
- **R23 — verbatim reading.** Gemini may still paraphrase. → Output transcript checked against the script; flagged on the activity screen; Play fallback.
- **R24 — cost.** ~$1 per run on the firm's key. → Per-firm caps; costs measured by the live score; Sonnet 5.5 as a cheaper pin if quality holds.
- **R25 — spoken in shared rooms.** → Speak answers off = screen only; revisit a "screen-first" default after first firm feedback.
- **R26 — gold set depends on tickets.** → 30 synthetic items let the build start; exit test requires real tickets.
- **R27 — archive order.** This change adds a new capability only; `ai/jarvis-voice` and `ai/support-assistant` deltas are untouched, so archive order doesn't matter.
- No open question blocks the build; see the next two sections.

### Inputs needed from the owner

| Input | Format | Needed by | Used for |
|---|---|---|---|
| 40–60 real support tickets (last 3 months), "why" and "how" | Ticket CSV above, anonymised; or `ENTITY_ID` + raw export run on a box with that data | Before phase 7 exit (the build starts on the synthetic seed) | Gold set |
| The Support Assistant topic counts | Output of `rake jarvis:support_topics DAYS=90` on production (counts only) | Before phase 4 | Confirm the three checklists |
| Anthropic key on the staging demo firm | Entity Settings | Phase 3 live check | Opus 5.5 run, cost measurement |
| Which firm goes to "Both" first | Name | Post-deploy | Rollout |

### Decisions the owner may want to revisit

| # | Decision | Alternative |
|---|---|---|
| D35 | Claude Opus 5.5 first; user's model picker ignored for deep runs | Honour the picker; or Fable 5.2 for top firms |
| D36 | 20 deep answers / user / day, shared with the 50 questions | Firm-wide pool; separate counts |
| D37 | 30 s quick-dig mark | 20 s or 45 s after timing data |
| D44 | Evidence check on every run | Only when a checklist ran; or off for quick profile |
| D45 | Spoken via Gemini read-only turn | Browser speech always (consistent, robotic) |
| D49 | 2,000-character text box | Keep 500 for voice sessions |
| D51 | The three checklists | Swap after topic counts |
| — | Admins can read colleagues' deep runs via the activity screen (console D21) | Own only |
| — | No alert for `needs_review` runs | Daily digest to CapHive support |

### Later, gated on the gold set

- Promote verified deep answers into user-guide FAQs and a cache keyed by code version (§7.6 rank 6).
- Code knowledge graph from runtime introspection, built in `SupportAssistantCodeCopy.build!` (§7.6 last row).
- Explain by comparison with a typical record (§7.3 #5).
- More checklists and rebuild tools as the gold set shows gaps.
- Ready answers as event briefings (Phase 3, §4.1); precomputed whys.
- Removing the Support Assistant window once every firm is on "Jarvis".

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| jarvis-sb-models | all | `bundle exec rake irm:ruby_llm:refresh_models`, then restart web and Sidekiq | Claude Opus 5.5 / Sonnet 5.5 / Haiku 5.5 newer than the bundled model list | `RubyLLM.models.find("claude-opus-5-5")` works in a console |
| jarvis-sb-restart | all | Restart web and Sidekiq after deploy | New config files and classes in `app/packs/ai/jarvis` | Deep run starts on the demo firm |
| jarvis-sb-schedule | all | Confirm `JarvisDeepRunSweepJob` in the Sidekiq schedule | Lost runs are failed | Listed in the scheduler |
| jarvis-sb-seed | staging_in | `bundle exec rake jarvis:seed_demo` then `bundle exec rake jarvis:gold:scenarios` | Gold scenarios on the demo firm | "30 scenarios ready" |
| jarvis-sb-baseline | staging_in | `bundle exec rake jarvis:gold:score ENGINE=both MODE=live` | Baseline and Phase 2b exit test | Summary shared with product |
| jarvis-sb-both | staging_in | Admin › Entities › Demo Capital › Jarvis › Front door: Both | Demo and QA | Deep card on the demo firm |
| jarvis-sb-qa | staging_in | Run `openspec/changes/add-jarvis-slow-brain/qa-checklist.md` | Manual sign-off | Sign-off filled |
| jarvis-sb-topics | production_in, production_us | `bundle exec rake jarvis:support_topics DAYS=90` (counts only) | Confirm checklists (D51) | Counts sent to product |
| jarvis-sb-prod-off | production_in, production_us | Confirm every firm's front door is `support_assistant` unless product decided | Nothing switches on at release | Confirmed |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ⑦ (the figure and evidence rules), then ④ (limits and model), then ⑥ (engine reuse). |
| Is anything switched on in production? | No. |
| What decides Phase 2b is done? | Gold score ≥ Support Assistant + 10 on ≥ 30 ready items with zero outright failures. |

## Decided by the owner (2026-12-18)
- **No production tickets.** The gold set will not come from real tickets. It is built from three sources instead, all on the demo firm:
  1. the 30 synthetic items (G01–G30), kept;
  2. about 20 more written from the Support Assistant's own skills and the user-guide FAQs (the questions those documents already answer, rephrased the way a GP would say them);
  3. questions the CapHive team asks while testing on staging, promoted to items when a reviewer marks them.
  `rake jarvis:gold:import` stays for later, but nothing in this change depends on it. **Why:** there is no ticket export from production, and the dev copy of production data is off limits. **Effect:** the gold set proves the slow brain beats the Support Assistant on the questions we wrote, not on real ones. Tune it on real usage once firms are on "Both".
- **Gemini, not Claude, on staging, and by default.** The deep-answer model is Gemini, using the firm's own Gemini key. That is the key Jarvis voice already needs, so no second key is required. `JarvisSlowBrainModel.for(entity)` prefers the strongest Gemini text model listed in configuration (`config/jarvis_models.yml`: deep model, then fast model for the router); a firm pin can still pick another provider whose key the firm has. No model id is hard-coded in Ruby. The Anthropic-specific settings in D35 (adaptive thinking, effort, refusal retry) apply only if a firm pins a Claude model. **Why:** the owner runs Gemini on staging; one key per firm is simpler to set up and to bill. Before the build, check the Gemini model list with the firm's key (the Live probe on 2026-12-18 listed Gemini 3.x/4 models) and put the ids in the YAML.
- **A deep dive is shown, approved, followed and cancellable** (owner, 2026-12-18; replaces "the slow brain starts without asking" in §7.6 and D-routing for type C):
  1. **Visible offer.** When a question routes to C, Jarvis gives the facts it has, then offers: "Shall I dig deeper? It takes about a minute." The panel shows a "Deep dive" card with the question, what it will look at (data, user guides, code), the expected time, and Dig deeper / Not now buttons.
  2. **Approval.** Nothing starts until the user clicks Dig deeper or says yes. Approval is a server-side record on the session (offer id, question, user); a spoken "yes" is relayed as a tool call `approve_deep_dive(offer_id)` and checked against the open offer, so a stray "yes" with no open offer does nothing. Offers expire after 2 minutes. Read-only work, so a spoken yes is enough (no passkey).
  3. **Progress.** While it runs, the card shows a progress bar and live steps from the server ("Reading Call 4's remittances", "Checking the allocation rules", "Reading the code for notices"), streamed over the session's channel. Steps come from the run's actual tool calls, not from model text. Elapsed time is shown, and the 30-second quick-dig mark is a visible step.
  4. **Cancel.** A Cancel button on the card, and "stop" or "cancel" by voice (the same relay as approval), stop the run: the job checks a cancel flag between steps and the model call is aborted. The card says "Cancelled — nothing was saved". A cancelled run counts against the daily limit only if a model call had already started (it cost money on the firm's key).
  Add H/E/X rows and Cucumber scenarios for: offer shown; approved by click; approved by voice; stray yes with no offer; offer expired; progress steps match tool calls; cancel by click; cancel by voice; cancel before and after the first model call (limit counted or not).

## Changed during the build

Phases 2 and 3 (the first two bullets restate the owner's decisions above; the rest are what the build changed).

- **Flash for deep dives too (owner, 2026-12-19).** `deep_ranking` now starts with `gemini-3.8-flash`, then `gemini-4-carbon`, `claude-opus-5-5`, `gpt-5.5`. Why: fast and cheap on the firm's own key while deep answers are new. The firm switches it itself: Settings › Jarvis house rules has "Model for deep answers" (company admins; only models the firm has a key for), stored as the same pin (`entity_settings.jarvis_slow_brain_model`) CapHive's Admin › Entities sets; saved with the rules in one transaction, and a model without a key refuses both (H122, X133 in add-jarvis-console). The next bullet's Carbon-first order is superseded.
- **Phase 1 is complete** (gold set G01–G50, scorer, importer, migrations on dev 3306); ticked in tasks.md.
- **Deep model is Gemini first** (`config/jarvis_models.yml`: `gemini-4-carbon`, then `claude-opus-5-5`, then `gpt-5.5`; fast: `gemini-3.8-flash`, `claude-haiku-5-5`, `gpt-5.4-mini`). So H308 reads "Demo Capital (Gemini + Anthropic) runs on `gemini-4-carbon`"; the Claude request body proof (task 3.2, H330) is for a firm that *pins* Claude. Body captured under WebMock: `{"thinking":{"type":"adaptive",...},"output_config":{"effort":"high"}}`, no `temperature`; RubyLLM 2.2.3 sends effort and adaptive thinking itself, so **no `LlmService` passthrough was added**. `tool_choice: none` at the limit is the existing engine's `answer_now!` (no tools offered), proved by E340.
- **A why question offers, it does not start** (owner decision). `JarvisRoutesController` records the route and makes a `JarvisDeepOffer`; the run is created by `JarvisDeepOffer#approve!` (Dig deeper click, spoken `approve_deep_dive`, or the Dig deeper button on an answer which is itself the yes). Therefore E320 (`deep_answer` tool) *offers* the dive, and E321 is the only path that creates a run straight from the route. New tables/columns: `jarvis_deep_offers`; `jarvis_deep_runs.steps/cancel_requested/long_announced/model_started_at`.
- **Cancel counts only if a model call started.** `model_started_at` is written in `JarvisSlowBrainProvider#chat_ready`, just before the model is asked; a run cancelled earlier is handed back to the day's counts (`SupportAssistantLimits.uncount_question`; `JarvisDeepRun.counted_today`). Cancel is read between steps (tool calls) and, outside tests, by a 1-second watcher thread around the model call.
- **Refusal retry (E332):** `JarvisSlowBrainModel.next_after` takes the first *other* model of the ranking the firm has a key for (it used to take only later ones, which left a pinned Claude with no retry on Gemini).
- **E345 query budget is 16 SELECTs, not 10.** Six are the sign-in, the session and the firm's own settings that every request runs; the rest are this change's (support agent, active run, today's count, the shared question count). The code now loads the support agent once per route.
- **The Deep dive card landed in phase 3, not phase 5** (`jarvis/_deep_dive_card`, `JarvisDeepBroadcast`, Turbo stream on `[user, :jarvis]`), because the offer, progress and Cancel are the owner's own requirement. Phase 5 still owes the answer card, tiles, Ready answers, badge and spoken delivery; the progress card reuses `FmCsChatProvider#progress_label`.
- **H311** uses `list_funds` ("Looking up funds"): `list_side_letters` is not on the user's tool list unless the firm has side letters, so the engine labels it "Working on your question".
- **The guide card** shows a one-paragraph passage as a paragraph, and numbered steps as a list. The top passage for "reissue call notice" is today the Call Notice Agent guide introduction; ranking is the Support Assistant's `SearchUserGuidesTool` and unchanged. A real "reissue" FAQ in docs/user_guides would give numbered steps.
- **Question limit** is 2,000 characters (`SupportAssistantLimits::MAX_QUESTION_LENGTH`); the console's panel scenario was updated.
- **Not done in this pass:** task 3.8 (real Anthropic/Gemini call on dev with the firm key) is a developer task and was not run; no generation call was made by the build.

Phase 4 (context pack, checklists, rebuilt figures).

- **Task 4.1 is open.** It needs `rake jarvis:support_topics` counts from production, from the owner. The three checklists (`notice_not_received`, `remittance_status_or_amount`, `fee_looks_wrong`) are the design's defaults (D51) until then.
- **The pack and the checklist sit in the model's context, not in a separate message.** `JarvisSlowBrainProvider#build_context` appends the fenced "Already read for you" block and the checklist block to the CONTEXT of the system message. The engine builds the chat from one system prompt and then asks the question, so a separate "already read" user message would have meant touching `GenericChatAgent`; the context is the existing seam and the content, fence and 16 KB cap are as designed (D38). Markers are `<<<READ [cN] tool` and `READ>>>`; the markers are removed from the data so it cannot close its own fence (X320).
- **Checklist cues stay in `jarvis_router.yml`.** `jarvis_playbooks.yml` holds the label, record, steps and verdicts only; the router already holds the cues and record types (phase 2), and two copies would drift. A boot check (`config/initializers/jarvis_playbooks.rb`, `JarvisPlaybook.validate!`) fails if the router names a checklist the file lacks, a step names an unknown tool or argument, or a template reads an attribute `JarvisPlaybookRecord::ATTRIBUTES` does not list.
- **Step tools as built.** `list_email_bounce_events` does not exist; the notice checklist uses `list_email_bounces` for the last 60 days (it takes no investor filter, so the model reads the window). `list_side_letters` has no investor filter either, so the fee checklist reads up to 100 and the model picks the investor's. `fee_looks_wrong` finds its entry as the commitment's newest non-cumulative entry whose name contains "fee" (two columns of one row); with none, the two entry steps are skipped and listed.
- **A record the checklist needs** comes from the page, from one record a fast lookup of this turn returned (exactly one row, read from the session's result cache), or, for the notice checklist, from a resolved investor plus the call on the page. Two matches means no checklist (E350).
- **The verdict check is minimal in phase 4.** `JarvisPlaybookVerdict` reads one `**Verdict:** words [cN]` line, keeps it only if it is on the list and cites one of the checklist's own reads, otherwise writes "Can't tell" and `needs_review` on the run (X321). Phase 5's `JarvisDeepAnswer` still parses the rest and the card shows it.
- **Reads count against the allowance.** `max_tool_iterations` is the firm's lookups per answer less the pack's and the checklist's reads (E353).
- **Rebuild tool.** `recompute_account_entry` reuses `AccountEntryExplanation` (the entry page's reading of the stored breakdown) through `AccountEntryRebuild`: a sum of terms (a term that is `rate * base * days / 365` is multiplied out from its recorded factors) or a product; anything else answers "can't rebuild this entry". Amounts print in the ledger's money format, so the worked examples read `₹3,150,000.00` where the business rules print `₹31,50,000.00`. The rate prints as recorded (`0.0225`), not `2.25%`. `explain_commitment_balance` sums called and verified-collected in SQL and lists at most 50 remittances.
- `JarvisCallRefs` gained `record`/`read` for reads Rails makes itself; `ScriptedLlm` accepts a lambda as the answer (a verdict must name a call reference only known once the lookups ran). `lookup_topics.yml` lists both tools so the Support Assistant opens them with their topics.


Phase 5 checks and phase 6 admin/retention (partial pass).

- **Checks built (5.1-5.3):** `JarvisDeepAnswer`, `JarvisFigureVerifier`, `JarvisEvidenceCheck`, `JarvisSpokenCheck`, orchestrated by `JarvisDeepChecks`, called from `JarvisDeepRunJob#finish` right after the read-log attach (results are still in Redis). Stored on the run: `spoken_text`, `key_points` (state supported / could_not_check / not_checked), `key_figures` (state, ref, source_label). Cited values go to `support_assistant_reads.figures` once. A failing check never fails the run. Scenarios: `jarvis_deep_answer.feature` (16, H316-H317, E357-E366, X322, X324).
- **Delivery built (5.4-5.7):** `JarvisDeepDelivery` (live vs ready, card/badge html, ready list), `jarvis/_deep_card` (tiles = `NumberStatsComponent` as in `security_events/_grid_stats`; answer layout = `ai_chat/_answer` classes; only the *supported* points head the card, the rest sit under "Could not check"; call marks `[c5]` are stripped from "Full answer"), `jarvis/_ready_answers`, `jarvis/_ready_count` (one badge partial drawn on the launcher and the Ready answers button, replaced everywhere by a Turbo stream with `targets: ".jv-ready-count"`), `JarvisDeepRunsController#index/#show/#delivered` (`PATCH delivered` is idempotent and returns the new count). `JarvisDeepBroadcast.html_for` now draws the card for a run that finished by the 30 s mark or failed, and the short "Your answer is ready" line (+ Open answer) for one that finished later; the badge broadcast happens there.
- **Delivery deviations:** (1) *Lit points follow the share of the script spoken*, not "sentence n lights point n": the Spoken text is at most 3 sentences but a card has up to 4 points, so point `ceil(fraction x points)` is lit as the transcript grows (1 -> 4 in order, recorded in `data-jarvis-lit-seen`); only supported points light, an unsupported one never does (E365). ▶ Play lights them from `SpeechSynthesisUtterance.onboundary` the same way. (2) *The read-back comparison is a normalised word match in the browser* (`data-jarvis-read-match` true/false on the card), not the console figure check, and nothing is shown to the user on a mismatch yet. (3) *A failed run is "live" too*: the card (with "Pass to CapHive support", a mailto like the guide card's) is shown and the failure line read when the panel is open; it stays under Ready answers when it was not. (4) *The launcher badge counts all unopened ready runs* (not capped at 20); the list shows the newest 20 of the last 7 days (E369 = 18 when 7 of 25 are older, 20 when all are recent). (5) *X323 and X331 live in `features/security/jarvis_slow_brain_delivery_isolation.feature`*, not `jarvis_slow_brain_isolation.feature`: they need `@javascript`, and a scenario cannot carry it beside that file's feature-level `@rack_test`. X331: the answer filter already removes the tag from the saved answer; the scenario also hands the card the raw text to prove ERB escapes it. (6) Session start does not yet say "N answers ready" in the instruction context (D46): `jarvis_instruction.md.erb` belongs to the briefing lane; it needs `JarvisDeepRun.ready_count_for(user)`. (7) The fake Live client's `readVerbatim` reads the script back in 4-word pieces with audio so the lit points can be tested; the real client's wrapper sentence ("Read the following aloud exactly...") is only in `gemini_live_client.js`.
- **Admin (6.1):** the six settings are fields on the existing nested Entity settings form (next to the Phase 0 allowances), not a separate tab; hints and tooltips give default and ceiling; the voice switch is `.ios-toggle`. `Admin::EntitiesController` refuses non-super changes (X330, message "Only super admins can change Jarvis settings."). A blank model select is stored as nil. Scenarios: `jarvis_front_door.feature` (H323, X329 plus a hints scenario), X330 in the security feature.
- **Retention (6.4):** `JarvisRetentionJob` purges deep runs and offers by the firm's retention; `DevPiiScrubber` covers `jarvis_deep_runs`, `jarvis_deep_offers`, `support_assistant_reads.figures`. E379 is in `jarvis_deep_run.feature`. Not yet verified on dev with a real 91-day-old row, and admin screenshots (6.6) not taken.

Phase 6 (typed mode and the front door, wave 2).

- **"Earlier conversations" opens the Support Assistant's own window**, not a new list page: with front door `jarvis` the window stays mounted on the page (its transcripts and PDFs keep working, E378) but its launchers (the S key, the "+" menu entry, the "Need help?" bubble) are not offered. `SupportAssistantWindowHelper#jarvis_front_door?` is true only when the firm's door is `jarvis` and the user passes `JarvisSessionPolicy#new?`, so a user Jarvis refuses keeps the window as their assistant.
- **Typed mode with voice on is today's panel** (Start opens the session and the microphone), with the text box focused. Only voice off is a different path: `JarvisSessionPolicy#typed_only?`, a session with no Gemini key, no token and no client (`JarvisSessionsController#render_typed_only`), `jarvis_controller.js#startTyped/askWithoutVoice`.
- **Quick profile** (voice off, type A/B): `JarvisRoutesController#quick_run` starts a `profile: :quick` run (no checklist); `JarvisSlowBrainProvider#tools` drops the four code tools; `JarvisDeepRunJob::QUICK_TIMEOUT` is 60 s; lookups are capped at 10 as before. The answer arrives as the existing deep answer card. A guide card for a typed B question is not drawn (the answer card carries the guide's content); open for the owner.
- **E377 sits in `jarvis_front_door.feature`**, not `jarvis_typed_mode.feature` (it needs the voice firm's sign-in).
- **D46**: `JarvisInstruction` passes `ready_count` (0 unless the door is both/jarvis) and the template says "N answers ready" only when N > 0.
- **`list_deleted_documents` under "This page"**: fund, capital call and investor pages were already limited by their own `fund_id` / `capital_call_id` / `investor_id`; `JarvisPageScope` gained rule 5, `owner_type` + `owner_id`, for any other record page (a remittance, a commitment). A folder is not a page record type (`McpRecordLookup::TYPES`), so a folder page carries no scope; not changed.

### Whole-change checks (phase 7, wave 3)

- **Coverage (7.1):** all 157 business-rules rows (H301–H330 incl. the 2026-12-18 additions H324–H330, E301–E393, X301–X334) have exactly one `# <ID> —` comment across the change's feature files (the two browser files `jarvis_deep_card.feature` and `jarvis_front_door_panel.feature` count); no comment lacks a row. Where one rule has a second scenario, the second comment reads "(same rule as the scenario above)" so the ID appears once. E356 got its own scenario in `mcp_rebuild_tools.feature` (the new step "the ontology includes … and …" plus the existing filter/sort drift steps, which walk every ontology file, rebuild tools included).
- **Gold set is 50 items (G01–G50), not 30** (see Phase 1 above); the offline score therefore reads "Jarvis 50 items · Support Assistant 50 items". `rake jarvis:gold:score ENGINE=both MODE=offline`: Jarvis mean 100.0, every item routed as expected (A/B/C and the three checklists), no `unverified_as_verified`; Support Assistant rows are `n/a: no draft` in offline mode by design.
- **Security checklist (7.4):** each of the 24 rows was read against the code. Spot-checked in code: `authorize`/`policy_scope` in the routes, deep-run, offer controllers; `constantize` only on constant lists; `text` is in `filter_parameters` (`/\Atext\z/`); admin settings refused for non-super admins; the stage/front-door settings sit behind the super-admin block. Brakeman over the whole app, compared with the files this change touched, reports one new line of the same class as its existing ones: `DevPiiScrubber` `:blank_text` (`UPDATE … WHERE id IN (#{ids.join(',')})`, table and column from a frozen constant, ids integers). The other `DevPiiScrubber` and `JarvisTurnsController#cards_for` findings predate this change. bundler-audit was not re-run (no Gemfile change).
