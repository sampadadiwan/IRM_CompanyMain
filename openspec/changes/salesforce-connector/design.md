# Salesforce Connector: Design

> **Audience:** Engineers. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [LLD](lld.md) · [Specs](specs/)
> **Builds on:** [`integration-connections`](../integration-connections/design.md) (connections, events, delivery job, Activity, matched records), [`integration-simulated-systems`](../integration-simulated-systems/design.md) (mock APIs, console), [`integration-showcase`](../integration-showcase/design.md).

> **Planning phase: no code changes.**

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
  - [① Connect](#-connect) · [② Matches](#-matches) · [③ Figures out](#-figures-out) · [④ Salesforce API client](#-salesforce-api-client) · [⑤ Scheduled fetch](#-scheduled-fetch) · [⑥ Won opportunities in](#-won-opportunities-in) · [⑦ Review and accept](#-review-and-accept) · [⑧ Screens, alerts, simulated Salesforce](#-screens-alerts-simulated-salesforce)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram) · [Data model and schema changes](#data-model-and-schema-changes) · [Component contracts](#component-contracts) · [Notifications](#notifications) · [Cross-cutting concerns](#cross-cutting-concerns) · [Worked examples](#worked-examples) · [Testing](#testing) · [Risks and open questions](#risks-and-open-questions) · [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- The first connector that **moves records both ways**: CapHive figures out to Salesforce (on the M1
  event machinery), won opportunities in (on a new, connector-neutral **scheduled fetch**).
- It follows the Slack connector's shape exactly: one `IntegrationProvider` subclass, a client that
  only uses the Faraday connection it's given, and a mock API for simulated connections.
- Two connector-neutral pieces are new and reused by Dynamics 365 and HubSpot later: **matches**
  (investor ↔ account, confirmed by a person) and the **review list** (pulled records waiting for
  Accept or Dismiss).

### The idea in one picture

```mermaid
flowchart LR
    A["① Connect<br/><i>sign in to Salesforce,<br/>keep the session renewed</i>"]
    B["② Matches<br/><i>investor ↔ Account,<br/>confirmed by an admin</i>"]
    C["③ Figures out<br/><i>commitment figures for<br/>matched investors</i>"]
    D["④ Salesforce API<br/><i>the real one, or the<br/>simulated Salesforce</i>"]
    E["⑤ Scheduled fetch<br/><i>every 60 min or Sync now,<br/>one at a time</i>"]
    F["⑥ Won opportunities in<br/><i>new Closed Won since<br/>the last fetch</i>"]
    G["⑦ Review and accept<br/><i>a person turns an item into<br/>investor + commitment</i>"]
    H["⑧ Screens and alerts<br/><i>Matches, Review, Activity,<br/>console</i>"]
    A -->|"a session"| D
    B -->|"which Account"| C
    C -->|"upserts"| D
    E -->|"runs"| F
    F -->|"queries"| D
    F -->|"new items"| G
    G -->|"links back"| B
    H -->|"shows"| G
```

### Key concepts

```mermaid
flowchart TD
    CONN["Connection<br/>(Salesforce org)"] --> MATCH["Match<br/>investor ↔ Account"]
    CONN --> PASS["Fetch<br/>(a pass)"]
    PASS --> CUR["Cursor<br/>last change seen"]
    PASS --> ITEM["Review item"]
    ITEM -->|"Accept"| COMMIT["Investor + commitment"]
    MATCH --> REC["CapHive commitment record<br/>(in Salesforce)"]
    COMMIT --> REC
    REC --> FP["Fingerprint<br/>what was last sent"]
```

| Concept | What it is, in one line | Example from the walkthrough | Stored in |
|---|---|---|---|
| Connection | One firm's authorised Salesforce org | "Salesforce · alpha.my.salesforce.com" | `integration_connections` (M1) |
| Session | A short-lived access token plus a renewal token | access 2 h; renewal until revoked | connection `credentials` (encrypted) |
| Match | An investor paired with its Account | Rhea Family Trust ↔ 001…RHEA | `integration_record_links` (local Investor, external `Account`) |
| CapHive commitment record | The Salesforce record CapHive keeps per commitment | `CapHive_Commitment__c` CH-4812 | in Salesforce; link: local CapitalCommitment |
| Fingerprint | Hash of the figures last sent | unchanged → not sent | link `fingerprint` |
| Fetch (pass) | One scheduled or manual read from the other system | 10:00, read 3, written 1, skipped 2 | `integration_sync_runs` kind `pass` |
| Cursor | The newest change a fetch has seen | `2026-11-20T09:58:12Z` | connection `settings["cursors"]` |
| Review item | A pulled record waiting for a person | "Nadia — Fund II, INR 2,00,00,000" | `integration_review_items` (new) |
| Accept / Dismiss | Turn an item into records, or set it aside | Accept → investor + commitment | item `status` |

#### Matches

- **What:** a confirmed pairing of a CapHive investor with one Account in the connected org. **Why:**
  names differ across systems; sending figures to the wrong Account is a data leak to the wrong RM.
- **Kinds of match:** suggested (exact name, unique on both sides) → confirmed by an admin; picked by
  hand (Account search); made by Accept (the item's Account).
- **Does NOT:** create Accounts, rename anything, or match Contacts.
- **Rules:** one investor ↔ one Account per connection, both ways; unmatching stops sending and keeps
  the CapHive commitment records in Salesforce as they are.

```mermaid
sequenceDiagram
    actor Meera
    participant M as Matches tab
    participant SF as Salesforce
    Meera->>M: Suggest matches
    M->>SF: Accounts WHERE Name IN (20 names)
    SF-->>M: 19 rows (one name twice)
    M-->>Meera: 18 suggestions, 2 unmatched
    Meera->>M: Confirm 18
    M-->>Meera: 18 investors matched
```

#### Review item

- **What:** one pulled record (a won opportunity) waiting in the connection's review list. **Why:**
  won opportunities often lack the fund or the final amount; creating LPs automatically would put
  wrong data on capital calls.
- **Triggers:** a fetch sees an opportunity with `IsWon = true` changed since the cursor.
- **Does NOT:** create or change anything in CapHive by itself.
- **Rules:** one item per opportunity per connection; dismissed items come back only if the amount
  or stage changes; accepted items whose opportunity changes get "changed since accepted", nothing
  more.

```mermaid
stateDiagram-v2
    [*] --> pending: fetched (won)
    pending --> accepted: Accept<br/>(records created)
    pending --> dismissed: Dismiss
    dismissed --> pending: amount or<br/>stage changed
    accepted --> accepted: changed in<br/>Salesforce (flag)
```

#### Fetch (pass)

- **What:** one run of a connector's `sync_pass` for one connection. **Why:** pulling needs a clock,
  single-flight and retries; M1 built the run log, this adds the runner.
- **Triggers:** the sweep (due), Sync now (manual).
- **Rules:** one at a time per connection (claim); a claim older than 30 minutes is abandoned;
  temporary failures retry for about 30 minutes; refusals don't retry.

### Walkthrough: one example, start to finish

**Setup:** Alpha Capital, Integrations on; Alpha Growth Fund I (INR) with 20 commitments; Rhea Family
Trust committed 5,00,00,000, called 1,25,00,000, paid 0. Alpha's org has the CapHive commitment
object and 21 Accounts (two called "Rhea Family Trust"? no — one "Rhea Family Trust Pvt Ltd").

```mermaid
timeline
    title Alpha Capital, Nov 20
    0930 : Meera connects Salesforce
    0935 : Matches confirmed, Send all figures
    1005 : Rhea pays in full
    1012 : Anika marks Nadia Closed Won
    1100 : Hourly fetch adds Nadia to Review
    1104 : Meera accepts Nadia
```

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 09:30 | Meera connects | ① OAuth; token + renewal stored; describe finds `CapHive_Commitment__c` | **Connected**; object: installed |
| 2 | 09:33 | Suggest matches | ② one Account query by 20 names | 19 suggested, 1 unmatched (Rhea) |
| 3 | 09:34 | Meera picks "Rhea Family Trust Pvt Ltd" | ② Account search, link saved | 20 matched |
| 4 | 09:35 | Send all figures | ③ one delivery run, 20 rows, one upsert request | Activity: **Delivered · 20 sent · 0 failed** |
| 5 | 09:36 | Send all figures again (double click) | ③ fingerprints equal | Activity: Delivered · 0 sent · 20 skipped |
| 6 | 10:05 | Raj records Rhea's payment | M1 event → ③ Rhea's commitment only | Rhea's record: paid 1,25,00,000 |
| 7 | 10:06 | Session expired mid-way | ④ 401 → renew once → repeat | Same as row 6 (no admin impact) |
| 8 | 11:00 | Hourly fetch | ⑤ claim → ⑥ query since cursor 09:30 | 1 item: Nadia, pending; alert to admins |
| 9 | 11:02 | Meera clicks Sync now | ⑤ claim taken? no, finished → runs | read 0 |
| 10 | 11:04 | Meera accepts Nadia → Fund II, folio NADIA-01 | ⑦ investor + commitment created; links Opportunity and Account | Item **Accepted**; Nadia matched |
| 11 | 11:20 | Anika edits Nadia's amount to 2,50,00,000 | next fetch: link exists, fingerprint differs | Item: "Changed in Salesforce since you accepted it" |
| 12 | 12:00 | Org at 92% of daily API calls | ⑤ checks limit first | **Skipped** "Salesforce API limit low (8% left)" |

```
 Activity · Salesforce · alpha.my.salesforce.com
 Time         Event                  Result     Detail
 Nov 20 12:00 Sync                   Skipped    Salesforce API limit low (8% left)
 Nov 20 11:00 Sync                   Completed  read 1 · written 1 · skipped 0 · failed 0
 Nov 20 10:05 Investor payment …     Delivered  1 sent
 Nov 20 09:36 Send all figures       Delivered  0 sent · 20 skipped
 Nov 20 09:35 Send all figures       Delivered  20 sent
```

**What to notice**
- Figures leave CapHive only for matched investors and only when they changed.
- Nothing is created in CapHive without Accept; a later change in Salesforce never edits a commitment.
- The session renews itself; only a refused renewal asks a person to reconnect.

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Push rides on M1 events | Salesforce is one more subscriber; `deliver_event` builds rows | [③](#-figures-out) |
| Upsert by CapHive's id | `CapHive_Id__c` external id; no lookups before writing | [③](#-figures-out) |
| Fetch is connector-neutral | Claim, due check, retries; Salesforce supplies `sync_pass` | [⑤](#-scheduled-fetch) |
| Review before create | Pulled records are items; Accept uses CapHive's own create rules | [⑦](#-review-and-accept) |
| Simulated org runs the real client | Same URLs, SOQL subset, error bodies | [⑧](#-screens-alerts-simulated-salesforce) |

**FAQ**

| Question | Answer |
|---|---|
| Why a custom object rather than Account fields? | A firm's LP has commitments in several funds, often in different currencies. One record per commitment keeps each in its currency, and needs no per-org field mapping. |
| Why not create the investor automatically? | Won opportunities are often incomplete (no fund, provisional amount). The review list costs one click and avoids wrong LPs on capital calls. |
| Why hourly? | Won opportunities aren't urgent; an hour is fine and costs ~24 API calls a day. Sync now covers impatience. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    A["① SalesforceProvider#exchange_code<br/>+ SalesforceSession<br/><i>OAuth, renew once on 401</i>"]:::new
    B["② IntegrationMatcher<br/>+ IntegrationRecordLink<br/><i>suggest, confirm, pick</i>"]:::new
    C["③ SalesforceProvider#deliver_event<br/>+ SalesforceCommitmentRows<br/><i>rows, fingerprint, upsert</i>"]:::new
    D["④ SalesforceClient<br/>/ SalesforceMockApi<br/><i>REST + SOQL subset</i>"]:::new
    E["⑤ IntegrationPassJob<br/>+ IntegrationSweepJob<br/><i>claim, due, retry</i>"]:::mod
    F["⑥ SalesforceProvider#sync_pass<br/><i>won since cursor</i>"]:::new
    G["⑦ IntegrationReviewItem<br/>+ IntegrationReviewAccept<br/><i>accept / dismiss</i>"]:::new
    H["⑧ connection tabs, notifier,<br/>SalesforceMockApi console<br/><i>Matches, Review, Activity</i>"]:::mod
    A -->|"Session(token, instance_url)"| D
    B -->|"Account id per investor"| C
    C -->|"PATCH composite upsert"| D
    E -->|"sync_pass(connection, run)"| F
    F -->|"GET query?q=SOQL"| D
    F -->|"upsert_item!"| G
    G -->|"link! Account, Opportunity"| B
    H -->|"renders"| G
    click A "#-connect"
    click B "#-matches"
    click C "#-figures-out"
    click D "#-salesforce-api-client"
    click E "#-scheduled-fetch"
    click F "#-won-opportunities-in"
    click G "#-review-and-accept"
    click H "#-screens-alerts-simulated-salesforce"
    classDef new fill:#e8f5e9,stroke:#2e7d32,color:#000
    classDef mod fill:#fff8e1,stroke:#f9a825,color:#000
```

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Connect | `SalesforceProvider`, `SalesforceSession` | OAuth web-server flow; renews the access token | sign-in; any 401 | renew, or Needs reconnecting | [①](#-connect) |
| ② | Matches | `IntegrationMatcher`, `IntegrationRecordLink` | suggests by exact name; saves confirmed pairs | Matches tab | which Account is which investor | [②](#-matches) |
| ③ | Figures out | `SalesforceProvider#deliver_event`, `SalesforceCommitmentRows` | builds per-commitment rows; sends changed ones | M1 delivery job | which commitments, changed or not | [③](#-figures-out) |
| ④ | API client | `SalesforceClient`, `SalesforceMockApi` | REST calls, error classification, limits header | every call | Refused / Transient / Rejected | [④](#-salesforce-api-client) |
| ⑤ | Scheduled fetch | `IntegrationPassJob`, `IntegrationSweepJob` | claim, run `sync_pass`, retry, record | sweep (5 min), Sync now | due? claimed? retry? | [⑤](#-scheduled-fetch) |
| ⑥ | Won in | `SalesforceProvider#sync_pass` | query won since cursor; upsert items | inside ⑤ | new, changed, ours, unchanged | [⑥](#-won-opportunities-in) |
| ⑦ | Review | `IntegrationReviewItem`, `IntegrationReviewAccept` | accept → investor + commitment; dismiss | admin click | create, refuse, flag | [⑦](#-review-and-accept) |
| ⑧ | Screens | connection tabs, `IntegrationConnectionNotifier`, console | shows and alerts | page views; after a fetch | — | [⑧](#-screens-alerts-simulated-salesforce) |

### One run, end to end

```mermaid
sequenceDiagram
    actor Raj
    participant CR as CapitalRemittance
    participant Pub as IntegrationEventPublisher
    participant Job as IntegrationDeliveryJob
    participant SF as SalesforceProvider
    participant Rows as SalesforceCommitmentRows
    participant Cl as SalesforceClient
    participant API as Salesforce
    Raj->>CR: Rhea Paid (commit)
    CR->>Pub: capital_remittance.paid
    Pub->>Job: queued run (payload ids only)
    Job->>SF: deliver_event(connection, payload)
    SF->>Rows: rows for commitment 4812
    Rows-->>SF: 1 row, fingerprint F2 (link has F1)
    SF->>Cl: upsert CapHive_Commitment__c by CapHive_Id__c
    Cl->>API: PATCH /composite/sobjects/…/CapHive_Id__c
    API-->>Cl: 401 INVALID_SESSION_ID
    Cl->>SF: renew session once
    Cl->>API: PATCH again
    API-->>Cl: 200 [success]
    SF->>Rows: touch links with F2
    Job->>Job: succeed! (1 sent)
```

### Lifecycles

- **Review item** (stored `status`): see [Key concepts](#review-item).
- **Connection, run:** unchanged from M1 (`integration-connections` Lifecycles); passes use the same
  run states.
- **Match:** none (a link exists or not).

### What users see

| At a glance | Screen | Change |
|---|---|---|
| Integrations page | Salesforce card | Connect / Try a simulated connection |
| Connection page | tabs | + Matches, + Review; header + Sync now, + Send all figures |
| Simulators | Salesforce tab | create simulated org; console |
| Bell / email | admins | "3 won opportunities to review in Salesforce" |

```
 Connection › Matches                                   ① [Suggest matches]
 ┌ Matched 18 ┐ ┌ Suggested 2 ┐ ┌ Unmatched 0 ┐   ② CapHive commitment object: ✓ installed
 Investor            Salesforce Account            Status      ③
 Rhea Family Trust   Rhea Family Trust Pvt Ltd     Matched     [Unmatch]
 Nadia Holdings      Nadia Holdings                Suggested   [✓]
                                                   ④ [Confirm selected]
```

| Step | The user… | They see |
|---|---|---|
| ① | clicks Suggest matches | suggested rows appear, ticked |
| ② | — | whether the object is installed (else the setup-guide link) |
| ③ | unmatches a row | it moves to Unmatched |
| ④ | confirms | "18 investors matched" |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Matches tab | tab pane | `capital_calls/_index` grid in `funds/_owner_fund_details` pane | Integrations › connection | lazy pill | frame; confirm/unmatch → stream row | Matched / Suggested / Unmatched = grid counts | status filter + name search | Suggest, Confirm | title ⓘ; empty state "No investors yet" | yes |
| Review tab | tab pane | same | same | lazy pill | frame; accept/dismiss → stream row | To review / Accepted / Dismissed | status filter | Accept (inline FormCard), Dismiss | ⓘ; empty "Nothing to review" + What's next | yes |
| Accept form | inline | `FormCard` | — | — | stream replaces row | — | — | Save / Cancel | field tooltips | — |
| Salesforce console | show | `integration_simulator_console/show` | Simulators › Console | lazy pill per object | as M1 | — | — | Reset, Mark Closed Won | as M1 | yes |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | One `CapHive_Commitment__c` per commitment, upserted by external id `CapHive_Id__c` | Per-fund currency; no lookups; no per-org mapping |
| D2 | Push rides on M1 events; Send all figures is a delivery run with event `figures.all` | One retry machine, one Activity |
| D3 | Matches are confirmed by a person; suggestions are exact, unique names | Wrong Account = data to the wrong RM |
| D4 | Pulled records become review items; Accept uses CapHive's create rules | No unreviewed LPs on calls |
| D5 | Connector-neutral `IntegrationPassJob` with `claim_pass!`, proven by a test fetcher | Built once for Salesforce, Dynamics, HubSpot, Xero |
| D6 | Cursor on `SystemModstamp`, kept in `settings["cursors"]` | Incremental, restart-safe, no schema |
| D7 | Session renewal once per 401, under the connection's row lock | Two jobs never renew twice; no loop |
| D8 | Skip a fetch below 10% of daily API calls | Never exhaust a client's org |
| D9 | Simulated Salesforce with a SOQL subset; anything else `MALFORMED_QUERY` | Real client, faithful errors, small parser |
| D10 | Tests run the connector against the simulated Salesforce; only OAuth is WebMock-stubbed | The mock is Salesforce's API shape; one source of truth |

**Changed during the build**

| Log # | What changed | Why |
|---|---|---|
| 1 | `integration_review_items` (and `IntegrationReviewItem.upsert_from!`) built in phase 2, not 3 | `sync_pass` writes items; phase 2's H12/H13 need them |
| 2 | Event publish moved from `after_commit` to `ActiveRecord.after_all_transactions_commit`, scheduled in `after_save` (changes integration-connections D5) | counter_culture's `execute_after_commit` totals use that hook; an `after_commit` callback published before a remittance's paid amount reached its commitment (found by H9) |
| 3 | Connector errors carry `plain` words; `IntegrationProvider::Skip` for "don't run now" | Salesforce's messages ("rejected field Paid__c", "API limit low") read better than the defaults |
| 4 | The simulated consent page is connector-neutral (`simulated_consent_choices`, `simulated_consent_text`) | It was written around Slack channels |
| 5 | Provider hooks `test_message?`, `investor_details_opt_in?`, `default_subscriptions`, `send_all?` | Send test message and the investor-details switch are Slack's; CRMs subscribe to all their events and offer Send all figures |
| 6 | `IntegrationSendAll` service shared by the button and tests | One path |
| 7 | The won-opportunity query has no `LIMIT`; Salesforce (and the mock) page it, the client follows up to 10 pages | `LIMIT 200` stopped paging (found by E24) |
| 8 | E21: the next fetch re-reads the boundary record and skips it | The cursor is inclusive by design (D6) |
| 9 | The mock's composite upsert loads the batch's existing records once and inserts new ones in one statement | Prosopite flagged per-row queries |
| 10 | The API log masks URL paths only for Slack webhooks | Salesforce's `/services/data/…` paths were hidden |
| 11 | Simulated session expiry via `settings["simulated_expired_token"]` | The mock accepts the stored token; expiry needed its own switch |
| 12 | Accept asks for the new investor's email | CapHive's investor rules require one (the investor's own entity is built from it) |
| 13 | Matches / Review actions answer HTML with the tab itself (message inside the frame) as well as Turbo streams | Frame requests and non-JS clients lost suggestions, search results and Accept errors |
| 14 | Confirm loads existing matches in two queries and inserts new ones in one statement | Prosopite flagged per-pair queries |
| 15 | Simulated org seeds an Account per investor up to 500 (not 50) | Firms with many investors had no Accounts for the showcase LPs |
| 16 | Prepare adds the simulated Salesforce to a firm prepared before M2 | Prepared firms otherwise never got it |
| 17 | Showcase remittances are saved through the model, not inserted | Their totals (called) must reach the commitment, or a demo shows paid > called |
| 18 | Inline-job Prosopite entries for two subscribers in one request accepted | Tests run each subscriber's delivery job inline; in production they are separate jobs |
| 19 | Brakeman: Matches reads the two pair values without `permit` | Nothing is mass-assigned; values are checked against the firm's scope |
| 20 | UI review (real browser): Turbo-stream answers stream their message into `user_alert` (`IntegrationStreamAlerts`), across all integration screens | `flash.now` is never shown on a stream answer; Confirm, Sync now, Send all figures, Save events … showed nothing (E27) |
| 21 | UI review: Review empty state per list; amounts as ISO code + the currency's grouping (firm's currency when Salesforce sends none, with a tooltip); Matches show "Matched" with the Account id in a tooltip; "Connected to" = the org's host, account = the org | Wording and clutter found on the screens |

#### D1. One record per commitment, upserted by CapHive's id

- **Problem:** Rhea commits INR 5 Cr to Fund I and USD 1 M to Fund III; one Account field can't hold both.
- **Decision:** a custom object `CapHive_Commitment__c` (lookup `Account__c`, external id
  `CapHive_Id__c` = `CH-<commitment id>`), written with the composite upsert endpoint.
- **Why:**
  - Currency stays with the fund.
  - Upsert by external id needs no prior query; a re-send is idempotent.
  - Every firm gets the same object from one setup guide; no field mapping screen yet.
- **Not chosen:** summary fields on Account (currency mixing; mapping per org); Salesforce's own
  Opportunity objects (owned by fundraising, not CapHive).
- **Where:** `SalesforceCommitmentRows`, `SalesforceClient#upsert_commitments`.

#### D2. Push on M1 events

- **Problem:** figures change on approve/pay/distribute; we already have durable delivery.
- **Decision:** `SalesforceProvider#supported_events` = the three M1 events; `deliver_event` turns a
  payload into commitment ids (remittance → its commitment; call/distribution → the fund's matched
  commitments). Send all figures queues an `event_delivery` run with event `figures.all`.
- **Why:** retries, Queued-then-sweep, Activity and alert-once are reused unchanged.
- **Not chosen:** a nightly full push (stale for hours, wastes API calls).
- **Where:** `SalesforceProvider`, `IntegrationConnectionsController#send_all`.

#### D3. Matches confirmed by a person

- **Problem:** "Rhea Family Trust" vs "Rhea Family Trust Pvt Ltd"; two Accounts named "Orion".
- **Decision:** `IntegrationMatcher.suggest` queries Accounts by exact names in batches of 100 and
  suggests only names unique on both sides; nothing is saved until Confirm.
- **Why:** sending figures to a wrong Account leaks LP data to another relationship.
- **Not chosen:** fuzzy matching (false positives), auto-confirm.
- **Where:** `IntegrationMatcher`, `IntegrationRecordLink` (local `Investor`, external `Account`).

#### D4. Review before create

- **Problem:** won opportunities lack fund/folio; auto-created LPs would end up on capital calls.
- **Decision:** `IntegrationReviewItem` per pulled record; Accept runs `IntegrationReviewAccept`,
  which builds the investor (if new) and calls `CapitalCommitmentCreate` with
  `onboarding_completed: false`, all as the accepting admin (policies apply).
- **Why:** CapHive's own rules decide; the item records who accepted.
- **Not chosen:** import rows through `ImportCapitalCommitment` (a file-import path, no per-row UI).
- **Where:** `IntegrationReviewItem`, `IntegrationReviewAccept`, `IntegrationReviewItemsController`.

#### D5. Connector-neutral pass job

- **Problem:** M1 deferred passes; every pull connector needs claim, due check, retries.
- **Decision:** `IntegrationPassJob(connection_id, trigger, user_id)`: `claim_pass!` → create a
  `pass` run → `connector.sync_pass(connection, run)` → counts → `release_pass!`. The sweep enqueues
  due ones (`last_pass_started_at` older than `pass_interval`).
- **Why:** proven on the test fetcher, then Salesforce adds only `sync_pass`.
- **Not chosen:** sidekiq-unique-jobs (not installed; claim survives restarts).
- **Where:** `IntegrationPassJob`, `IntegrationSweepJob`, `TestFetcherProvider` (features/support).

#### D6. Cursor on SystemModstamp

- **Problem:** fetch only what changed, survive crashes, never miss a change at the boundary.
- **Decision:** query `SystemModstamp >= cursor` ordered ascending, limit 200 per page; the cursor
  advances to the last row's stamp only after the page is processed; equal stamps are de-duplicated
  by the item's fingerprint.
- **Why:** inclusive boundary + idempotent upsert = nothing lost, nothing doubled.
- **Not chosen:** `LastModifiedDate` (misses system updates); Streaming/CDC (needs a listener, out of scope).
- **Where:** `SalesforceProvider#sync_pass`; `settings["cursors"]["Opportunity"]`.

#### D7. Renew once, under a lock

- **Problem:** two jobs hit 401 together and both renew; or a refused renewal loops.
- **Decision:** `SalesforceSession#renew!` runs under `connection.with_lock`; if the stored token
  changed since the failing call, use it; else call the token endpoint once. A second 401 after
  renewal, or a refused renewal, raises `Refused`.
- **Why:** one renewal per expiry; refusal follows M1's Needs reconnecting path.
- **Where:** `SalesforceSession`, `SalesforceClient`.

#### D8. API limit guard

- **Problem:** an org has a daily API allowance shared with everything else they run.
- **Decision:** every response's `Sforce-Limit-Info: api-usage=used/max` is stored in settings; a
  fetch starts only if remaining ≥ 10%; pushes always go (they are few and important).
- **Where:** `SalesforceClient`, `SalesforceProvider#sync_pass`.

#### D9. Simulated Salesforce

- **Problem:** no org; the client must still be exercised for real.
- **Decision:** `SalesforceMockApi` on `login.salesforce.com` and `simulated.my.salesforce.com`:
  token (code and refresh grants), revoke, `query` with a SOQL subset parser, `sobjects/<obj>/describe`,
  composite upsert by external id; Salesforce error bodies. Records live in the simulator store.
- **Where:** `app/packs/integrations/salesforce/simulator/`.

#### D10. Tests on the simulated org

- **Problem:** WebMock stubs of every Salesforce call duplicate the mock and drift from it.
- **Decision:** connector features use a simulated connection (the mock answers); OAuth sign-in and
  renewal against real hosts are WebMock-stubbed once to prove the real path.
- **Where:** `features/integrations/salesforce*.feature`.

**FAQ**

| Question | Answer |
|---|---|
| What if a firm can't install the custom object? | Matching and review still work; figures wait, and the Matches tab says why. Field mapping onto their own Account fields is a later change. |
| Why is Send all figures a delivery run, not a pass? | It only writes; the delivery job already retries and records counts. Passes are for reading. |
| Why not Salesforce's Bulk API? | Batches of 200 cover firms up to a few thousand commitments; Bulk is listed as a risk for very large firms. |

---

## 3. One card per box

### ① Connect

Signs in with Salesforce's OAuth web-server flow and keeps the session renewed.

| Owns | Reads / receives | Produces |
|---|---|---|
| `SalesforceProvider#authorize_url/exchange_code/revoke`, `SalesforceSession` | code, region credentials | `Grant` (access, refresh, `instance_url`, org id/name) |

```mermaid
sequenceDiagram
    participant C as SalesforceClient
    participant S as SalesforceSession
    participant Conn as IntegrationConnection
    participant T as login.salesforce.com
    C->>S: 401 INVALID_SESSION_ID
    S->>Conn: with_lock, reload
    alt token changed since the call
        S-->>C: use the new token
    else same token
        S->>T: grant_type=refresh_token
        alt ok
            T-->>S: access_token
            S->>Conn: store
        else invalid_grant
            S-->>C: Refused
        end
    end
```

- Scopes: `api refresh_token`. `instance_url` must match `https://*.my.salesforce.com` (or the
  simulated host) — refused otherwise (security item 15).
- `external_account_id` = org id; name "Salesforce · <my domain>".

**Worked examples:** H8, E17, E22, X9 ([business rules § 3](business-rules.md#3-salesforce-connector)).

**FAQ**

| Question | Answer |
|---|---|
| Sandboxes? | Not in this change; a "Sandbox" choice on Connect (test.salesforce.com) is a small follow-up. |
| Why store `instance_url`? | Every REST call goes to the org's own host; Salesforce returns it at sign-in. |

### ② Matches

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationMatcher`, Matches tab | the firm's investors; Account queries | links (local Investor, external `Account`, origin `external`) |

```mermaid
flowchart TD
    S["Suggest"] --> Q["Account query:<br/>Name IN (100 names)"]
    Q --> U{"name unique in<br/>both systems?"}
    U -->|"yes"| SG["suggested (not saved)"]
    U -->|"no"| UN["unmatched"]
    SG --> CF["Confirm → link!"]
    CF --> CK{"Account already<br/>linked?"}
    CK -->|"yes"| R["refuse: already<br/>matched to X"]
    CK -->|"no"| OK["matched"]
```

- Suggestions are computed on request and shown, never stored.
- Pick Account searches `Name LIKE '%q%'` (escaped), 20 results.
- Role → access: company admin of the connection's entity (M1 `IntegrationConnectionPolicy#update?`).

**Worked examples:** H3, H4, E9, E10, X5 ([§ 2](business-rules.md#2-matches-and-review)).

**FAQ**

| Question | Answer |
|---|---|
| 2,000 investors? | Suggest pages in batches of 100 names (20 queries); the grid is paged 25. |

### ③ Figures out

| Owns | Reads / receives | Produces |
|---|---|---|
| `SalesforceCommitmentRows`, `deliver_event` | payload ids; commitments of matched investors | upserts; link fingerprints; run counts |

| Event | Commitments sent |
|---|---|
| `capital_remittance.paid` | the remittance's commitment |
| `capital_call.approved`, `capital_distribution.approved` | the fund's commitments whose investor is matched |
| `figures.all` | every commitment of every matched investor |

- Row fields: `CapHive_Id__c`, `Account__c`, `Fund__c`, `Folio__c`, `Currency__c`, `Committed__c`,
  `Called__c`, `Paid__c`, `Unfunded__c` (= committed − called), `Distributed__c`, `CapHive_URL__c`
  (`safe_sub_domain`). Amounts in major units of the folio currency.
- One query for the commitments (`pluck` of the needed columns), one for their links; rows whose
  fingerprint is unchanged are skipped; changed rows go 200 per request, `allOrNone: false`.
- Per-record failures: run Failed with "N of M failed: <first error>"; successful ones are touched.

**Worked examples:** H9, H10, H11, E15, E16, X10, X11.

**FAQ**

| Question | Answer |
|---|---|
| A call approval on a 600-LP fund? | 3 requests of 200; one query each for commitments and links. |

### ④ Salesforce API client

| Owns | Reads / receives | Produces |
|---|---|---|
| `SalesforceClient` | Faraday from `http_for` | parsed JSON; `Refused` / `Transient` / `Rejected` |

| Salesforce answer | Class | Activity detail |
|---|---|---|
| 401 `INVALID_SESSION_ID` | renew once (①), then `Refused` | "Salesforce refused CapHive's access" |
| 403 `REQUEST_LIMIT_EXCEEDED`, 503, timeouts | `Transient` | after retries: "Salesforce was unavailable" |
| 400 `INVALID_FIELD`, `JSON_PARSER_ERROR` | `Rejected` | "Salesforce rejected field <name>" |
| 404 `NOT_FOUND` on the CapHive object | `Rejected` (setup) | "Install the CapHive commitment object in Salesforce first" |
| 400 `MALFORMED_QUERY` | `Rejected` (our bug, logged error) | "Salesforce rejected the query" |

- API version pinned `v62.0`; `Sforce-Limit-Info` recorded (D8). Timeouts 5 s open / 20 s read.

**Worked examples:** E17, E18, E19, X11, X13.

### ⑤ Scheduled fetch

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationPassJob`, sweep's due step, Sync now | due connections; trigger | `pass` runs with counts |

```mermaid
flowchart TD
    J["IntegrationPassJob"] --> CL{"claim_pass!"}
    CL -->|"lost"| SK["run skipped<br/>Already running"]
    CL -->|"won"| R["run running"]
    R --> P["connector.sync_pass"]
    P -->|"ok"| OK["succeeded + counts;<br/>record_success!"]
    P -->|"Refused"| RF["failed; Needs<br/>reconnecting"]
    P -->|"Transient"| TR{"attempts left?"}
    TR -->|"yes"| RT["retry_job<br/>1/2/5/10/15 min"]
    TR -->|"no"| FL["failed; record_failure!"]
    OK --> RL["release_pass!"]
    RF --> RL
    FL --> RL
```

- Retries keep the claim (the retry re-claims only if released); a crash leaves it to go stale at 30 min.
- Due: `pull?` connectors, status Connected / Sync failing, Integrations on, `last_pass_started_at`
  nil or older than `pass_interval` (Salesforce 60 min).

**Worked examples:** H1, H2, E1–E8, X1–X4 ([§ 1](business-rules.md#1-scheduled-fetch-connector-neutral)).

### ⑥ Won opportunities in

| Owns | Reads / receives | Produces |
|---|---|---|
| `SalesforceProvider#sync_pass` | cursor, links, items | review items; counts; new cursor |

- SOQL: `SELECT Id, Name, Amount, CloseDate, StageName, IsWon, AccountId, Account.Name, Owner.Name,
  SystemModstamp [, CurrencyIsoCode] FROM Opportunity WHERE IsWon = true AND SystemModstamp >= <cursor>
  ORDER BY SystemModstamp ASC LIMIT 200`, following `nextRecordsUrl` up to 10 pages per pass.
- Per row: linked and `ours?` → skipped; item exists, same fingerprint → skipped; else upsert item
  (pending / dismissed-returns / accepted-flag) → written.
- First fetch: cursor = connection time (only opportunities won from now on).

**Worked examples:** H12, E20, E21, H13.

### ⑦ Review and accept

| Owns | Reads / receives | Produces |
|---|---|---|
| `IntegrationReviewItem`, `IntegrationReviewAccept`, controller | admin's form | investor, commitment, links |

```mermaid
flowchart TD
    A["Accept (admin)"] --> I{"existing investor<br/>chosen?"}
    I -->|"yes"| PI{"policy_scope<br/>includes it?"}
    PI -->|"no"| RX["refuse: no access"]
    I -->|"no"| NI["Investor.new (name)"]
    PI -->|"yes"| C["CapitalCommitmentCreate<br/>(onboarding false)"]
    NI --> C
    C -->|"errors"| RE["show the rule's message;<br/>nothing saved"]
    C -->|"ok"| L["link Opportunity → commitment,<br/>Account → investor"]
    L --> S["item accepted, by, at"]
```

- One transaction for investor + commitment + links + item; Pundit `create?` on each as the admin.
- Fund list: `policy_scope(Fund)` of the firm.

**Worked examples:** H5, H6, H7, E11–E14, X6–X8.

### ⑧ Screens, alerts, simulated Salesforce

| Owns | Reads / receives | Produces |
|---|---|---|
| Matches/Review tabs, `new_items` alert, `SalesforceMockApi`, schema.yml | — | pages; one alert per fetch with new items |

- Alert: `IntegrationConnectionNotifier` kind `new_items` ("3 won opportunities to review in
  Salesforce"), only when a fetch adds ≥ 1 pending item.
- Simulated records: Account (`001…`), Contact (`003…`), Opportunity (`006…`),
  CapHive_Commitment__c (`a0C…`), 18-character ids. Dynamic seed: an Account per firm investor
  (first 50). Console tool on Opportunity: **Mark Closed Won** (sets stage, `IsWon`, stamp).
- SOQL subset: `SELECT fields FROM obj [WHERE c (AND c)*] [ORDER BY f [ASC|DESC]] [LIMIT n]`; ops
  `= != < > <= >= LIKE IN`; literals: quoted strings, numbers, booleans, ISO datetimes; one level of
  `Account.`/`Owner.` relationship. Anything else → 400 `MALFORMED_QUERY`.

**Worked examples:** H14, E23, E24, X12, H15, H16 ([§ 4–5](business-rules.md#4-simulated-salesforce)).

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace connections {
        class IntegrationPassJob {
            <<job>>
            +perform(connection_id, trigger, user_id)
        }
        class IntegrationReviewItem {
            <<model>>
            +upsert_from!(connection, type, id, fields)
            +accept!(user, record)
            +dismiss!(user)
        }
        class IntegrationReviewAccept {
            <<service>>
            +call(item, user, params) CaptureReply
        }
        class IntegrationMatcher {
            <<service>>
            +suggest(connection, investors)
            +confirm!(connection, user, pairs)
            +search(connection, q)
        }
    }
    namespace salesforce {
        class SalesforceProvider {
            <<connector>>
            +exchange_code()
            +deliver_event()
            +sync_pass()
            +search_accounts()
        }
        class SalesforceClient {
            <<client>>
            +query(soql)
            +describe(obj)
            +upsert_commitments(rows)
        }
        class SalesforceSession {
            <<service>>
            +renew!(connection, failed_token)
        }
        class SalesforceCommitmentRows {
            <<service>>
            +for(connection, commitment_ids)
        }
        class SalesforceMockApi {
            <<mock>>
            +call(env)
        }
        class SoqlSubset {
            <<parser>>
            +parse(q)
        }
    }
    SalesforceProvider --> SalesforceClient
    SalesforceClient --> SalesforceSession
    SalesforceProvider --> SalesforceCommitmentRows
    SalesforceMockApi --> SoqlSubset
    IntegrationPassJob --> SalesforceProvider
    IntegrationReviewAccept --> IntegrationReviewItem
```

### Data model and schema changes

```mermaid
erDiagram
    integration_connections ||--o{ integration_review_items : "holds"
    integration_connections ||--o{ integration_record_links : "remembers"
    integration_review_items }o--o| capital_commitments : "accepted as"
    integration_review_items {
        bigint entity_id
        bigint integration_connection_id
        string external_type
        string external_id
        string status
        json fields
        string fingerprint
        boolean changed_since_accept
        string record_type
        bigint record_id
        bigint reviewed_by_id
        datetime reviewed_at
    }
```

Indexes: unique `[integration_connection_id, external_type, external_id]`; `[integration_connection_id, status, id]`.

**Schema changes**

`integration_review_items` (new): pulled records waiting for a person (D4).

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` | new, not null, readonly | tenant scope |
| `integration_connection_id` | new, not null | the connection it came from |
| `external_type` (40), `external_id` (64) | new | e.g. `Opportunity`, `006…` |
| `status` (10) | new, default `pending` | pending / accepted / dismissed |
| `fields` | new json | name, account, amount, currency, close date, owner (≤ 4 KB) |
| `fingerprint` (64) | new | detect changes on re-fetch |
| `changed_since_accept` | new boolean | E14 flag |
| `record_type`/`record_id` | new polymorphic, nullable | the accepted commitment |
| `reviewed_by_id`, `reviewed_at` | new | who decided |
| unique `[connection, external_type, external_id]` | new | one item per record (E11) |
| `[connection, status, id]` | new | the tab's filtered list |

Existing models: `IntegrationSyncRun` gains trigger `backfill`? — no; `figures.all` is an
`event_delivery` (D2). `IntegrationConnectionNotifier` gains kind `new_items`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ④ | `Session(access_token, instance_url)` | client never stores tokens itself |
| ② → ③ | links local Investor ↔ external `Account` | only matched investors are sent |
| ③ → ④ | `upsert_commitments(rows)` ≤ 200 | rows carry no investor names beyond the Account id |
| ⑤ → ⑥ | `sync_pass(connection, run)` → `{read:, written:, skipped:, failed:}` | raises `Refused`/`Transient` only |
| ⑥ → ④ | `query(soql)` | SOQL built from constants + escaped literals |
| ⑥ → ⑦ | `IntegrationReviewItem.upsert_from!` | no CapHive business record written |
| ⑦ → ② | `IntegrationRecordLink.link!` | origin `external` |
| ⑧ → ⑦ | controller actions | Pundit per action |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| "N won opportunities to review in Salesforce" | a fetch adds ≥ 1 pending item | company admins of the entity | bell + email (`IntegrationMailer`) | no (internal) | on | once per fetch (the run id is in the event) |
| Needs reconnecting / Sync failing | as M1 | as M1 | as M1 | no | on | once per transition (M1) |
| Investor-facing | — | none: investors are never notified by this change (Accept creates a commitment with onboarding not completed; existing onboarding emails are unchanged and not triggered) | — | — | — | — |

### Cross-cutting concerns

#### Transactions and queries

- Accept: one transaction (investor, commitment, links, item). No HTTP inside.
- Push: queries outside any transaction; links touched after Salesforce answers.

#### Exception handling and monitoring

- Unexpected errors in passes/deliveries: run Failed "Something went wrong", `ExceptionNotifier`;
  `MALFORMED_QUERY` logged as error (our bug).

#### Performance

**Query budget**

| Page / frame / job | Rows | Queries budget | Preloads / grouped | Per-row lookups avoided |
|---|---|---|---|---|
| Matches tab (25/page) | 25 investors | ≤ 8 | links `where(local_id: ids)` once | link per investor |
| Suggest matches | 100 names / batch | ≤ 4 + 1 API call per 100 | — | per-name API calls |
| Review tab (25/page) | 25 items | ≤ 6 | reviewers preloaded | user per row |
| Accept | 1 | ≤ 40 (commitment create callbacks) | — | — |
| `deliver_event` (call on 600 LPs) | 600 | ≤ 6 + 3 API calls | commitments `pluck`; links one query; funds one | per-commitment queries |
| `IntegrationPassJob` (Salesforce, 200 opps) | 200 | ≤ 8 per page | links and items `where(external_id: ids)` | per-row find_by |

- Each row has a `runs at most N database queries` scenario on data with more items than a page.

#### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| 1 Pack boundaries | `integrations/salesforce` pack folder; connector-neutral parts in `connections` | `integrations/slack` | all |
| 2 Thin controllers | tabs render; services decide | `IntegrationConnectionsController` | ②⑦ |
| 3 Single responsibility | client / session / rows / provider split | Slack client/provider | ①③④ |
| 4 Reuse before you add | M1 events, delivery job, links, runs, simulator, `CapitalCommitmentCreate` | listed | all |
| 5 Configuration as data | not needed — fixed object (D1); mapping later | — | — |
| 6 State machines | review item status (stateDiagram) | runs (M1) | ⑦ |
| 7 Append-only | runs append-only; items keep who/when | M1 runs | ⑤⑦ |
| 8 Background work | pass job, delivery job, sweep (cron exists) | M1 jobs | ③⑤ |
| 9 Notifications | `IntegrationConnectionNotifier` kind `new_items` | M1 kinds | ⑧ |
| 10 UI | lazy tabs, Turbo streams, FormCard | `funds/_owner_fund_details` | ⑧ |
| 11 Queries | pluck, grouped link lookups, no per-row queries | M1 publisher | ③⑥ |
| 12 AI | not needed — no AI | — | — |
| 13 Rollout | per firm (flag + connect); phases shippable | M1 | — |
| 14 YAGNI / DRY | no field mapping, no Bulk API, no sandbox yet | — | — |

#### Security

| Item | How this design meets it | Where | Test |
|---|---|---|---|
| 1 Authorization | every action `authorize`; items/links via `policy_scope(IntegrationConnection)`; Accept checks `Investor`/`CapitalCommitment` policies as the admin | controllers, ⑦ | X7, X8 |
| 2 Tenant isolation | items, links scoped by connection → entity; `entity_id` readonly; fund and investor validated same-firm | ⑦ | X7, X4 |
| 3 Mass assignment | Accept permits `investor_id`, `investor_name`, `fund_id`, `amount`, `folio_id` only | ⑦ | X6 |
| 4 No code from data | object/field names are constants; mock's SOQL parser never evaluates | ④⑧ | E23 |
| 5 Injection | SOQL literals escaped (`'` and `\`); names never interpolated unescaped | ②⑥ | E9 |
| 6 Background jobs | jobs take ids, reload through the connection, re-check flag/status | ③⑤ | E2, E8 |
| 7 Files | N/A — no uploads | — | — |
| 8 AI | N/A — no AI | — | — |
| 9 Webhooks, tokens, links | OAuth state as M1; `instance_url` host allowlist; CapHive link uses `safe_sub_domain` | ① | H8 |
| 10 Rate limiting | API-limit guard (D8); passes hourly; Send all figures single-flight per connection | ⑤ | E18 |
| 11 Audit | Accept records reviewer; commitments `audited` as today; matches audited via link rows | ⑦ | H6 |
| 12 Verification | Brakeman/bundler-audit; `features/security/integrations_salesforce.feature` | — | X7, X8 |
| 13 Stored paths | N/A — no user-saved paths | — | — |
| 14 File names | N/A | — | — |
| 15 Hosts and URLs | only `*.my.salesforce.com` / `login.salesforce.com` (or the simulated host) | ①④ | X12 |
| 16 Enforce at the endpoint | Accept/Dismiss/Match actions refuse non-admins directly | controllers | X8 |
| 17 Impersonation | no connect while support is signed in (M1 rule) | ① | M1 X6 |
| 18 Second person on money | N/A — Accept creates a commitment with onboarding not completed; approvals of money happen later as today | — | — |
| 19 Verification flags | `onboarding_completed` forced false; never from params | ⑦ | H6 |
| 20 Security events | `integration.connected/…` (M1) for Salesforce | ① | H8 |
| 21 PII and secrets | tokens encrypted in credentials; item `fields` (names, amounts) scrubbed by `DevPiiScrubber` | ⑦ | — |
| 22 Emails that carry access | alert links to the Review tab (sign-in required) | ⑧ | H13 |
| 23 Front end | Salesforce names shown escaped | ⑦⑧ | E9 |
| 24 Inbound and switch-on | no inbound endpoint; pull only | — | — |

### Worked examples

All H/E/X rows are in [business-rules.md](business-rules.md): § 1 scheduled fetch (H1–H2,
E1–E8, X1–X4), § 2 matches and review (H3–H7, E9–E14, X5–X8), § 3 Salesforce connector (H8–H13,
E15–E22, X9–X11), § 4 simulated Salesforce (H14, E23, E24, X12, X13), § 5 showcase (H15, H16).

### Testing

- Cucumber only. Shared setup in business-rules.md; reuse `integrations_steps.rb`,
  `integrations_events_steps.rb`, simulator steps; new `integrations_salesforce_steps.rb`,
  `integrations_pass_steps.rb`, `features/support/integrations/test_fetcher_provider.rb`.
- Every scenario carries `# <ID> — <path>`; code comments name the IDs they implement.

### Risks and open questions

- **Firms that can't install the object** → matching and review still work; field mapping is the next change.
- **Very large firms** (10,000+ commitments) → batches of 200 within API limits; Bulk API later.
- **Multi-currency orgs** → `CurrencyIsoCode` read when present; otherwise the fund's currency on Accept.
- **Token refresh races** → D7 lock.
- No open questions.

### Post-deploy steps

| Step id | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| salesforce-connected-app | production | Create the region's Salesforce connected app (callback `/integrations/oauth/salesforce/callback`, scopes `api refresh_token`); add `integrations.salesforce.client_id`/`client_secret` | Real sign-in | Salesforce card shows Connect; skip until offered |
| salesforce-setup-guide | production | Publish `docs/modules/integrations/salesforce_setup.md` to CS | Clients install the object | CS has the guide |
| qa-checklist | staging_in | Run qa-checklist.md | Sign-off | Recorded |

### FAQ

| Question | Answer |
|---|---|
| Can Dynamics reuse this? | Matches, review items, pass job and Accept are connector-neutral; Dynamics adds a provider, client and mock. |
| What does Disconnect do to Salesforce data? | Nothing; CapHive commitment records stay. Links and items stay in CapHive for history. |
