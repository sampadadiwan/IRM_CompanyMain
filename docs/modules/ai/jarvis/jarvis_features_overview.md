# Jarvis: features overview

Written Dec 19, 2026 from the code on branch `jarvis-voice`. Where this file and an older design note disagree, the code was
followed (see "Further reading" for the notes).

## What Jarvis is

Jarvis is a voice and typed assistant for fund managers (company admins and employees of a GP firm). The manager asks a
question out loud or by typing, such as "Which capital calls are overdue?". Jarvis looks the answer up in the firm's own data,
speaks a short answer and draws a table, chart or headline figures on screen. It reads data through the same tools and access
rules as the MCP server (`/mcp`), as the signed-in user, so it never sees more than that person may open. It does not write
business data. The exceptions are drafting reminders into the Agent Outbox and proposing changes to distributions; a person still approves both with a passkey. The
voice runs in the browser against Google Gemini Live, using the firm's own Gemini key.

## Features at a glance

| # | Feature | In one line | Switch that turns it on |
|---|---|---|---|
| 1 | Voice sessions | Ask out loud, hear the answer, see a table, chart or tiles | `enable_jarvis` permission (CapHive super admin) + `mcp_enabled` and role list on the firm + firm Gemini key |
| 2 | Console | House rules, activity log, limits | Same as 1; house rules need a company admin |
| 3 | Brief me | "What happened since I last looked?" | Each of four kinds ticked in house rules; all off by default |
| 4 | Deep answers | "Why..." questions get a checked, slower answer | Front door `both` or `jarvis` (CapHive super admin) |
| 5 | Typed mode, front door | Jarvis without voice; Jarvis in place of the Support Assistant window | `jarvis_voice_enabled`, `jarvis_front_door` (CapHive super admin) |
| 6 | Outbox drafting | Draft and propose reminders; a person approves | `enable_agent_outbox` permission (CapHive super admin) |
| 6b | Managing distributions | Propose approving, paying, emailing or creating a distribution; the person confirms with a passkey ([design](jarvis_distribution_management_design.md)) | `enable_jarvis` + `jarvis_changes_allowed` (off by default) |
| 7 | IC deck | The sitting's answers (up to 12) become slides | Same as 1 |
| 8 | Stage mode | Full-screen Jarvis for demos | `jarvis_stage_allowed` (CapHive super admin) |
| 9 | Chart reveal | The chart grows as Jarvis speaks | Same as 1 |
| 10 | Ghost navigation | Jarvis opens a record or rings a part of the page | Same as 1, floating panel only |
| 11 | Deleted documents | "Who deleted that document?" | Same as 1 |
| 12 | Reviews | "Review Call 4": a checked review of one capital call | Same as 4 (deep answers) + the firm's Gemini key |

## Where the settings live

| Setting | Who changes it | Screen |
|---|---|---|
| `enable_jarvis`, `enable_agent_outbox` (permissions) | CapHive super admin | `/admin/entities` (Admin › Entities › permissions) |
| `jarvis_front_door`, `jarvis_voice_enabled`, `jarvis_stage_allowed` | CapHive super admin | `/admin/entities` (entity settings) |
| `jarvis_changes_allowed`: may Jarvis make changes (plans, distribution changes, Outbox drafts)? Off by default: it then only answers | CapHive super admin | `/admin/entities` (entity settings) |
| Allowances: sessions a day, lookups per session and per minute, retention days, deep answers a day, lookups per deep answer, Support Assistant questions a day | CapHive super admin | `/admin/entities`; each is checked against a ceiling in `JarvisLimits::CEILINGS` and `JarvisDeepLimits::CEILINGS` |
| Deep-answer model pin (`jarvis_slow_brain_model`) | CapHive super admin, or the firm's company admin | `/admin/entities`, or "Model for deep answers" on `/jarvis_house_rules/edit` |
| `mcp_enabled` and allowed roles | Firm admin | Entity edit screen (`/entities/edit`); Jarvis needs the same switches as `/mcp` |
| Gemini key | Firm admin | Entity Settings (the key field `gemini_api_key`) |
| House rules: amount style, decimals, English only, preferences, briefing kinds, large-payment line | Company admin acting as themselves | `/jarvis_house_rules/edit` (Settings › Jarvis house rules) |
| Jarvis activity (read only) | Company admin sees the firm; a GP user sees their own | `/jarvis_turns` |
| Live voice model name | Developers | Environment variable `JARVIS_LIVE_MODEL` (default `gemini-4-live`) |
| Model ranking, deep and fast | Developers | `config/jarvis_models.yml` |

Only these fields reach the Admin form for Jarvis: see `SLOW_BRAIN_FIELDS` in
`app/packs/core/base/controllers/admin/entities_controller.rb`. Switching `enable_jarvis` on writes the `jarvis_enabled`
security event and emails the firm's admins. Changing `jarvis_stage_allowed` writes the `jarvis_stage_allowed` event.

---

## 1. Voice sessions

**For the fund manager.** Press Alt+J on any page (or "Start Jarvis"), hold the space bar and ask. Example: "How much is
outstanding on Capital Call 7?" Jarvis looks it up, says "Three crore rupees, from nine investors" and draws the table. Money is
spoken in the firm's style (crore and lakh, or million and billion). Figures Jarvis speaks are checked against what the server
looked up. A "This page" pill limits every lookup to the record on screen (for example Fund 1).

**Voice tail (CFO review B1).** People let go of the talk key while still saying the last word, so the microphone stays open for
400 ms after release and only then does Jarvis stop capturing and tell Gemini the question is over. Press again inside those
400 ms and it is the same question carrying on (nothing is started twice). Example: "Open fund ID" ... let go ... "11" is now one
question, not two. Why: the review found about 15 questions cut off mid-sentence.

**Screen actions leave a row (CFO review B4).** Showing a table, chart or tiles, building a deck, the evidence card, opening a
record and ringing a thing each write a row in jarvis_lookups (outcome ok / refused / error) without using up the session's
lookup allowance. Jarvis activity shows them as "Shown on screen" / "Not shown", apart from the reads. Why: a made-up "I've
plotted it" can now be checked against what the server actually did.

**Spoken text and answers (CFO review B5, B7, B8).** The recorded spoken text puts a space between parts that start a new
sentence ("...a minute. The detailed table..."). When Jarvis sends a bare field in a condition (`fund_id`) or a key the lookup
does not take (`filter`), the answer names the fix (`fund_id_eq`; "conditions go inside query") instead of "lookup failed". The
instruction tells Jarvis to filter in the lookup so the table is the answer, to say a refusal in its own words, and to give one
answer per turn.

**Amounts in words and exact names (CFO review B2, B3).** Every amount Jarvis may say comes with its words, however long the list: above
50 rows each money cell is replaced by its `_spoken` form (the exact figures stay in the table), so no raw rupee figure reaches the
model. A KPI value is said in its own unit ("7,560 crore rupees", "12.5 percent"); one with no unit recorded is said as a plain number
with "units not recorded". Names: a name that equals one record once case, punctuation, "Private Limited"/"Pvt Ltd", "and"/"&" and
spoken numbers or Roman numerals are folded ("fund one" is Fund 1, not also Showcase Fund I) is that record alone; one- and
two-letter words match whole words only; two exact twins ask, unless the page the user is on is one of them.

**How it works.** The browser talks to Gemini directly for audio; every piece of data goes through our server.

```mermaid
sequenceDiagram
    autonumber
    actor U as Fund manager
    participant P as Panel (jarvis_controller.js)
    participant S as CapHive server
    participant G as Gemini Live
    participant R as Redis
    U->>P: Start
    P->>S: POST /jarvis_sessions
    S->>S: JarvisSessionPolicy gate, daily limit, firm's Gemini key
    S->>G: JarvisTokenService asks for a single-use token (model, instruction, tools locked in)
    S-->>P: session id + token (never stored or logged)
    P->>G: opens the Live socket with the token
    U->>P: holds Space and speaks
    P->>G: microphone audio (16 kHz PCM)
    G-->>P: tool call, e.g. list_capital_remittances
    P->>S: POST /jarvis_sessions/:id/tool_calls
    S->>S: JarvisToolRunner: allowlist, limits, page pill, then McpToolBridge as the user
    S->>R: cache rows under jarvis:result:sid:call_ref
    S-->>P: exact figures plus spoken words (no rows for the model to retype)
    P->>G: tool response
    G-->>P: tool call show_table(call_ref, columns)
    P->>S: POST .../tool_calls
    S->>R: read the cached rows
    S-->>P: table HTML drawn by the server
    G-->>P: spoken answer (audio and captions)
    P->>S: POST .../turns (what was heard and said, timings)
    S->>S: JarvisFigureCheck marks the turn ok / mismatch / none
```

- **Key point:** the model only ever passes a `call_ref` and column names to the screen tools. It never sends a figure, so the
  table can only show what the server looked up.
- **Why questions on funds:** `explain` (`JarvisExplainTool`) is one lookup in front of ten of the Support Assistant's explain / diagnose / why_no
  lookups; see [40 CFO and operations questions](jarvis_40_cfo_ops_questions.md).
- **Where the tool list comes from:** `app/packs/ai/jarvis/config/jarvis_tools.yml`, intersected with what the user's MCP role is
  offered; names and arguments come from the ontology YAML (`app/packs/ai/mcp_server/ontology/`). `list_account_entries` is
  deliberately not on it.
- **Stored:** `jarvis_sessions` (15 minutes, one open per user), `jarvis_lookups`, `jarvis_turns`. Redis: result cache (12 entries,
  500 rows and 256 KB each), per-minute counter, reconnects (5 a session), page reference. `JarvisRetentionJob` deletes turns and
  lookups after the firm's retention (default 90 days).
- **Security:** the browser is untrusted. Tool names are looked up in a hash, never constantized. Every call is authorised again,
  so switching Jarvis off stops an open session at its next lookup. Only a GP user acting as themselves (`AiSelfGpUser`).
- **Limits:** 100 sessions a day, 150 lookups a session, 30 a minute (`JarvisLimits::DEFAULTS`).

## 2. Console: house rules, activity, limits

**For the fund manager.** A company admin opens Settings › Jarvis house rules and picks how amounts are said (by currency,
Indian, or international), how many decimals, "always answer in English", and up to ten plain-text preferences, for example
"Say fund names in full". Changes apply from the next session. The same admin opens Jarvis activity and sees every question
asked, the answer, each lookup behind it and whether the spoken figures matched. A GP user sees only their own turns.

**How it works.**

```mermaid
flowchart LR
    A["Company admin saves<br/>PATCH /jarvis_house_rules"] --> B[("jarvis_house_rules<br/>one row per firm, audited")]
    B --> C["Next POST /jarvis_sessions"]
    C --> D["JarvisInstruction:<br/>fixed rules + house rules as flat text"]
    D --> E["Locked into the Gemini token"]
    C --> F["Session stores house_rules_version"]
    F --> G["Reconnect rebuilds the same<br/>instruction from the audit history"]
    H["Every turn and lookup"] --> I[("jarvis_turns, jarvis_lookups")]
    I --> J["Jarvis activity /jarvis_turns<br/>JarvisTurnPolicy::Scope: firm for admins, own for GPs"]
```

- The rule record is always the signed-in user's firm; there is no id in the URL.
- Preferences are instruction text only and cannot widen what Jarvis reads.
- Limits (`jarvis_sessions_per_day`, `jarvis_lookups_per_session`, `jarvis_lookups_per_minute`, `jarvis_retention_days`) are on
  `entity_settings`, super admin only, audited. Blank means the default.

## 3. Brief me and the briefing card

**For the fund manager.** On opening the panel, a card lists what CapHive noticed since this user last heard a briefing.
Saying "Brief me" reads the first lines aloud and keeps the full list on screen. Example: "Brief me" → "Three things since
yesterday: Capital Call 7 is overdue, one KYC has expired, a payment of four crore came in." The kinds are: overdue call,
expired KYC, large payment (above the firm's line, default 1 crore), and documents added to a fund, call, distribution or KYC.
The window is seven days.

**How it works.** Two halves: a background sweep that notes *what happened*, and a per-user read that decides *what you may see*.

```mermaid
sequenceDiagram
    autonumber
    participant C as sidekiq-cron (every 15 min)
    participant W as JarvisBriefingSweep
    participant DB as jarvis_briefing_events
    actor U as Fund manager
    participant P as Panel
    participant S as Server
    participant G as Gemini Live
    C->>W: JarvisBriefingSweepJob, each firm with a kind ticked
    W->>W: one bounded query per kind (JarvisBriefingKinds)
    W->>DB: insert references only (kind, subject, fund, when), unique dedupe_key
    Note over W,DB: no names, no amounts stored. 200 events, 2,000 rows a run
    U->>P: opens the panel
    P->>S: GET /jarvis_briefing
    S->>DB: events since the user's briefed_through
    S->>S: JarvisBriefingInbox loads each subject through the user's Pundit scope, reads figures now
    S-->>P: briefing card (or 204 when nothing is new)
    U->>P: "Brief me"
    P->>G: typed "Brief me"
    G->>P: tool call read_briefing
    P->>S: POST .../tool_calls read_briefing
    S->>S: same inbox, then moves jarvis_sessions.briefed_through
    S-->>G: the lines to say
```

- A record the user cannot open is never listed or counted.
- **First run:** on a fresh install, or when a firm first ticks a kind, the card is empty until the sweep has run once (up to
  15 minutes; on dev, only after Sidekiq is restarted with the job). That run finds overdue calls and expired KYCs of the last
  7 days at once, but looks back only 15 minutes for payments and documents (`JarvisBriefingSweep::FIRST_LOOK`).
- **Switches:** house rules, one tick per kind (`briefing_kinds`, all off by default) and the large-payment line. Events are
  deleted after seven days.

## 4. Slow brain and deep answers

**For the fund manager.** Short factual questions are answered at once. A "why" or "explain" question gets an offer: "This needs
a closer look. Dig deeper?" Saying yes (or pressing the button) starts a background investigation. Example: "Why was Bluepeak's
notice not received?" → Jarvis runs a checklist (was the call approved, was the notice sent, who was notified), then gives a
verdict, a short spoken summary and a card with key figures marked "Ledger" when verified. If it takes longer than 30 seconds,
the answer waits under "Ready answers". "How do I..." questions are answered from the user guides.

**How it works — sorting the question.**

```mermaid
flowchart TD
    Q["Question text<br/>POST /jarvis_sessions/:id/routes"] --> R{"JarvisRouter<br/>cue lists in config/jarvis_router.yml"}
    R -->|no cue, long question| F["one fast-model call, 2 s<br/>falls back to A"]
    F --> R2{type}
    R -->|cue matched| R2
    R2 -->|"A: lookup"| A["Gemini answers with tools as in §1"]
    R2 -->|"B: how do I"| B["guide card from the user guides"]
    R2 -->|"C: why / explain"| O["jarvis_deep_offers row<br/>Dig deeper? card, lapses in 2 min"]
    O -->|"click, or spoken yes (approve_deep_dive)"| RUN["jarvis_deep_runs row, queued"]
    O -->|Not now / 2 min| X["nothing runs"]
```

**How it works — the deep run.**

```mermaid
sequenceDiagram
    autonumber
    participant S as Server
    participant J as JarvisDeepRunJob
    participant T as JarvisDeepRunTimerJob
    participant M as Deep model (JarvisSlowBrainModel)
    participant P as Panel (Turbo stream)
    S->>J: enqueue run
    S->>T: enqueue at +30 s
    J->>J: re-check switches and limits
    J->>J: playbook lookups as the user (config/jarvis_playbooks.yml)
    J->>M: Support Assistant engine with JarvisSlowBrainProvider
    M-->>J: answer: spoken text, key points, key figures, verdict
    J->>J: JarvisDeepChecks: figures vs the run's own lookups, evidence check, spoken check
    alt finished within 30 s
        J->>P: card replaced and read aloud
    else still running at 30 s
        T->>P: "This needs longer. I'll put it under Ready answers."
        J->>P: card done, Ready answers badge +1
    end
```

- **Model:** the first in `config/jarvis_models.yml` (`deep_ranking`) whose provider key the firm has. Since Dec 19, 2026 that is
  Gemini 3.8 Flash. The firm can pin another in house rules; CapHive can pin it in Admin › Entities. CapHive's own credentials
  are never used.
- **Checks never fail a run:** a check that cannot pass is shown as not checked, and the voice gets "Here's what I found."
  instead of an unchecked sentence. The voice only receives the checked spoken script.
- **Pages:** the panel reads `GET /jarvis_deep_runs` as JSON (newest 20 unopened). Opened in a browser, `/jarvis_deep_runs` is
  the user's own list (newest 50) and `/jarvis_deep_runs/:id` shows one card.
- **Limits:** 20 deep runs a user a day, 50 lookups a run, one running run per user, 300 seconds. A sweep every 10 minutes fails
  runs a dead worker left running. Deep runs only read; cancel means nothing is saved.

## 5. Typed mode and the front door

**For the fund manager.** A firm can turn voice off. Jarvis then answers typed questions only, and needs no Gemini key. A firm
can also make Jarvis the main assistant: "Support Assistant window only", "Both", or "Jarvis only". With "Jarvis only" the
Support Assistant window button is hidden for users who may use Jarvis, and the Jarvis panel is the place to ask.

**How it works.**

```mermaid
flowchart TD
    S["POST /jarvis_sessions"] --> V{"jarvis_voice_enabled?"}
    V -->|yes| L["Gemini token, voice + typed over the Live socket<br/>(typed text goes to Gemini as text)"]
    V -->|no| FD{"front door both or jarvis?"}
    FD -->|no| N["Jarvis not offered"]
    FD -->|yes| T["typed_only: no token, no Gemini key needed"]
    T --> Q["Each question: POST .../routes"]
    Q --> K{type}
    K -->|A or B| QR["quick deep run: fast model, 10 lookups, 60 s"]
    K -->|C| OF["Dig deeper offer, as in §4"]
```

- **Front door** (`entity_settings.jarvis_front_door`): `support_assistant` (default), `both`, `jarvis`. A value other than
  `support_assistant` is refused on save unless Jarvis is switched on for the firm.
- Typed mode skips only the voice token; every other check applies. Super admin sets both switches in `/admin/entities`.

## 6. Agent Outbox drafting from Jarvis

**For the fund manager.** "Draft reminders for everyone who has not paid Capital Call 7." Jarvis drafts them into the Outbox and
shows a card. "Send five, hold Bluepeak" turns into an Approve card. The person taps it and confirms with a passkey. Jarvis
never sends and has no tool that confirms. Full guide: `docs/user_guides/agent_outbox_user_guide.md`.

**How it works.**

```mermaid
sequenceDiagram
    autonumber
    actor U as Fund manager
    participant G as Gemini Live
    participant P as Panel
    participant S as Server
    participant O as Agent Outbox
    U->>G: "Draft reminders for Call 7"
    G->>P: draft_capital_call_reminders
    P->>S: POST .../tool_calls
    S->>O: drafts created as the user (counted like a lookup)
    S-->>P: batch card
    U->>G: "Send five, hold Bluepeak"
    G->>P: propose_outbox_decision
    P->>S: POST .../tool_calls
    S->>S: match names inside the batch (JarvisNameFold)
    S-->>P: Approve card (nothing sent yet)
    U->>P: taps Approve
    P->>S: popup (appended to body), passkey challenge
    U->>P: passkey
    P->>S: confirm with WebAuthn assertion
    S->>O: send / hold as approved
    S-->>P: X-Outbox-Outcome header with the server's own sentence
    P->>G: the outcome, so Jarvis says only what really happened
```

- **Passkey only** (`ApprovalConfirmation`), no 2FA fallback. Jarvis has no tool that confirms.
- Ids go through `policy_scope` as the user; KYC ids must come from a cached `list_investor_kycs` lookup; another firm's batch
  reads as not found.
- **Switches:** `enable_agent_outbox` (super admin); with it off the four tools are absent. Allowances `outbox_drafts_per_day`,
  `outbox_sends_per_day` (default 200). Upkeep job hourly at :07.

## 7. IC deck

**For the fund manager.** After Jarvis has shown some answers, say "Put these in an IC deck." Every table, chart and set of
tiles drawn in the sitting goes in, in order (up to 12), unless you name particular ones. A deck page opens with one slide per
answer. The manager can rename slide titles, download PowerPoint or print to PDF at any time, and mark the deck reviewed to
record that they checked it.

**How it works.**

```mermaid
sequenceDiagram
    autonumber
    participant G as Gemini Live
    participant P as Panel
    participant S as Server
    participant R as Redis
    participant DB as jarvis_decks
    Note over P,R: during the sitting, every show_table / show_chart / show_kpis
    P->>S: show_chart(call_ref, x, y)
    S->>R: JarvisDrawnScreens: args under jarvis:drawn:sid, screen ref appended to jarvis:drawn:sid:order
    Note over G,DB: later, "put this in an IC deck"
    G->>P: build_deck (no slides = whole sitting)
    P->>S: POST .../tool_calls build_deck
    S->>R: in_order: screens oldest first, a lookup drawn twice the same way once
    loop each slide, at most 12
        S->>R: cached rows for its lookup
        S->>S: redraw with the panel's own builders (table keeps 12 rows)
    end
    S->>DB: slides stored as data (figures fixed from now on)
    S-->>P: link to /jarvis_decks/:id
    S-->>G: "deck ready: N slides" (counts only, never figures)
```

- No new query and no model-written figure: a slide whose lookup has left the cache is left out and named.
- Title edits (`PATCH`, titles only) and **Mark reviewed** (`POST .../review`, records who and when). Download and Print work
  on a draft too; a title change after review returns the deck to Draft.
- Only the person who built the deck may open it (`JarvisDeckPolicy`). The deck outlives the session cache and is removed with
  the firm's retention.

## 8. Stage mode

**For the fund manager (and the demo presenter).** `/jarvis/stage` shows Jarvis full screen for a room, with a "Demo firm" label
and the firm's name. Start begins with "Brief me".

**How it works.**

```mermaid
flowchart TD
    A["GET /jarvis/stage"] --> B{"JarvisSessionPolicy stage?<br/>Jarvis gate + jarvis_stage_allowed"}
    B -->|no| C["403: Stage mode is for firms CapHive has allowed on stage"]
    B -->|yes| D["panel with surface: stage"]
    D --> E["Start: POST /jarvis_sessions surface=stage<br/>(re-checked: a hand-made request is refused)"]
    E --> F["sends Brief me at once"]
    D --> G["large captions, newest answer only, Fullscreen button,<br/>typed box behind a toggle"]
    E --> H["tools: same lookups as the dashboard,<br/>no navigate_to / highlight"]
```

- The switch is CapHive's (super admin, Admin › Entities); each change is a `jarvis_stage_allowed` security event.

## 9. Chart reveal

**For the fund manager.** When Jarvis speaks about a chart, the chart builds point by point as the matching label is said.
Example: "Called capital was one crore in Q1, two in Q2..." → bars appear in that order.

**How it works.**

```mermaid
sequenceDiagram
    autonumber
    participant G as Gemini Live
    participant P as Panel
    participant S as Server
    G->>P: show_chart(call_ref, x, y)
    P->>S: POST .../tool_calls
    S-->>P: chart card, x labels in order in data-jarvis-reveal
    P->>P: chart starts empty
    loop each caption fragment Jarvis speaks
        G-->>P: spoken transcript
        P->>P: label heard? show that point
    end
    P->>P: timer: whole chart within 6 s regardless
```

- Drawn whole at once when the browser asks for reduced motion or **Speak answers** is off. Nothing is stored or sent back.

## 10. Ghost navigation

**For the fund manager.** In the floating panel (Alt+J), Jarvis can open a record it just looked up, and ring part of the page.
Example: "Open Call 4" → the capital call page opens, the panel and conversation carry on. "Where is the outstanding amount?" →
a ring pulses on the Due card.

**How it works.**

```mermaid
sequenceDiagram
    autonumber
    actor U as Fund manager
    participant G as Gemini Live
    participant P as Floating panel (data-turbo-permanent)
    participant S as Server
    U->>G: "Open Call 4"
    G->>P: navigate_to(type: capital_call, id)
    P->>S: POST .../tool_calls
    S->>S: type in JarvisNavigation::TYPES? id seen in this session's lookups? Pundit allows?
    S-->>P: path built by a route helper
    P->>P: Turbo.visit(path), panel element survives, socket and mic stay open
    P->>S: PATCH /jarvis_sessions/:id/page (new page, checked as the user)
    U->>G: "Where is the outstanding?"
    G->>P: highlight(key: call-outstanding)
    P->>S: POST .../tool_calls
    S->>S: key listed in config/jarvis_highlights.yml for the current page type?
    S-->>P: key
    P->>P: ring the element with data-jarvis-key="call-outstanding"
```

- No URL ever comes from the model or the browser; the panel only visits a path starting with a single `/`.
- A full page reload (not a Turbo visit) ends the socket: the panel offers **Resume Jarvis**, which mints a fresh token
  (counts against the 5 reconnects).
- Declared only on the `floating` surface. Clicked links in the panel open in a new tab instead (Dec 19, 2026).
- Adding a highlight means a key in `config/jarvis_highlights.yml` and the `data-jarvis-key` attribute on the page.

## 11. Deleted documents lookup

**For the fund manager.** "Were any documents deleted from the Fund 1 data room last month, and who deleted them?" Jarvis answers
in one sentence and draws a table (name, folder, owner, deleted on, deleted by). A link under it opens
`/documents/show_deleted` with the same filters, where a person can restore. There is no restore tool. Details and an example
trace: `docs/modules/ai/jarvis/deleted_documents_lookup.md`.

**How it works.**

```mermaid
flowchart TD
    A["list_deleted_documents<br/>(ontology deleted_document.yml)"] --> B["firm scope, deleted rows only"]
    B --> C["DeletedRecordFilters:<br/>folder + subfolders, owner, dates, name"]
    C --> D["DeletionAudit.users_for:<br/>who deleted, one query on audits<br/>(deleted-by search: newest 5,000 candidates)"]
    D --> E{"company admin?"}
    E -->|yes| G["all matching"]
    E -->|no| F["DeletedDocumentAccess:<br/>only what they could open before deletion<br/>(checks the newest 5,000)"]
    F --> G
    G --> H["at most 50 rows + total_matching<br/>+ deleted_list_link"]
    H --> I["show_table: table with<br/>Deleted records with Restore link"]
```

- Every cap announces itself (`searched_latest`, `access_checked_latest`) rather than truncating silently.
- Nothing new is stored; it reads `documents` and `audits`. Private folders are hidden from non-admins.

---


## 12. Reviews (capital call, phase 1)

**For the fund manager.** "Review Call 4." Jarvis finds the call, says the review has started, and a Review card appears with sections
(where the call stands, payments, notices, amounts and fees), each finding with the facts it comes from, questions to ask and next
steps. Example: "1 of 4 investors have paid nothing, and the due date passed 10 days ago" with the amount still due and the investor's
name. A finding whose figure does not match its facts is marked "Not checked" and never spoken. A review never recommends an
investment decision. Design and business rules: `docs/modules/ai/jarvis/jarvis_reviews_design.md` (end of the file).

**How it works.** A review is a deep run with profile `review`: it shares the daily limit, the one-at-a-time rule, the card, Ready
answers and the page with deep answers, but not their engine. The pack is built in Ruby; Gemini 3.8 Flash (the only model, on the
firm's own key) writes from it with no tools; every finding is checked against the facts it cites.

```mermaid
sequenceDiagram
    autonumber
    actor U as Fund manager
    participant G as Gemini Live (voice)
    participant S as CapHive server
    participant P as JarvisReviewPack (Ruby, no model)
    participant F as Gemini 3.8 Flash (firm's key, no tools)
    participant V as JarvisReviewVerifier
    U->>G: "Review Call 4"
    G->>S: list_capital_calls, then start_review(kind: capital_call, id)
    S->>S: load the call through the user's Pundit scope, check limits and the Gemini key
    S-->>G: "Review started" (no figures)
    S->>P: build as the user (diagnose_capital_call, list_capital_remittances, explain_*)
    P-->>S: facts f1..fn (raw numbers) and flags g1..gn (severity, section, fact ids)
    S->>F: brief + facts + flags as fenced data
    F-->>S: JSON: spoken, sections with findings and fact ids, questions, next steps
    S->>V: every figure and date must equal a fact the finding cites
    V-->>S: verified findings, or "Not checked" with a reason, plus the spoken line or the safe line
    S-->>U: Review card (Turbo broadcast), Ready answers, /jarvis_deep_runs/:id
```

- Flash only: `JarvisSlowBrainModel.for(profile: :review)` ignores the firm's pin and ranking; no Gemini key means no review
  ("Reviews need the firm's Gemini key."); a refusal or failed reply fails the run with no retry on another model.
- The review is stored on the run (`key_figures`: facts, flags, sections, questions, next steps, spoken); it is deleted with the
  other deep runs by `JarvisRetentionJob`. No migration: the record's kind and id sit in `page_ref`.
- Capital distributions answer "not built yet"; the other seven reviews of the design are later phases.
- New folder `app/packs/ai/jarvis/services/jarvis_review_pack/` (excluded as a Zeitwerk root in `config/application.rb`, like
  `jarvis_gold`): restart Puma and Sidekiq.

---


## Operations

Background jobs (all from `config/initializers/sidekiq.rb` unless noted):

| Job | Schedule | What it does |
|---|---|---|
| `JarvisBriefingSweepJob` | every 15 minutes | Notes overdue calls, expired KYCs, large payments and new documents per firm that has a kind switched on |
| `JarvisDeepRunSweepJob` | every 10 minutes | Fails deep runs left running for over 6 minutes |
| `JarvisRetentionJob` | daily at 21:30 | Deletes turns, lookups, decks, deep runs and offers past each firm's retention (default 90 days), and briefing events past 7 days |
| `JarvisDeepRunJob`, `JarvisDeepRunTimerJob` | on demand | One deep run; the 30-second mark |
| Outbox upkeep | hourly at :07 | Expires and withdraws drafts, re-queues stuck approvals |

Restarts: a new `app/packs/**` folder is not autoloaded until Puma and Sidekiq are both restarted. Changes to
`config/jarvis_models.yml`, `config/jarvis_highlights.yml` and the playbooks YAML also need a restart; the playbooks YAML is
checked when the app boots, so a typo fails at start. `JARVIS_LIVE_MODEL` is read from the environment. Run
`bundle exec rake jarvis:seed_demo` to prepare the Demo Capital firm (stage allowed, briefing kinds, sample data).

Post-deploy step files (`post_deploy_steps/`): `add-jarvis-voice-spike.md`, `add-jarvis-console.md`, `add-jarvis-slow-brain.md`
(refresh the model list with `bundle exec rake irm:ruby_llm:refresh_models`), `add-jarvis-outbox.md`, `add-jarvis-wow.md`.

## Further reading

- `docs/modules/ai/jarvis/jarvis_voice_design.md`
- `docs/modules/ai/jarvis/deleted_documents_lookup.md`
- `docs/modules/ai/jarvis/jarvis_reviews_design.md`
- `docs/user_guides/jarvis_voice_user_guide.md`
- `docs/user_guides/agent_outbox_user_guide.md`
- `openspec/changes/add-jarvis-voice-spike/design.md`
- `openspec/changes/add-jarvis-console/design.md`
- `openspec/changes/add-jarvis-slow-brain/design.md`
- `openspec/changes/add-jarvis-outbox/design.md`
- `openspec/changes/add-jarvis-wow/design.md`
