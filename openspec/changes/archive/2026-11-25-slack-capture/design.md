# Capture from Slack: Design

> **Audience:** Engineers.
> **Companions:** [Proposal](proposal.md) · [Specs](specs/) · [Business rules](business-rules.md) · [LLD](lld.md) · [Tasks](tasks.md)
> **Builds on:** [`integration-connections` design](../integration-connections/design.md). Its connections, Activity
> (`integration_sync_runs`), matched records (`integration_record_links`), connector contract and
> `SlackProvider` are reused and not re-explained here.

> **Planning phase: no code changes.**

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [Extending: tasks, events, Teams, WhatsApp](#extending-tasks-events-teams-whatsapp)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① Inbound endpoint](#①-inbound-endpoint)
  - [② Connection finder](#②-connection-finder)
  - [③ Sender matcher](#③-sender-matcher)
  - [④ Record-type catalogue](#④-record-type-catalogue)
  - [⑤ Investor picker](#⑤-investor-picker)
  - [⑥ Capture filer](#⑥-capture-filer)
  - [⑦ Slack adapter](#⑦-slack-adapter)
  - [⑧ Capture tab and Activity](#⑧-capture-tab-and-activity)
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

- An **inbound capture pipeline** in the `integrations` pack. A signed request from a connected
  system is tied to one connection, the sender is matched to a CapHive user, and one CapHive
  record is created or updated *as that user* under the existing Pundit policy. The source
  item is remembered so it is saved once.
- Two seams are pluggable:
  - **source**: the connector contract gains a `capture` capability (Slack now).
  - **record type**: a capture catalogue (Note now, Task and Event next).
- **Slack** is the first source, with a message shortcut, the `/caphive` command and a modal.
- It follows the existing patterns:
  - The Zoho Sign webhook: a token or HMAC authenticated endpoint with no session.
  - The `integration-connections` registry and record links.
  - The Granola design's rule that a CapHive edit wins over a re-sync.

### The idea in one picture

```mermaid
flowchart LR
    IN["① Inbound endpoint<br/>is this genuinely<br/>from Slack?"]
    CF["② Connection finder<br/>which firm's<br/>connection?"]
    SM["③ Sender matcher<br/>who is this<br/>in CapHive?"]
    CAT["④ Record-type catalogue<br/>Note now,<br/>Task and Event next"]
    OP["⑤ Investor picker<br/>which investors<br/>may they choose?"]
    FI["⑥ Capture filer<br/>create it under<br/>CapHive's rules, once"]
    AD["⑦ Slack adapter<br/>forms, commands,<br/>replies"]
    UI["⑧ Capture tab<br/>and Activity"]
    AD -- "signed request" --> IN
    IN -- "account id" --> CF
    CF -- "connection" --> SM
    SM -- "CapHive user" --> FI
    CAT -- "how to build<br/>and check" --> FI
    OP -- "allowed investor" --> FI
    FI -- "saved or<br/>refused" --> AD
    FI -- "entry" --> UI
```

### Key concepts

```mermaid
flowchart TB
    subgraph SRC["From the other system"]
        R["Capture request<br/>signed, one person,<br/>one item"]
        I["Source item<br/>a Slack message<br/>or command"]
    end
    subgraph CH["In CapHive"]
        U["Matched user"]
        K["Record type<br/>Note"]
        O["Owner<br/>an investor"]
        REC["Created record"]
    end
    R --> U
    R --> I
    I -->|"becomes"| REC
    K -->|"defines"| REC
    O -->|"owns"| REC
    U -->|"authors, and is<br/>checked as"| REC
```

- The top group is what the other system tells us, and none of it is trusted until it has
  been verified and matched.
- The bottom group is ordinary CapHive objects, created exactly as if the user had typed them in.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Capture request | A signed request from a connector asking to search, prepare or save | Slack `message_action` | Not stored (verified, then discarded) |
| Capture capability | A connector that can receive capture requests | `SlackProvider.capabilities` includes `:capture` | Code |
| Workspace key | The other system's account id used to route requests | Slack team `T0ALPHA` | `integration_connections.inbound_account_key` (new) |
| Capture switch | Per-connection admin setting, with the record types allowed | on, `["note"]` | `integration_connections.settings` (`capture_enabled`, `capture_kinds`) |
| Capture-ready | The connection has the permissions capture needs | Slack scopes include `commands`, `users:read`, `users:read.email` | `settings["granted_scopes"]` |
| Matched user | The CapHive user the sender is, by email, in the connection's entity | U0RAJ → Raj Iyer | `integration_record_links` (local `User`, external `User`) |
| Record type | A kind of record capture can create | `note` | `IntegrationCaptureKinds::CATALOGUE` (code) |
| Owner | The record's parent, picked from the user's own access | Rhea Family Trust | the created record's `owner` |
| Source item | The thing saved; its external id keys "save once" | message `C0FUND/1732086000.123456` | `integration_record_links` (local `Note`, external `Message`) |
| Source line | The link back, appended to the record | "Saved from Slack: #fund-ops, posted by Asha Menon, Nov 20, 2026 · Open in Slack" | the note's `details` |
| Edited since | The record's content no longer matches the fingerprint stored at the last save | Meera edited the note | derived: link fingerprint ≠ current fingerprint |

#### Capture request: the three actions

- **What:** every capture request is one of `search`, `prepare` or `save` (plus `help`).
- **Why:** Slack's flow is open form → search as you type → submit. Teams and WhatsApp map onto
  the same three.

| Action | Slack payload | Does | Returns |
|---|---|---|---|
| `prepare` | `message_action`, or `/caphive note` with zero or several matches | resolve sender; build form defaults (text, date, matches, already-saved notice) | adapter opens the modal |
| `search` | `block_suggestion` | investor picker for the typed text | up to 20 options |
| `save` | `view_submission`, or `/caphive note` with one exact match | capture filer | saved or refusal |
| `help` | `/caphive help` | — | usage text |

**What it does NOT cover:** reading channels, events subscriptions, file import.

```mermaid
sequenceDiagram
    actor Raj
    participant S as Slack
    participant IN as Inbound endpoint
    participant FI as Capture filer
    Raj->>S: Save to CapHive
    S->>IN: message_action (prepare)
    IN-->>S: views.open (form)
    Raj->>S: types Rhea
    S->>IN: block_suggestion (search)
    IN-->>S: 2 options
    Raj->>S: Save
    S->>IN: view_submission (save)
    IN->>FI: save note as Raj
    IN-->>S: update view: Saved to Rhea Family Trust
```

**Rules**
- Every action re-verifies the signature and re-matches the sender. Nothing from an earlier step is trusted.
- `prepare` and `search` create nothing. Only `save` writes.

#### Save once, and "edited since"

| Situation | Result |
|---|---|
| No link for the source item | create record, link it (origin `external`), fingerprint the saved content |
| Link exists, current content fingerprint = stored | update record, re-fingerprint |
| Link exists, fingerprints differ | leave the record; refuse "That note was edited in CapHive, so it wasn't changed." |
| Link exists, record deleted | create a new record and repoint the link |

```mermaid
sequenceDiagram
    participant FI as Capture filer
    participant L as Record links
    participant N as Note
    FI->>L: find Message C0FUND/…123456
    L-->>FI: Note 4812, fingerprint F1
    FI->>N: fingerprint(current details) = F1?
    N-->>FI: F2 (Meera edited)
    FI-->>FI: refuse, edited since
```

### Walkthrough: one example, start to finish

Alpha Capital, Nov 20, 2026. Legend: ✓ done · ● **current: waiting on this, not done yet** · ○ not started.

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 09:30 | Meera opens Slack · #fund-ops › Capture | the Capture tab and Activity (⑧) see `capture_ready?` is false | **●&nbsp;Reconnect&nbsp;for&nbsp;permissions** |
| 2 | 09:32 | She reconnects and approves | `integration-connections` reconnect stores new `granted_scopes` and `inbound_account_key = T0ALPHA` | ✓&nbsp;Reconnect<br>**●&nbsp;Switch&nbsp;on&nbsp;capture** |
| 3 | 09:33 | Switches on Allow saving from Slack | the Capture tab (⑧) sets `capture_enabled`, `capture_kinds ["note"]`; security event | ✓&nbsp;Switch&nbsp;on&nbsp;capture |
| 4 | 10:00 | Sam tries Save to CapHive | the inbound endpoint (①) verifies; the connection finder (②) finds Alpha; the sender matcher (③) finds no user | Sam refused privately; Activity Skipped |
| 5 | 10:05 | Raj: Save to CapHive on Asha's message | ① → ② → ③ (`users.info` → raj@alphacap.com → Raj; link cached); the Slack adapter (⑦) opens the form | **●&nbsp;Pick&nbsp;investor** |
| 6 | 10:05 | Raj types "Rhea" | the investor picker (⑤) returns Rhea Family Trust and Rhea Capital LLP | **●&nbsp;Pick&nbsp;investor** |
| 7 | 10:06 | Picks Rhea Family Trust, Save | the capture filer (⑥) builds the note through the record-type catalogue (④), checks `NotePolicy#create?` as Raj, saves, links, logs | ✓&nbsp;Pick&nbsp;investor<br>✓&nbsp;Saved |
| 8 | 11:00 | Meera edits the note in CapHive | — | Same as row 7 |
| 9 | 11:30 | Raj saves the same message again | the capture filer (⑥) sees the fingerprint differs | Refused "edited in CapHive" |
| 10 | 12:00 | Raj: `/caphive note Rhea: called back` | the investor picker (⑤) finds 2 matches → `prepare` → form with both | **●&nbsp;Pick&nbsp;investor** |

```
Slack (private to Raj)
  Saved to Rhea Family Trust as a note dated Nov 20, 2026. Open in CapHive
```

**What to notice**
- Row 4: a refusal is logged against the right firm's connection even though nothing was saved.
- Row 6: the picker is the user's Pundit scope, so the form can't offer what CapHive wouldn't.
- Row 9: a CapHive edit wins over Slack.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Verify, then route by workspace | Signature first; the workspace key picks the firm | [①](#①-inbound-endpoint) [②](#②-connection-finder) |
| 2 | Act as the matched CapHive user | Email match in the connection's entity; existing policies decide | [③](#③-sender-matcher) [⑥](#⑥-capture-filer) |
| 3 | Record types are a catalogue | Note now; Task and Event plug in with fields, owner types and a policy action | [④](#④-record-type-catalogue) |
| 4 | Save once, CapHive edits win | Link + fingerprint | [⑥](#⑥-capture-filer) |
| 5 | Slack is just an adapter | Payload shapes, modal and replies live only in ⑦ | [⑦](#⑦-slack-adapter) |

### Extending: tasks, events, Teams, WhatsApp

Nothing below is built in this change. The tables show each addition is a catalogue entry or an
adapter, not a foundation change.

**Record types**

| Kind | Model (exists) | Owner types | Fields in the form | Build | Policy checked | Fingerprint | Next change |
|---|---|---|---|---|---|---|---|
| `note` (built) | `Note` | `Investor` | owner, date, text | `Note(owner:, user:, on:, details:, tags:)` | `NotePolicy#create?` / `#update?` | plain text of `details` | — |
| `task` | `Task` (`details`, `due_date`, `assigned_to_id`, polymorphic owner) | `Investor`, `Fund` | owner, text, due date, assignee (user picker from `entity.employees.active`) | `Task(owner:, user:, details:, due_date:, assigned_to_id:)` | `TaskPolicy#create?` | details + due + assignee | `slack-capture-tasks-events` |
| `event` | `Event` (`title`, `start_time`, `end_time`, `all_day`, polymorphic owner) | `Investor`, `Fund` | owner, title, start, end or all-day | `Event(owner:, user:, title:, start_time:, end_time:)` | `EventPolicy#create?` | title + times | `slack-capture-tasks-events` |

- The Slack form gains a first "Save as" radio built from `capture_kinds`. `/caphive task …` and
  `/caphive event …` reuse the `<owner>: <rest>` parse, with kind-specific parsing of the rest
  (`due Nov 28 @Raj`, `Nov 25 15:00-15:30`).
- A second owner type (Fund) makes the picker search across the kind's owner types, each
  through its own policy scope.

**Sources**

| Source | How captured | Verification | Workspace key | Sender email from | Adapter work |
|---|---|---|---|---|---|
| Slack (built) | message shortcut, `/caphive` | `X-Slack-Signature` v0 HMAC + timestamp | team id | `users.info` | — |
| Microsoft Teams | message extension action, bot mention | Bot Framework JWT (Microsoft keys) | tenant id | Graph `user.mail` | `TeamsProvider` capture members + Adaptive Card form |
| WhatsApp | message to the CapHive number: `note Rhea: …` | Meta `X-Hub-Signature-256` (existing WhatsApp webhook) | phone number id | sender phone → user's phone | `WhatsAppProvider`; picker via numbered reply |

**FAQ**

| Question | Answer |
|---|---|
| Why not reuse the existing Gmail and Outlook add-in "filings" API? | Those authenticate a CapHive user directly with a Doorkeeper token in an add-in. Chat platforms send server-to-server requests signed by the platform, so the sender must be matched. Both end in normal policies. |
| Why investors only? | Notes today hang off `Investor`, `DealInvestor` or `User`. Investor is the demo story. `DealInvestor` is a catalogue owner-type addition. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    IN["① IntegrationInboundController<br/>+ provider.verify_inbound!<br/>+ IntegrationInboundRateLimit<br/><i>accepts only signed requests</i>"]:::new
    CF["② IntegrationCaptureConnectionFinder<br/><i>workspace key to one connection</i>"]:::new
    SM["③ IntegrationSenderMatcher<br/><i>external user to CapHive user</i>"]:::new
    CAT["④ IntegrationCaptureKinds<br/>+ NoteCapture<br/><i>what can be created</i>"]:::new
    OP["⑤ IntegrationOwnerPicker<br/><i>policy-scoped search</i>"]:::new
    FI["⑥ IntegrationCaptureFiler<br/>+ IntegrationRecordLink<br/><i>build, authorize, save once</i>"]:::new
    AD["⑦ SlackProvider (capture)<br/>+ SlackCaptureViews<br/>+ SlackTextConverter<br/><i>Slack shapes and replies</i>"]:::mod
    UI["⑧ IntegrationConnectionsController#capture<br/>+ Capture tab + IntegrationSyncRun<br/><i>switch and history</i>"]:::mod
    AD -- "Rack request" --> IN
    IN -- "InboundRequest" --> CF
    CF -- "IntegrationConnection" --> SM
    SM -- "User" --> FI
    CAT -- "kind.build /<br/>policy_action" --> FI
    OP -- "Investor" --> FI
    FI -- "CaptureResult" --> AD
    FI -- "sync run<br/>kind capture" --> UI
    click IN "#①-inbound-endpoint" "Open card ①"
    click CF "#②-connection-finder" "Open card ②"
    click SM "#③-sender-matcher" "Open card ③"
    click CAT "#④-record-type-catalogue" "Open card ④"
    click OP "#⑤-investor-picker" "Open card ⑤"
    click FI "#⑥-capture-filer" "Open card ⑥"
    click AD "#⑦-slack-adapter" "Open card ⑦"
    click UI "#⑧-capture-tab-and-activity" "Open card ⑧"
```

Colour: **green** new; **amber** modified (from `integration-connections`). File list: [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Inbound endpoint | `IntegrationInboundController#create`, `provider.verify_inbound!`, `IntegrationInboundRateLimit` | verifies, rate-limits, parses to `InboundRequest`, dispatches, renders | request (no session) | genuine? too many? | [card ①](#①-inbound-endpoint) |
| ② | Connection finder | `IntegrationCaptureConnectionFinder` | workspace key → one capture-on connection | per request | which firm? usable? | [card ②](#②-connection-finder) |
| ③ | Sender matcher | `IntegrationSenderMatcher` | external user → active user of the entity, cached 24h | per request | who? | [card ③](#③-sender-matcher) |
| ④ | Record-type catalogue | `IntegrationCaptureKinds`, `NoteCapture` | defines fields, owner types, build, policy action, fingerprint | inside ⑥ | allowed kind? | [card ④](#④-record-type-catalogue) |
| ⑤ | Investor picker | `IntegrationOwnerPicker` | search and find within the user's policy scope | search, prepare, save | which owners? | [card ⑤](#⑤-investor-picker) |
| ⑥ | Capture filer | `IntegrationCaptureFiler`, `IntegrationRecordLink` | build or update, authorize as user, save, link, log | save | create, update or refuse? | [card ⑥](#⑥-capture-filer) |
| ⑦ | Slack adapter | `SlackProvider` capture members, `SlackCaptureViews`, `SlackTextConverter`, `SlackClient#views_open` / `#users_info` | parses payloads, builds the modal, converts text, renders replies | per request | which action? | [card ⑦](#⑦-slack-adapter) |
| ⑧ | Capture tab and Activity | `IntegrationConnectionsController#capture`, `_capture` tab, `IntegrationSyncRun` (kind `capture`) | admin switch; history | request | — | [card ⑧](#⑧-capture-tab-and-activity) |

### One run, end to end

```mermaid
sequenceDiagram
    participant S as Slack
    participant C as IntegrationInboundController
    participant P as SlackProvider
    participant F as ConnectionFinder
    participant M as SenderMatcher
    participant O as OwnerPicker
    participant FI as CaptureFiler
    participant N as Note
    S->>C: POST /integrations/inbound/slack (view_submission)
    C->>P: verify_inbound!(request)
    C->>P: parse_inbound(request)
    P-->>C: InboundRequest(save, note, T0ALPHA, U0RAJ, …)
    C->>F: call(provider, T0ALPHA)
    F-->>C: connection (Alpha, capture on)
    C->>M: call(connection, U0RAJ)
    M-->>C: Raj
    C->>O: find(Raj, investor_id)
    O-->>C: Rhea Family Trust
    C->>FI: call(connection, Raj, note, Rhea, attrs, source)
    FI->>N: build, NotePolicy create? as Raj, save
    FI-->>C: CaptureResult(saved, note)
    C->>P: render(result)
    P-->>S: response_action update (Saved to …)
```

### Lifecycles

**Capture switch** (stored: `settings["capture_enabled"]`)

```mermaid
stateDiagram-v2
    [*] --> not_ready: connection lacks scopes
    not_ready --> off: reconnect grants<br/>scopes
    [*] --> off: new connection<br/>with scopes
    off --> on: admin switches on
    on --> off: admin switches off
    on --> not_ready: reconnect without<br/>scopes
```

- `not_ready` is derived (`capture_ready?` false). `off` / `on` are stored.

**Capture run** (an `integration_sync_runs` row with kind `capture`): created as `running`, then
`succeeded` (saved) or `skipped` (refused, with a reason). There is no `queued` state, because
it is synchronous. `prepare` and `search` don't create runs. Refusals at `prepare` do.

### What users see

| Where | Today | After this change | Who |
|---|---|---|---|
| Slack message ⋯ menu | — | **Save to CapHive** | Workspace members |
| Slack message box | — | `/caphive` | Workspace members |
| Slack modal | — | Save to CapHive form | The sender |
| Connection page | Events, Activity | + **Capture** tab; reconnect banner when not ready | Company admins |
| Investor › Notes | notes | + notes tagged `slack` with a source line | As today |
| Security Events | — | Integration capture switched on / off | Admins |

**Main journey** is the proposal's [Part B](proposal.md#part-b-every-time). The Capture tab:

```
( Events ) ( Capture ) ( Activity )
 Allow saving from Slack        [ on ]  ①
 Save as: ☑ Note ☐ Task (coming soon) ☐ Event (coming soon)   ②
```

| Step | The user… | They see |
|---|---|---|
| ① | toggles | flash "People in Alpha Capital's Slack can now save messages to CapHive." |
| ② | reads | Task and Event greyed "coming soon" |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Capture tab | tab pane | `funds/_owner_fund_details` pane; toggle `.ios-toggle` | (connection page) | Events · Capture · Activity | toggle = stream replacing the pane + flash | none | none | none | ⓘ on title; tooltip on each kind; not-ready info box | inherits |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One provider-agnostic inbound endpoint per connector: `POST /integrations/inbound/:provider` | Slack has one Request URL per app; routing is by workspace inside |
| D2 | Workspace key stored in a new indexed column | JSON lookups differ between sqlite (test) and MySQL |
| D3 | Sender matched by email within the connection's entity, cached as a record link, re-checked after 24h | No new table; deactivations take effect within a day, and immediately at the user check |
| D4 | Authorize with the existing policies as the matched user | No second permission system |
| D5 | Record types in a code catalogue with a small contract | Task and Event plug in; nothing constantized from payloads |
| D6 | Save once via a record link plus a content fingerprint; CapHive edits win | Granola's rule; prevents duplicates and overwrites |
| D7 | Synchronous within Slack's 3 s, ≤ 2 Slack calls per request | Slack requires it for modals and slash replies |
| D8 | Plain-text storage with escaped HTML and a source line | Untrusted text never becomes markup |
| D9 | Per-connection capture switch, off by default, admin only, security-evented | Firm opts in; matches the investor-details opt-in |
| D10 | Phase 1 proven with a test-only "Test messenger" connector | Foundation is connector-neutral by test, not by claim |

#### D1. One inbound endpoint per connector

- **Problem:** Slack sends commands, shortcuts, suggestions and submissions to app-level URLs, not per connection.
- **Decision:** `IntegrationInboundController#create` at `POST /integrations/inbound/:provider`.
  The provider comes from `IntegrationProviders.fetch` (404 if unknown or without `:capture`).
  `skip_before_action :authenticate_user!` and CSRF. `verify_authorized` / `verify_policy_scoped`
  are excluded with the written reason "authenticated by provider signature; authorization is
  done per record as the matched user (⑥)".
- **Why:** one URL to register per Slack app and region. The same controller serves Teams and WhatsApp later.
- **Not chosen:** a per-connection token URL like Zoho Sign's (`/zoho_sign/webhooks/:token`), because Slack can't vary the URL per workspace.
- **Where:** ①.

#### D2. Workspace key column

- **Problem:** find connections for team `T0ALPHA` quickly in both databases.
- **Decision:** add `integration_connections.inbound_account_key` (string 100) with index
  `[provider, inbound_account_key]`. Slack sets it to `team.id` on connect and reconnect. A
  backfill derives it from `external_account_id` (`T0ALPHA/C0FUND` → `T0ALPHA`).
- **Why:** an indexed equality lookup, portable across databases.
- **Not chosen:** JSON path query on `settings`, which is not portable or indexable in sqlite.
- **Where:** ②, migration.

#### D3. Sender matching

- **Problem:** the request says "U0RAJ", and CapHive needs a user.
- **Decision:** `IntegrationSenderMatcher` looks up the link (local `User`, external `User`,
  `U0RAJ`) on the connection. If it is missing or older than 24h, it calls
  `provider.lookup_user_email`. It then finds `entity.employees.active.find_by(email:)`
  (case-insensitive), and links with fingerprint = SHA-256 of the lower-cased email. Every
  request also checks that the linked user is still active and in the entity.
- **Why:**
  - Reuses record links.
  - The user check catches deactivation at once. The 24h re-check catches email changes on the Slack side.
- **Not chosen:**
  - Asking users to link accounts through OAuth sign-in: better proof, but heavy for a demo. Listed as an open question.
  - Matching on display name: not unique.
- **Where:** ③.

#### D4. Existing policies decide

- **Problem:** what may a Slack sender create?
- **Decision:** the owner comes from `Pundit.policy_scope!(user, Investor)`. The record is built
  then checked with `Pundit.policy!(user, record).public_send(kind.policy_action)`, where the
  action is allowlisted `:create?` / `:update?`.
- **Why:** identical to the UI. A permissions change in CapHive applies to Slack automatically.
- **Not chosen:** a capture-specific permission, which would be a second source of truth.
- **Where:** ⑤⑥.

#### D5. Record-type catalogue

- **Problem:** notes now, tasks and events next, without touching the pipeline.
- **Decision:** `IntegrationCaptureKinds::CATALOGUE = { "note" => NoteCapture }`. Each kind
  implements `key`, `label`, `owner_types`, `form_fields`, `build(user:, owner:, attrs:)`,
  `apply(record, attrs)`, `policy_action(new_record?)`, `fingerprint(record)`, `validate(attrs)`
  and `summary(record)`.
- **Why:** this is the second axis of extension, mirroring the provider registry.
- **Not chosen:** `case kind` branches in the filer, which would rot.
- **Where:** ④.

#### D6. Save once, CapHive edits win

- **Problem:** double saves, and a re-save overwriting a colleague's edit.
- **Decision:** link (local record, external `Message`, `channel/ts`) with fingerprint =
  `kind.fingerprint(record)` after save. On re-save, compare the current fingerprint with the
  stored one, and refuse if they differ. Slash commands have no message id, so each one creates
  a new note.
- **Why:** this is the Granola "detached" rule, with no extra column.
- **Not chosen:** always overwrite (loses edits) or always create (duplicates).
- **Where:** ⑥, `IntegrationRecordLink`.

#### D7. Synchronous within 3 seconds

- **Problem:** Slack drops `views.open` triggers after 3 s and expects command replies in 3 s.
- **Decision:**
  - Everything runs in the request.
  - Slack HTTP timeouts are 1.0 s open and 1.2 s read.
  - At most one `users.info` call (sender, only on a cache miss) plus one `views.open`.
  - Mention names come from a 24h `Rails.cache` of `users.info` results. An uncached mention
    renders as "@member" rather than adding calls (see Risks).
- **Why:** this is a hard platform constraint.
- **Not chosen:** acknowledging, then running a job with `response_url`. That works for
  commands but not for opening modals.
- **Where:** ①⑦.

#### D8. Plain text, escaped

- **Problem:** Slack text is untrusted and Note `details` is rich text.
- **Decision:** `SlackTextConverter` produces plain text. `NoteCapture` sets `details` to
  `ERB::Util.html_escape(text)` with newlines turned into `<br>`. It then appends the source line
  as HTML whose only dynamic parts are escaped names and a permalink built from a validated team
  domain (`/\A[a-z0-9-]+\z/`), channel and ts.
- **Why:** no markup injection; the link can only point at `*.slack.com`.
- **Where:** ④⑦.

#### D9. Capture switch

- **Problem:** firms must opt in to inbound data.
- **Decision:** `PATCH /integration_connections/:id/capture` with policy `configure_capture?`
  (company admin, flag on). It sets `settings["capture_enabled"]` and `capture_kinds`
  (∩ catalogue), refused unless `provider.capture_ready?(connection)`. It records
  `integration.capture_on` / `_off`.
- **Where:** ⑧.

#### D10. Test messenger

- **Decision:** `features/support/integrations/test_messenger_provider.rb` registers a `:capture`
  connector with HMAC signing and canned emails, through `IntegrationProviders.register_for_test!`.
- **Why:** phase 1's features prove ①–⑥ with no Slack code. Phase 2 adds only ⑦.

**FAQ**

| Question | Answer |
|---|---|
| Why is the sender's own email shown in the refusal? | It tells them exactly what to fix. It is shown only to them (ephemeral). |
| Can a Slack guest from another company save? | Only if their email matches an active user of the firm, which is the same as a login. |

---

## 3. One card per box

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | Tasks and calendar events built in this change (`TaskCapture`, `EventCapture`, "Save as" in the form, `/caphive task` and `/caphive event`), not a follow-up | User decision for M1; the pipeline didn't change, as *Extending* predicted |
| 2 | Pipeline code in `app/packs/integrations/capture/` (flat class names; `IntegrationCapture` dispatches) | One folder for the connector-neutral part; every pack folder is an autoload root |
| 3 | The endpoint is an `ActionController::API` controller | No session, cookies or CSRF exist at all, rather than being skipped one by one |
| 4 | `verify_inbound!` also accepts the simulated Slack app's secret, and the request is then marked simulated: the finder only routes it to simulated connections (and real-secret requests only to real ones) | The simulated secret is in the code; it must never reach a real workspace |
| 5 | Rate limit and single use counted in Redis, not `Rails.cache` | `Rails.cache` is a null store in test |
| 6 | Capture settings (`capture_enabled`, `capture_kinds`) live in `settings`; only `inbound_account_key` is a column | Only the routing key is queried |
| 7 | Links use `external_type` `Message:<kind>`, so one message can be saved once as a note and once as a task | The local unique index is per external type |
| 8 | A shortcut's refusal is posted to `response_url` only for real connections; it is also in the HTTP answer | The simulated workspace must never call the network |
| 9 | The Capture tab is its own lazy tab (`capture_tab`); a not-ready connection gets 422 with the reconnect sentence | Matches the design's ⑧ |
| 10 | Several matches render a `static_select` of those investors; none or a typed search use `external_select` | Slack can't preset options on an external select (E15) |

### ① Inbound endpoint

| Owns | Reads / receives | Produces |
|---|---|---|
| route, controller, rate limit | raw request | `InboundRequest`; rendered reply |

```mermaid
flowchart TD
    R["POST /integrations/inbound/:provider"] --> P{"provider known<br/>and capture?"}
    P -- "no" --> N404["404"]
    P -- "yes" --> V{"verify_inbound!<br/>signature + 5 min"}
    V -- "fail" --> N401["401, nothing logged"]
    V -- "ok" --> RL{"≤ 60 per minute<br/>for this workspace?"}
    RL -- "no" --> N429["429"]
    RL -- "yes" --> D["parse, then dispatch<br/>help / prepare /<br/>search / save"]
```

- The raw body is read once (`request.raw_post`) for the signature, before params parsing is relied on.
- Rate limit: a `Rails.cache.increment` counter keyed by provider + workspace + minute.

**Worked examples:** X1, X2, X14, X16.

**FAQ**

| Question | Answer |
|---|---|
| Why not rack-attack? | The workspace id is inside the signed body. Counting after verification also avoids letting unsigned junk consume a workspace's quota. |

### ② Connection finder

| Owns | Reads / receives | Produces |
|---|---|---|
| routing rules | provider key, workspace key | connection, or a refusal reason |

| Matches (capture on) | Result |
|---|---|
| none, and none at all for the workspace | `not_connected` |
| none, but some with capture off | `capture_off` |
| connections in ≥ 2 entities | `ambiguous_firm` |
| ≥ 1 in one entity | oldest by `connected_at` |
| chosen one not deliverable | `needs_attention` |
| entity flag off | `integrations_off` |
| not `capture_ready?` | `missing_permissions` |

**Worked examples:** E7, X3–X7, X15.

### ③ Sender matcher

| Owns | Reads / receives | Produces |
|---|---|---|
| user links (local `User`) | connection, external user id | `User` or `no_user(email)` |

**Worked examples:** H5, E1, X8–X10.

**FAQ**

| Question | Answer |
|---|---|
| Two CapHive users with the same email? | Not possible: `users.email` is unique. |

### ④ Record-type catalogue

| Owns | Reads / receives | Produces |
|---|---|---|
| `CATALOGUE`, `NoteCapture` | kind key, attrs | built record, validation errors, fingerprint |

`NoteCapture`: owner types `["Investor"]`; fields `owner_id`, `on` (default `Time.zone.today`),
`text` (1–10,000 chars after trim); `tags` = provider key; policy `create?` / `update?`;
fingerprint = SHA-256 of `details.to_plain_text`; summary "Note saved · <investor> · by <user>".

**Worked examples:** H1, E3–E6, E10, E11.

### ⑤ Investor picker

| Owns | Reads / receives | Produces |
|---|---|---|
| search and find | user, text or id | ≤ 20 investors, or one |

- `Pundit.policy_scope!(user, Investor).where(entity_id: connection.entity_id).where("investor_name LIKE ?", "%#{sanitize_sql_like(q)}%").order(:investor_name).limit(20).pluck(:id, :investor_name)`.
- Exact match for commands is a case-insensitive equality within the same scope.
- An id outside the scope gives `no_access`, with the same message whether the investor exists or not (X11, X12, X17).

**Worked examples:** H2, X11, X12, X17.

### ⑥ Capture filer

| Owns | Reads / receives | Produces |
|---|---|---|
| save-once decision, authorization, link, run | connection, user, kind, owner, attrs, source | `CaptureResult(saved / updated / refused, record, message)` |

```mermaid
flowchart TD
    A["save"] --> K{"kind in connection's<br/>capture_kinds?"}
    K -- "no" --> R1["refuse: can't save yet"]
    K -- "yes" --> V{"kind.validate"}
    V -- "errors" --> R2["refuse with message"]
    V -- "ok" --> L{"link for source?"}
    L -- "no / record gone" --> B["build"]
    L -- "yes" --> F{"fingerprint<br/>unchanged?"}
    F -- "no" --> R3["refuse: edited<br/>in CapHive"]
    F -- "yes" --> U["apply attrs"]
    B --> P{"policy as user"}
    U --> P
    P -- "no" --> R4["refuse: no access"]
    P -- "yes" --> S["save in a transaction,<br/>link! / touch_sync!"]
    S --> RUN["sync run succeeded"]
```

- The save and the link run in one DB transaction, with no HTTP inside. The run is written after commit.

**Worked examples:** H1, H3, E2, E10, X11.

### ⑦ Slack adapter

| Owns | Reads / receives | Produces |
|---|---|---|
| payload parsing, modal JSON, text conversion, replies, scope check | Slack requests | `InboundRequest`; HTTP replies; `views.open` calls |

| Slack request | Action | Reply |
|---|---|---|
| slash `/caphive help` | help | 200 JSON `{response_type: "ephemeral", text}` |
| slash `/caphive note X: t` with 1 match | save | ephemeral "Saved to …" |
| slash with 0 or several matches | prepare | `views.open` (trigger_id), then 200 empty |
| slash without colon | — | ephemeral usage |
| `message_action` (callback `save_to_caphive`) | prepare | `views.open`, 200 empty |
| `block_suggestion` | search | 200 `{options: [...]}` |
| `view_submission` | save | 200 `{response_action: "update", view: saved}`, or `{response_action: "errors", errors: {field: msg}}` |

- Scopes requested from now on: `incoming-webhook,commands,users:read,users:read.email`.
  `capture_ready?` checks these against `settings["granted_scopes"]`.
- The modal `private_metadata` carries only `{source: "C0FUND/1732086000.123456", poster, place, kind}`.
  It is re-validated on submit, with the channel and ts format checked.
- Old-scope connections: refusals are rendered as ephemeral messages (X15).

**Worked examples:** H6–H10, E12–E18, X15, X16.

### ⑧ Capture tab and Activity

| Owns | Reads / receives | Produces |
|---|---|---|
| `#capture` action, `_capture` pane | connection | settings change, security event; runs listed in Activity |

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| `PATCH /integration_connections/:id/capture` | capture | `configure_capture?`; refuse if not `capture_ready?`; set `capture_enabled`, `capture_kinds ∩ catalogue` | stream (pane + flash) |

**Worked examples:** H4, E8, E9, X13.

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace Inbound {
        class IntegrationInboundController {
            <<Controller>>
            +create()
        }
        class IntegrationInboundRateLimit {
            <<Service>>
            +allow!(provider, account_key)$
        }
        class InboundRequest {
            <<Value>>
            action
            kind
            account_key
            external_user_id
            text
            on
            owner_id
            query
            source
            reply_context
        }
        class IntegrationCaptureConnectionFinder {
            <<Service>>
            +call(provider, account_key)$
        }
        class IntegrationSenderMatcher {
            <<Service>>
            +call(connection, external_user_id)$
        }
        class IntegrationOwnerPicker {
            <<Service>>
            +search(connection, user, kind, query)$
            +find(connection, user, kind, id)$
            +exact(connection, user, kind, name)$
        }
        class IntegrationCaptureFiler {
            <<Service>>
            +call(connection, user, kind, owner, attrs, source)$
        }
        class CaptureResult {
            <<Value>>
            status
            record
            message
        }
    }
    namespace Kinds {
        class IntegrationCaptureKinds {
            <<Service>>
            +CATALOGUE$
            +fetch(key)$
        }
        class NoteCapture {
            <<Service>>
            +owner_types()
            +build(user, owner, attrs)
            +apply(record, attrs)
            +policy_action(new_record)
            +fingerprint(record)
            +validate(attrs)
            +summary(record)
        }
    }
    namespace Slack {
        class SlackProvider {
            <<Service>>
            +verify_inbound!(request)
            +parse_inbound(request)
            +render(result, inbound)
            +capture_ready?(connection)
            +lookup_user_email(connection, user_id)
        }
        class SlackCaptureViews {
            <<Service>>
            +form(defaults)$
            +saved(result)$
            +options(investors)$
        }
        class SlackTextConverter {
            <<Service>>
            +call(text, files_count)$
        }
    }
    IntegrationInboundController --> SlackProvider
    IntegrationInboundController --> IntegrationInboundRateLimit
    IntegrationInboundController --> IntegrationCaptureConnectionFinder
    IntegrationInboundController --> IntegrationSenderMatcher
    IntegrationInboundController --> IntegrationOwnerPicker
    IntegrationInboundController --> IntegrationCaptureFiler
    IntegrationCaptureFiler --> IntegrationCaptureKinds
    IntegrationCaptureKinds --> NoteCapture
    SlackProvider --> SlackCaptureViews
    SlackProvider --> SlackTextConverter
```

### Data model and schema changes

```mermaid
erDiagram
    integration_connections ||--o{ integration_record_links : "remembers"
    integration_connections ||--o{ integration_sync_runs : "logs"
    integration_connections {
        bigint id PK
        string provider
        string inbound_account_key "NEW"
        json settings "capture_enabled, capture_kinds, granted_scopes"
    }
    integration_record_links {
        string local_type "User or Note"
        bigint local_id
        string external_type "User or Message"
        string external_id
        string fingerprint
    }
    integration_sync_runs {
        string kind "NEW value capture"
        string trigger "NEW value inbound"
    }
```

**Indexes:** new `integration_connections [provider, inbound_account_key]`.

**Schema changes**

**`integration_connections`** (existing, from `integration-connections`): routes inbound requests.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `inbound_account_key` | Added, string 100, nullable | The other system's workspace or tenant id (Slack team id) |
| `[provider, inbound_account_key]` | New index | ②'s lookup per request |

**Changes to existing models:**
- `IntegrationConnection`: `capture_enabled?`, `capture_kinds`, `granted_scopes` readers over `settings`.
- `IntegrationSyncRun`: kind `capture`, trigger `inbound` added to the allowlists.
- `IntegrationRecordLink`: no change (new type values `User`, `Message`).
- `Note`: no change.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ⑦ → ① | Rack request at `/integrations/inbound/slack` | nothing trusted before `verify_inbound!` |
| ① → ② | `(provider_key, account_key)` | ② never reads the payload |
| ② → ③ | connection | ③ only searches `connection.entity` |
| ③ → ⑥ | `User` (active, same entity) | ⑥ re-checks nothing about identity |
| ④ → ⑥ | kind contract | ⑥ calls only allowlisted policy actions |
| ⑤ → ⑥ | `Investor` from the user's scope | ids from the payload always go through `find` |
| ⑥ → ⑦ | `CaptureResult` | ⑦ renders; never writes |
| ⑥ → ⑧ | `IntegrationSyncRun` kind `capture` | append-only |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Slack reply ("Saved to …", refusals, help) | each capture request | the sender only (ephemeral or their own modal) | Slack | No | On | Per request |
| Investors / internal CapHive emails | — | — | — | — | — | **None.** No email, bell or WhatsApp is sent to investors or users. Notes from Slack behave like notes typed in CapHive (no existing note notification fires) |

### Cross-cutting concerns

#### Transactions and queries

- Save: one transaction (note + rich text + link). The run row is written after it. No HTTP inside.
- Per request: connection lookup (1), sender link (1) plus user (1), picker (1), note save (rich text: about 3), link (1), run (1).

#### Exception handling and monitoring

| Failure | Who is told | Channel | Detail |
|---|---|---|---|
| Signature or timestamp | nobody | 401 | info log with provider and IP |
| Refusals ②③⑤⑥ | sender | Slack ephemeral or modal | Skipped run with the reason |
| Slack API timeout on `views.open` / `users.info` | sender sees Slack's generic error | — | warn log; Skipped run "Slack didn't respond in time" |
| Unexpected error | engineering | ExceptionNotifier | 200 with "Something went wrong saving to CapHive." so Slack doesn't retry |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All inside `app/packs/integrations` (connections/ + slack/); depends on `core` for `Note`, `Investor` | packwerk | all |
| 2 | Thin controllers | Controller verifies, dispatches, renders; logic in services | `ZohoSignWebhooksController` | ① |
| 3 | Deep modules | Two catalogues (providers, kinds), each with a small contract | `IntegrationProviders` | ④⑦ |
| 4 | Reuse before you add | `IntegrationRecordLink`, `IntegrationSyncRun`, Pundit policies and scopes, `SecurityEvents`, `.ios-toggle`, `EmailDateLocalization` format for Slack dates. **Flag:** `integration_connections` gains a column | listed | ③⑤⑥⑧ |
| 5 | Configuration as data | Capture switch and kinds per connection | — | ⑧ |
| 6 | Explicit state machines | Capture switch states derived and stored as drawn | — | ⑧ |
| 7 | Append-only audit | Runs written once; links updated only via `touch_sync!` | — | ⑥ |
| 8 | Background work | Not used: Slack's 3 s contract forces synchronous work, so it is kept small | — | ① |
| 9 | Notifications | None added | — | — |
| 10 | UI | One tab pane; Turbo stream; no new CSS | `funds/_owner_fund_details` | ⑧ |
| 11 | Queries and data | Policy-scoped search with `sanitize_sql_like`, limit 20, `pluck` | — | ⑤ |
| 12 | AI | Not needed | — | — |
| 13 | Rollout | Off by default per connection; needs `enable_integrations`; phased (foundation, then Slack) | — | all |
| 14 | YAGNI / DRY | Task and Event are designed, not built; one owner type | — | ④ |

#### Performance

**Query budget**

| Page / frame / job | Rows | Queries (budget) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Inbound `help` | — | ≤ 2 | — | — |
| Inbound `search` | ≤ 20 | ≤ 6 | `pluck(:id, :investor_name)` | no model loads |
| Inbound `prepare` | 1 | ≤ 8 | link lookup for already-saved | — |
| Inbound `save` | 1 | ≤ 14 | — | — |
| Capture tab | 1 | ≤ 4 | — | — |

- Slack's 3 s limit: the DB budget is under about 50 ms, with Slack calls ≤ 2 × 1.2 s worst case (D7).

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | Inbound: `Pundit.policy!(matched_user, record)` with allowlisted action; investors via `policy_scope!`. Controller excluded from `verify_authorized` with the written reason (D1). Capture tab: `configure_capture?` | ①⑤⑥⑧ | X11, X12, X13 |
| 2 | Tenant isolation | Entity from the connection only; user and investor constrained to it; links scoped by connection | ②③⑤ | X5, X10, X12 |
| 3 | Mass assignment | Inbound attrs built field by field from the kind's `form_fields`; Capture tab permits `capture_enabled`, `capture_kinds: []` | ④⑧ | E10, X13 |
| 4 | No code from data | Provider via `IntegrationProviders.fetch`; kind via `IntegrationCaptureKinds.fetch`; policy action allowlisted | ①④ | E10 |
| 5 | Injection | `sanitize_sql_like` + bound params in search; text escaped before rich text | ⑤④ | E3 |
| 6 | Background jobs | N/A: no jobs (synchronous by design) | — | — |
| 7 | Files and documents | Slack files never fetched; count only | ⑦ | E14 |
| 8 | AI / LLM | N/A: no AI | — | — |
| 9 | Webhooks, tokens, links | Slack v0 HMAC over `v0:timestamp:body` with the app signing secret, constant-time compare, 5-minute window; permalink host fixed to `*.slack.com` with a validated team domain | ①⑦ | X1, X2, X16 |
| 10 | Rate limiting and cost | 60 per minute per workspace after verification | ① | X14 |
| 11 | Audit and logging | Run per save or refusal; security events for the capture switch; signing headers and payload text not logged | ⑥⑧ | H1, E8, H4 |
| 12 | Verification | Brakeman, bundler-audit; `features/security/integrations_capture.feature` | — | X5, X10–X13, X16 |
| 13 | Stored paths and merge fields | N/A | — | — |
| 14 | File names from data | N/A: no files | — | — |
| 15 | Hosts and URLs | "Open in CapHive" links from `Entity#safe_sub_domain`; Slack API calls to `slack.com` only | ⑦ | H7 |
| 16 | Enforce at the endpoint | Capture switch refused server-side when not ready; kinds outside the catalogue refused at save | ⑥⑧ | E9, E10 |
| 17 | Impersonation | N/A for inbound (no CapHive session). Capture tab: support may toggle as with other non-credential settings, and it is audited | ⑧ | — |
| 18 | Second person on money | N/A | — | — |
| 19 | Verification flags | N/A | — | — |
| 20 | Security events | `integration.capture_on` (alert), `integration.capture_off` | ⑧ | H4 |
| 21 | PII and secrets | Signing secret in credentials; sender email stored only as a SHA-256 fingerprint; refusal run reason includes the sender's email (admin-only Activity, covered by `DevPiiScrubber` for `integration_sync_runs.error_message`) | ③⑥ | E8 |
| 22 | Emails that carry access | N/A: no emails | — | — |
| 23 | Front end | Note shows escaped text; modal content is Slack-rendered plain_text | ④⑦ | E3 |
| 24 | Inbound and switch-on | Signature mandatory, no log-only mode; capture off by default per connection | ①⑧ | X1, H4 |

### Worked examples

Every H/E/X row lives in [business-rules.md](business-rules.md): H1–H10, E1–E18, X1–X17.

### Testing

- Cucumber only. Phase 1 uses the test-only **Test messenger** connector (D10). Phase 2 drives
  CapHive's real inbound endpoint with `SlackMockCaller` (integration-simulated-systems D10), which
  builds and signs real Slack payloads, and answers CapHive's calls to Slack's Web API (`users.info`,
  `views.open`) with `SlackMockApi`, so no WebMock stubs are needed. Our code and endpoints stay
  real; only Slack is mocked.
- Reuses `integration-connections` factories and steps. New steps go in `integrations_capture_steps.rb`.
- Traceability: `# <ID> — <path>` on each scenario, and IDs on code branches.

### Risks and open questions

- Slack's 3 s limit with slow `users.info` → 1.2 s read timeout; sender cached 24h; mentions only from cache.
- Email-based identity can be spoofed if a Slack workspace lets users set any email without
  verification → Slack verifies emails for normal accounts. Guests and external users are matched
  only if their email equals a CapHive user's. An explicit "link your Slack account" sign-in is
  open question 1.
- Requests for two firms sharing one workspace are refused → support must keep capture on in only one firm.
- Note `details` rich text fingerprinting depends on `to_plain_text` stability → fingerprint the
  plain text, not the HTML.

| # | Open question | Current thinking | Status |
|---|---|---|---|
| 1 | Require users to link Slack to CapHive by signing in once (stronger than email) | Add if a client's security review asks; the matcher has one seam for it | Deferred |
| 2 | Capture onto DealInvestor and Fund | Catalogue owner-type additions | Deferred |

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| slack-app-capture-staging-in | staging_in | In the staging IN Slack app: add scopes `commands`, `users:read`, `users:read.email`. Add slash command `/caphive` and Interactivity (Request URL and Options Load URL both `https://<staging_in host>/integrations/inbound/slack`), plus message shortcut "Save to CapHive" (callback `save_to_caphive`). Copy the signing secret to `integrations.slack.signing_secret` in the region's credentials; restart | Slack only shows these if the app declares them | `/caphive help` answers in a test workspace |
| slack-app-capture-production-in | production_in | Same for the production IN app | Regions never share apps or secrets | Same |
| slack-app-capture-production-us | production_us | Same for the production US app | | Same |
| backfill-inbound-key | production | `bin/rails integrations:backfill_inbound_account_key` (dry run), then `EXECUTE=1` | Existing Slack connections need the workspace key | Count of Slack connections with a nil key is 0 |
| tell-demo-admins-reconnect | production | Message the demo firms' admins to Reconnect Slack, then switch on capture | New permissions need consent | Each demo connection shows the Capture switch |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | D3 (identity), D4 (policies) and D7 (3 s). Then card ⑥. |
| What does the tasks and events change add? | `TaskCapture`, `EventCapture`, a "Save as" field in the modal, `/caphive task` and `/caphive event` parsing. No pipeline change. |
