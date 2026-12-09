# Plaid — fund bank feed (use cases)

Research note, first written 2026-12-09. This is a scoping document, not a design; a change proposal belongs in
`openspec/changes/` (see [architecture.md § 7](architecture.md#7-adding-a-connector)). **Built** on branch `plaid-bank-feed` as the
OpenSpec change `openspec/changes/plaid-bank-feed/`; real-connection testing: [live_testing/plaid.md](live_testing/plaid.md).
Where the build differs from this note, design.md › "Changed during the build" is the record.

## Scope

- **In scope:** a fund's **own** US bank account (the account investors wire capital to) connected once through
  Plaid. Its transactions flow into CapHive on their own and feed the capital call matcher that already exists
  (`RemittanceReconciliationAgent`), replacing the hand-uploaded bank statement workbook.
- **Pull only, read only.** Plaid reads the account. It never moves money.
- **US only (production.us).** Plaid covers the US, Canada, UK and EU, not India. India's equivalent is Account
  Aggregator, a separate integration (see the [catalogue § 4](third_party_systems_catalogue.md#4-banking-payments-treasury)).
- **Out of scope:**
  - Checking an **investor's** bank account is real and in their name (Plaid Auth + Identity). That is the
    [Bank Instruction Controls](../../gtm/us_gtm/bank_instruction_controls.md) proposal, a separate use of Plaid.
  - Paying distributions out (Plaid Transfer, Modern Treasury). Moving money needs dual control and is "later, not
    first" in the catalogue.
  - Bank reconciliation of the fund ledger's Bank account. It's a possible Phase II, once the feed exists.

| # | Source | Lands in CapHive as | Buyer |
|---|---|---|---|
| A | The fund's US operating / capital call bank account | `CapitalRemittancePayment` rows, through `RemittanceReconciliationAgent` | US fund CFO / fund admin |

## Key terms

- **Plaid Link:** Plaid's login popup, a JavaScript widget. The user picks their bank and signs in there (usually
  by being redirected to the bank's own OAuth page). CapHive never sees the bank password.
- **Item:** Plaid's word for one login at one bank. One Item can hold several accounts (operating, money market…).
- **`public_token` → `access_token`:** Link hands the browser a short-lived `public_token`. CapHive's server swaps
  it (`/item/public_token/exchange`) for a permanent **`access_token`**. Anyone holding the access token can read the
  fund's bank transactions, so it is a secret on the same level as a password.
- **`/transactions/sync` + cursor:** Plaid's "what changed since last time" call. Each reply has
  `added`, `modified` and `removed` transactions, plus a new **cursor** to send next time.
- **Webhook:** Plaid calls CapHive when there is something new (`SYNC_UPDATES_AVAILABLE`) or something is wrong
  (`ITEM_LOGIN_REQUIRED`, `PENDING_EXPIRATION`, `USER_PERMISSION_REVOKED`). The webhook carries **no amounts**:
  it only says "go and sync".
- **Pending vs posted:** a transaction can first appear as **pending** with one id, then be **removed** and come
  back **posted** with a new id. The posted row points back via `pending_transaction_id`.
- **Plaid sign convention:** `amount` is **positive when money leaves** the account. An incoming $250,000
  wire is `-250000.00`.

## The idea in one picture

```mermaid
flowchart LR
    subgraph SETUP["Once: fund CFO"]
        BTN["CapHive<br/>Connect bank"] --> LINK["Plaid Link popup<br/>CFO signs in at bank"]
        LINK --> PT["public_token"]
        PT --> EX["CapHive server<br/>exchange → access_token<br/>(encrypted on the connection)"]
    end

    subgraph ONGOING["Every day: nobody clicks"]
        WIRE["Investor wire lands<br/>in fund's bank"] --> PL["Plaid"]
        PL -- "webhook:<br/>SYNC_UPDATES_AVAILABLE" --> NUDGE["CapHive<br/>schedules a pass"]
        NUDGE --> PASS["IntegrationPassJob<br/>provider.sync_pass<br/>/transactions/sync + cursor"]
        PASS --> RRA["RemittanceReconciliationAgent<br/>(same matching as the upload)"]
        RRA --> PAY["CapitalRemittancePayment<br/>reference_no = Plaid transaction_id"]
    end

    EX -.-> PASS
```

## Today vs with Plaid

| | Today (upload) | With Plaid |
|---|---|---|
| How the statement arrives | Someone downloads an xlsx from the bank and uploads it, once per call | Plaid sends it minutes after the bank posts the transaction |
| Who has to remember | The fund ops team | Nobody. A broken connection shows Needs reconnecting. |
| Bank-specific narration parsing | `IciciNarrationParser`, `AxisNarrationParser`, `JpmcNarrationParser`, fallback | Still needed. Plaid's description text is its own shape → a `PlaidNarrationParser` in the same registry |
| Matching, tiers, `auto_apply_exact`, report email | `RemittanceReconciliationAgent` | **Unchanged.** Only the input changes. |
| No duplicates on re-runs | Bank's own transaction id (ICICI "Tran Id") or a hash | Plaid `transaction_id`, which is stable for a posted transaction |

## Worked examples

All examples use one fund: **Alpha Growth Fund I** (US), **Capital Call #3**, and one investor, **Smith Family Trust**
(folio 1042), who owes **$250,000**. The fund banks at Chase, account ending **4521**.

### P1 — Happy path: a wire is matched and recorded with no upload

1. **Dec 3, 10:14:** the trust wires $250,000 to Chase ****4521.
2. **Dec 3, 10:20:** Plaid calls CapHive's webhook: `{ webhook_code: "SYNC_UPDATES_AVAILABLE", item_id: "…" }`.
   CapHive checks the signature, finds the connection by `item_id`, and schedules a pass. It does **no work in
   the web request**.
3. The pass calls `/transactions/sync` with the cursor saved last time. Plaid replies:
   ```json
   { "added": [
       { "transaction_id": "lPNjeW1nR6CDn5okmGQ6hEpMo4lLNoSrzqDje",
         "account_id": "…4521…",
         "amount": -250000.00,
         "date": "2026-12-03",
         "pending": false,
         "original_description": "FEDWIRE CREDIT ORIG:SMITH FAMILY TRUST OBI:ALPHA CALL 3 FOLIO 1042" } ],
     "modified": [], "removed": [],
     "next_cursor": "…", "has_more": false }
   ```
4. CapHive flips the sign (−250,000 → **+250,000 in**) and hands the row to the matcher.
5. `PlaidNarrationParser` reads name **SMITH FAMILY TRUST** and folio **1042**.
6. `RemittanceReconciliationAgent` finds the trust's Call #3 remittance, due $250,000. Name and amount both agree,
   so the tier is **exact**.
7. The fund has `auto_apply_exact = Yes`, so a `CapitalRemittancePayment` is created with
   `reference_no = "lPNjeW1nR6CDn5okmGQ6hEpMo4lLNoSrzqDje"`.
8. CapHive saves `next_cursor` on the connection only after steps 4–7 succeed. A crash part-way through re-reads the
   same page next time.

**Result:** the trust's remittance shows paid by about 10:21, with no upload.

### P2 — The same transaction comes back again: no duplicate

1. **Dec 4:** a manual **Sync now** asks Plaid for history again, and the Dec 3 wire is in the reply a second time.
2. The matcher looks for an existing payment with `reference_no = "lPNjeW1nR6CDn5okmGQ6hEpMo4lLNoSrzqDje"`, finds the
   one from P1, and **skips** it.

**Result:** still one payment of $250,000. This is the same protection ICICI's "Tran Id" gives the upload path.

### P3 — Pending first, posted later

1. **Dec 3, 09:00:** the wire first shows as **pending**: id `P-111`, `pending: true`.
2. CapHive **does not match pending rows**. The connection's Activity counts it as `skipped`.
3. **Dec 3, 15:00:** the next sync has `removed: ["P-111"]` and `added: [{ id: "T-222", pending: false,
   pending_transaction_id: "P-111" }]`.
4. Only `T-222` is matched. It becomes the payment's `reference_no`.

**Why:** if pending rows were matched, `P-111` would become a payment whose reference later vanishes. The posted
row would then create a **second** payment, because its id is different.

### P4 — The bank asks the CFO to sign in again

1. **Dec 10:** Chase forces a new login. Plaid sends `ITEM_ERROR` / `ITEM_LOGIN_REQUIRED`, and any sync now fails
   with the same error.
2. The provider raises `IntegrationProvider::Refused`. The framework moves the connection to **Needs reconnecting**,
   sends **one** alert to the firm's admins, and shows a **Reconnect** button.
3. **Reconnect** opens Plaid Link in **update mode** with the existing `access_token`. The CFO signs in again.
   The Item, accounts and cursor stay the same.
4. The next pass picks up from the saved cursor, so wires that arrived while it was broken are **not lost**.
5. Meanwhile the xlsx upload still works. Ops can upload a statement, and when Plaid catches up its rows are skipped
   as duplicates **only if** the upload used the same reference. See risk R3.

### P5 — Access about to expire

1. Some banks give consent for a fixed period. Plaid sends `PENDING_EXPIRATION` about 7 days ahead.
2. CapHive shows a warning on the connection and emails the admins: "Reconnect before Dec 17 to keep the bank feed
   running".
3. The fix is the same Reconnect as in P4, done **before** it breaks.

### P6 — CFO revokes access at the bank

1. Plaid sends `USER_PERMISSION_REVOKED`.
2. The connection goes to **Needs reconnecting**, as in P4. Payments already created and the Activity history are
   kept.
3. **Disconnect** in CapHive calls Plaid `/item/remove` and wipes the `access_token`.

### P7 — Money that isn't from an investor

1. **Dec 5:** a $1,000,000 sweep comes in from the fund's own money market account ("BOOK TRANSFER FROM …7788").
2. The parser marks it `internal: true`, as `BankDepositNarrationParser` already does for FD sweeps, and it is left
   out of matching.

**Result:** no investor is matched, and it is not flagged as an unknown depositor.

### P8 — Money going out

1. **Dec 6:** the fund pays $40,000 of legal fees by wire. Plaid sends `amount: 40000.00` (positive = out).
2. Phase I matches **deposits only** (amount < 0 in Plaid terms), so the row is skipped.

**Result:** nothing changes. Phase II could use outflows to confirm distribution payments were sent.

## How it fits the connector framework

This reuses the shared integrations core ([architecture.md § 4](architecture.md#4-how-it-works)). There are no
bank-specific connection tables.

| Need | Existing piece | What's new |
|---|---|---|
| One fund's link to one bank login | `IntegrationConnection`, owner = `Fund`, key `plaid`. `credentials` (encrypted, out of audits) hold `access_token` and `item_id`. `settings` hold the account ids to read and the `sync_cursor`. | — |
| Connecting | The `IntegrationProvider` hooks | A **new connect style**. Plaid Link is a JS popup, not an OAuth redirect, so the provider needs a "link token" step (`/link/token/create`) and an exchange step. Closest existing pattern: `connect_by_form?`. |
| Getting the data | `sync_pass` + `pass_interval`, run by `IntegrationSweepJob` / `IntegrationPassJob` on `:low` | `PlaidProvider#sync_pass`: loop `/transactions/sync` until `has_more` is false, then hand deposits to the matcher. Use a long `pass_interval` (e.g. 6 h) as a safety net. |
| Being told there is news | `POST /integrations/inbound/:provider`, or Instant sync's `IntegrationPush.nudge!` | Verify Plaid's signed JWT (`Plaid-Verification` header, key from `/webhook_verification_key/get`), map `item_id` → connection, then nudge a pass |
| Broken / expired / revoked | `Refused` → Needs reconnecting, one alert, Reconnect | Reconnect opens Link in update mode instead of an OAuth redirect |
| Matching to remittances | `RemittanceReconciliationAgent` phases 2–3 | Today phase 1 reads an xlsx. It needs a second input: an array of rows from the feed. Plus a `PlaidNarrationParser`. |
| Activity / counts | `IntegrationSyncRun` (read / written / skipped / failed) | — |
| Testing without Plaid | Simulator: `plaid/simulator/plaid_mock_api.rb`, `contracts.yml` | Mock `/link/token/create`, `/item/public_token/exchange`, `/transactions/sync`, `/item/remove` |
| App credentials | `config/credentials/production.us.yml.enc` under `integrations.plaid` | One Plaid `client_id` / `secret` for CapHive. **Not** per firm in `EntitySetting` (the GTM note suggests that). With Plaid the platform holds one contract and each firm links its own Items. |
| Per-firm switch | `Entity.enabled_integrations` | New `plaid` bit (migration) |

```mermaid
sequenceDiagram
    participant CFO as Fund CFO (browser)
    participant CH as CapHive
    participant P as Plaid
    participant B as Bank

    CFO->>CH: Connect bank (fund page)
    CH->>P: /link/token/create
    P-->>CH: link_token
    CH-->>CFO: open Plaid Link(link_token)
    CFO->>B: sign in (bank OAuth page)
    B-->>CFO: consent given
    CFO->>CH: public_token (from Link onSuccess)
    CH->>P: /item/public_token/exchange
    P-->>CH: access_token, item_id
    Note over CH: IntegrationConnection<br/>credentials encrypted

    B->>P: new posted wire
    P->>CH: webhook SYNC_UPDATES_AVAILABLE
    CH->>CH: verify JWT, nudge pass
    CH->>P: /transactions/sync(cursor)
    P-->>CH: added / modified / removed, next_cursor
    CH->>CH: RemittanceReconciliationAgent → payments
```

## Platform constraints and risks

| # | Risk | Why it matters | What to do |
|---|---|---|---|
| R1 | **Business account coverage** | Plaid is strongest on consumer and small-business online banking. Many funds bank through **commercial treasury portals** (e.g. JPMorgan Access rather than Chase Business Online). Plaid's support for those is patchier. | Check the actual US clients' banks against Plaid's institution list **before** building. For big commercial banks the fallback is BAI2 / MT940 files over SFTP, or the bank's own API (catalogue § 4). |
| R2 | **Description quality** | Plaid's text may cut off the wire's OBI / remittance info that the statement export shows in full. Without the folio, the matcher falls back to name-only matching. | Compare real Plaid descriptions with the JPMC statement export for the same wires. Keep `auto_apply_exact` off until that's checked. |
| R3 | **Upload and feed overlap** | An xlsx upload gives a payment the bank's statement id or a hash. Plaid gives its own `transaction_id`. The same wire could become two payments. | Pick one source per fund (the connection's existence switches the upload off for that account), or match across sources on account + date + amount + name. Decide in the design. |
| R4 | **The access token is a secret** | It reads every transaction on the fund's account. | Encrypted `credentials` only. Never logged, never in the API, MCP tools, exports or audits. Add to `dev_pii_scrubber`. Disconnect calls `/item/remove`. |
| R5 | **History on first connect** | Plaid defaults to about 90 days, and allows up to 24 months if requested at Link time. | Request enough days to cover open calls (`transactions.days_requested`). Duplicate protection (P2) makes overlap safe. |
| R6 | **Who may connect** | Connecting a bank feed is a fund-side admin act. | Pundit policy on the connection (fund-side role). Investors never see it. |
| R7 | **Plaid production approval and cost** | Plaid runs a security questionnaire and review. Transactions is billed per connected Item per month. | Commercial lead time, not engineering. Start early. |
| R8 | **IN and US are separate** | Plaid only makes sense on production.us. | Credentials only in `production.us`. The `plaid` switch is not offered on IN firms. |

## Open questions for the design

- Should probable / needs-review matches from the feed become `IntegrationReviewItem`s on the connection, or stay in
  the reconciliation agent's own report as today?
- Should the raw feed rows be kept (an audit trail of exactly what the bank said), or only the payments made from
  them plus `IntegrationSyncRun` counts? Keeping them means a new table. `IntegrationRecordLink`
  (transaction id ↔ payment) covers the "already applied" check without one.
- One run per open capital call (today's agent scope), or one pass that tries every open call of the fund?

## Phase II (not scoped)

- **Outflows:** confirm that distribution and fee payments actually left the account (P8).
- **Fund ledger bank reconciliation:** match feed rows to the fund ledger's Bank account entries.
- **Investor account verification:** Plaid Auth + Identity for the LP's own account. See
  [Bank Instruction Controls](../../gtm/us_gtm/bank_instruction_controls.md).

## Sources

- Plaid docs: Link, `/item/public_token/exchange`, `/transactions/sync`, Transactions webhooks, Item errors,
  webhook verification (plaid.com/docs). Endpoint names and behaviour as of mid-2026. Re-check them before the
  design, especially business-account coverage and consent expiry.
- CapHive code: `RemittanceReconciliationAgent`, `BankDepositNarrationParser` (`app/packs/funds/capital_remittances/services/`),
  `IntegrationProvider` and the connection core (`app/packs/integrations/connections/`).
