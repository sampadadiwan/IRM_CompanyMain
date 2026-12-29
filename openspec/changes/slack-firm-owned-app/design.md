# Slack: each firm's own Slack app — Design

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/) · [LLD](lld.md)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.

> **Zoom one picture.** Part 1 draws it in plain words; Part 2 redraws it with real names; Part 3
> has one card per box; Part 4 is reference. ①②③ mean the same box everywhere.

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
  - [① Setup page](#-setup-page)
  - [② Firm's Slack app](#-firms-slack-app)
  - [③ Connect](#-connect)
  - [④ Front door](#-front-door)
  - [⑤ Saving](#-saving)
  - [⑥ Alerts](#-alerts)
  - [⑦ Slack](#-slack)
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

- A firm-level record of the firm's own Slack app (its keys, a private capture address, the fixed workspace and the Saving check), replacing the region's shared Slack app credentials.
- The existing OAuth flow, capture pipeline and delivery job are reused; only where Slack's keys come from changes, plus an address in front of capture and a same-firm guard before delivery.
- The setup page follows the existing "connect by form" screen (`integration_webhooks/new`).

### The idea in one picture

```mermaid
flowchart LR
    U["① Setup page<br/>admin gets the app<br/>description, saves keys"]
    A["② Firm's Slack app<br/>keys, private address,<br/>workspace, check times"]
    C["③ Connect<br/>sign in with the firm's<br/>keys, welcome message"]
    F["④ Front door<br/>firm's address and<br/>firm's signature"]
    S["⑤ Saving<br/>note, task or event<br/>on an investor"]
    L["⑥ Alerts<br/>same-firm check<br/>before sending"]
    K["⑦ Slack<br/>the firm's workspace<br/>and channels"]
    U -- "keys" --> A
    A -- "client keys" --> C
    C -- "channel connection" --> L
    K -- "signed request" --> F
    A -- "signing secret" --> F
    F -- "verified request" --> S
    F -- "check times" --> A
    L -- "message" --> K
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph FIRM["One firm"]
        APP["Firm's Slack app"] --> KEYS["App keys"]
        APP --> ADDR["Capture address"]
        APP --> WS["Fixed workspace"]
        APP --> CHK["Saving check"]
    end
    subgraph CH["Per channel"]
        CONN["Slack connection"]
    end
    APP --> CONN
    DESC["App description"] --> APP
```

- The top box is one record per firm: everything Slack needs to trust and reach that firm.
- Each channel is an ordinary integration connection, as today, made through the firm's app.
- The app description is generated from the record; it is not stored.

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| Firm's Slack app | The firm's own Slack app, as CapHive knows it | Alpha Capital's "CapHive" app | `slack_apps` |
| App description | The Slack manifest (YAML) the firm creates its app from | name, `/caphive`, scopes, URLs | Not stored (generated) |
| App keys | Client ID, Client Secret, Signing Secret from Slack | `4829301746.7712093384` | `slack_apps.client_id`, `client_secret`, `signing_secret` (encrypted) |
| Capture address | Random path part that identifies the firm to Slack requests | `/integrations/inbound/slack/k3J9…` | `slack_apps.inbound_token` |
| Fixed workspace | The Slack workspace of the first successful connect | `T0CPAQPK6ET` "Alpha Capital" | `slack_apps.team_id`, `team_name` |
| Saving check | Last genuine request time and last failed-signature time | working · 14:02 | `slack_apps.last_verified_at`, `last_failed_at` |
| Slack connection | One channel; unchanged model | "Slack · #fund-ops" | `integration_connections` |
| Welcome message | The test message, now also sent on connect | "CapHive is connected…" | Activity entry (`integration_sync_runs`, kind test_message) |
| Same-firm guard | Delivery refuses an event whose firm differs from the connection's | — | Not stored |
| Simulated app | CapHive's mock Slack app for simulated connections; unchanged | `SlackMockCaller::SIGNING_SECRET` | Code |

#### Saving check

- **What:** two timestamps on the firm's app: the latest request that verified, the latest that reached the firm's address and failed the signature.
- **Why:** the Signing Secret is only used by Slack to sign requests to us; it can't be tested outbound. The first genuine request proves it.

| Trigger | Effect | Example |
|---|---|---|
| Verified request at the firm's address | `last_verified_at` = now | Raj's `/caphive help` at 14:02 |
| Bad signature at the firm's address | `last_failed_at` = now | Wrong secret pasted; Slack request at 14:05 |
| Secrets replaced | both cleared | Meera replaces the Signing Secret |
| App removed | record deleted | — |

**What it does NOT cover:** whether the sender is a CapHive user (that's capture's own reply and Activity entry); stale or unknown-address requests.

```mermaid
sequenceDiagram
    actor R as Raj
    participant SL as Slack
    participant FD as Front door
    participant AP as Firm's app
    R->>SL: /caphive help
    SL->>FD: POST .../slack/k3J9 (signed)
    FD->>AP: verify with signing_secret
    AP-->>FD: ok
    FD->>AP: last_verified_at = 14:02
    FD-->>SL: help text (ephemeral)
```

**Rules**
- Shown state is derived: never checked → "not checked yet"; `last_failed_at` > `last_verified_at` → warning; else working.
- Writes are throttled to one per minute per field, so a burst never writes per request.
- Shown only once the firm has at least one Slack connection.

#### Capture address

- **What:** a 32-character random token, unique per firm, in the request URL the app description gives Slack.
- **Why:** the firm is known *before* the signature is checked, so the right secret can be used and a failure can be shown to the right firm.
- **Not covered:** the token is not a secret; security comes from the signature. Knowing the token lets someone only cause a "couldn't be verified" warning (throttled).
- Created with the record; a removed app takes its token with it.

### Walkthrough: one example, start to finish

Alpha Capital (entity 17), Meera Shah (company admin), Raj Iyer (employee). Region IN. Legend: ✓ done · ● we are here (waiting on this, not done yet) · ○ not started.

```mermaid
timeline
    title 10 Dec 2026
    1340 : Meera opens Set up
    1345 : Keys saved
    1347 : Connect fails (secrets swapped)
    1350 : Keys fixed and fund-ops connected
    1402 : Raj types caphive help
    1510 : Call approved and alert posted
```

| # | When | What happens | Behind the scenes | Result&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
|---|---|---|---|---|
| 1 | 13:40 | Meera opens Integrations › Slack › Set up your Slack app | the setup page (①) creates the firm's Slack app (②) with a token | ✓&nbsp;Create&nbsp;app<br>**●&nbsp;Save&nbsp;keys**<br>○&nbsp;Connect&nbsp;a&nbsp;channel<br>○&nbsp;Check&nbsp;saving |
| 2 | 13:42 | Clicks Create app in Slack; Slack creates the app | the setup page (①) builds the prefilled link from the description | Same as row 1 |
| 3 | 13:45 | Pastes keys — Client Secret and Signing Secret swapped | the setup page (①) checks formats (both pass), saves to the firm's Slack app (②) | ✓&nbsp;Create&nbsp;app<br>✓&nbsp;Save&nbsp;keys<br>**●&nbsp;Connect&nbsp;a&nbsp;channel**<br>○&nbsp;Check&nbsp;saving |
| 4 | 13:47 | Connect; Slack consent; return | connect (③) exchanges the code with the firm's keys; Slack answers `bad_client_secret` | Same as row 3; alert "Slack didn't accept your app's Client ID or Client Secret…" |
| 5 | 13:49 | Replace secrets with the right ones | the setup page (①) stores them, clears check times on the firm's Slack app (②) | Same as row 3 |
| 6 | 13:50 | Connect, picks #fund-ops | connect (③) creates the connection, fixes the workspace on the firm's Slack app (②), posts the welcome message to Slack (⑦) | ✓&nbsp;Create&nbsp;app<br>✓&nbsp;Save&nbsp;keys<br>✓&nbsp;Connect&nbsp;a&nbsp;channel<br>**●&nbsp;Check&nbsp;saving** |
| 7 | 14:02 | Raj types `/caphive help` | the front door (④) finds the firm by token, verifies with its secret, writes `last_verified_at`; saving (⑤) replies with help | ✓&nbsp;Create&nbsp;app<br>✓&nbsp;Save&nbsp;keys<br>✓&nbsp;Connect&nbsp;a&nbsp;channel<br>**✓&nbsp;Check&nbsp;saving** |
| 8 | 15:10 | Q3 2026 Drawdown approved | alerts (⑥) check event, entry and connection are entity 17; build the Full message; post to Slack (⑦) | Same as row 7; message in #fund-ops |

```
+--------------------------------------------------------------+
| Your Slack app                                               |
| 2  Client ID 4829301746.7712093384 . Client Secret ****     |
|    Signing Secret **** . saved by Meera Shah on 10 Dec 2026  |
|    Replace secrets . Remove app                              |
| 3  Connected: #fund-ops (Connected)   [ Connect a channel ]  |
| Saving from Slack: working . checked 10 Dec 2026 14:02       |
+--------------------------------------------------------------+
```

**What to notice**
- The mistake (row 4) was caught by Slack itself at Connect; nothing was stored.
- The firm was identified by the address (row 7) before its secret was used.
- Alerts never look at the app record; the same-firm guard is independent of Slack.

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Firm-owned keys | All Slack keys live on one firm-level record | [②](#-firms-slack-app) |
| 2 | Address before signature | The capture URL names the firm; its own secret verifies | [④](#-front-door) |
| 3 | Same OAuth, other keys | Sign-in is unchanged except where the keys come from | [③](#-connect) |
| 4 | Guard at send time | Delivery re-checks firm equality, for every connector | [⑥](#-alerts) |
| 5 | Saving check | Two timestamps make the Signing Secret visible | [②](#-firms-slack-app) |

**FAQ**

| Question | Answer |
|---|---|
| Why not keep the shared app as a fallback? | Any shared key reintroduces the cross-firm risk; nothing uses it today |
| Does this touch Teams or webhooks? | Only through the same-firm guard in delivery |
| Do simulated connections change? | No; they keep the simulated app and the token-less address |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    U["① SlackAppsController<br/>SlackAppManifest, slack_apps/show<br/><i>description and keys form</i>"]:::new
    A["② SlackApp<br/>slack_apps<br/><i>firm's keys, token, workspace</i>"]:::new
    C["③ IntegrationOauthController<br/>SlackProvider#exchange_code<br/><i>sign in with the firm's keys</i>"]:::mod
    F["④ IntegrationInboundController<br/>SlackProvider#verify_inbound!<br/><i>token, then signature</i>"]:::mod
    S["⑤ IntegrationCapture<br/>IntegrationCaptureConnectionFinder<br/><i>saves the note, task or event</i>"]:::mod
    L["⑥ IntegrationDeliveryJob<br/>SlackMessageBuilder<br/><i>same-firm guard</i>"]:::mod
    K["⑦ Slack API<br/>SlackClient<br/><i>webhook, oauth, users</i>"]:::reuse
    U -- "SlackApp.save" --> A
    A -- "client_id,<br/>client_secret" --> C
    C -- "IntegrationConnection" --> L
    K -- "POST .../slack/:token" --> F
    A -- "signing_secret" --> F
    F -- "InboundRequest<br/>+ slack_app" --> S
    F -- "record_check!" --> A
    L -- "post_webhook" --> K
    click U "#-setup-page" "Open card ①"
    click A "#-firms-slack-app" "Open card ②"
    click C "#-connect" "Open card ③"
    click F "#-front-door" "Open card ④"
    click S "#-saving" "Open card ⑤"
    click L "#-alerts" "Open card ⑥"
    click K "#-slack" "Open card ⑦"
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged. Exact files are in [lld.md File Map](lld.md#file-map).

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Setup page | `SlackAppsController`, `SlackAppManifest`, `slack_apps/show` | Shows description, saves/replaces/removes keys | Request | Format of keys; Client ID change allowed? | [card ①](#-setup-page) |
| ② | Firm's Slack app | `SlackApp` (`slack_apps`) | Holds keys, token, workspace, check times | — | Saving check state | [card ②](#-firms-slack-app) |
| ③ | Connect | `IntegrationOauthController`, `SlackProvider` | OAuth with the firm's keys; fixes workspace; welcome message | Request | App present? same workspace? | [card ③](#-connect) |
| ④ | Front door | `IntegrationInboundController`, `SlackProvider#verify_inbound!` | Finds firm by token; verifies signature | Request from Slack | Accept or refuse | [card ④](#-front-door) |
| ⑤ | Saving | `IntegrationCapture`, `IntegrationCaptureConnectionFinder` | Existing capture, scoped to the firm | Request from Slack | Which connection | [card ⑤](#-saving) |
| ⑥ | Alerts | `IntegrationDeliveryJob`, `SlackMessageBuilder` | Same-firm guard; message text unchanged | Sidekiq | Send or refuse | [card ⑥](#-alerts) |
| ⑦ | Slack | `SlackClient` | HTTP to Slack | — | — | [card ⑦](#-slack) |

### One run, end to end

```mermaid
sequenceDiagram
    actor M as Meera
    participant UI as SlackAppsController
    participant APP as SlackApp
    participant OA as IntegrationOauthController
    participant SP as SlackProvider
    participant SL as Slack
    participant IN as IntegrationInboundController
    participant DJ as IntegrationDeliveryJob
    M->>UI: GET /integrations/slack/app
    UI->>APP: find_or_create (token)
    M->>UI: PATCH keys
    UI->>APP: save (encrypted)
    M->>OA: POST /integrations/slack/connect
    OA->>SP: authorize_url_for(client_id)
    OA-->>SL: redirect to consent
    SL-->>OA: callback code
    OA->>SP: exchange_code(entity_id)
    SP->>SL: oauth.v2.access (firm keys)
    OA->>APP: fix_workspace!(team)
    OA->>SP: welcome via test_run
    SP->>SL: post_webhook
    SL->>IN: POST /integrations/inbound/slack/k3J9
    IN->>SP: verify_inbound!(request, slack_app)
    IN->>APP: record_check!(verified)
    DJ->>DJ: same-firm guard
    DJ->>SP: deliver_event
    SP->>SL: post_webhook
```

### Lifecycles

Saving check (derived from two stored timestamps):

```mermaid
stateDiagram-v2
    [*] --> NotChecked
    NotChecked --> Working: verified<br/>request
    NotChecked --> Failing: bad<br/>signature
    Working --> Failing: bad signature<br/>after verified
    Failing --> Working: verified<br/>request
    Working --> NotChecked: secrets<br/>replaced
    Failing --> NotChecked: secrets<br/>replaced
```

Firm's Slack app (derived from stored columns):

```mermaid
stateDiagram-v2
    [*] --> NoKeys: page opened
    NoKeys --> Ready: keys saved
    Ready --> Bound: first connect<br/>fixes workspace
    Bound --> Ready: Client ID changed<br/>(no channels)
    Ready --> [*]: removed
    Bound --> [*]: removed
```

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Integrations › Slack card | Connect, or "Not set up in this region" | Set up your Slack app / Connect a channel + Your Slack app | Company admins |
| Your Slack app page | — | New | Company admins |
| Connection › Capture tab | Capture switch | + Saving check line | Company admins |
| Slack channel | Test message on request | Welcome message on connect | Channel members |

Main journey (setup):

```
+----------------------------------------------------------+
| Your Slack app (i)                                       |
| (1) [Create app in Slack]  Copy description  Download    |
| (2) Client ID [....]  Client Secret [....]  Signing [..] |
|                                    [Save app details]    |
| (3) [Connect a channel]                                  |
| (4) Saving from Slack: not checked yet ...               |
+----------------------------------------------------------+
```

| Step | The user… | They see |
|---|---|---|
| ① | clicks Create app in Slack | Slack's create-app page, prefilled |
| ② | pastes keys, saves | "Slack app details saved. Next: connect a channel." |
| ③ | connects | "Slack connected to #fund-ops"; welcome message in Slack |
| ④ | waits for a `/caphive help` | "working · checked …" |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs (lazy pills) | Turbo (frames / streams per action) | Stats cards (= grid totals) | Filter + search | Actions (header + Actions dropdown) | Help (title ⓘ intro, field tooltips, empty state, What's next) | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Your Slack app | form/show | `integration_webhooks/new` (FormCard) + `integration_webhooks/secret` | Integrations › Slack › Your Slack app | none | full-page form posts (`turbo: false`, like webhooks/new); Remove via modal | none | none | header: Remove app (danger, modal) | ⓘ title tooltip; field tooltips naming Slack's location; What's next = step 3 | no (form width) |
| Slack catalogue card | card | existing `_catalogue_card` | — | — | — | — | — | Set up / Connect a channel | existing tooltip | — |
| Capture tab line | partial | existing `_capture` | — | existing pill | inside existing frame | — | — | — | tooltip on the line | — |

- Save and Remove redirect back to the page with a flash (whole page changes).

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | New firm-level `SlackApp` record | Keys exist before any connection; one app, many channels |
| D2 | Slack-specific, not a generic "integration app" | One caller; YAGNI |
| D3 | Token in the capture URL, then signature | Pick the right secret; show failures to the right firm |
| D4 | Keep the token-less route for the simulated app only | Simulators unchanged |
| D5 | Keys passed through existing OAuth hooks | No new sign-in flow |
| D6 | Workspace fixed on first connect | One workspace per firm; refuse others |
| D7 | Welcome = existing test message, sent on connect | One message, one code path |
| D8 | Saving check as two timestamps | No status machine to keep in step |
| D9 | Same-firm guard in `IntegrationDeliveryJob` | Covers every connector at the last moment |
| D10 | Remove region Slack credentials | No shared key may exist |

#### D1. New firm-level `SlackApp` record

- **Problem:** OAuth needs the Client ID before a connection exists; Alpha Capital's two channels share one app.
- **Decision:** table `slack_apps`, one row per entity, holding keys, token, workspace and check times.
- **Why:**
  - Matches Slack's own shape (app → installs).
  - `IntegrationConnection` statuses and scopes stay untouched.
- **Not chosen:** a "pending" `IntegrationConnection` — a new status every list, health page and scope would need to skip.
- **Where:** `SlackApp`, `slack_apps`.

#### D2. Slack-specific, not generic

- **Problem:** other connectors use region credentials too; should this be a generic "firm's own app"?
- **Decision:** `SlackApp` only.
- **Why:** no other connector is moving; a generic table would have one caller.
- **Not chosen:** `IntegrationApp` with `provider` — speculative.
- **Where:** `app/packs/integrations/slack/models/slack_app.rb`.

#### D3. Token in the capture URL, then signature

- **Problem:** with per-firm secrets, which secret checks an incoming request? Slack sends `team_id` only inside the signed body.
- **Decision:** route `POST /integrations/inbound/slack/:token`; find `SlackApp` by token; verify with its `signing_secret`; then require `team_id` = `SlackApp.team_id`.
- **Why:**
  - Exactly one secret is tried; no loop over firms.
  - A bad signature can be shown to the firm that owns the address.
  - Two firms in one workspace stop being ambiguous.
- **Not chosen:** parse `team_id` before verifying and try each firm's secret — uses unverified data to pick secrets and can't separate two firms in one workspace.
- **Where:** `config/routes/integrations.rb`, `IntegrationInboundController#create`, `SlackProvider#verify_inbound!`.

#### D4. Token-less route for the simulated app only

- **Problem:** simulators post to `/integrations/inbound/slack` signed with `SlackMockCaller::SIGNING_SECRET`.
- **Decision:** keep the route; accept only the simulated signature there.
- **Why:** simulators and showcase stay unchanged.
- **Not chosen:** a token for simulated connections — churn in the mock with no security gain.
- **Where:** `SlackProvider#verify_inbound!`.

#### D5. Keys through existing OAuth hooks

- **Problem:** `SlackProvider#client_id` reads Rails credentials today.
- **Decision:** `sign_in_extra(params, connection, entity:)` returns the firm's `client_id` (refuses when no app); `exchange_code(entity_id:)` loads `SlackApp` for the secret.
- **Why:** the controller flow (state, redirect host check, cancel, expire) is unchanged.
- **Not chosen:** a Slack-only controller — duplicates the OAuth guards.
- **Where:** `IntegrationProvider#sign_in_extra`, `DynamicsProvider#sign_in_extra` (signature only), `SlackProvider`.

#### D6. Workspace fixed on first connect

- **Problem:** a firm could install its app into a second workspace (if distributed).
- **Decision:** after exchange, if `SlackApp.team_id` is set and differs, raise `IntegrationConnection::WrongAccount` with the spec message; if blank, set it with the connection create.
- **Why:** reuses the existing wrong-account path in `finish_sign_in`.
- **Not chosen:** trusting Slack's install restriction alone — the app may be distributed by mistake.
- **Where:** `SlackProvider#exchange_code`, `IntegrationOauthController#finish_sign_in`.

#### D7. Welcome = test message on connect

- **Problem:** a test message exists only as a button.
- **Decision:** `SlackProvider::TEST_MESSAGE` becomes the welcome text; `finish_sign_in` calls the existing test-message delivery after create/reconnect, for connectors with `welcome_on_connect?`.
- **Why:** one message, one Activity entry kind, existing refusal handling.
- **Not chosen:** a separate welcome job — another code path for the same post.
- **Where:** `IntegrationConnectionTestMessage` (extracted from `IntegrationConnectionsController#deliver_test_message`).

#### D8. Saving check as two timestamps

- **Problem:** the page must show not checked / working / failing.
- **Decision:** `last_verified_at`, `last_failed_at`; state derived in `SlackApp#saving_check`.
- **Why:** no transitions to guard; replacing secrets clears both.
- **Not chosen:** a status column — needs ordering logic anyway.
- **Where:** `SlackApp`.

#### D9. Same-firm guard in the delivery job

- **Problem:** the main leak path is CapHive posting firm A's event to firm B's connection.
- **Decision:** before `deliver_run`, `IntegrationDeliveryJob` requires `run.entity_id == connection.entity_id` and, when the payload has `entity_id`, that too; else `run.fail!("Not sent: this event belongs to another firm")` and `ExceptionNotifier`.
- **Why:** last moment before the network; covers Teams, webhooks and Slack.
- **Not chosen:** a check only in the publisher — it already filters; the guard is defence in depth.
- **Where:** `IntegrationDeliveryJob#skipped?` neighbour `#foreign?`.

#### D10. Remove region Slack credentials

- **Problem:** leftover `integrations.slack.*` credentials would invite a shared app back.
- **Decision:** `SlackProvider` stops reading them; `IntegrationLiveCheck::CREDENTIALS["slack"]` becomes `required: []` with a firm-app note; dev credentials entry deleted by the developer.
- **Why:** one source of keys.
- **Not chosen:** fallback to region keys — the risk we are removing.
- **Where:** `SlackProvider`, `IntegrationLiveCheck`, docs.

**FAQ**

| Question | Answer |
|---|---|
| Why not store the Client ID encrypted? | It is not secret (it is in every authorize URL); stored plain so the page can show it |
| Why one row per entity? | Spec: one workspace per firm |
| What if Slack changes the manifest format? | `SlackAppManifest` is the one place; covered by a scenario comparing its keys |

---

## 3. One card per box

### ① Setup page

The "Your Slack app" page: description, keys form, replace and remove.

| Owns | Reads / receives | Produces |
|---|---|---|
| Key format checks, Client ID change rule, manifest text | `SlackApp` of `current_user.entity`, region host | Saved `SlackApp`, security events |

**Routes**

| Verb and path | Action | Does | Responds with |
|---|---|---|---|
| GET `/integrations/slack/app` | `show` | find or create the firm's `SlackApp`; render | page |
| GET `/integrations/slack/app/manifest.yaml` | `manifest` | the description | `text/yaml` download |
| PATCH `/integrations/slack/app` | `update` | save or replace keys | redirect + flash, or re-render with field errors |
| DELETE `/integrations/slack/app` | `destroy` | disconnect Slack connections, delete record | redirect + flash |

**Access**

| Role | show / manifest | update / destroy |
|---|---|---|
| Company admin, Integrations on, Slack enabled | yes | yes, unless support signed in |
| Employee | no | no |
| Other firm | no (record is always `current_user.entity`'s) | no |

- `SlackAppPolicy` delegates to `IntegrationConnectionPolicy.admin_with_integrations?` + `IntegrationProviders.enabled?(entity, "slack")`; update/destroy add `user.support_user_id.blank?`.
- The record is never loaded by id from params; always `SlackApp.for_entity(current_user.entity)`.

**Manifest** (`SlackAppManifest.for(slack_app, host:)`):
- `display_information.name: CapHive`; bot user; `/caphive` with `usage_hint: "note <investor>: <text>"`; shortcut `save_to_caphive`.
- `oauth_config.redirect_urls: [https://<host>/integrations/oauth/slack/callback]`; scopes `SlackProvider::SCOPES`.
- `settings.interactivity.request_url`, `slash_commands[].url`, options load URL: `https://<host>/integrations/inbound/slack/<token>`.
- Host from `ENV["BASE_URL"]`; prefilled link `https://api.slack.com/apps?new_app=1&manifest_yaml=<url-encoded YAML>`.

```mermaid
flowchart TD
    P["PATCH keys"] --> S{"support<br/>session?"}
    S -- "yes" --> R1["refuse"]
    S -- "no" --> F{"formats ok?"}
    F -- "no" --> R2["field errors"]
    F -- "yes" --> C{"Client ID<br/>changed?"}
    C -- "no" --> SV["save; clear<br/>check if secrets"]
    C -- "yes" --> L{"live Slack<br/>connections?"}
    L -- "yes" --> R3["refuse: disconnect<br/>channels first"]
    L -- "no" --> SV2["save; clear<br/>workspace + check"]
```

**Worked examples:** H1, H2, H3, E1, E2, E3, E4, X1, X2, X3, X4, X12

**FAQ**

| Question | Answer |
|---|---|
| Why create the record on GET? | The description needs the token before keys exist; creation is idempotent (unique entity_id) |
| Why can't secrets be shown once like webhook secrets? | The firm already has them in Slack; showing them adds risk only |
| Blank secret fields on replace? | Blank means "keep"; Client ID is always shown filled |

### ② Firm's Slack app

The `SlackApp` model; see [schema](#data-model-and-schema-changes).

| Owns | Reads / receives | Produces |
|---|---|---|
| Keys, token, workspace, check times | Writes from ①, ③, ④ | `client_id`, `client_secret`, `signing_secret`, `saving_check` |

- `encrypts :client_secret, :signing_secret`; `audited except: %i[client_secret signing_secret]`.
- `record_check!(:verified | :failed)`: `update_column` only when the stored time is nil or older than 1 minute.
- `fix_workspace!(team_id, team_name)`: conditional update where `team_id IS NULL`.
- `entity_id` `attr_readonly`, unique.

**Worked examples:** H5, E5, E6, E7

**FAQ**

| Question | Answer |
|---|---|
| Why `update_column` for checks? | Inbound requests must not run validations/audits per call |
| Concurrent first connects? | Conditional update; the loser re-reads and compares |

### ③ Connect

Existing OAuth flow with the firm's keys.

| Owns | Reads / receives | Produces |
|---|---|---|
| Firm-app presence check, workspace check, welcome | `SlackApp`, OAuth callback | `IntegrationConnection`, welcome Activity entry |

```mermaid
sequenceDiagram
    participant OA as IntegrationOauthController
    participant SP as SlackProvider
    participant APP as SlackApp
    participant SL as Slack
    OA->>SP: sign_in_extra(entity:)
    SP->>APP: for_entity
    alt no keys
        SP-->>OA: Rejected "Set up your Slack app first"
    end
    OA->>SL: authorize (client_id)
    SL-->>OA: code
    OA->>SP: exchange_code(entity_id:)
    SP->>SL: oauth.v2.access
    alt bad_client_id / bad_client_secret / invalid_client
        SP-->>OA: Rejected plain "Slack didn't accept…"
    end
    alt team differs
        SP-->>OA: WrongAccount plain
    end
    OA->>APP: fix_workspace!
    OA->>SP: welcome (test message)
```

- `finish_sign_in` rescue `IntegrationProvider::Error` uses `e.plain` when present (else today's text).
- Welcome failures never undo the connection; they follow the test-message refusal rules.
- Reconnect also posts the welcome.

**Worked examples:** H4, H6, E8, X5, X6, X7

**FAQ**

| Question | Answer |
|---|---|
| Is the welcome synchronous? | Yes, like Send test message; a Slack timeout leaves a Failed entry and the connection Connected |
| Simulated connect? | Unchanged; uses the mock app's keys, no `SlackApp` |

### ④ Front door

Accepts Slack requests only at a firm's address with its signature.

| Owns | Reads / receives | Produces |
|---|---|---|
| Token lookup, signature, check times | raw request, `params[:token]` | verified `InboundRequest` tagged with `slack_app`, or 401/404 |

```mermaid
flowchart TD
    R["POST /integrations/inbound/slack(/:token)"] --> T{"token<br/>given?"}
    T -- "no" --> SIM{"simulated<br/>signature?"}
    SIM -- "yes" --> OK1["simulated request"]
    SIM -- "no" --> X401["401"]
    T -- "yes" --> FA{"SlackApp<br/>by token?"}
    FA -- "no" --> X404["404, nothing logged"]
    FA -- "yes" --> TS{"timestamp<br/>within 5 min?"}
    TS -- "no" --> X401b["401"]
    TS -- "yes" --> SG{"signature<br/>with its secret?"}
    SG -- "no" --> FL["record failed;<br/>401"]
    SG -- "yes" --> VF["record verified;<br/>continue"]
```

- Token format checked by the route constraint before any lookup.
- Failed signatures also count against `IntegrationInboundRateLimit` keyed by token.

**Worked examples:** H5, E9, E10, X8, X9, X10, X11

**FAQ**

| Question | Answer |
|---|---|
| Why 404 for an unknown token? | Nothing to tell; same as an unknown provider |
| Could the token leak? | It sits in the firm's Slack app config; leaking it allows only throttled failure stamps |

### ⑤ Saving

Existing capture pipeline, now scoped to the firm found at the door.

| Owns | Reads / receives | Produces |
|---|---|---|
| Connection choice | `InboundRequest` + `slack_app` | capture reply |

- `IntegrationCaptureConnectionFinder.call(provider, inbound)` adds `where(entity_id: inbound.entity_id)` when the request came through a token, and requires `inbound.account_key == slack_app.team_id`.
- The two-firms refusal (`:ambiguous_firm`) is unreachable for token requests; kept for simulated ones.

**Worked examples:** H7, E11, X13

**FAQ**

| Question | Answer |
|---|---|
| Why keep team matching at all? | Defence in depth: the firm's workspace is fixed; a mismatched team means a misconfigured app |

### ⑥ Alerts

The delivery job and Slack's message text.

| Owns | Reads / receives | Produces |
|---|---|---|
| Same-firm guard | Activity entry, connection | message, or Failed entry + exception alert |

```mermaid
flowchart TD
    J["IntegrationDeliveryJob#perform"] --> SK{"skipped?"}
    SK -- "yes" --> SKP["Skipped"]
    SK -- "no" --> FO{"run.entity_id,<br/>payload entity_id,<br/>connection.entity_id equal?"}
    FO -- "no" --> FF["Failed: Not sent…<br/>ExceptionNotifier"]
    FO -- "yes" --> FU["SlackMessageBuilder<br/>message as today"]
```

**Worked examples:** H8, X14, X15

**FAQ**

| Question | Answer |
|---|---|
| Does the guard change health? | No; it's our bug, not the vendor's |
| Payloads without entity_id? | Only the run/connection pair is compared then |

### ⑦ Slack

`SlackClient` is unchanged: `oauth_access` takes the firm's keys via `SlackClient.new(client_id:, client_secret:)`.

| Owns | Reads / receives | Produces |
|---|---|---|
| HTTP to Slack | keys, tokens, webhook URLs | Slack answers |

**Worked examples:** covered through ③ and ⑥.

**FAQ**

| Question | Answer |
|---|---|
| Any new Slack API? | No |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace slack {
        class SlackApp {
            <<Model>>
            +for_entity(entity)
            +keys_saved?()
            +saving_check()
            +record_check!(kind)
            +fix_workspace!(team_id, team_name)
        }
        class SlackAppManifest {
            <<Service>>
            +for(slack_app, host)
            +create_link(slack_app, host)
        }
        class SlackAppsController {
            <<Controller>>
            +show()
            +manifest()
            +update()
            +destroy()
        }
        class SlackAppPolicy {
            <<Policy>>
            +show?()
            +update?()
            +destroy?()
        }
        class SlackProvider {
            <<Service>>
            +sign_in_extra(params, connection, entity)
            +exchange_code(code, simulated, entity_id)
            +verify_inbound!(request, slack_app)
            +deliver_event(connection, payload)
        }
        class SlackMessageBuilder {
            <<Service>>
            +build(payload, details)
        }
    }
    namespace connections {
        class IntegrationDeliveryJob {
            <<Job>>
            +perform(run_id)
        }
        class IntegrationConnectionTestMessage {
            <<Service>>
            +call(connection, user)
        }
        class IntegrationOauthController {
            <<Controller>>
            +start()
            +callback()
        }
    }
    namespace capture {
        class IntegrationInboundController {
            <<Controller>>
            +create()
        }
        class IntegrationCaptureConnectionFinder {
            <<Service>>
            +call(provider, inbound)
        }
    }
    SlackAppsController --> SlackApp
    SlackAppsController --> SlackAppManifest
    SlackProvider --> SlackApp
    IntegrationOauthController --> SlackProvider
    IntegrationOauthController --> IntegrationConnectionTestMessage
    IntegrationInboundController --> SlackApp
    IntegrationCaptureConnectionFinder --> SlackApp
    SlackProvider --> SlackMessageBuilder
```

### Data model and schema changes

```mermaid
erDiagram
    entities ||--o| slack_apps : "has"
    entities ||--o{ integration_connections : "has"
    slack_apps {
        bigint id PK
        bigint entity_id FK "unique"
        string inbound_token "unique"
        string client_id
        text client_secret "encrypted"
        text signing_secret "encrypted"
        string team_id
        string team_name
        bigint saved_by_id FK
        datetime saved_at
        datetime last_verified_at
        datetime last_failed_at
        datetime created_at
        datetime updated_at
    }
    integration_connections {
        bigint id PK
        bigint entity_id FK
        json settings
    }
```

**Indexes:** `slack_apps(entity_id)` unique · `slack_apps(inbound_token)` unique.

**Schema changes**

**`slack_apps`** (new): the firm's Slack app keys must exist before any connection and serve all its channels.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | Added: bigint FK, not null | Owning firm |
| `inbound_token` | Added: string(40), not null | Firm's capture address |
| `client_id` | Added: string(40) | OAuth authorize and exchange; shown on page |
| `client_secret` | Added: text, encrypted | OAuth exchange |
| `signing_secret` | Added: text, encrypted | Verify Slack requests |
| `team_id` | Added: string(20) | Fixed workspace; capture team check |
| `team_name` | Added: string(255) | Wrong-workspace message |
| `saved_by_id` | Added: bigint FK users | "saved by Meera Shah" |
| `saved_at` | Added: datetime | "on 10 Dec 2026" |
| `last_verified_at` | Added: datetime | Saving check |
| `last_failed_at` | Added: datetime | Saving check |
| index `entity_id` unique | Added | One app per firm; find_or_create race |
| index `inbound_token` unique | Added | Lookup at the door |

**Changes to existing models:**
- None. `SlackApp.for_entity(entity)` / `find_by(entity_id:)` instead of `Entity has_one :slack_app`, so the core pack doesn't depend on the Slack pack (as `ZohoSignConnection`); the FK on `slack_apps.entity_id` keeps the row tied to the firm.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `SlackApp#update!(client_id:, client_secret:, signing_secret:, saved_by:, saved_at:)` | Only ① writes keys |
| ② → ③ | `SlackApp.for_entity(entity).client_id / client_secret` | ③ reads; writes only `fix_workspace!` |
| ③ → ⑥ | `IntegrationConnection` with `settings["team_id"]` | Unchanged |
| ⑦ → ④ | `POST /integrations/inbound/slack/:token`, Slack v0 signature | Raw body read before params |
| ② → ④ | `signing_secret` | ④ reads; writes only `record_check!` |
| ④ → ⑤ | `InboundRequest` + `entity_id`, `team_id` of the app | ⑤ never widens past `entity_id` |
| ⑥ → ⑦ | `SlackClient#post_webhook(url, message)` | Only after the guard |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Welcome message | Connect / reconnect | Members of the chosen Slack channel | Slack | No | On | One per connect (one Activity entry) |
| Same-firm guard failure | Mismatched delivery | CapHive developers | ExceptionNotifier | No | On | One per run (terminal) |

- No investor emails, WhatsApp or in-app notices are added or changed; investors never see Slack.
- Existing "Needs reconnecting" emails to company admins apply unchanged to a refused welcome.

### Cross-cutting concerns

#### Transactions and queries

- `SlackAppsController#destroy`: each connection's revoke (HTTP) runs outside a transaction; then the record delete. A failed revoke is logged and the local disconnect continues (existing `disconnect!` behaviour).
- `fix_workspace!` is a single conditional UPDATE.

#### Exception handling and monitoring

| Failure | Who is alerted | Channel | Detail |
|---|---|---|---|
| Same-firm guard | CapHive developers | ExceptionNotifier | run id, both entity ids |
| Welcome refused | Company admins | Existing Needs reconnecting alert (Noticed/mail) | — |
| Inbound bad signature | Firm admins (page) | Saving check line | time only |

#### Architecture and design patterns

| # | Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|---|
| 1 | Pack boundaries | All new code in `app/packs/integrations/slack` | Slack pack | ①② |
| 2 | Thin controllers | Controller authorizes and renders; format checks on the model | `IntegrationWebhooksController` | ① |
| 3 | Single responsibility | Manifest builder separate from controller | `SlackCaptureViews` | ① |
| 4 | Reuse before you add | OAuth flow, capture pipeline, test message, WrongAccount | named in cards | ③④⑤ |
| 5 | Configuration as data | not needed — no CapHive-tunable rule | — | — |
| 6 | Explicit state machines | Saving check derived from timestamps, drawn above | — | ② |
| 7 | Append-only audit | `audited` on `SlackApp` (secrets excluded); security events | `IntegrationConnection` audited | ② |
| 8 | Background work | Delivery stays in Sidekiq; no new jobs | `IntegrationDeliveryJob` | ⑥ |
| 9 | Notifications | No new Noticed notifier; existing alerts | — | — |
| 10 | UI | FormCard page, existing card and capture partials | `integration_webhooks/new` | ① |
| 11 | Queries and data | One-row lookups by unique index | — | ②④ |
| 12 | AI | not needed — no AI | — | — |
| 13 | Rollout | Per-firm Slack entitlement unchanged; no flag | `Entity.enabled_integrations` | — |
| 14 | YAGNI / DRY | Slack-only model (D2) | — | ② |

#### Performance

- Inbound: one indexed lookup by token plus at most one throttled UPDATE per request.
- Setup page: one `SlackApp` lookup, one grouped count of Slack connections.

**Query budget**

| Page / frame / job | Rows shown or processed | Queries (budget, independent of rows) | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Your Slack app page | 1 app, 0–10 connections | ≤ 8 | `IntegrationConnection.where(entity, provider: slack).not_disconnected` once | per-connection policy → one `connect?` check |
| Integrations page (Slack card) | 1 card | +1 over today | `SlackApp.exists?` memoised per request | — |
| Inbound request | 1 | ≤ 4 before capture | unique index lookup | — |
| Delivery job | 1 run | +0 (ids already loaded) | — | — |

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | `SlackAppPolicy` on every action; `verify_authorized` | ① | X2, `features/security/integrations_slack_app.feature` |
| 2 | Tenant isolation | Record always from `current_user.entity`; capture scoped by token's entity; delivery guard | ①④⑤⑥ | E11, X14, security feature |
| 3 | Mass assignment | `params.require(:slack_app).permit(:client_id, :client_secret, :signing_secret)` only | ① | X1 |
| 4 | No code from data | No dynamic dispatch on params | — | N/A — nothing dispatched |
| 5 | Injection | No SQL from params; YAML built from a Hash with `to_yaml` | ① | E3 |
| 6 | Background jobs | Job reloads run and connection; guard compares entity ids | ⑥ | X14 |
| 7 | Files and documents | N/A — no uploads; manifest download is generated text | — | — |
| 8 | AI / LLM | N/A — no AI | — | — |
| 9 | Webhooks, tokens, links | Slack v0 signature with the firm's secret; 5-minute window; token only addresses | ④ | X8–X11 |
| 10 | Rate limiting and cost | `IntegrationInboundRateLimit` per workspace and per token; throttled check writes | ④ | E10 |
| 11 | Audit and logging | `audited except secrets`; `filter_parameters` for `client_secret`, `signing_secret`; no token in logs beyond first 4 chars | ② | H2 |
| 12 | Verification | Brakeman clean; security feature for `SlackAppsController` (other firm, employee, support, direct requests) | ① | security feature |
| 13 | Stored paths and merge fields | N/A — none | — | — |
| 14 | File names from data | N/A — fixed download name `caphive-slack-app.yaml` | — | — |
| 15 | Hosts and URLs | Manifest host from `BASE_URL`, never the request Host; prefilled link host fixed `api.slack.com` | ① | E3 |
| 16 | Enforce at the endpoint | Connect refusal in `sign_in_extra`, not only the hidden button; update/destroy policy | ①③ | X5, X2 |
| 17 | Impersonation | Save/replace/remove refused with `support_user_id`; connect already refused | ① | X3 |
| 18 | Second person on money | N/A — no money figures prepared | — | — |
| 19 | Verification flags | Check times written only by ④, never from params | ② | X1 |
| 20 | Security events | `integration.slack_app_saved`, `integration.slack_app_secrets_replaced`, `integration.slack_app_removed` in `SecurityEventCatalogue`; admin bell as other integration events | ① | H2, H3 |
| 21 | PII and secrets | `encrypts`; masked on page; `filter_parameters`; `DevPiiScrubber` nulls both secrets and `client_id` | ② | H2 |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Copy button uses `textContent`; manifest shown in `<pre>` escaped | ① | — |
| 24 | Inbound and switch-on | Signature required at every address; no log-only mode | ④ | X8 |

### Worked examples

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error (exception) case.

**Shared setup:**

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital (17) | Integrations on, Slack enabled |
| Entity | Beta Partners (18) | Integrations on, Slack enabled |
| User | Meera Shah | company_admin, Alpha |
| User | Raj Iyer | employee, Alpha; Slack email = CapHive email |
| SlackApp | Alpha's | client_id `4829301746.7712093384`, token `k3J9…`, team `T0ALPHA` "Alpha Capital" |
| Connection | Slack · #fund-ops | Alpha, Connected, capture on |
| Fund | Alpha Growth Fund I | INR |

#### Happy Path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Description | Alpha, no SlackApp | Meera opens Your Slack app | token created; Create-app link and download contain the IN host + token | slack-app: Create app in Slack; Description names the firm's address; Same address on every visit | slack_app.feature |
| H2 | Keys saved | page open | valid keys saved | flash; masked page; security event | slack-app: Keys saved; Secrets never shown; Save recorded | slack_app.feature |
| H3 | Replace Signing Secret | checks set | replace | checks cleared; event | slack-app: Replace Signing Secret | slack_app.feature |
| H4 | Connect + welcome | keys saved | OAuth returns T0ALPHA | connection; workspace fixed; welcome posted; Activity entry | slack: Channel chosen; Welcome on connect | slack.feature |
| H5 | Saving check working | connected | signed `/caphive help` at token | help reply; "working · checked …" | slack-app: Working; inbound: (accepted path) | slack_app.feature |
| H6 | Second channel | connected #fund-ops | connect #ir-team | second connection | slack-app: Second channel same workspace | slack.feature |
| H7 | Note saved via token | connected, capture on | `/caphive note Rhea Family Trust: …` | note saved on Alpha's investor | inbound: (tied to firm) | slack_capture.feature |
| H8 | Full alert | #fund-ops Full | call approved | full sentence | events: Same firm | slack.feature |
| H9 | Test message with saving on | capture on | Send test message | welcome ends "To check saving to CapHive works, type /caphive help" | slack: Test message with saving on | slack.feature |
| H10 | Form switched to a task | form open as Note (Save as, Investor, Date, Text) | Save as → Task | views.update with Due date and Assign to; text kept | slack-capture: Switching to a task | slack_capture.feature |
| H11 | Form switched to an event | form open as Note | Save as → Calendar event | views.update with Day, Starts, Ends | slack-capture: Switching to an event | slack_capture.feature |
| H12 | Saving off until switched on | #fund-ops capture off | open Your Slack app | "saving from Slack is off: switch it on" → Capture tab; step 4 note; after switching on, "is on" | slack-app: Saving off shown | slack_app.feature |

#### Edge Cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Client ID change, no channels | all disconnected | new Client ID | saved; workspace cleared | slack-app: Different Client ID without channels | slack_app.feature |
| E2 | Blank secrets on replace | keys saved | submit with blank secrets | kept unchanged | slack-app: Keys saved | slack_app.feature |
| E3 | Manifest escapes | firm name with `<b>&` | open page | YAML/HTML escaped; host from BASE_URL even with a forged Host header | slack-app: Description names the firm's address | slack_app.feature |
| E4 | Remove with two channels | #fund-ops, #ir-team | Remove app | both disconnected + revoked; keys gone; event | slack-app: Remove with two channels | slack_app.feature |
| E5 | Not checked yet | connected, no requests | open page | "not checked yet" | slack-app: Not checked yet | slack_app.feature |
| E6 | Failing after working | verified 14:02 | bad signature 14:05 | warning line | slack-app: Signing Secret wrong | slack_app.feature |
| E7 | Throttled writes | verified 14:02:00 | 20 requests in 30 s | one write | — (performance) | slack_app.feature |
| E8 | Reconnect posts welcome | Needs reconnecting | reconnect | welcome posted; settings kept | slack: Welcome on connect | slack.feature |
| E9 | Old address after removal | app removed | request at old token | 404; nothing logged | slack-app: Old address after removal; inbound: Unknown address | inbound_capture.feature |
| E10 | Burst of bad signatures | token known | 61 bad requests/min | rate limited; one failed stamp/min | inbound: Bad signature | inbound_capture.feature |
| E11 | Two firms one workspace | Alpha and Beta apps both in T0SHARED | Raj uses Alpha's app | only Alpha's connections considered | inbound: Two firms share a workspace | inbound_capture.feature |
| E12 | Kind not saved by this connection | #fund-ops saves notes only | Save as → Task | 200 {}; no views.update | slack-capture: Kind not saved | slack_capture.feature |
| E13 | A newer change wins | Slack answers hash_conflict | Save as → Task | 200 {}; no error, no alert | slack-capture: Switching to a task | slack_capture.feature |

#### Error Cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Bad format | page | 20-char Client Secret | field error; nothing saved | slack-app: Wrong format | slack_app.feature |
| X2 | Employee | Raj | GET/PATCH page by URL | refused | slack-app: Not an admin | security/integrations_slack_app.feature |
| X3 | Support signed in | support as Meera | save | "Slack app details can't be changed while…" | slack-app: Support signed in | slack_app.feature |
| X4 | Client ID change with channels | #fund-ops connected | new Client ID | "Disconnect your Slack channels…" | slack-app: Different Client ID with channels | slack_app.feature |
| X5 | Connect without app | no keys | POST connect directly | "Set up your Slack app first…" | slack-app: No app details; connections: Slack before setup | slack_app.feature |
| X6 | Slack refuses keys | wrong secret | callback | "Slack didn't accept your app's…"; no connection | slack-app: Slack refuses the keys | slack.feature |
| X7 | Other workspace | fixed T0ALPHA | callback returns T0SANDBOX | wrong-workspace message; no connection | slack-app: Other workspace | slack.feature |
| X8 | Bad signature at token | — | request with wrong secret | 401; failed stamp; no Activity | inbound: Bad signature | inbound_capture.feature |
| X9 | Other firm's secret | Beta's secret | request at Alpha's token | 401 | inbound: Signed by another firm's app | inbound_capture.feature |
| X10 | Unknown token | — | request at random token | 404 | inbound: Unknown address | inbound_capture.feature |
| X11 | Real signature, no token | — | request at `/integrations/inbound/slack` signed by Alpha | 401; stale also 401 | inbound: No address; Stale request | inbound_capture.feature |
| X12 | Catalogue without region keys | no `integrations.slack` creds | open Integrations | Set up shown; no "Not set up in this region"; after keys, Connect a channel | connections: Catalogue shown; Slack after setup; slack: No shared app | slack_app.feature |
| X13 | Capture unhealthy / off / not connected / integrations off | per spec | request at token | existing messages | inbound: Workspace not connected; Capture switched off; Unhealthy connection; Firm's integrations switched off | inbound_capture.feature |
| X14 | Same-firm guard | run for Beta's connection with Alpha payload | job runs | Failed "Not sent…"; ExceptionNotifier; connection Connected | events: Mismatched firm | events.feature |
| X15 | Test refused | app removed in Slack | Send test message | refusal text; Needs reconnecting | slack: Test sent; Test refused by Slack | slack.feature |
| X16 | Kind change for another form | — | block_actions with a callback CapHive didn't set | 401; Slack not called | slack-capture: Another form | slack_capture.feature |

### Testing

- Cucumber only. New `features/integrations/slack_app.feature` and `features/security/integrations_slack_app.feature`; extend `slack.feature`, `slack_capture.feature`, `inbound_capture.feature`, `events.feature`.
- `features/support/integrations/slack_stubs.rb` creates a `SlackApp` instead of `SlackProvider.test_credentials`; `slack_inbound_signing.rb` signs with the app's secret and posts to its token.
- Every scenario carries a comment naming its ID and path; code comments name the IDs they implement.

### Risks and open questions

- Prefilled `manifest_yaml` link may stop working or truncate long URLs → Copy and Download always shown; a live click-through in the QA checklist.
- Firms can't create apps (workspace policy) → proposal and docs name the Slack admin approval step.
- A firm pastes secrets the wrong way round → Connect fails clearly (X6); the Saving check catches a wrong Signing Secret (E6).
- The capture token appears in Slack's app config → it only addresses; signature still required; failures throttled.

No open questions. Link only alerts (no figures in Slack) are deferred to a later change.

### As built

Differences from the plan above, settled during apply:

- Simulated connects post no welcome; the simulated channel gets the welcome only from **Send test message**.
- **Remove app** returns to the Integrations page (the setup page has nothing left to show).
- The per-address rate limit counts every request at the firm's address (60 a minute) before the signature check, so a burst of bad requests can't write the warning time more than once a minute.
- The welcome is a `test_message` entry with trigger `manual`, the same as **Send test message**.
- Saving from Slack starts switched off on every connection, so the welcome (and Send test message) says how to switch it on until it is on: "To save Slack messages to CapHive, a company admin first switches it on in CapHive: Settings › Integrations › <connection> › Capture. Then type /caphive help". Your Slack app shows on/off per channel with a link to its Capture tab (H9, H12).
- The Save to CapHive form shows only the chosen kind's fields. "Save as" sends `block_actions` (`dispatch_action`); CapHive answers with `views.update` (the view's `hash`, so an older copy loses quietly) using the connection's bot token. Blocks keep their ids, so Slack keeps what was entered. The simulated Slack answers `views.update` too; its console form still shows every field (H10, H11, E12, E13, X16).

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| remove-slack-region-creds | production (each region) | `EDITOR=vi bin/rails credentials:edit --environment <env>`: delete `integrations.slack` if present | No shared Slack keys may remain | Key absent; `bin/rails "integrations:live:readiness[slack]"` shows the firm-app note |
| remove-slack-staging-creds | staging_in | The same for `staging.in` (and `staging.us`) | No shared Slack keys may remain | As above |
| slack-qa | staging_in | Run the qa-checklist's live Slack section with a test workspace | The manifest link and real signatures can only be checked live | Checklist signed off |

**FAQ**

| Question | Answer |
|---|---|
| Where do I start reviewing? | Card ④ (the security change), then ③ |
| Is there a data migration? | Only the new table; no connections exist |
