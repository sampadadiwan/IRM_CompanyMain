# Plaid fund bank feed — Design

> **Audience:** Engineers. **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) ·
> [LLD](lld.md) · [Specs](specs/) · [Scoping note](../../../docs/modules/integrations/plaid_bank_feed.md)

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough: one example, start to finish](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
  - [FAQ](#faq)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [Lifecycles](#lifecycles)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
  - [Assumptions](#assumptions)
  - [FAQ](#faq-1)
- [3. One card per box](#3-one-card-per-box)
  - [① Connect](#-connect)
  - [② Bank connection](#-bank-connection)
  - [③ Plaid's message](#-plaids-message)
  - [④ Read the feed](#-read-the-feed)
  - [⑤ Kept deposits](#-kept-deposits)
  - [⑥ Match each open call](#-match-each-open-call)
  - [⑦ Results and payments](#-results-and-payments)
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
  - [FAQ](#faq-2)

---

## 1. The idea

### What this adds

- A new **connector** in the Integrations framework — `plaid`, owned by a **Fund**, like Xero fund books
  (`xero_ledger`). Connect, Activity, health, Reconnect, Pause, Sync now and the simulator all come from the framework.
- Its pass reads the fund's **posted deposits** from Plaid and keeps them. When something changed, it runs the
  **existing remittance reconciliation** on each open capital call with those deposits instead of an uploaded file.

### The idea in one picture

```mermaid
flowchart LR
    C1["① Connect<br/>admin signs in at the bank<br/>in Plaid's popup"]
    C2["② Bank connection<br/>the fund's link to one<br/>bank login"]
    C3["③ Plaid's message<br/>'there is news' —<br/>only a nudge"]
    C4["④ Read the feed<br/>what changed since<br/>last time"]
    C5["⑤ Kept deposits<br/>posted money-in,<br/>fund currency"]
    C6["⑥ Match each open call<br/>the existing matcher,<br/>fed by the feed"]
    C7["⑦ Results and payments<br/>Reconciliation tab,<br/>exact → payment"]
    C1 -- "creates" --> C2
    C3 -- "schedules a read of" --> C2
    C2 -- "is read by" --> C4
    C4 -- "keeps" --> C5
    C4 -- "if changed,<br/>starts" --> C6
    C5 -- "window of<br/>deposits" --> C6
    C6 -- "writes" --> C7
```

### Key concepts

```mermaid
flowchart LR
    ITEM["Plaid item<br/>(one bank login)"] -- "is held by" --> CONN["Bank connection"]
    CONN -- "lists" --> ACC["Chosen accounts"]
    CONN -- "remembers" --> CUR["Cursor"]
    CUR -- "gives" --> CHG["Changes<br/>added/modified/removed"]
    CHG -- "posted money-in" --> DEP["Kept deposit"]
    DEP -- "inside" --> WIN["Call window"]
    WIN -- "feeds" --> RUN["Feed run"]
    RUN -- "exact + auto-apply" --> PAY["Payment<br/>ref PLD-…"]
    PAY -. "same amount+date<br/>other source" .-> GUARD["Cross-source guard"]
```

| Concept | What it is, in one line | Example from the walkthrough | Stored in |
|---|---|---|---|
| Plaid item | One bank login at Plaid, holding one or more accounts | Chase login, item `itm_7Q…` | Connection `settings.item_id` |
| Access token | Plaid's long-lived key to read the item | `access-production-…` | Connection `credentials` (encrypted) |
| Bank connection | The fund-owned `IntegrationConnection` for one item | "Chase ****4521" on Alpha Growth Fund I | `integration_connections` |
| Chosen accounts | The item's accounts picked in Plaid's popup | checking ****4521 | Connection `settings.accounts` |
| Cursor | Plaid's bookmark: "changes since here" | `CAESJ…` | Connection `settings.sync_cursor` |
| Changes | One read's added / modified / removed transactions | 1 added | Not stored (read in the pass) |
| Posted / pending | Whether the bank has finished the transaction | wire pending 09:00, posted 15:00 | Plaid field `pending` |
| Kept deposit | A posted, money-in, fund-currency transaction on a chosen account | $250,000 Dec 3 | `bank_feed_deposits` (new) |
| Withdrawn deposit | A kept deposit Plaid later removes | bank reversal | `bank_feed_deposits.withdrawn_at` |
| Open call | Approved call with any remittance collected < called | Call #3 | Derived |
| Call window | Kept deposits dated ≥ call date − 7 days | from Nov 24 for Call #3 (Dec 1) | Derived |
| Feed run | A reconciliation run whose input is the call window | run after Dec 3 read | `support_agent_reports` (existing) |
| Feed reference | The payment's `reference_no` for a feed deposit: `PLD-` + 32 hex of SHA-256(transaction id) | `PLD-9f2c…` (36 chars) | `capital_remittance_payments.reference_no` |
| Cross-source guard | Exact row → Needs review when the remittance already has a same-amount, same-date payment from the other source | upload #8812 then feed | Logic only |
| Consent expiry | When the bank's consent to Plaid ends | Dec 17 | Connection `settings.consent_expires_at` |
| Nudge | "Read now", debounced to one read a minute | Plaid message → read | `IntegrationPush.nudge!` (existing) |

#### Kept deposit — what is kept and what isn't

- **What:** a copy of one Plaid transaction that is posted, money-in (Plaid `amount` < 0) and in the fund's currency,
  on an account chosen at connect.
- **Why:** a feed run must see the whole call window, not only the newest read. Otherwise the tab (which shows the
  newest report only) would drop earlier Needs review rows.

| Plaid transaction | Kept? | Counted as |
|---|---|---|
| Posted, −250000.00 USD, ****4521 | Yes | written |
| Pending | No | skipped (pending) |
| Posted, +40000.00 (money out) | No | skipped (outgoing) |
| Posted, EUR on a USD fund | No | skipped (other currency) |
| Posted, on an account not chosen | No | skipped (other account) |
| Same transaction id again | Updated in place | skipped if unchanged |

- **Does NOT cover:** money out, other currencies, pending. Nothing is matched from a pending row.
- **Removed later:** unrecorded → deleted; recorded → kept with `withdrawn_at`, admins told once (E22, E23).

```mermaid
sequenceDiagram
    participant B as Bank
    participant P as Plaid
    participant CH as CapHive pass
    B->>P: wire seen (pending)
    P->>CH: added: P-111 pending
    CH->>CH: skip (pending)
    B->>P: wire posted
    P->>CH: removed: P-111, added: T-222 posted
    CH->>CH: keep T-222
```

#### Feed run — the existing matcher with another input

- **What:** `RemittanceReconciliationAgent` run with `bank_feed: true`. Steps 1–2 read the call window from
  `bank_feed_deposits` instead of an xlsx. Steps 3–8 are unchanged.
- **Triggers:** a pass that wrote or withdrew a deposit (once per open call, oldest first); **Use the bank feed** in Run
  Reconciliation.
- **Does NOT:** change scoring, tiers, auto-apply, Confirm/Reassign/Undo, or the report layout (one Source line added).
- **Email:** sent only when this run's rows differ from the call's previous report (fingerprint), so a quiet read emails
  nobody (H17, E31).

#### Cross-source guard — never record one wire twice

- **What:** an **exact** row is moved to Needs review when its remittance already has a payment with the same amount and
  date whose reference comes from the other source.
- **Sources:** feed = `PLD-…`; upload = anything else (bank id like ICICI "Tran Id", or `SYN-…`).
- **Today's rule kept:** an upload `SYN-` row against a same amount/date payment still goes to review (existing).
- **Example:** payment #8812 (upload, ref `SYN-a1…`, $250,000, Dec 3) + feed row `PLD-9f…` $250,000 Dec 3 →
  Needs review "may already be recorded from an uploaded statement (payment #8812)".
- **Reject/undo:** the person confirms (records a second payment on purpose) or ignores the row. Nothing automatic.

### Walkthrough: one example, start to finish

**Setup:** firm **Orbit Capital (US)**, fund **Alpha Growth Fund I** (USD). **Dana Ortiz** is the company admin; **Sam
Lee** runs fund ops. Call #3 is dated **Dec 1, 2026**, $5,000,000 called. **Smith Family Trust** owes $250,000; its KYC
bank account is 4417889210. Rivera Holdings LLC owes $500,000. The firm's Remittance Reconciliation agent has tolerance
$0, auto-apply exact **Yes**, and the report email goes to ops@orbit.example.

Legend: ✓ done · ⏳ waiting · ✗ refused.

```mermaid
timeline
    Dec 1 : Call #3 approved
    Dec 2 : Dana connects Chase (①②) : First read keeps Rivera $499,975 (④⑤) : Feed run → Needs review (⑥⑦)
    Dec 3 : Trust wires $250,000 : Plaid nudges (③) : Read + feed run → payment (④⑥⑦)
    Dec 10 : Chase needs sign-in → Needs reconnecting
    Dec 11 : Sam uploads a statement (fallback)
    Dec 12 : Dana reconnects → missed deposits read, duplicate goes to review
```

**Part A — connect (Dec 2)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | 09:55 | Dana opens Call #3 › Reconciliation | ⑦ card: no connection | Bank feed card: **Not connected** · Connect bank |
| 2 | 09:56 | Dana clicks Connect bank | ① link token made; Plaid JS opens | Plaid popup |
| 3 | 09:58 | Dana approves checking ****4521 | ① public token → access token; ② connection created | Card: **Connected · Chase ****4521** |
| 4 | 09:58 | First read queued | ④ 90 days read; ⑤ keeps Rivera's $499,975 (Dec 2) | Activity: Read 12 · Written 1 · Skipped 11 |
| 5 | 09:59 | Feed run on Call #3 | ⑥ window from Nov 24; Rivera name-only → probable | Tab: Rivera **Likely match** |

**Part B — a wire lands (Dec 3)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 6 | 10:14 | Trust wires $250,000 | — | Same as row 5 |
| 7 | 10:20 | Plaid sends SYNC_UPDATES_AVAILABLE | ③ signature checked; nudge | Read queued |
| 8 | 10:20 | Read | ④ cursor → 1 added, posted; ⑤ kept (`PLD-9f2c…`) | Activity: Written 1 |
| 9 | 10:21 | Feed run on Call #3 | ⑥ window: Rivera + Trust; ORG=/4417889210 = KYC → exact; ⑦ payment | Trust **Matched · Recorded**<br/>Rivera **Likely match** (same as row 5)<br/>Email sent (rows changed) |
| 10 | 16:00 | Scheduled read finds nothing | ④ no changes → no feed run | No email |

**Part C — something goes wrong (Dec 10–12)**

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 11 | Dec 10 | Read refused: ITEM_LOGIN_REQUIRED | ④ raises Refused → framework | Connection **Needs reconnecting**<br/>One email to company admins<br/>Card: Reconnect |
| 12 | Dec 11 | Rivera wires again? No — Lee Family Office wires $100,000; Sam uploads the bank's xlsx | Upload run (existing) records payment #8812 (`SYN-…`) | Lee **Recorded** (from upload) |
| 13 | Dec 12 | Dana clicks Reconnect | ① update-mode popup; ② same item, new grant | Connected |
| 14 | Dec 12 | Read from saved cursor | ④ Lee's wire arrives from the feed; ⑤ kept | Written 1 |
| 15 | Dec 12 | Feed run | ⑥ Lee exact, but #8812 same amount/date from upload → guard | Lee **Needs review** "may already be recorded from an uploaded statement (payment #8812)"<br/>No second payment |
| 16 | Dec 12 | Sam clicks Undo? No — leaves it | Existing panel | Row stays for reference |

**The key moment (row 15):**

```
Call #3 › Reconciliation        Source: Bank feed · Chase ****4521 · read Dec 12, 2026 09:04 (deposits since Nov 24, 2026)
 Investor               Deposit        Tier           Payment
 Rivera Holdings LLC    $499,975.00    Likely match   —            [Confirm] [Reassign]
 Smith Family Trust     $250,000.00    Matched        Recorded     (PLD-9f2c…)
 Lee Family Office      $100,000.00    Needs review   —            may already be recorded from an uploaded statement (payment #8812)
```

**What to notice**
- Nobody uploaded anything for rows 4–10.
- Row 10: a read with no change costs one API call and no run, no email.
- Row 15: the guard only fires because the same wire came in twice, from two sources.
- The tab always shows the whole window (Rivera from Dec 2 is still there on Dec 12).

### Key ideas

| Idea | In one line | Card |
|---|---|---|
| Framework connector | Everything but connect + read is the Integrations framework | [②](#-bank-connection) |
| Message is a nudge | Plaid's webhook body is never trusted for data | [③](#-plaids-message) |
| Keep, then match | Deposits are stored so each run sees the full window | [⑤](#-kept-deposits) |
| Matcher unchanged | Only its input steps learn a second source | [⑥](#-match-each-open-call) |
| One wire, one payment | Feed reference + cross-source guard | [⑦](#-results-and-payments) |

### FAQ

| Question | Answer |
|---|---|
| Why not feed Plaid rows straight into the matcher without storing them? | The tab shows the newest report only; a run with only the newest wire would hide earlier review rows. Storing also makes "Use the bank feed" work without calling Plaid. |
| Why a fund-owned connection and not firm-owned? | Each fund has its own bank account; the Xero fund books precedent already supports Fund owners. |
| Why not block uploads while the feed is on? | The upload is the fallback when the feed breaks (row 12); the guard covers the overlap. |
| Does Plaid move money? | No. Only `transactions/sync`, `item/get`, `accounts/get`, `item/remove` are called. |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    C1["① PlaidConnectionsController<br/>+ plaid_link_controller.js<br/><i>link token → exchange → connect</i>"]
    C2["② IntegrationConnection<br/>provider plaid, owner Fund<br/><i>grant, cursor, health</i>"]
    C3["③ PlaidWebhooksController<br/>+ PlaidWebhookVerifier<br/><i>verify JWT, nudge</i>"]
    C4["④ PlaidProvider#sync_pass<br/>→ PlaidFeedSync<br/><i>transactions/sync loop</i>"]
    C5["⑤ BankFeedDeposit<br/>table bank_feed_deposits<br/><i>posted money-in rows</i>"]
    C6["⑥ BankFeedReconcile<br/>→ SupportAgentJob(bank_feed)<br/>→ RemittanceReconciliationAgent"]
    C7["⑦ SupportAgentReport +<br/>CapitalRemittancePayment<br/><i>tab, payments, email</i>"]
    C1 -- "IntegrationOrganisation<br/>Choice.connect!" --> C2
    C3 -- "IntegrationPush.nudge!" --> C2
    C2 -- "IntegrationPassJob" --> C4
    C4 -- "upsert / withdraw" --> C5
    C4 -- "changed? →<br/>enqueue(fund)" --> C6
    C5 -- "BankFeedDeposit.<br/>window_for(call)" --> C6
    C6 -- "report + payments" --> C7
    click C1 "#-connect"
    click C2 "#-bank-connection"
    click C3 "#-plaids-message"
    click C4 "#-read-the-feed"
    click C5 "#-kept-deposits"
    click C6 "#-match-each-open-call"
    click C7 "#-results-and-payments"
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eeeeee,stroke:#777,color:#000
    class C1,C3,C4,C5 new
    class C6,C7 mod
    class C2 reuse
```

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | Connect | `PlaidConnectionsController`, `plaid_link_controller.js`, `PlaidClient`, `IntegrationConnectionPolicy#connect_bank_feed?` | Link token, exchange, create/reconnect the connection | Admin click | Who may connect; duplicate account | [①](#-connect) |
| ② | Bank connection | `IntegrationConnection`, `PlaidProvider` | Holds grant, cursor, health | Always | Status | [②](#-bank-connection) |
| ③ | Plaid's message | `PlaidWebhooksController`, `PlaidWebhookVerifier`, `IntegrationPush` | Verifies, nudges a read | Plaid POST | Genuine? which connection? | [③](#-plaids-message) |
| ④ | Read the feed | `PlaidFeedSync`, `PlaidClient` | Cursor loop, filters, consent check | Pass (nudge, 6 h, Sync now) | Keep / skip / withdraw; changed? | [④](#-read-the-feed) |
| ⑤ | Kept deposits | `BankFeedDeposit` | Stores posted money-in rows | Written by ④ | Window per call | [⑤](#-kept-deposits) |
| ⑥ | Match each open call | `BankFeedReconcile`, `SupportAgentJob`, `RemittanceReconciliationAgent`, `PlaidNarrationParser` | Runs the matcher per open call | After a changed read; Run Reconciliation | Which calls; email or not | [⑥](#-match-each-open-call) |
| ⑦ | Results and payments | `SupportAgentReport`, `RemittanceDepositPaymentApplier`, `_capital_remittance_reconciliation_panel`, `plaid/_bank_feed_card` | Tab, payments, card | End of run | Cross-source guard | [⑦](#-results-and-payments) |

### One run, end to end

```mermaid
sequenceDiagram
    participant P as Plaid
    participant W as PlaidWebhooksController
    participant V as PlaidWebhookVerifier
    participant N as IntegrationPush
    participant J as IntegrationPassJob
    participant S as PlaidFeedSync
    participant D as BankFeedDeposit
    participant R as BankFeedReconcile
    participant A as RemittanceReconciliationAgent
    P->>W: POST /integrations/plaid/webhook (JWT)
    W->>V: verify!(request, connection)
    V->>P: webhook_verification_key/get(kid)
    V-->>W: ok
    W->>N: nudge!(connection)
    N->>J: perform_later(id, "inbound")
    J->>S: sync_pass(connection, run)
    S->>P: item/get, transactions/sync(cursor)…
    S->>D: upsert posted money-in
    S->>S: save cursor
    S->>R: enqueue(fund) (changed)
    R->>A: SupportAgentJob(bank_feed: true) per open call
    A->>D: window_for(call)
    A->>A: parse, score, apply exact, email if changed
```

### Lifecycles

**Connection status** (stored, `integration_connections.status`, existing framework — unchanged):

```mermaid
stateDiagram-v2
    [*] --> connected: connect
    connected --> needs_reconnect: Refused<br/>(login/revoked)
    connected --> sync_failing: failing 24 h
    sync_failing --> connected: a success
    needs_reconnect --> connected: Reconnect
    connected --> paused: Pause
    paused --> connected: Resume
    connected --> disconnected: Disconnect
    needs_reconnect --> disconnected: Disconnect
```

**Kept deposit** (stored `withdrawn_at`; "recorded" derived from a payment with its feed reference):

```mermaid
stateDiagram-v2
    [*] --> kept: posted, money-in
    kept --> recorded: payment with<br/>PLD ref
    kept --> [*]: Plaid removed<br/>(unrecorded)
    recorded --> withdrawn: Plaid removed<br/>(alert once)
```

### What users see

| At a glance | Where | Who |
|---|---|---|
| Bank feed card (not connected / connected / needs reconnecting / consent ending / agent missing) | Capital call › Reconciliation tab, top | Company admins with Integrations on; status line for others who can see the tab |
| Plaid popup | Over the tab | Company admin |
| Run Reconciliation › source choice | Call › Actions | Users who can run reconciliation (existing) |
| Source line on results | Reconciliation tab | Same as today |
| Plaid catalogue card + connection page | Integrations | Company admins (existing pages) |

**Main journey — Dana connects, Sam sees the match:**

```
┌ Call #3 › Reconciliation ──────────────────────────────────────────────────────┐
│ 🏦 Bank feed ⓘ ①                                                               │
│ Connected to Chase · ****4521 · ● Connected ②  Last read Dec 3, 2026 10:21     │
│                                   [ Sync now ③ ] [ Open connection ④ ]         │
│ Source: Bank feed · Chase ****4521 · read Dec 3, 2026 10:21 (since Nov 24) ⑤   │
│  Investor             Deposit       Tier          Payment                      │
│  Smith Family Trust   $250,000.00   Matched       Recorded ⑥                   │
└────────────────────────────────────────────────────────────────────────────────┘
```

| Step | The user… | They see |
|---|---|---|
| ① | hovers ⓘ | "Reads posted deposits only — never money out, pending items or investors' accounts" |
| ② | reads status | Connection health badge (framework `integration_health_badge`) |
| ③ | clicks Sync now | Flash "Reading Chase now"; tab reloads after the run |
| ④ | opens connection | Existing connection page (Activity, Pause, Disconnect) |
| ⑤ | reads source | Which source and window made these results |
| ⑥ | sees payment | Existing Recorded state |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| Bank feed card | Card in a tab | `xero_ledger/_fund_card` | Existing (call show) | Inside existing Reconciliation pill | Inside the tab's reconciliation frame (morph reload) | None | None | Card buttons; Connect/Reconnect `btn-outline-primary` | Title ⓘ tooltip; card text is the empty state | Yes (tab) |
| Run Reconciliation modal | Bootstrap modal | `_remittance_run_modal` (itself) | — | — | turbo-stream submit (existing) | — | — | Cancel / Run | Action-summary cards (existing) + a source card | — |
| Results Source line | Line in panel | `_capital_remittance_reconciliation_panel` header | — | — | frame (existing) | Unchanged | Unchanged | Unchanged | Tooltip on "since" date | — |
| Plaid connection page | Show | Existing `integration_connections/show` | Existing | Existing | Existing | Existing | Existing | Existing | `IntegrationAbout` text | Existing |

### Design decisions

| # | Decision | Why, in one line |
|---|---|---|
| D1 | `plaid` connector, owner Fund, in the Integrations framework | Reuse health, Activity, Reconnect, simulator, per-firm switch |
| D2 | Connect through Plaid Link with a plaid-only controller; simulated connect via Plaid's sandbox token flow against the mock | Link is a popup, not a redirect; keeps the framework's OAuth path untouched |
| D3 | Webhook = verified nudge (`IntegrationPush.nudge!`) | Never trust the body; reuse debounce |
| D4 | Store posted money-in deposits in `bank_feed_deposits` (funds pack) | Full-window runs; no funds → integrations dependency |
| D5 | Cursor saved only after a full read; restart on mutation | No lost or doubled transactions |
| D6 | Feed run per open call after a changed read; same agent, `bank_feed: true` | Matcher reused whole |
| D7 | Feed reference `PLD-` + 32 hex | Fits `reference_no` (40) without changing the column |
| D8 | Cross-source guard widens the existing lookalike check | Smallest change that stops double-recording |
| D9 | Email only when rows changed | Quiet reads send nothing |
| D10 | Platform Plaid credentials per region; `configured?` from them | Firms don't sign Plaid contracts |
| D11 | Plaid off by default per firm | Needs Plaid production approval and a commercial decision |
| D12 | Card on the call's Reconciliation tab | One place where the work happens |

#### D1. A framework connector owned by the fund
- **Problem:** the bank feed needs connect, health, alerts, Activity, Pause, Reconnect, a per-firm switch and a
  simulator — e.g. "Chase needs sign-in" must alert admins once.
- **Decision:** `PlaidProvider < IntegrationProvider`, key `plaid`, `owner_types ["Fund"]`, `capabilities [:pull]`,
  `pass_interval 6.hours`, `same_account_on_reconnect? true`, registered in `IntegrationProviders`, `IntegrationMockApis`.
- **Why:** every health rule already exists (`mark_needs_reconnect!`, `record_failure!`); `xero_ledger` proves Fund
  owners work; Activity gives read/written/skipped counts for free.
- **Not chosen:** a standalone `BankConnection` model — duplicates the framework.
- **Where:** `app/packs/integrations/plaid/`, `IntegrationProviders.registry`, `Entity` `enabled_integrations` flag `plaid`.

#### D2. Connect through Plaid Link
- **Problem:** Plaid's sign-in is a JS popup returning a `public_token`, not an OAuth redirect with a `code`.
- **Decision:** `PlaidConnectionsController#link_token` (JSON) and `#create` (exchange + connect, or reconnect);
  `plaid_link_controller.js` loads `https://cdn.plaid.com/link/v2/stable/link-initialize.js` on click. Simulated:
  `#create` with `simulated=1` calls the mock's `/sandbox/public_token/create`, then the same exchange.
  `IntegrationSimulation` takes the same path (new hook `link_sign_in?`).
- **Why:** keeps `IntegrationOauthController` untouched; the client code is the same for real and simulated; Plaid's
  own sandbox uses exactly this token flow.
- **Not chosen:** routing Link through the OAuth controller (would need a code/state shape Plaid doesn't use).
- **Where:** `PlaidConnectionsController`, `plaid_link_controller.js`, `PlaidProvider#connect!`, `IntegrationSimulation#connect`.

#### D3. Plaid's message is a verified nudge
- **Problem:** anyone can POST to a public URL; Plaid signs messages with an ES256 JWT (`Plaid-Verification`).
- **Decision:** `PlaidWebhooksController` (sessionless) reads only `item_id` and `webhook_code`; finds the connection
  by `provider: "plaid", inbound_account_key: item_id`; `PlaidWebhookVerifier.verify!` fetches the key for the JWT's
  `kid` through that connection's HTTP (mock for simulated), checks ES256, `iat` ≤ 5 min old, body SHA-256; then
  `IntegrationPush.nudge!`.
- **Why:** state (login required, revoked, consent) is read by the pass from Plaid's API, never from the message; the
  debounce exists.
- **Not chosen:** acting on `webhook_code` directly (trusting the body); the generic `/integrations/inbound/:provider`
  (capture-only).
- **Where:** `PlaidWebhooksController`, `PlaidWebhookVerifier`, `IntegrationPush.nudge!`.

#### D4. Keep posted money-in deposits
- **Problem:** the tab shows the newest report; a run fed only the newest wire would hide Dec 2's review row on Dec 3.
- **Decision:** new table `bank_feed_deposits` in the **funds** pack (`BankFeedDeposit`), unique on
  (`integration_connection_id`, `transaction_id`); feed runs read `window_for(call)`.
- **Why:** funds may not depend on integrations (package.yml); deposits are the fund's data; small table (credits only).
- **Not chosen:** re-reading Plaid's history each run (`transactions/get`) — slower, a second API, mock work.
- **Where:** `BankFeedDeposit`, migration.

#### D5. Cursor discipline
- **Problem:** a read can fail part-way, and Plaid can report `TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION`.
- **Decision:** loop `transactions/sync` until `has_more` false, collecting pages in memory (max 20 pages × 500);
  on mutation error restart from the saved cursor (max 3 restarts → Transient); write rows and the new cursor in one
  transaction.
- **Why:** a crash re-reads the same pages; unique index makes re-writes idempotent.
- **Not chosen:** saving the cursor per page — a crash mid-way loses earlier pages' rows.
- **Where:** `PlaidFeedSync#call`.

#### D6. Feed run per open call
- **Problem:** which calls to reconcile, and how, without a second matcher.
- **Decision:** `BankFeedReconcile.enqueue(fund, connection)` → for each open call (oldest first) one
  `SupportAgentJob.perform_later(..., bank_feed: true)` with the firm's enabled Remittance Reconciliation agent.
  The agent's `ingest_statement` / `parse_narrations` read `BankFeedDeposit.window_for(call)` and parse with
  `PlaidNarrationParser`.
- **Why:** report, steps, broadcast, email, payments all reused.
- **Not chosen:** one fund-wide run — the agent is per call by design.
- **Where:** `BankFeedReconcile`, `SupportAgentJob#perform` (one new kwarg), agent steps 1–2.

#### D7. Feed reference fits the column
- **Problem:** `reference_no` is `limit: 40`; Plaid ids are ~37 chars (not guaranteed).
- **Decision:** `PLD-` + first 32 hex of SHA-256(transaction_id) = 36 chars; deposit hash carries it as `tran_id`.
- **Why:** deterministic, unique in practice, no column change on an existing large-ish table.
- **Not chosen:** widening `reference_no` (changing an existing model — needs approval; not needed).
- **Where:** `BankFeedDeposit#reference_no`, `RemittanceDepositPaymentApplier.reference_no_for` (unchanged — reads `tran_id`).

#### D8. Cross-source guard
- **Problem:** a wire recorded from an upload (`SYN-`/bank id) and again from the feed (`PLD-`) would be two payments.
- **Decision:** `RemittanceReconciliationAgent#synthetic_reference_lookalike?` becomes `lookalike_payment(deposit,
  remittance)`: checks same amount + date when the deposit is `SYN-` (today) **or** `PLD-`, or when any same amount/date
  payment's ref is `PLD-` (upload after feed); returns the payment so the reason names it.
- **Why:** one existing seam; no new table.
- **Not chosen:** blocking uploads while the feed is on (removes the fallback).
- **Where:** agent `apply_exact_matches` path.

#### D9. Email only on change
- **Problem:** every read with a new wire runs every open call; an unchanged call shouldn't email.
- **Decision:** the report stores `rows_fingerprint` (SHA-256 of sorted reference+tier+payment status); a feed run skips
  the email step when it equals the call's previous report's. Upload runs unchanged.
- **Why:** quiet; uploads keep today's behaviour.
- **Where:** agent `send_reconciliation_report`, `generate_progress_reports`.

#### D10. Credentials per region
- **Problem:** who holds Plaid keys.
- **Decision:** `credentials.integrations.plaid.{client_id, secret, environment}`; `configured?` = both present; webhook
  URL from `BASE_URL`. Only production.us gets them.
- **Why:** one Plaid contract; IN never shows Plaid as connectable (Coming soon).
- **Where:** `PlaidProvider#configured?`, `PlaidClient`.

#### D11. Off by default
- **Decision:** append `plaid` to `enabled_integrations`; no data migration turns it on.
- **Why:** go-live depends on Plaid production approval and pricing.

#### D12. Card on the Reconciliation tab
- **Problem:** where admins connect and everyone sees feed health.
- **Decision:** `plaid/_bank_feed_card` rendered at the top of `capital_calls/_reconciliation_frame` (guarded by
  `defined?(PlaidProvider)` like the Xero card); the proposal's "fund page" card moves here.
- **Why:** reconciliation is where the feed matters; no new tab.

### Assumptions

Made on the user's instruction to decide from the app and move on (2026-12-09). Each can be revisited.

| # | Assumption | Based on | Where it bites if wrong |
|---|---|---|---|
| A1 | Only company admins connect / reconnect / disconnect (not any fund-side user) | `IntegrationConnectionPolicy#connect?` rule for every connector | Proposal said "may manage the fund's connections" — same thing |
| A2 | The card lives on the call's Reconciliation tab, not the fund page | D12 | Proposal mockups say "Fund page"; updated to the tab |
| A3 | USD funds only | Plaid coverage; matcher compares in fund currency | Non-USD US funds |
| A4 | Plaid off by default per firm | Commercial approval | — |
| A5 | First read 90 days; window = call date − 7 days | Plaid default; wires before a notice are rare | Very early payers |
| A6 | Pass every 6 hours as a safety net | Webhooks are primary | Late deposits if webhooks fail |
| A7 | Identity still needs the sender account (ORG=) for exact; name-only stays "Likely match" | Existing matcher rule | Proposal's "name + folio = exact" corrected |
| A8 | Plaid `original_description` carries the Fedwire text the JPMC parser reads; else counterparty name | Plaid docs; risk R2 | More "Likely match" rows |
| A9 | `jwt` gem (already in Gemfile.lock) verifies ES256 | Present transitively; added to Gemfile explicitly | — |
| A10 | Real Plaid Link can't be exercised in Cucumber (CDN + real bank); E2E tests use the simulated flow | `cucumber_timeouts_are_cdn_assets`, WebMock | Real popup covered by live_testing guide |
| A11 | A Plaid item = one connection; several chosen accounts allowed | Plaid model | — |
| A12 | The firm's Remittance Reconciliation agent must exist and be enabled for feed runs | Agent holds the settings | Card warns |

### FAQ

| Question | Answer |
|---|---|
| Why a new hook `link_sign_in?` rather than `connect_by_form?` | `connect_by_form?` changes the catalogue's Connect button to a form; Link needs neither form nor redirect. |
| Why not put `BankFeedDeposit` in the plaid pack? | The agent (funds) reads it; funds can't depend on integrations. |
| Why ES256 verification when the body isn't trusted? | It stops anyone from triggering reads (cost, rate limits) for real items. |

---

## 3. One card per box

### ① Connect

The admin's click becomes a Plaid link token, Plaid's popup, a public token, and a connection.

| Owns | Reads / receives | Produces |
|---|---|---|
| `PlaidConnectionsController`, `plaid_link_controller.js`, `PlaidProvider#connect!` / `#reconnect_with!` | fund id, `public_token`, Plaid metadata (institution, accounts) | `IntegrationConnection` (new or reconnected), security event |

```mermaid
sequenceDiagram
    participant U as Dana (browser)
    participant C as PlaidConnectionsController
    participant P as Plaid
    U->>C: POST link_token (fund_id[, connection_id])
    C->>C: authorize connect_bank_feed? / reconnect?
    C->>P: link/token/create (user.client_user_id = "u{user.id}", webhook, products [transactions], days_requested 90[, access_token])
    P-->>C: link_token
    C-->>U: {link_token}
    U->>P: Link popup → onSuccess(public_token, metadata)
    U->>C: POST create (fund_id, public_token, accounts)
    C->>P: item/public_token/exchange
    C->>P: accounts/get
    C->>C: connect! (lock firm, duplicate check) or reconnect!
    C-->>U: redirect to call tab, "Chase ****4521 connected"
```

| Role | link_token / create | reconnect | Notes |
|---|---|---|---|
| Company admin, Integrations on, Plaid enabled, own firm, USD fund | ✓ | ✓ (own connection, needs_reconnect/sync_failing) | `connect_bank_feed?` |
| Same, support signed in as them | ✗ "Bank connections can't be made while CapHive support is signed in as you" | ✗ | `connect?` |
| Other fund-side user | ✗ | ✗ | status only |
| Investor | ✗ | ✗ | never sees card |
| Other firm's admin | ✗ 404 (fund via `policy_scope(Fund)` + entity check) | ✗ | tenant |

- Routes: `POST /integrations/plaid/link_token`, `POST /integrations/plaid` (create), `POST /integrations/plaid/webhook`.
- Duplicate account: fingerprint `plaid:` + SHA-256(institution_id + sorted account masks)[0,40] as
  `external_account_id`; `IntegrationOrganisationChoice.connect!` raises `Taken` → "Chase ****4521 is already connected to
  Alpha Growth Fund I".
- Reconnect: `create` with `connection_id`. Plaid's update mode repairs the existing item; its access token works
  again and nothing needs exchanging. So reconnect = `item/get` with the stored token succeeds →
  `connection.reconnect!(grant built from the stored token)`.

**Worked examples:** [business-rules §1](business-rules.md#1-connect--phase-1) H1–H3, E1–E8, X1–X5; [§4](business-rules.md#4-security--phase-4) S1, S3, S4.

| Question | Answer |
|---|---|
| Why `client_user_id = "u{id}"`, not the email? | Plaid requires a stable id; no PII sent. |
| Why check `item/get` on reconnect? | Update mode keeps the same token; `item/get` proves the item works before clearing the status. |

### ② Bank connection

The framework's `IntegrationConnection` with `provider: "plaid"`, `owner: Fund`.

| Owns | Reads / receives | Produces |
|---|---|---|
| `PlaidProvider` (identity, `configured?`, `revoke`, `sync_pass`, simulator seed) | credentials, settings | status transitions (framework) |

| Field | Value |
|---|---|
| `credentials` | `{"access_token": "…"}` (encrypted, not audited) |
| `settings` | `item_id`, `institution_id`, `institution_name`, `accounts: [{id, mask, name, subtype}]`, `sync_cursor`, `last_read_at`, `consent_expires_at`, `consent_warned_for`, `simulated` |
| `inbound_account_key` | `item_id` (webhook routing; indexed) |
| `external_account_name` | "Chase ****4521" |

- `revoke` → `item/remove` (errors swallowed by `disconnect!`, E5 framework).
- `PlaidProvider.fund_owner?(fund)` = fund currency USD; used by policy and `IntegrationSimulation#simulation_owner`.

**Worked examples:** [§2](business-rules.md#2-health-and-disconnect--phase-2) H5, H7, E23–E25, X9–X10.

| Question | Answer |
|---|---|
| Why `same_account_on_reconnect? true`? | A reconnect must be the same item — never silently swap banks. |

### ③ Plaid's message

| Owns | Reads / receives | Produces |
|---|---|---|
| `PlaidWebhooksController`, `PlaidWebhookVerifier` | raw body, `Plaid-Verification` | a nudge, or 401/200 |

```mermaid
flowchart TD
    A["POST /integrations/plaid/webhook"] --> B{"body ≤ 64 KB,<br/>JSON, item_id?"}
    B -- "no" --> R400["400"]
    B -- "yes" --> C{"plaid connection<br/>with item_id?"}
    C -- "no" --> OK1["200 ignored"]
    C -- "yes" --> D{"JWT ES256 ok,<br/>iat ≤ 5 min,<br/>body sha ok?"}
    D -- "no" --> R401["401"]
    D -- "yes" --> E{"deliverable &<br/>enabled?"}
    E -- "no" --> OK2["200 not syncing"]
    E -- "yes" --> F["IntegrationPush.nudge!<br/>202"]
```

- Keys cached per `kid` in `Rails.cache` 24 h (null store in test → fetched each time from the mock).
- Rate limit: `IntegrationInboundRateLimit.allow?("plaid", item_id)` (existing).

**Worked examples:** [§2](business-rules.md#2-health-and-disconnect--phase-2) H6, E17–E19, X6–X8.

| Question | Answer |
|---|---|
| Why look up the connection before verifying? | The key must be fetched through that connection's HTTP (mock vs real). A forged item_id only reaches a lookup. |
| Why 200 for unknown items? | Plaid retries non-2xx; an old item shouldn't be retried forever. |

### ④ Read the feed

| Owns | Reads / receives | Produces |
|---|---|---|
| `PlaidFeedSync`, `PlaidClient` | connection (token, cursor, accounts), fund currency | deposits upserted/withdrawn, cursor, counts, consent warning, reconcile enqueue |

```mermaid
flowchart TD
    S["sync_pass"] --> I["item/get → consent_expiration_time"]
    I --> L["transactions/sync(cursor) until has_more false"]
    L -- "MUTATION error" --> L
    L --> F["filter: posted, amount<0,<br/>fund currency, chosen account"]
    F --> T["transaction: upsert kept,<br/>withdraw removed, save cursor"]
    T --> Q{"written or<br/>withdrawn > 0?"}
    Q -- "yes" --> RC["BankFeedReconcile.enqueue"]
    Q -- "no" --> END["counts only"]
```

| Error from Plaid | Raised | Framework result |
|---|---|---|
| ITEM_LOGIN_REQUIRED, ITEM_NOT_FOUND, ACCESS_NOT_GRANTED, INVALID_ACCESS_TOKEN, USER_PERMISSION_REVOKED, NO_ACCOUNTS | `Refused` | Needs reconnecting, one alert |
| HTTP 429, RATE_LIMIT_EXCEEDED, INSTITUTION_DOWN, INSTITUTION_NOT_RESPONDING, PRODUCT_NOT_READY, 5xx, timeout | `Transient` | retried 1/2/5/10/15 min |
| TRANSACTIONS_SYNC_MUTATION_DURING_PAGINATION | restart (≤3), then `Transient` | — |
| anything else | `Rejected` | Failed, connection unchanged |

- Counts: read = transactions seen; written = kept new/changed; skipped = pending/outgoing/other currency/other account/unchanged; failed = 0.
- Pass is single-flight (`claim_pass!`), queue `:low`.

**Worked examples:** [§2](business-rules.md#2-health-and-disconnect--phase-2) H4, E9–E16, E20–E22.

| Question | Answer |
|---|---|
| Why read `item/get` every pass? | It is how consent expiry is known without trusting the webhook. |
| Why money-in only? | Phase I matches remittances; less data held. |

### ⑤ Kept deposits

| Owns | Reads / receives | Produces |
|---|---|---|
| `BankFeedDeposit` (funds pack) | rows from ④ | `window_for(call)`, `reference_no`, deposit hash for the agent |

- `window_for(call)`: `where(fund_id:, withdrawn_at: nil).where(date: (call.call_date || call.created_at.to_date) - 7.days..)` ordered by date, id; selects only the columns the agent needs.
- Deposit hash = the agent's shape (`sheet` = "Bank feed · Chase ****4521", `row` = id, `raw_narration`, `amount`,
  `tran_id` = `reference_no`, `value_date`).

**Worked examples:** [§3](business-rules.md#3-match-each-open-call--phase-3) E26–E27; [§4](business-rules.md#4-security--phase-4) S2.

| Question | Answer |
|---|---|
| Why keep `entity_id`? | Tenant scoping on every query; `attr_readonly`. |

### ⑥ Match each open call

| Owns | Reads / receives | Produces |
|---|---|---|
| `BankFeedReconcile`, agent steps 1–2 (feed path), `PlaidNarrationParser`, `SupportAgentJob` kwarg | fund, connection | one `SupportAgentJob` per open call |

- Open calls: `CapitalCall.where(fund_id:, approved: true).where(id: CapitalRemittance.where(fund_id:).where("collected_amount_cents < call_amount_cents").select(:capital_call_id)).order(:call_date, :id)` — one query.
- Agent: `SupportAgent.enabled.find_by(entity_id:, agent_type: "RemittanceReconciliationAgent")`; none → `settings["agent_missing"] = true` (card warns), no runs.
- Narration: `PlaidNarrationParser.parse(text, institution_name:, counterparty:)` → `JpmcNarrationParser` for JPMorgan/Chase, else `FallbackNarrationParser`; a nil name takes the counterparty name (confidence `:low`, note).
- Run Reconciliation with "Use the bank feed": `SupportAgentsController#run` passes `bank_feed: true` (no upload required).

**Worked examples:** [§3](business-rules.md#3-match-each-open-call--phase-3) H8–H12, E28–E34, E39–E40, X12.

| Question | Answer |
|---|---|
| Why oldest call first? | A wire paying Call #3 is recorded there first; Call #4 then shows it as recorded elsewhere. |

### ⑦ Results and payments

| Owns | Reads / receives | Produces |
|---|---|---|
| guard + fingerprint in the agent, `plaid/_bank_feed_card`, Source line | runs' deposits | report json `source`, `rows_fingerprint`; payments; card |

- Source line: report json `source` = `{"kind" => "bank_feed", "label" => "Chase ****4521", "read_at" => …, "since" => …}`
  or `{"kind" => "upload"}`.
- Card states: not connected · connected · needs reconnecting · consent ending (≤ 7 days) · agent missing · switched off.

**Worked examples:** [§3](business-rules.md#3-match-each-open-call--phase-3) H13, E35–E38, X11.

| Question | Answer |
|---|---|
| Why not show feed rows that are in no window? | They match no open call; Activity counts them. |

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
    namespace integrations_plaid {
        class PlaidProvider {
            <<IntegrationProvider>>
            +key() "plaid"
            +configured?()
            +fund_owner?(fund)$
            +link_sign_in?() true
            +connect!(fund:, public_token:, user:, simulated:)
            +reconnect_with!(connection, user:)
            +sync_pass(connection, run)
            +revoke(connection)
            +inbound_account_key(grant)
        }
        class PlaidClient {
            <<client>>
            +link_token_create(user_id:, webhook:, access_token:)
            +sandbox_public_token_create()
            +exchange(public_token)
            +accounts(access_token)
            +item(access_token)
            +transactions_sync(access_token, cursor)
            +item_remove(access_token)
            +verification_key(kid)
        }
        class PlaidFeedSync {
            <<service>>
            +call() counts
        }
        class PlaidWebhookVerifier {
            <<service>>
            +verify!(request, connection)$
        }
        class PlaidConnectionsController
        class PlaidWebhooksController
    }
    namespace funds_capital_remittances {
        class BankFeedDeposit {
            <<model>>
            +window_for(call)$
            +reference_no()
            +to_deposit_hash(label)
        }
        class BankFeedReconcile {
            <<service>>
            +enqueue(fund, connection)$
            +open_calls(fund)$
        }
        class PlaidNarrationParser {
            <<module>>
            +parse(text, institution_name:, counterparty:)$
        }
        class RemittanceReconciliationAgent {
            <<modified>>
            ingest_statement (feed path)
            parse_narrations (feed path)
            lookalike_payment()
            rows_fingerprint()
        }
    }
    PlaidProvider --> PlaidClient
    PlaidProvider --> PlaidFeedSync
    PlaidFeedSync --> BankFeedDeposit
    PlaidFeedSync --> BankFeedReconcile
    BankFeedReconcile --> RemittanceReconciliationAgent
    RemittanceReconciliationAgent --> BankFeedDeposit
    RemittanceReconciliationAgent --> PlaidNarrationParser
```

### Data model and schema changes

```mermaid
erDiagram
    ENTITIES ||--o{ BANK_FEED_DEPOSITS : "entity_id"
    FUNDS ||--o{ BANK_FEED_DEPOSITS : "fund_id"
    INTEGRATION_CONNECTIONS ||--o{ BANK_FEED_DEPOSITS : "integration_connection_id"
    BANK_FEED_DEPOSITS {
        bigint entity_id
        bigint fund_id
        bigint integration_connection_id
        string transaction_id
        string account_id
        string account_mask
        date date
        decimal amount_cents
        string currency
        string description
        string counterparty_name
        datetime withdrawn_at
    }
```

Indexes: unique (`integration_connection_id`, `transaction_id`) · (`fund_id`, `date`) · (`entity_id`).

**Schema changes — `bank_feed_deposits` (new):** the fund's posted money-in bank transactions read through Plaid.

| Column / index | What changed | Why it's needed |
|---|---|---|
| `entity_id` bigint not null | new | tenant scope |
| `fund_id` bigint not null | new | window per fund |
| `integration_connection_id` bigint not null | new | which bank login; uniqueness |
| `transaction_id` string(100) not null | new | Plaid id; idempotency |
| `account_id` string(100) | new | which chosen account |
| `account_mask` string(10) | new | "****4521" in labels |
| `date` date not null | new | window; payment date |
| `amount_cents` decimal(20,2) not null | new | positive money-in, fund currency |
| `currency` string(5) | new | audit of the filter |
| `description` string(1000) | new | narration for the parser |
| `counterparty_name` string(255) | new | fallback name |
| `withdrawn_at` datetime | new | recorded then removed by bank |
| timestamps | new | — |
| unique (`integration_connection_id`, `transaction_id`) | new | one row per transaction |
| (`fund_id`, `date`) | new | `window_for` |

**Existing models:** `Entity` — `plaid` appended to `enabled_integrations` flags (no column change). No other existing
table changes.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| ① → ② | `IntegrationOrganisationChoice.connect!(provider:, grant:, tenant:, owner: fund, user:)` / `connection.reconnect!(grant, user)` | Only ① creates plaid connections |
| ③ → ② | `IntegrationPush.nudge!(connection)` | Message never writes data |
| ② → ④ | `IntegrationPassJob` → `PlaidProvider#sync_pass(connection, run)` → `{read:, written:, skipped:, failed:, detail:}` | Single-flight |
| ④ → ⑤ | `BankFeedDeposit.upsert_all` / `where(...).update_all(withdrawn_at:)` / `delete_all` in one transaction with the cursor | Only ④ writes |
| ④ → ⑥ | `BankFeedReconcile.enqueue(fund, connection)` when written+withdrawn > 0 | After commit |
| ⑤ → ⑥ | `BankFeedDeposit.window_for(call)` → deposit hashes | Read-only |
| ⑥ → ⑦ | existing agent steps 3–8 | unchanged except guard + fingerprint |

### Notifications

| Notification | Trigger | Recipients | Channel | Customisable | Default | Sent once? |
|---|---|---|---|---|---|---|
| Connection needs reconnecting (existing) | Refused in a pass | Firm's company admins | Email + bell (`IntegrationConnectionNotifier`) | No | On | Per transition (conditional update) |
| Sync failing (existing) | 24 h of failures | Company admins | Email + bell | No | On | Per transition |
| **Bank consent ending (new kind `consent_expiring`)** | `item/get` consent ≤ 7 days away | Company admins | Email + bell | No | On | Once per expiry date (`settings.consent_warned_for`) |
| **Deposit withdrawn after recording (new kind `deposit_withdrawn`)** | Plaid removes a recorded kept deposit | Company admins | Email + bell | No | On | Once per deposit (`withdrawn_at` set once) |
| Reconciliation report (existing) | Feed run whose rows changed | Agent's `notify_email` | Email | Agent setting | Agent `send_report` | Fingerprint: not re-sent for unchanged rows |
| Investor emails | — | — | — | — | — | **None new.** Payments recorded by a feed run behave exactly like upload-recorded payments (no new investor email is added or suppressed). |

### Cross-cutting concerns

#### Transactions and queries
- ④ writes rows + cursor in one transaction; `BankFeedReconcile.enqueue` runs `after_commit` style (after the block).
- Upserts via `upsert_all` with `unique_by` the unique index; at most 500 rows per page.

#### Exception handling and monitoring
- Provider errors map to framework errors (card ④ table); unexpected errors → `IntegrationJobFailure.record` (existing).
- Webhook errors logged without body or tokens; `ExceptionNotifier` only for unexpected errors.

#### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| 1 Packwerk | Plaid code in `integrations/plaid`; deposits + parser + reconcile in `funds/capital_remittances`; integrations → funds only | `xero_ledger` uses funds | ①–⑦ |
| 2 Thin controllers | Controllers authorize + call provider; logic in services | `TallyConnectionsController` | ①③ |
| 3 Single responsibility | Client = HTTP; Sync = read; Reconcile = trigger; Verifier = JWT | Tally client/parser split | ④⑥ |
| 4 Reuse | Framework connection/health/Activity/nudge; agent whole; `JpmcNarrationParser`; `IntegrationConnectionNotifier` | — | all |
| 5 Config as data | Matching settings stay in the agent's `json_fields` | Agent settings | ⑥ |
| 6 State machines | Connection statuses (framework); deposit kept/withdrawn drawn above | `IntegrationConnection` | ②⑤ |
| 7 Append-only | Reports append (existing); deposits are copies, only `withdrawn_at` set once | `SupportAgentReport` | ⑤⑦ |
| 8 Background work | Pass on `:low`; agent runs in `SupportAgentJob`; idempotent | `IntegrationPassJob` | ④⑥ |
| 9 Notifications | Two new kinds on the existing notifier | `IntegrationConnectionNotifier` | ④ |
| 10 UI | Turbo frame (reconciliation frame), one Stimulus controller, card copied from Xero card | `_fund_card` | ①⑦ |
| 11 Queries | Window query selects needed columns; open calls one query | CLAUDE.md large-table rules | ⑤⑥ |
| 12 AI | not needed — no AI | — | — |
| 13 Rollout | Per-firm flag, US credentials only | entitlements | D10, D11 |
| 14 YAGNI/DRY | No bank-connection model, no second matcher | — | — |

#### Performance

| Page / frame / job | Rows | Queries budget | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Reconciliation tab with Bank feed card | 1 card + N deposits | existing + ≤ 4 (connection, agent, card status) | connection loaded once | no per-deposit connection lookups |
| Run Reconciliation modal | — | existing + ≤ 2 | — | — |
| `PlaidFeedSync` pass | ≤ 10,000 transactions | ≤ 12 + 1 per 500-row page | existing ids loaded once per page (`where(transaction_id: page_ids)`) | no per-transaction find |
| `BankFeedReconcile.enqueue` | open calls | ≤ 3 | open calls in one query | — |
| Agent feed ingest | window rows | 1 | `select` only agent columns | — |
| Webhook | 1 | ≤ 3 | — | — |

- Budget scenarios assert the tab and the pass stay within budget with 3 open calls and 40 deposits.

#### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | `authorize` on every action; fund via `policy_scope(Fund)`; new `connect_bank_feed?`; webhook excluded (signed) | ①③ | X1–X3, S1, S3, S4 |
| 2 | Tenant isolation | fund + connection loaded in user's entity; deposits carry `entity_id` (`attr_readonly`); window filtered by fund | ①⑤ | S1, S2 |
| 3 | Mass assignment | only `fund_id`, `public_token`, `connection_id`, `simulated` read; never entity/owner/status | ① | S1 |
| 4 | No code from data | provider fetched from frozen registry; no constantize | ② | existing registry scenario (integration-connections X7) |
| 5 | Injection | Arel/bound params; no raw SQL interpolation; narration rendered escaped | ⑤⑦ | E38 |
| 6 | Background jobs | jobs take ids; reload; pass skips if integrations off / disabled | ④⑥ | E24 |
| 7 | Files | N/A — no uploads added (existing upload path unchanged) | — | — |
| 8 | AI | N/A — no AI | — | — |
| 9 | Webhooks/tokens | ES256 JWT, `iat` ≤ 5 min, body SHA-256, `kid` key fetch | ③ | X6–X8 |
| 10 | Rate limiting | `IntegrationInboundRateLimit` per item, counted before the signature check; nudge debounce | ③ | E17, S5 |
| 11 | Audit/logging | connection `audited except credentials`; security events connect/reconnect/disconnect (existing); `access_token`, `public_token` in `filter_parameters` | ①② | H1, X5 |
| 12 | Verification | Brakeman + bundler-audit; `features/security/plaid_bank_feed_security.feature` | — | S1–S4 |
| 13 | Stored paths | N/A — none | — | — |
| 14 | File names | N/A — none | — | — |
| 15 | Hosts/URLs | Plaid hosts fixed per environment in the client; webhook URL from `BASE_URL` | ① | E8 |
| 16 | Endpoint enforcement | card buttons hidden AND actions refused by the same policy | ① | X1, S3 |
| 17 | Impersonation | no connect/reconnect while support signed in (`connect?`) | ① | X2 |
| 18 | Second person on money | Payments recorded only under the agent's existing auto-apply (exact identity) — same rule as uploads; no new money approval | ⑥ | H8, H9 |
| 19 | Verification flags | N/A — none | — | — |
| 20 | Security events | existing `integration.connected/reconnected/disconnected` | ② | H1, H3 |
| 21 | PII/secrets | `access_token` encrypted (connection `credentials`), filtered; deposits' `description`/`counterparty_name` in `DevPiiScrubber` | ②⑤ | X5 |
| 22 | Emails with access | links go to signed-in pages only | Notifications | H5 |
| 23 | Front end | Plaid's script must load from `cdn.plaid.com` unpinned (Plaid forbids self-hosting/pinning) — documented exception; names rendered with `textContent` | ① | E8 |
| 24 | Inbound/switch-on | webhook signature required always; no log-only mode | ③ | X6 |

### Worked examples

Over 30 rows across 4 feature files → **[business-rules.md](business-rules.md)**: H1–H13, E1–E40, X1–X12, S1–S4 (69 scenarios).

### Testing

- Cucumber only, simulated Plaid (mock API) for every scenario; WebMock blocks the real Plaid.
- New: `features/integrations/plaid_connect.feature`, `features/integrations/plaid_feed.feature`,
  `features/funds/capital_call_bank_feed_reconciliation.feature`, `features/security/plaid_bank_feed_security.feature`;
  steps in `features/step_definitions/integrations/plaid_steps.rb`; reuse integrations + reconciliation steps.
- Every scenario has a `# ID — …` comment; code comments name the IDs of their paths.

### Risks and open questions

- **R1 Business-account coverage** → check clients' banks before go-live; upload stays.
- **R2 Description quality** → counterparty fallback; keep auto-apply off until live wires are compared.
- **R3 Feed/upload overlap** → D8 guard.
- **R4 Token is a secret** → encrypted, filtered, never shown.
- **R5 Plaid API drift** → contracts.yml + `integrations:live:contracts[plaid]` against Plaid sandbox.
- No open questions (resolved as [Assumptions](#assumptions)).

### Post-deploy steps

| Step id | Environment | What to do (exact command) | Why | Done when |
|---|---|---|---|---|
| PBF1 | production_us | Add `integrations.plaid.{client_id, secret, environment: production}` to `config/credentials/production.us.yml.enc` after Plaid production approval | `configured?` | `bin/rails "integrations:live:readiness[plaid]"` passes |
| PBF2 | production_us | In the Plaid dashboard, set allowed redirect/webhook domain to the US app host | Plaid rejects unknown webhooks | Webhook test from dashboard returns 202 |
| PBF3 | all | `bin/rails db:migrate` (creates `bank_feed_deposits`) | new table | table exists |
| PBF4 | production_us | CS switches Plaid on for pilot firms (Admin › Entities › enabled integrations) | off by default | pilot firm sees Connect bank |
| PBF5 | production_in | Nothing — leave Plaid credentials absent | US only | catalogue shows Coming soon |

### FAQ

| Question | Answer |
|---|---|
| Can a staging test hit real Plaid? | Yes with Plaid sandbox credentials (`environment: sandbox`) in staging credentials; not required. |
| What if a fund changes currency? | New reads skip other-currency rows; kept rows stay. |

## 5. Changed during the build

Each row: what the design said, what was built, and why. Phase numbers are tasks.md's.

| # | Phase | Design said | Built | Why |
|---|---|---|---|---|
| C1 | 1 | Simulated Link offers a failing bank through a mock fault on the exchange (X4) | A second simulated bank, "Platypus Bank (simulated failure)", whose sandbox token the mock's exchange refuses | A fault scoped "next" would land on the Link token request, not the exchange; a failing bank is how Plaid's own sandbox tests it |
| C2 | 1 | Simulated client used its own host | Simulated connections name Plaid's sandbox host (`PlaidClient::SIMULATED_URL = HOSTS["sandbox"]`); the mock transport is chosen by connection, never by host, so nothing leaves CapHive | One `contracts.yml` runs against the mock and against Plaid's real sandbox (live checks) |
| C3 | 1 | — | A simulated connection's credentials carry the mock's fixed app keys (`client_id`, `secret`, not secrets) | `contracts.yml` fills `{{credentials.client_id}}` from the connection: the simulated one in tests, the sandbox credentials in a live check |
| C4 | 1 | H2 "Sync now from the card" | The card has **Open connection**; Sync now stays on the connection page | One Sync now control (UI checklist: no duplicate views); the card links straight to it |
| C5 | 1 | E4 "connect ****4521 again for Alpha" | Tested from a second USD fund (Beta Growth Fund II) | A connected fund's card offers no Connect button, so the only way to try the same account again is from another fund; the refusal names the fund that has it |
| C6 | 1 | E7 "direct POST reconnect" | The card offers no Reconnect while healthy; the controller still refuses a healthy, non-expiring connection | When-steps drive the screen (no `page.driver` posts) |
| C7 | 1 | Bank choice on the simulated Link page as a select | Radio buttons | Two options; the app's dropdown enhancement hides a plain `<select>` from the tests |
| C8 | 1 | Card always on the Reconciliation tab | The tab itself only exists when the firm's Remittance Reconciliation agent is enabled and the user can run it, so the card follows the tab | Existing rule (`CapitalCallsController#reconciliation_agent_for`); E31's "agent missing" warning shows on the connection's Activity when the agent is switched off after connecting |
| C9 | 1 | — | `config/application.rb` lists `plaid` in `integrations_view_paths` | Pack views are registered by name; a new connector pack's views are not found otherwise |
| C10 | 2 | E19 paused → 409 | 200 `{"status":"not_syncing","reason":…}` and no read | Plaid retries any non-2xx answer for up to a day; a paused connection would be hammered for nothing |
| C11 | 2 | Reconnect only when broken | Also when the bank's consent ends within 7 days (`IntegrationConnectionPolicy#reconnect_bank_feed?`, `PlaidProvider.consent_ending?`) | E20's warning says "reconnect before …": the card must offer the button. Plaid's update mode renews consent; the mock renews its end date the same way |
| C12 | 2 | E24 "Sync now" when Plaid is switched off | The scheduled read is the trigger | Sync now is hidden while a connector is switched off (`IntegrationConnectionPolicy#sync_now?`) |
| C13 | 1 | — | `cdn.plaid.com` added to the CSP script hosts (report-only today) | Plaid Link's script would otherwise be reported, and blocked once CSP is enforced |
| C14 | 3 | Each run saves a new results row | A run's live step progress reuses only a *progress* row (no `deposits`); results rows are kept. One hook, `SupportAgentService#progress_report_for`, asked by both `SupportAgentsController#run` and the job; `RemittanceReconciliationAgent` overrides it, every other agent keeps its old behaviour | The modal's progress row used to overwrite the newest results, so E30 (no email when rows are unchanged) compared a run with itself's predecessor gone |
| C15 | 3 | X11 "not auto-recorded beyond existing rules" | X11 expects the existing rule's outcome: an exact sender account $25 short is Matched + Partial payment and recorded as received; $25 stays due | Read off the agent's scoring and auto-apply; the feed changes nothing here |
| C16 | 3 | Run modal: file always required | The file is required only when "Upload a statement" is chosen (`remittance_source` Stimulus controller disables the hidden input) | A disabled input is neither validated nor sent, so the feed run posts no file |
| C17 | 2 | One scenario per worked example | E11, E12 and E13 (money out, other currency, account not chosen) share one scenario, `# E11, E12, E13 — …` | Same set-up and one read; three reads would triple the slowest steps for no extra coverage |
| C18 | 3 | — | The card counts "deposit"/"deposits" by number and shows the last read in the locale's default time format, the same as the results header beside it | Found in the Phase 3 screen review |
| C19 | 4 | PBF3 `db:migrate` as a post-deploy step | Not a post-deploy step | Every deploy runs migrations itself; `post_deploy_steps/plaid-bank-feed.md` holds only the manual steps (keys, dashboard, pilot firms, FAQ refresh, QA) |
| C20 | 4 | Rate limit per item (Security 10) | Counted **before** the signature check (capture counts after) and tested as S5 | Found missing in the Phase 4 security review; each check can fetch a key from Plaid, so forged messages must be bounded too |
| C21 | 1 | E4 compared the item's whole set of accounts (the connection fingerprint) | Each chosen account is compared on its own (bank + last four digits) against every live feed in the firm; the fingerprint stays as the race guard. Tested as E41 | Each fund has its own bank account: Alpha on ****4521 and Beta on ****4521 + ****7788 had different fingerprints, so one account fed two funds and a deposit could reach the wrong fund |
| C22 | 1 | The simulated bank had two accounts; the console always took ****4521 | Six simulated accounts; the simulated Link names the fund that already reads an account and ticks the first free one; the console connects the first USD fund with no feed, on the first free account (E42). The Integrations card of a fund-owned connector links to its Simulators tab | A demo firm could not give several funds their own account, and the simulator was not findable from the Integrations page |
| C23 | 4 | — | `rake plaid:demo_feed ENTITY_ID= [FUND_ID= CALL_ID= USER_ID=] EXECUTE=1` (PlaidDemoFeed): simulated deposits of each kind on a fund's simulated feed, read and reconciled at once; exact wires only from investors whose KYC bank account no one else on the call has; a picked call that isn't open (e.g. not approved) is then run from the feed, as Run Reconciliation › Use the bank feed does; never a real feed, never production; report email only with MAIL=1. Tested as E43 | Asked for, to see the real reconciliation on a fund in a demo firm without a bank |
| C24 | 3 | A feed row shows "Bank feed · <bank> · ****<last four> · row N" | The row's "View deposit" opens a popup with the deposit as Plaid sent it (`CapitalCallsController#bank_feed_deposit`, policy `bank_feed_deposit?` = `reconciliation?`; only a deposit of the call's fund, S6); the results' Source links to the connection page, and the popup offers "Open connection", for company admins with Integrations on (the Bank feed card's rule). A feed row's "row" is already the deposit's id, so results saved before this change link too. Tested as E44, E45, S6 | Asked for: see the source of a reconciled row |
