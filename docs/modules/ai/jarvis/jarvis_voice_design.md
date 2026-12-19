# Jarvis — voice-first assistant for GP users (design note)

- **Date:** 2026-12-17
- **Status:** Design note. Phase 0 (`add-jarvis-voice-spike`), Phase 1 (`add-jarvis-console`), Phase 2b (`add-jarvis-slow-brain`) and Phase 3 (`add-jarvis-wow`) are built; later phases each need their own change.
- **Audience:** GP staff only. LP portal is out of scope.
- **Demo targets:** stage demos and one-to-one demos at a laptop, from the same build.
- **Mocks:** design canvas "Jarvis for CapHive — voice concept" (screens 0–5 + Demo moments). The mocks show the concept, not the look: the build **reuses the app's styles** and extends them only where the app has no equivalent (talk button states, live captions, speaking indicator). Decided 2026-12-17.
- **Related:** [../roadmap/ai_coworkers_gap_analysis.md](../roadmap/ai_coworkers_gap_analysis.md) (gaps G1–G4, G6 used below) · [../support_assistant.md](../support_assistant.md) · [../mcp_server/](../mcp_server/)

---

## TL;DR

- Jarvis is **voice in, voice + screen out**. No chat box. You speak; it speaks the answer and draws the figures on screen.
- **Gemini Live** does the listening and speaking (low latency, interruptible, multilingual).
- **CapHive does the knowing.** Every figure comes from the existing MCP tools, run in-process as the signed-in user through `McpToolBridge`, so Pundit, `McpGovernance` and the ontology checks apply exactly as they do for Claude.ai today.
- **The screen shows database numbers, never model-typed numbers.** Screen tools render rows a data tool already returned.
- **Thinking fast and slow (§7).** Jarvis replaces the Support Assistant as the single front door. CapHive routes each question by type: lookups and how-tos go to a fast brain (voice + data tools + user guides, 2–5 s); why / looks-wrong questions get facts at once while the Support Assistant's engine, now the slow brain (code + data + guides), offers to dig deeper, and starts only when the user says yes or clicks (shown on screen, with progress, cancellable; owner decision 2026-12-18). Its text is filtered before anything is shown or spoken, and it ends with a spoken summary plus highlighted key points and verified figures.
- Five capabilities from the gap analysis are mocked and planned: event briefings (G1), approval outbox (G2), standing orders (G3), house rules (G4), run audit (G6, called "5" in the mocks).

---

## 1. Why voice, and why Gemini Live

| Need | Why it matters for the demo and for daily use | What gives it to us |
|---|---|---|
| Answer starts within ~1–3 s | A pause longer than that feels broken when spoken | Gemini Live streams audio both ways over one websocket |
| Interrupt mid-sentence ("no — Fund III only") | This is what makes it feel human rather than like a phone menu | Gemini Live handles barge-in natively |
| Hindi and English in one session | Indian GPs switch languages; it's a strong live moment | Gemini's multilingual voice |
| Tool calls during a spoken turn | Every figure must come from CapHive, not the model | Live API function calling: the client receives the call and returns the result |
| Firm pays, firm controls | Same rule as every other assistant (Support Assistant decision 1) | `EntitySetting#gemini_api_key` |

**Why not route every question through the Support Assistant:** it answers in `SupportAssistantTurnJob`, with up to 50 lookups and 300 s per answer. That is right for chat, wrong for voice. Jarvis uses the same MCP tools directly for lookups and hands only the hard questions to the Support Assistant.

---

## 2. Architecture

```mermaid
flowchart LR
    subgraph Browser["Browser — jarvis Stimulus controller"]
        MIC["Mic → 16 kHz PCM<br/>(AudioWorklet)"]
        SPK["Speaker ← 24 kHz PCM"]
        SCR["Screen panel<br/>tables · KPIs · charts · highlights"]
    end

    subgraph Google["Gemini Live API"]
        GL["Live session<br/>voice + model"]
    end

    subgraph Rails["CapHive (Rails)"]
        SES["JarvisSessionsController#create<br/>gate + short-lived token"]
        TC["JarvisToolCallsController#create<br/>runs one tool call as the user"]
        BR["McpToolBridge → MCP tools<br/>Pundit · McpGovernance · ontology"]
        ST["Screen tools<br/>show_table · show_kpis · navigate_to …"]
        AUD["JarvisTurn<br/>run audit"]
        DEEP["deep_answer → SupportAssistantTurnJob<br/>(slow path)"]
    end

    MIC -- audio --> GL
    GL -- audio --> SPK
    SES -- "token + locked config" --> Browser
    GL -- "toolCall" --> Browser
    Browser -- "POST tool call" --> TC
    TC --> BR
    TC --> ST
    TC --> DEEP
    TC --> AUD
    TC -- "result for Gemini + screen payload" --> Browser
    Browser -- "toolResponse" --> GL
    ST -. screen payload .-> SCR
```

### 2.1 Session start — `JarvisSessionsController#create`

1. **Gate**, same switches as the Support Assistant: the CapHive permission (new `enable_jarvis`), the firm's AI client integration (`McpGovernance`), the user's role. "Login as" is refused.
2. **Build the locked config:**
   - System instruction: who the user is, the firm, today's date, the page they are on (record type + id, from `SupportAssistantPageRef`), house rules (G4, later phase), the rules below (§3).
   - Function declarations: `McpToolBridge.tools_for(user:, entity:)` already gives each tool's ontology-generated `name`, `description` and `parameters_schema`. Converted to Gemini's function-declaration shape, plus the screen tools.
3. **Create a short-lived Gemini token** with the firm's key and that config locked in, so the browser cannot change the tools or instructions. Return the token and the model name (from configuration, not hard-coded).

**Why a token, not a relay:** the browser talks to Gemini directly, so audio never passes through Puma and we need no long-lived socket server. Rails only sees tool calls, which are small JSON requests.

### 2.2 Tool calls — `JarvisToolCallsController#create`

- The browser forwards each `toolCall` from Gemini. Rails looks up the tool **by name in the set allowed for this user** (`McpToolRegistry.for(user)`), never by a class name from the request, and runs it via `McpToolBridge::Tool#execute`.
- The bridge's `recorder` hook writes one `JarvisTurn` tool row (tool, argument summary, outcome). Results are summaries; no full rows are stored (CLAUDE.md large-table rules).
- Response to the browser: `{ for_model: <text Gemini gets>, screen: <optional payload> }`. The browser sends `for_model` back to Gemini as the `toolResponse` and renders `screen`.

**Why tool calls go through Rails:** permission is checked next to the data, as the signed-in user, by code we already trust. A token leaked from the browser could talk to Gemini, but cannot read CapHive data.

### 2.3 Screen tools

| Tool | What it does | Why |
|---|---|---|
| `show_table(source_call_id, columns, title)` | Renders rows a previous data tool returned | Screen figures come from the database result, never from model text |
| `show_kpis(items)` | Up to 4 tiles; each value references a field of a previous result | Same |
| `show_chart(source_call_id, x, y, kind, title)` | Line, bar or stacked bar of rows a previous data tool returned. Rails builds the chart config itself from the cached rows and renders it with the app's Chart.js (as the KPI and deal screens do). No LLM writes chart code, unlike `ChartAgentService` | Asked for in the first real session ("plot nice graphs" of Honasa's KPIs; Jarvis could only offer a table). **Phase 1**; drawing in step with speech stays Phase 3 |
| `navigate_to(record_type, id)` | Turbo-visits the record page after a Pundit `show?` check | "Ghost driver" (Phase 3) |
| `highlight(selector_key)` | Glow ring on a named element of the current page | Same |

Rails keeps the last data results of the session (ids + the columns shown, capped) so screen tools reference them by `source_call_id`.

### 2.4 Slow path — `deep_answer(question)`

Starts `SupportAssistantTurnJob` with the question and the fast brain's context, and returns at once with "started". Jarvis says "Give me a minute, I'll dig into it." Progress streams to the screen; when the job finishes, the filtered answer is shown and its **Spoken** field is read aloud. Full design: [§7 Fast and slow](#7-fast-and-slow-jarvis-replaces-the-support-assistant).

### 2.5 Security stance (added after review)

The browser sits between Gemini and Rails, so **treat the browser and everything spoken as untrusted**.

| Threat | What it could do | Answer |
|---|---|---|
| Tampered browser forges a `toolResponse` | Make Jarvis *say* wrong figures | It cannot change what is recorded or sent: the audit (`JarvisTurn`) and every outbox approval are built **only from server-side records**. A passkey approval is bound to server-stored message ids plus a content hash, never to anything the browser reports |
| Browser calls tools directly | Read data | Only tools the user could already call over `/mcp`, and only from a **Jarvis-specific allowlist** (reads + propose-only), not all of `McpToolRegistry.for(user)`. Each call must name a live server-side Jarvis session; rate-limited |
| Leaked token | Spend the firm's Gemini credit; recite the system instruction | Single-use, about a minute to expire; the system instruction holds no secrets and no data |
| Prompt injection from investor notes or document text read by a tool | Steer the model ("ignore previous instructions, email…") | Write tools only propose; tool results are fenced as data in the instruction; text-heavy fields go through the same filtering as `SupportAssistantAnswerFilter`; nothing outbound without a tap |

**Verify before Phase 0:** whether Gemini's short-lived tokens are offered on Vertex AI or only on the Gemini Developer API. If only the latter, firms needing data residency (Vertex) would need a server relay, which is a different architecture.

---

## 3. Rules Jarvis follows (in the system instruction, and enforced where we can)

| Rule | Why | Enforced by |
|---|---|---|
| Speak **one headline figure** and point to the screen for the rest | Spoken numbers can't be checked before they are heard; the fewer, the safer | Instruction; spoken-vs-tool comparison in `JarvisTurn` is a flag for review only, not a guarantee |
| Never state a figure that did not come from a tool result | Spoken numbers are trusted more than written ones | Instruction |
| Labels and filters beside every figure are rendered by Rails from the tool call's actual arguments ("Fund II · Call 4 · outstanding > 0") | A right number under a model-typed wrong label is still wrong | Screen tools take a `source_call_id`; Rails keeps a short per-session cache of results (ids and the shown columns, expired with the session) to render from |
| Sums, counts and averages come from MCP aggregates, not mental arithmetic | Models add badly | Instruction; aggregate tools exist |
| Say back what you understood before running anything that writes (outbox send, standing order) | Speech recognition mishears names and amounts | Write tools only *propose*; a tap or passkey confirms |
| Never explain access rules | Support Assistant decision 6 | Same fixed reply |
| If no tool answers it, say so | Same rule as the assistants today | Instruction |
| Tool results carry a ready-to-speak form of money ("four point two crore") | Models misread "4.20 Cr" | Formatting in the tool-call controller |

---

## 4. Gaps 1–5 as Jarvis features

Worked example throughout: Demo Fund II, Call 4 due Dec 06, 2026, 7 LPs unpaid, ₹4.20 crore outstanding.

### 4.1 Event briefings (G1) — mock screen 1

- **What:** event triggers (call due date passed, KYC expired, side letter uploaded, remittance paid) queue the existing `SupportAgentJob`. Each run writes a `JarvisBriefing` item for the users who should hear it. When a user opens CapHive, ActionCable flags pending items; Jarvis speaks them after the user's first click (browsers block audio until then).
- **Why:** turns calendar-only agents into ones that react on time, and gives the "walk in and it briefs you" moment.
- **Example:** at 00:01 Call 4 passes its due date → chaser runs → 7 drafts. At 08:12 Nair Trust pays → its draft is withdrawn. Meera opens CapHive at 08:30, clicks once, and hears "Four things happened overnight… six overdue now, not seven."

### 4.2 Approval outbox (G2) — mock screen 2

- **What:** `AgentOutboxMessage` (recipient, subject, body, quoted figures, source record links, status). Investor-facing agents create pending messages instead of calling `deliver_later`. Jarvis reads them out on request. "Send five, hold Bluepeak" **proposes** the decision; a tap or Touch ID (WebAuthn passkey) approves it. Figures are re-read at approval time.
- **Why not voice match:** Gemini does not do speaker verification. A passkey tap is stronger and still looks futuristic. The mock's "voice match" badge becomes "Touch ID ✓".
- **Who approves:** a Pundit rule (maker = agent, checker = approver role).

### 4.3 Standing orders (G3) — mock screen 3 · voice set-up dropped (see §5)

- **What:** standing orders stay an ordinary form (`AssistantTask` + `AgentSchedule`); Jarvis speaks their results. Finally enqueue `AssistantReportJob` from the scheduler (today nothing enqueues it). Results arrive as briefings (4.1); any outgoing email goes to the outbox (4.2).
- **Why:** the model and job exist; only wiring is missing. Tools stay fixed per assistant type, so a spoken order can only ask what those tools answer.

### 4.4 House rules (G4) — mock screen 4 · voice edits dropped (see §5)

- **What:** a versioned per-firm record (signatory, cc, tone, amount format, words never to use, Jarvis's voice, languages). Added to every Jarvis session's system instruction and every agent prompt. Edited in an ordinary admin form; each change is a new version.
- **Why:** better drafts, fewer edits at review. No learned memory: everything that shapes output is readable and versioned.

### 4.5 Run audit (G6) — mock screen 5

- **What:** `JarvisTurn` per exchange: input transcript, output transcript, tools called with argument summaries and row counts, response time, approvals. "How do you know?" makes Jarvis call `explain_last_answer`, which renders this trail on screen.
- **Why:** trust. It is also the strongest demo moment for a finance audience.
- **Retention:** transcripts and summaries follow the `SupportAssistantRead` pattern (90 days). Raw audio is not stored by CapHive.

---

## 5. Phasing

| Phase | Scope | Rough size | Exit test |
|---|---|---|---|
| **0 · Spike** (`add-jarvis-voice-spike`) | Hold Space to talk on the dashboard; token endpoint; tool-call endpoint with the **full Jarvis read allowlist declared**; spoken answer + `show_table` with server-rendered labels; live captions; `JarvisTurn` with timings; behind `enable_jarvis`, off by default | ~1 week | A **scored question set** (about 30 questions) run on a seeded demo firm: right tool and arguments chosen; 20 real-style Indian investor names and crore/lakh amounts recognised; spoken headline figure matches the tool result; Hindi questions answered; time to first spoken word recorded. Token/Vertex question answered |
| **1 · Console** | Name resolution (`resolve_investor`, `resolve_fund`) as a first-class feature, `show_kpis`, **`show_chart`** (line / bar / stacked bar from a cached lookup: KPI trends, called vs paid by call, NAV over time; built by Rails, never by the model; one chart per answer, next to the table), run audit screen (G6, brought forward), house rules record (G4), interruptions, on-demand "what changed since yesterday" briefing, ready-to-speak money, text fallback for noisy rooms | 2–3 weeks | Demo script steps 1–4 on the demo firm |
| **2a · Outbox** (its own change) | `AgentOutboxMessage` across investor-facing agents, WebAuthn approval bound to server state | 4–5 weeks | "Send five, hold Bluepeak" end to end, nothing sent without a tap |
| **2b · Slow brain** (its own change) | §7.6: server routing by question type (A/B/C), `search_user_guides` as a fast tool, gold question set from real support tickets (first), context pack, 2–3 diagnostic playbooks, reproduce-don't-infer tools, evidence-bound claims, slow brain on the Support Assistant engine with the strongest text model, 30 s quick dig then briefing, progress on screen, Spoken (read verbatim) + Key points, key figures rendered from tool-call ids, typed mode replacing the Support Assistant chat window. Later, gated on the gold set: promoting answers to FAQs, code graph | ~5–6 weeks | Scored why/how question set (about 30) beats today's Support Assistant; no unverified figure shown as verified |
| **3 · Wow** | Event-triggered briefings (G1), charts that draw in step with speech (the Phase 1 chart, animated to the spoken words), "three slides for IC" by voice, stage kiosk mode; stretch: ghost navigation | ~3 weeks | Full 3-minute stage script |
| **1+ · Screen snapshots** (owner, 2026-12-18; build next, after the page pill) | Each turn keeps a snapshot of what Jarvis put on screen: the table's columns and rows (capped at about 50 rows and 64 KB a turn) and the chart's series, as they were at the time, not today's data. Jarvis activity shows them under each turn of the Conversation card. Stored on the turn's own row (jarvis_turns), so the nightly JarvisRetentionJob (21:30, in batches) deletes it with the turn and no snapshot can outlive it; a scenario proves an old turn's snapshot is gone after the job. Kept as long as the turn (the firm's Jarvis retention, 90 days by default), visible only to those who can see the turn (an admin for the firm, otherwise one's own), blanked by the dev PII scrubber. Chosen over re-running the lookup because a review must show what Jarvis actually showed, and a re-run as a colleague could show a different table. | ~1 day | Ask for a table and a chart, end the session, open the turn in Jarvis activity: the same table and chart |
| **4 · Later: conversations that last** (owner, 2026-12-18; build after Phase 3) | **(1) Stay connected across pages:** the panel and the Gemini session survive Turbo navigation, so clicking around the app no longer ends the conversation. The mic is still live only while Space is held; End / Esc still end everything. **(2) Resume after a reload:** a "Resume Jarvis" button for 2 minutes after a full reload, using Gemini's session-resumption handle and counting against the firm's reconnect allowance. **(3) "This" follows the page:** each new page's record becomes the new reference mid-session, sent to the model as an app note (as data, never an instruction). **(4) Reopen an earlier conversation:** from the panel's history and the Jarvis activity screen, "Continue" on one of the user's own conversations still within the firm's retention period. It opens a new Gemini session seeded with that conversation's questions and answers (text only, flattened as data). Old tables and charts come back from each turn's snapshot (below), shown as they were at the time; Jarvis looks the data up again only when asked a follow-up. The user's own conversations only, never a colleague's, even for admins who can read them. | ~1–1.5 weeks | Ask about a call on its page, open the fund page and say "and this one?", reload, then Resume. Next day, Continue yesterday's conversation and ask a follow-up that needs it |

Sizes are estimates. About two months gets a stage-ready demo on a seeded firm; production quality for real firms is more like **3–4 months**.

**Testing:** the tool-call endpoint gets a text-driven harness (a question in, tool calls and screen payload out) so Cucumber can cover it without audio. The scored question set from Phase 0 is re-run on every phase as a regression check.

**Decided 2026-12-17 (after review):**
- **Dropped:** standing orders *set by voice* (G3) and house-rule *edits by voice* (G4). Both work as ordinary forms; the house-rules record itself stays (Phase 1). Mock screens 3 and 4 show the voice flows only as ideas.
- **Dropped:** the "Jarvis" wake word. Hold Space / a button stays: no on-device model, no streaming silence.
- **Kept as a Phase 3 stretch:** ghost navigation (`navigate_to`, `highlight`), because it is one of the strongest stage moments.

**Decided 2026-12-18 (after the first real session, entity 157, 8 questions):**
- **Charting moves to Phase 1.** Asked for a KPI graph, Jarvis said it "cannot generate or plot visual graphs" and offered a table. `show_chart` (§2.3) joins `show_table` as a screen tool. It follows the same rule: the figures come from the cached lookup, and Rails draws the chart with the app's Chart.js. The system instruction stops saying charts are impossible once the tool exists.
- **Also for Phase 1, from the same session:**
  - **The figure check flags rounded figures.** "Approximately three hundred seventy-five crore" and "seven lakh fifty thousand rupees" were marked mismatches. The check must read spoken number words, crore and lakh, and treat "approximately" as rounding, before its result means anything.
  - **The first answer was slow** (first word after 12.7 s; later turns 0.7–5 s). Measure where the time goes: the 81-row commitments lookup, or the model starting up.
  - **Jarvis overclaims.** It offered to "manage capital calls" when it can only read. The instruction must say plainly that Jarvis only looks things up until the Outbox (2a).

---

## 6. How good it can get — honest limits

| Area | Expectation | Mitigation |
|---|---|---|
| Lookups ("who's late", "what's undrawn") | Strong: tool-backed, permission-limited, ontology rejects bad filters | — |
| Response time | Estimate 1.5–3 s with one tool call, under 1 s for small talk; Phase 0 measures it | Jarvis says what it's checking while the tool runs |
| Names and amounts misheard | Likely for some Indian names and crore/lakh amounts | Fuzzy `resolve_investor`; screen shows what it understood |
| Multi-step reasoning | Native-audio models are weaker than top text models | `deep_answer` slow path |
| Audio autoplay | Browsers need one user gesture first | One click per session; kiosk flag for stage |
| Session length | Live sessions are time-limited and can drop | Session resumption + automatic reconnect |
| Data leaving the firm | Audio of fund data goes to Google | Firm's own key, off by default per firm, Vertex AI for residency; some firms will decline |
| Wake word "Jarvis" | Needs an on-device model | Dropped: hold Space / button |
| Cost | Charged per audio minute, to the firm's own keys | Push-to-talk: no streaming silence |
| Usage limits | Not about our LLM cost (the firm's keys); they protect our servers and stop runaway use | **Configurable per firm** (decided 2026-12-17): defaults in code, per-firm overrides set by CapHive super admins, so higher-paying clients get more; hard ceilings protect the database and bound PII retention. The Support Assistant's fixed 50-a-day should follow the same pattern in Phase 2b |
| Prompt injection via notes or document text | Native-audio models are the weakest injection target in the app | §2.5: propose-only writes, fenced tool results, tap to send |
| Spoken figures | Cannot be checked before they are heard | One headline figure; the screen is the record |
| Many tools declared at once | Tool choice gets worse as the list grows | Phase 0 tests with the full allowlist; trim the allowlist if accuracy drops |
| Live API is changing fast | Preview models and message shapes change | Keep Gemini-specific code in the browser client and token endpoint only |
| `deep_answer` waits | Up to 300 s is dead air on stage; the live session may drop | Show the answer on screen when it lands; speak one line; reconnect if needed |

---

## 7. Fast and slow: Jarvis replaces the Support Assistant

- **Decided 2026-12-17:** Jarvis becomes the single front door. The Support Assistant's engine (cleaned code copy, `SupportAssistantPathGuard`, `SupportAssistantAnswerFilter`, `SupportAssistantRead` log, fixed access reply) is kept and becomes Jarvis's **slow brain**. Only the front door changes.
- **Why this is safe with code:** the objection to code access was never "Jarvis must not use code". It was "the voice must not speak unfiltered code output". The slow brain reads code and writes **text**; the text goes through the answer filter; only then does anything reach the screen or the voice.

### 7.1 The shape

```mermaid
flowchart LR
    Q["You ask"] --> R{"Question<br/>type?"}
    R -- "A lookup /<br/>B how-to" --> F["Fast brain<br/>Gemini Live + data tools<br/>+ user guides · 2–5 s"]
    F --> E["Done"]
    R -- "C why /<br/>looks wrong" --> FF["Fast brain<br/>states facts only"]
    FF -- "starts at once" --> S["Slow brain<br/>strongest text model<br/>code + data + guides"]
    S -- "structured text" --> AF["Answer filter"]
    AF -- "full answer" --> SCR["Screen<br/>key figures · key points"]
    AF -- "spoken field" --> V["Voice reads<br/>2–3 sentences"]
    V -- "follow-ups" --> S
```

| Brain | Model | Sources | Typical time | Output |
|---|---|---|---|---|
| Fast | Gemini Live (voice) | MCP data tools on the Jarvis allowlist | ~2 s | Spoken headline + `show_table` / `show_kpis` from database results |
| Slow | Strongest text model the firm has a key for (not the voice model) | MCP data tools, user guides, code tools over the cleaned code copy | 1–3 min | Structured text (§7.4), filtered, then shown and spoken |

### 7.2 When the fast brain offers to dig deeper — superseded by §7.6

> **Superseded 2026-12-17:** depth is now chosen by question type on the server (§7.6). Kept for the record: the signals below now feed the Tier C classification, and the user can still say "dig into this" at any time.

It offered ("Short answer: … Want me to dig into why? About a minute.") when:

- the question is a why or a how ("why is Kotak's fee different?");
- the figures it found don't add up;
- the user asks "are you sure?";
- no data tool explains the number.

Asking first keeps quick questions quick. The user can also say "dig into this" at any time.

### 7.3 What makes deep answers brilliant, not shallow

| # | Option | What it means | When |
|---|---|---|---|
| 1 | Best model per job | Voice model for talking; strongest text model for investigating | Phase 2b |
| 2 | ~~Offer, with a cost~~ | Superseded by routing by question type (§7.6) | — |
| 3 | Plan first, show progress | Investigation plan ticked off live on screen over ActionCable | Phase 2b |
| 4 | Recompute, don't describe | Rebuild the figure from the formula and that record's inputs, read-only; show the arithmetic | Next, gated on evals |
| 5 | Explain by comparison | Compare the record with a typical one in the same class: side letter, override, close date | Next, gated on evals |
| 6 | Graph as map, code as proof | A code graph (or `SupportAssistantSymbolIndex`) finds where to look; the real code confirms | Next, gated on evals |
| 7 | Three kinds of evidence | Code (how it works), records (what happened), guides (what to do next) | Phase 2b |
| 8 | Self-check before showing | Every claim must point to something it actually read; unsupported claims dropped | Phase 2b |
| 9 | Hand over context | The question, what's on screen and the records already pulled go to the slow brain | Phase 2b |
| 10 | Keeps working if you leave | The answer arrives later as a briefing; follow-ups by voice | Next, gated on evals |
| 11 | Scored why/how question set | About 30 questions re-scored on every change | Phase 2b, before anything else |

Worked example for 4: `2.25% × ₹56 Cr × 92/365 = ₹31.76 lakh`; the ledger says ₹31.50 lakh; the difference is a ₹0.26 lakh late-close adjustment in the side letter.

### 7.4 How a deep answer ends: spoken summary + highlights

The slow brain returns the Assistants' existing layout (`AiChatAnswerLayout`) plus two new fields. All of it passes `SupportAssistantAnswerFilter` before the browser or the voice sees it.

| Part | Holds | Used by |
|---|---|---|
| **Spoken** (new) | 2–3 sentences, at most 2 figures, written to be said ("thirty-one point five lakh") | Jarvis reads it as written |
| **Key figures** | 3–5 figures: label, value, source (record or tool call) | Screen tiles |
| **Key points** (new) | 3–4 one-line findings, in the order the spoken summary says them | Screen cards, each lit while it is spoken |
| Summary · Verdict · Checks · What to do · Details | The full answer | Screen, below the highlights |

**Why the slow brain writes the spoken part, not Gemini:**
- Gemini reads it as written, so it can't garble a figure or add a claim.
- Rails checks it deterministically: every figure in **Spoken** must appear in **Key figures**. If not, the spoken part becomes "Here's what I found" and the screen carries the answer.

**Key figures must be verified.** On the fast path, screen numbers come straight from the database. On the slow path the model writes them, so each key figure cites the tool call it came from, and Rails checks the value appears in that call's result before showing it. A figure that fails is shown greyed as "not verified", never silently. This needs the slow brain's lookups to keep the returned values of the figures it cites (only those, not whole results).

```
┌ Kotak Family Office · Q3 management fee ───────────────────────────────┐
│ ₹31.50 lakh charged │ 2.25% rate       │ ₹56 Cr committed │ –₹0.26 lakh adj │
│ ▶ 1  Rate is 2.25%, not the fund's 2%: side letter §4       ← lit while spoken
│   2  Worked out on commitment, not called capital
│   3  3-day late-close adjustment: –₹0.26 lakh
│   4  Matches the ledger to the rupee
│   2.25% × ₹56 Cr × 92/365 = ₹31.76 lakh − ₹0.26 lakh = ₹31.50 lakh
└──────────────────────────────────────── Full answer ▾ · How I know ▾ ┘
🔊 "Kotak pays more because their side letter sets the rate at two and a quarter
    percent, not two. With a small late-close adjustment that comes to thirty-one
    point five lakh, which matches the ledger."
```

### 7.5 What "replace" means in practice

- **Typed mode.** The Support Assistant chat window becomes Jarvis with a text box: for firms that switch voice off, noisy rooms, and people who prefer typing. Same brains, same audit.
- **Same guards.** Cleaned code copy, path guard, answer filter, lookup log, fixed access reply: all unchanged.
- **One audit.** Each `JarvisTurn` links to the slow brain's `SupportAssistantRead` rows, so "how do you know?" shows the code and records it read, under the fixed labels the Support Assistant already uses.

### 7.6 Routing by question type, and what makes deep answers brilliant — decided 2026-12-17

**Decided:** depth is chosen by question type (Tiers A/B/C below), not by Jarvis asking "dig deeper?". The ranked list below is Phase 2b's scope. This supersedes §7.2 and option 2 in §7.3; §7.1 already shows the routing.

Reviewed independently by Fable (2026-12-17). Both reviews agree the two-brain split is right and that the weak part is the trigger: **the fast brain is the worst judge of its own shallowness**. It will answer a "why" confidently from data alone, and a later correction from the slow brain costs trust. Asking "dig deeper?" after every answer also feels like a phone menu.

**Recommended shape: route by question type, not by asking**

| Tier | Question type | Path | Time | Delivery |
|---|---|---|---|---|
| A · Lookup | "Who's late on Call 4?" | Fast brain + MCP data tools | ~2 s | Spoken headline + screen |
| B · How-to | "How do I reissue a call notice?" | Fast brain + `search_user_guides` (added as a fast tool) | 3–5 s | Spoken steps + guide section on screen |
| C · Why / looks wrong | "Why is Kotak's fee different?" | Fast brain states **facts only, no causes**, asks one clarifying question if needed, then **offers a deep dive on screen and by voice; it starts only on approval (click or "yes"), shows live progress and can be cancelled** (owner decision 2026-12-18, see add-jarvis-slow-brain design) | 30 s quick dig, then up to 300 s | Quick dig: live with progress. Longer: arrives as a briefing (§4.1), so the live session isn't held open |

- **Who decides the tier:** a classification step on the server, not the fast brain judging its own answer. The user can always say "dig into this".
- **The voice never paraphrases deep answers.** The **Spoken** field (§7.4) is read verbatim, by plain text-to-speech or a strict read-only turn. Gemini never sees code or code-tool output, only the filtered script.
- **Key figures render from tool-call ids, by Rails.** Today the answer layout draws figure cards from the model's "Label: value" bullets (`ai_chat_helper.rb`); the deep path must use the `source_call_id` mechanism instead (§7.4).
- **Text chat stays** on the same engine (§7.5).

**What makes deep answers brilliant — merged ranking (value vs effort)**

| Rank | Move | Effort | Notes |
|---|---|---|---|
| 1 | Gold question set built from **real support tickets**, scored on every change | Low | Without it "brilliant" can't be measured |
| 2 | **Context pack** pre-fetched before the slow brain starts: page record, its history, workflow status, recent imports | Low | Fewer lookups; answer is about *this* record |
| 3 | **Diagnostic playbooks** per common "why" class, extending the Support Assistant's template-check and allocation-figure patterns | Medium | Fixed check sequences that end in a verdict; highest quality gain |
| 4 | **Reproduce, don't infer**: more "explain this record" tools like `explain_account_entry`, plus recomputing from formula inputs (§7.3 #4) | Medium–high | Code says what *could* happen; the trace says what *did* |
| 5 | **Evidence-bound claims** with a verifier pass (§7.3 #8) | Medium | |
| 6 | **Promote verified answers** into user-guide FAQs and a cache keyed by code version | Medium | Slow answers become Tier B answers over time |
| 7 | Progress on screen (§7.3 #3) | Low | Perceived quality only |
| — | Code knowledge graph | Medium | Build-time only, inside `SupportAssistantCodeCopy.build!` from the cleaned copy, pinned to the code version, a slow-brain tool only. Prefer a graph from **runtime introspection** (associations, callbacks, routes, state machines, ontology YAML) over a generic code-parsing graph, which tends to miss Rails links. Adopt only if the gold set improves |

**Extra risks raised in review**
- A plain-language explanation can still reveal sensitive logic, even with code and paths stripped.
- Text injected into records now reaches a model that also has code access.
- Speech is overheard; deep answers should default to screen-first in shared rooms.
- The fixed access reply must hold on both brains.
- Cost: deep runs use the strongest model for up to 50 lookups, and auto-started runs count against the 50-questions-a-day limit.

**Earlier ideas, now covered above:** a middle tier (now Tier B), starting the deep dive without asking (Tier C), precomputed whys (pairs with briefings, §4.1), a reviewed answer library (rank 6), one knowledge index with deterministic links first (the runtime-introspection graph).

The original list follows for reference.

- **Start the deep dive speculatively.** For why/how questions, start the slow brain in the background while the fast brain answers, so "dig deeper?" can say "already on it". Capped per user per day.
- **A middle tier.** Many questions that feel deep are multi-step *data* questions ("compare Fund II's call pace with Fund I's"). A single strong text-model call with data tools only (~10–20 s) answers them without the cost of code investigation.
- **Precomputed whys.** Overnight, investigate known anomalies (a fee off the class norm, a large NAV move) and store the explanation, so the "why" is ready before anyone asks. This pairs with event briefings (§4.1).
- **Reviewed answer library.** A deep answer that a person marks correct is kept, tied to the code version and the records it used, and reused while both are unchanged. Reviewed and versioned, so this is not learned memory.
- **One knowledge index, deterministic links first.** Record → formula → code location → user-guide section, from links the code already knows (no model-inferred links at first). Both brains query it.

---

## 8. Demos

- **Stage:** a separate seeded demo firm (never the dev DB, which holds production data), wired network, headset or directional mic, rehearsed script with a quiet fallback path.
- **One-to-one:** the same build at the person's laptop; interruptions and Hindi land best here.
- **3-minute script:** walk in → briefing; "who's late?"; interrupt in Hindi; "how do you know?"; "send five, hold Bluepeak" + Touch ID; "three slides for IC".

---

## Phase 0 — built

Phase 0 (OpenSpec change `add-jarvis-voice-spike`) is built and uncommitted; it ships switched off for every firm. What exists and where:

| Piece | Where |
|---|---|
| Gate: `enable_jarvis` permission (Admin › Entities), `JarvisSessionPolicy`, `AiSelfGpUser` | `app/packs/ai/jarvis/policies`, `app/packs/ai/base/services` |
| Sessions, one-use Gemini token on the firm's own key, reconnect cap | `JarvisSessionsController`, `JarvisTokenService`, `JarvisLimits` |
| Per-firm allowances (sessions/day, lookups/session, lookups/minute, retention days), super-admin only | `entity_settings` columns, `Admin::EntitiesController#update` |
| Read-only lookups through the MCP bridge, fixed list, result cache, answer table | `jarvis_tools.yml`, `JarvisToolRunner`, `JarvisAnswerTable` |
| Turn records, spoken-figure check, nightly retention | `JarvisTurnsController`, `JarvisFigureCheck`, `JarvisRetentionJob` |
| Dashboard panel and voice client | `jarvis/_panel`, `jarvis_controller.js`, `gemini_live_client.js`, `public/jarvis/pcm_worklet.js` |
| **Any page, Alt+J** (follow-on): the same panel as a small floating launcher on every GP page (`layouts/modernize`, `floating: true`), opened and started with Alt+J, ended with Alt+J or Esc. The page's record reaches the model: the panel sends `page_type`, `page_id`, `page_path`, `page_label` as the Support Assistant window does; `JarvisPageContext` re-checks it as the user (`SupportAssistantPageRef`, `McpRecordLookup`) and tells the model the record and how to narrow lookups to it, derived from `jarvis_tools.yml` and the MCP ontology (e.g. `list_capital_remittances` with `capital_call_id_eq`). A record the user cannot see, an address with a host, or a type with no lookup gives no reference or says no lookup exists | `JarvisPageContext`, `JarvisInstruction`, `jarvis/_panel` (`floating`), `jarvis_controller.js` (`shortcut`), `features/ai/jarvis/jarvis_any_page.feature` |
| Spike tooling: demo firm and 30-question score | `rake jarvis:seed_demo` (random one-time password for new demo users), `rake jarvis:score SESSION_IDS=...` |
| Tests | `features/ai/jarvis/`, `features/security/jarvis_isolation.feature` |

Still manual: task 4.3 (one real spoken question on a real Gemini key; the `LIVE_WS_URL` and `buildSetup` guesses in `gemini_live_client.js` may need correcting), task 5.7 (product runs the 30 questions on staging, then `rake jarvis:score`; the go / adjust / stop result goes in the change's design.md), task 6.6 (QA checklist on a staging build). The new `app/packs/ai/jarvis` folder is not autoloaded until the web server and Sidekiq are restarted. Post-deploy steps: `post_deploy_steps/add-jarvis-voice-spike.md`. Admin guide: [Jarvis user guide](../../../user_guides/jarvis_voice_user_guide.md).

**Spike result:** not yet recorded.

## Phase 1 — Console (built)

Phase 1 (OpenSpec change `add-jarvis-console`) is built and uncommitted; it ships switched off like Phase 0. The model still names columns and Rails supplies every figure from the per-session result cache. What it adds, as one flow: Meera asks "Compare revenue for the three companies, March against June". Jarvis runs `list_portfolio_kpis` (6 rows cached), then `show_table` with `pivot` draws Kestrel -1.3 / -7.1%, Nilgiri +2.7 / +28.7%, Saffron +5.5 / +13.1% with a Change column, and `show_chart` draws the three lines next to it. She asks "How do you know?" and `explain_last_answer` shows the lookups the server recorded. Her firm admin later opens **Settings > Jarvis activity**, sees that turn, its timing bar and the figure notes.

| Piece | What and why | Where |
|---|---|---|
| Comparison tables, charts, tiles | `show_table` + `pivot`, `show_chart`, `show_kpis`: the model picks columns, Rails builds the screen; the cache holds 500 rows per lookup, 12 lookups per session | `JarvisPivot`, `JarvisAnswerChart`, `JarvisKpiTiles`, `JarvisResultCache`, `jarvis/_pivot_table`, `_answer_chart`, `_kpi_tiles` |
| Spoken money and house rules | Each amount is also written the way the firm wants it said ("4.2 crore rupees"); one audited record per firm (amount style, decimals, English, preferences) that a session snapshots by version | `JarvisSpokenMoney`, `JarvisHouseRule`, `JarvisHouseRulesController`, Settings > Jarvis house rules |
| Names and the briefing | `resolve_investor` / `resolve_fund` / `resolve_portfolio_company` (spelling and Devanagari tolerant, as the user); `what_changed` counts new calls, payments (one total per currency, never mixed), KYCs and documents since the last session | `JarvisNameResolver`, `JarvisBriefing`, `JarvisLookupTools` |
| Figure check that understands speech | "seven lakh fifty thousand", "four point two crore", "about four crore", Hindi; hedged figures get half the stated unit of tolerance; each verdict keeps notes | `JarvisSpokenNumber`, `JarvisFigureCheck`, `jarvis_turns.figure_notes` |
| Timings | The browser marks question end, first lookup, lookups done, first word; the server records each lookup's own time and payload size | `jarvis_controller.js`, `JarvisToolRunner`, `jarvis_turns.first_tool_ms/tools_ms/after_tools_ms`, `jarvis_lookups.server_ms/for_model_bytes` |
| Jarvis activity and "how do you know" | Admins read the firm's turns, other GP users their own (investor persona, RM and support "Login as" are refused); `explain_last_answer` is not counted as a lookup | `JarvisTurnPolicy`, `JarvisTurnFilter`, `JarvisTurnsController#index/show`, `JarvisEvidence` |
| Typed questions and Speak answers | A text box on the panel sends `realtimeInput.text` (confirmed on a real Live session, 2026-12-18); Speak answers off drops audio before playback | `gemini_live_client.js#sendText`, `jarvis_controller.js` |
| Console question set | 12 questions (demo steps, comparisons, names, three read-only) scored from stored rows; a read-only question is wrong when Jarvis offers an action | `jarvis_console_questions.yml`, `rake jarvis:score SET=console` |

What changed from the plan is in the change's design.md under "Changed during the build". Still manual: the QA checklist (`openspec/changes/add-jarvis-console/qa-checklist.md`) on staging and the console score run. Post-deploy steps: `post_deploy_steps/add-jarvis-console.md`. Guide: [Jarvis user guide](../../../user_guides/jarvis_voice_user_guide.md).

## Phase 2b — Slow brain (built)

Phase 2b (OpenSpec change `add-jarvis-slow-brain`) is built and ships switched off: every firm keeps the Support Assistant front door. One flow: Meera types "Why is Kotak's fee different?" The server routes it type C (why) by rules, the panel offers **Dig deeper**, she clicks, a `JarvisDeepRun` starts on the strongest model her firm has a key for, reads a context pack and the fee checklist through the same MCP bridge as her, rebuilds the fee from its stored rate, then the checks keep only the points and figures it can tie to a read, and the short Spoken text is read out word for word; a run that outlasts 30 seconds waits under Ready answers.

| Piece | Where |
|---|---|
| Gold question set (G01–G50) and scorer, `rake jarvis:gold:*`, `rake jarvis:support_topics` | `JarvisGold::*`, `config/jarvis/gold` |
| Router A/B/C by rules, `search_user_guides` guide card | `JarvisRouter`, `jarvis_router.yml`, `JarvisGuideSearch` |
| Deep run engine on the Support Assistant stack, model ranking, per-firm limits | `JarvisDeepRun`, `JarvisDeepRunJob`, `JarvisSlowBrainProvider`, `JarvisSlowBrainModel`, `JarvisDeepLimits` |
| Context pack, three checklists, rebuild tools | `JarvisContextPack`, `jarvis_playbooks.yml`, `recompute_account_entry`, `explain_commitment_balance` (ontology YAML) |
| Answer checks and delivery | `JarvisDeepAnswer`, `JarvisFigureVerifier`, `JarvisEvidenceCheck`, `JarvisSpokenCheck`, `JarvisDeepDelivery`, `jarvis/_deep_card`, `_ready_answers` |
| Typed mode, front door, quick profile | `SupportAssistantWindowHelper`, `JarvisSessionPolicy#typed_only?`, six `entity_settings` columns |

**What changed from the plan** (full list in the change's design.md, "Changed during the build"):
- **A why question offers, it does not start** (owner, 2026-12-18): `JarvisDeepOffer` (2-minute life) is created by the route and the run only starts on Dig deeper or a spoken yes. Cancel is on the progress card.
- **Model order is Gemini first** (`gemini-3.8-flash` since 2026-12-19, then `gemini-4-carbon`, `claude-opus-5-5`, `gpt-5.5`) unless the firm picks one in Settings › Jarvis house rules; RubyLLM sends adaptive thinking and effort itself, so no `LlmService` passthrough was added.
- **Lit points follow the share of the Spoken text read**, not sentence n for point n, and the read-back match is a word match in the browser.
- **The six settings sit on the existing Entity settings form**, not a separate tab; the text limit is 2,000 characters.
- **Checklist cues stay in `jarvis_router.yml`**; the pack and checklist go in the system context, not a separate message.
- Open for people: task 3.8 (a real model call on dev), 4.1 (production topic counts) and 7.3 (live score on staging).

Guide: [Jarvis user guide](../../../user_guides/jarvis_voice_user_guide.md). Post-deploy steps: `post_deploy_steps/add-jarvis-slow-brain.md`.

## Phase 3 — Wow (built)

Phase 3 (OpenSpec change `add-jarvis-wow`) is built and ships switched off (briefing kinds and stage mode are per-firm switches). One flow: at 08:15 the sweep notes Anil Kulkarni's ₹1.1 crore payment; Meera opens the dashboard, sees the briefing card, clicks **Brief me**, hears "1.1 crore rupees ..." and later says "three slides for IC": a draft deck of three slides appears, she renames one, marks it reviewed and downloads the PowerPoint.

| Piece | Where |
|---|---|
| Briefing events, sweep every 15 minutes, card, `read_briefing`, Briefings switches | `JarvisBriefingKinds`, `JarvisBriefingSweep(Job)`, `JarvisBriefingInbox`, `JarvisBriefingTool`, `jarvis/_briefing_card` |
| IC deck | `JarvisDeck`, `JarvisDeckBuilder`, `build_deck`, `jarvis_decks/*`, `ppt_export_controller.js` |
| Stage mode | `JarvisStageController`, `entity_settings.jarvis_stage_allowed` (security event) |
| Chart reveal in step with speech | `jarvis_controller.js#revealChart`, `data-jarvis-reveal` |
| Ghost navigation | `JarvisNavigation`, `navigate_to`, `highlight`, `config/jarvis_highlights.yml` |

**What changed from the plan:**
- **§4.1's ActionCable push is replaced by D63**: no push audio; the card plus Brief me, and only stage mode speaks at Start.
- **The sweep is a Sidekiq-cron job** in `config/initializers/sidekiq.rb` (not `config/schedule.rb`); `briefing_kinds` is nullable JSON; the 2-day backdate test is applied in Ruby because the test database is sqlite.
- **Decks store the builders' snapshots**, not HTML; only slide titles are editable; `JarvisDeck` is `audited`, not paranoid.
- **Staying connected across pages moved to Phase 4** (owner, 2026-12-18): navigation ends the sitting and the user presses Alt+J again; stage mode does not mask names.

Guide: [Jarvis user guide](../../../user_guides/jarvis_voice_user_guide.md). Post-deploy steps: `post_deploy_steps/add-jarvis-wow.md`.

---

## FAQ

**Q: Why doesn't Gemini call CapHive's MCP server directly?**
Tool calls from a Live session arrive at the client, not at a server we name. Routing them through Rails keeps permission checks next to the data, as the signed-in user, and lets us add screen payloads and the audit row in one place.

**Q: Could we use Claude or GPT for the voice?**
Yes, the design does not depend on Gemini beyond the voice session. The tool and screen layers are provider-neutral; only the browser client and token endpoint are Gemini-specific.

**Q: What happens if the firm has no Gemini key?**
`enable_jarvis` is refused at session start with a message to add the key in Entity Settings. Nothing falls back to CapHive's own key (Support Assistant decision 1).

**Q: Does Jarvis have access to the code?**
Only through the slow brain (§7), which is the Support Assistant's engine with all its guards. The fast, voice-facing brain has data tools only, because spoken audio can't be filtered before it's heard.

**Q: Do Jarvis and the Support Assistant share MCP tools?**
Yes: the same tools, the same ontology-generated definitions, the same `McpToolBridge` and permission checks. Jarvis's fast brain gets an allowlist. A new MCP tool appears in the Support Assistant automatically but must be added to the Jarvis allowlist on purpose; that step belongs in the "adding an MCP tool" checklist.

**Q: What stops Jarvis sending an email by mishearing?**
No Jarvis tool sends. Write tools only propose; the outbox sends after a tap or passkey by a user with the approver role, with figures re-read at that moment.
