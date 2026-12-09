# Plaid fund bank feed — Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Connect — Phase 1](#1-connect--phase-1)
- [2. Health and disconnect — Phase 2](#2-health-and-disconnect--phase-2)
- [3. Match each open call — Phase 3](#3-match-each-open-call--phase-3)
- [4. Security — Phase 4](#4-security--phase-4)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Connect"]
    end
    subgraph P2["Phase 2"]
        G2["2 Health and<br/>disconnect"]
    end
    subgraph P3["Phase 3"]
        G3["3 Match each<br/>open call"]
    end
    subgraph P4["Phase 4"]
        G4["4 Security"]
    end
    G1 --> S1["integrations/plaid"]
    G2 --> S1
    G3 --> S2["funds/capital-call-<br/>bank-feed-reconciliation"]
    G4 --> S1
    G4 --> S2
```

- **ID legend:** **H** happy path · **E** edge case · **X** error case · **S** security (direct requests). IDs run across the file.
- **Spec scenario:** `PL: <scenario>` = integrations/plaid; `RC: <scenario>` = funds/capital-call-bank-feed-reconciliation.
- **Feature:** `connect` = `features/integrations/plaid_connect.feature`; `feed` = `features/integrations/plaid_feed.feature`;
  `match` = `features/funds/capital_call_bank_feed_reconciliation.feature`; `sec` = `features/security/plaid_bank_feed_security.feature`.
- Every scenario carries `# H7 — Happy path: …` above it.
- Money in USD, 2 decimals, compared as displayed. Dates in the `en` screen format (`%d/%m/%Y`) on screens.
- Plaid is always the **simulated** Plaid (mock API); the mock's bank is "Chase" with checking ****4521 and savings ****7788.

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Orbit Capital | Integrations on, Plaid enabled, currency USD |
| Company admin | Dana Ortiz | company_admin of Orbit |
| Fund-side user | Sam Lee | fund access, not company admin |
| Investor user | Trust contact | investor user of Smith Family Trust |
| Fund | Alpha Growth Fund I | USD |
| Fund | Rupee Fund | INR (for E1) |
| Capital call | Call #3 | approved, call date 01/12/2026, $5,000,000 |
| Capital call | Call #4 | approved, call date 05/12/2026 (two-call rows only) |
| Remittance | Smith Family Trust · folio 1042 | $250,000 due; KYC bank account 4417889210 |
| Remittance | Rivera Holdings LLC · folio 1017 | $500,000 due |
| Remittance | Lee Family Office · folio 1050 | $100,000 due |
| Agent | Remittance Reconciliation | tolerance 0, auto_apply_exact Yes, send_report Yes, notify ops@orbit.example |
| Trust wire | FEDWIRE CREDIT VIA: WELLS FARGO BANK/121000248 B/O: SMITH FAMILY TRUST ORG=/4417889210 SMITH FAMILY TRUST OBI=ALPHA CALL 3 | −250000.00 USD, 03/12/2026, posted |
| Rivera wire | FEDWIRE CREDIT VIA: CITIBANK/021000089 B/O: RIVERA HOLDINGS LLC OBI=CALL 3 | −499975.00 USD, 02/12/2026, posted |
| Second firm | Nova Partners | its own admin Kai, its own USD fund Nova Fund |

---

## 1. Connect — Phase 1

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Admin connects the fund's bank | Dana on Call #3 › Reconciliation, no connection | Connect bank (simulated) › tick ****4521 › Approve | Card "Connected to Chase · ****4521"; connection Connected owned by Alpha; security event "integration.connected"; a pass ran | PL: Successful connect; PL: First read; PL: USD fund on the US site; PL: Simulated connection | connect |
| H2 | Sync now from the card | H1 done | Dana clicks Sync now | Flash "Reading Chase now"; Activity has a Completed pass | PL: No message received | connect |
| H3 | Reconnect after the bank asks | connection Needs reconnecting | Dana clicks Reconnect › Approve | Connected; last error cleared; security event "integration.reconnected" | PL: Reconnect | connect |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Non-USD fund | Rupee Fund call | Dana opens its Reconciliation tab | "Bank feeds need a USD fund on the US site"; no Connect bank | PL: Non-USD fund | connect |
| E2 | Plaid off for the firm | Plaid not enabled | Dana opens the tab | "Plaid isn't enabled for your firm…"; no Connect bank | PL: Connector switched off for the firm | connect |
| E3 | Site without Plaid credentials | no `integrations.plaid` credentials | Dana opens Integrations | Plaid card "Coming soon"; tab shows only "Try a simulated bank" | PL: Site without Plaid credentials | connect |
| E4 | Same account again | H1 done | Dana connects ****4521 again for Alpha | "Chase ****4521 is already connected to Alpha Growth Fund I"; one connection | PL: Same account again | connect |
| E41 | Account already feeding another fund | H1 done (Alpha reads ****4521); Beta Growth Fund II (USD) has a call | Dana, on Beta's call: simulated bank shows ****4521 "connected to Alpha Growth Fund I" and ticks ****7788; she ticks ****4521 and ****7788 › Approve; then ****7788 alone › Approve | first refused: "Chase ****4521 is already connected to Alpha Growth Fund I", still one connection; then Beta Connected on "Chase · ****7788" — each fund its own account | PL: Same account again | connect |
| E42 | Simulators console sets up the next fund | Alpha reads ****4521; Beta has no feed | Simulators › Plaid tab › Create simulated connection | Beta (the first USD fund with no feed) Connected on "Chase · ****7788 (simulated)", the first account no fund reads | PL: Simulated connection | connect |
| E5 | Popup cancelled | no connection | Connect bank › Cancel | "Connection cancelled"; no connection | PL: Popup cancelled | connect |
| E6 | Two accounts chosen | no connection | tick ****4521 and ****7788 › Approve | name "Chase · ****4521, ****7788"; both accounts in the connection | PL: Successful connect | connect |
| E7 | Reconnect while healthy | connection Connected | direct POST reconnect | refused, status unchanged | PL: Reconnect | connect |
| E8 | Webhook address and user id given to Plaid | no connection | Connect bank › Approve | the mock recorded webhook `<BASE_URL>/integrations/plaid/webhook` and client user id `u<Dana id>` (no email) | PL: Successful connect | connect |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Fund user without connection rights | Sam on the tab | page loads | no Connect bank button | PL: User without connection rights | connect |
| X2 | Support signed in as the admin | support as Dana | Connect bank | "Bank connections can't be made while CapHive support is signed in as you"; none | PL: Support signed in as a user | connect |
| X3 | Investor | Trust contact | opens Call #3 as investor | no Bank feed card | PL: Investor | connect |
| X4 | Plaid refuses the token exchange | mock fault on exchange | Connect bank › Approve | "Plaid couldn't finish connecting. Try again."; no connection | PL: Popup cancelled | connect |
| X5 | Access key never shown | H1 done | Dana opens the connection page and its Activity | page has no access token; audit has no credentials | PL: Connection page | connect |

---

## 2. Health and disconnect — Phase 2

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H4 | A posted deposit is kept | connected; mock has the Trust wire | Sync now | 1 kept deposit $250,000 03/12/2026; Activity Read 1 · Written 1 | PL: First read | feed |
| H5 | Bank asks to sign in again | connected | mock fault "refused" (ITEM_LOGIN_REQUIRED) › Sync now | Needs reconnecting; one email to Dana "…needs to be reconnected"; card Reconnect | PL: Bank asks to sign in again | feed |
| H6 | Plaid's signed message triggers a read | connected; mock has the Trust wire | Plaid posts a signed SYNC_UPDATES_AVAILABLE | 202; deposit kept | PL: Valid message | feed |
| H7 | Disconnect | connected; 1 kept deposit | Dana Disconnect › confirm | Disconnected; mock got item/remove; credentials empty; deposit kept | PL: Disconnect | feed |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E9 | Pending skipped | mock: Trust wire pending | Sync now | 0 kept; Skipped 1 | PL: Pending deposit | feed |
| E10 | Pending then posted | E9 done; mock removes pending, adds posted | Sync now | 1 kept, the posted one | PL: Pending becomes posted | feed |
| E11 | Money out skipped | mock: +40000.00 legal fee | Sync now | 0 kept; Skipped 1 | PL: Outgoing payment | feed |
| E12 | Other currency skipped | mock: EUR deposit | Sync now | 0 kept; Skipped 1 | PL: Other currency | feed |
| E13 | Account not chosen | connected with ****4521 only; mock deposit on ****7788 | Sync now | 0 kept; Skipped 1 | PL: First read | feed |
| E14 | Same transaction twice | H4 done; mock resends it (cursor reset) | Sync now | still 1 kept | PL: Same transaction twice | feed |
| E15 | Mutation during pagination | mock returns MUTATION once on page 2 of 3 | Sync now | all 3 kept once; Completed | PL: Read interrupted | feed |
| E16 | Read interrupted | mock "unavailable" on page 2 (every call), then cleared | Sync now; clear fault; Sync now | first: no rows, cursor unchanged; second: all rows once | PL: Read interrupted | feed |
| E17 | Burst of messages | connected | 5 signed messages within seconds | at most 2 reads | PL: Burst of messages | feed |
| E18 | Message for unknown item | — | signed message, unknown item | 200; nothing read | PL: Unknown bank login | feed |
| E19 | Message while paused | connection Paused | signed message | 409 "not_syncing"; no read | PL: Valid message | feed |
| E20 | Consent ending | mock consent ends in 5 days | Sync now twice | card "Reconnect before <date> to keep the bank feed running"; exactly one email | PL: Consent ends soon | feed |
| E21 | Withdrawn, not recorded | 1 kept unrecorded deposit; mock removes it | Sync now | 0 kept | PL: Withdrawn, not recorded | feed |
| E22 | Withdrawn after recording | kept deposit recorded as a payment; mock removes it | Sync now twice | payment stays; deposit withdrawn; one email "Chase withdrew a deposit already recorded as payment #<id> — check it" | PL: Withdrawn after recording | feed |
| E23 | Disconnect while Plaid down | connected; fault unavailable every call | Disconnect | Disconnected; credentials empty | PL: Plaid unreachable on disconnect | feed |
| E24 | Plaid switched off later | connected | support switches Plaid off › Sync now | Activity Skipped "Plaid · bank feed not enabled for your firm"; card says switched off; settings kept | PL: Connector switched off for the firm | feed |
| E25 | Access revoked at the bank | connected | mock fault "refused" with USER_PERMISSION_REVOKED › Sync now | Needs reconnecting; deposits kept | PL: Access revoked at the bank | feed |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X6 | Unsigned message | connected | POST without Plaid-Verification | 401; nothing read | PL: Unsigned or forged message | feed |
| X7 | Tampered body | connected | signed message, body changed after signing | 401 | PL: Unsigned or forged message | feed |
| X8 | Stale signature | connected | message signed 10 minutes ago | 401 | PL: Unsigned or forged message | feed |
| X9 | Plaid temporarily down | connected | fault "unavailable" next call › Sync now | retried; Completed with 2 attempts | PL: Read interrupted | feed |
| X10 | Plaid rejects for another reason | connected | fault "field_rejected" › Sync now | Activity Failed; connection stays Connected | PL: Read interrupted | feed |

---

## 3. Match each open call — Phase 3

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H8 | Exact wire recorded | connected; mock Trust wire | Sync now; open Call #3 › Reconciliation | Trust "Matched" + payment $250,000 dated 03/12/2026 ref `PLD-…`; Source "Bank feed · Chase ****4521 …(deposits since 24/11/2026)" | RC: New deposit, one open call; RC: Exact with auto-apply on | match |
| H9 | Auto-apply off | agent auto_apply_exact No | Sync now; Confirm on the Trust row | before Confirm no payment; after, one payment | RC: Exact with auto-apply off | match |
| H10 | Run from the feed in the modal | 1 kept Trust deposit | Actions › Run Reconciliation › Use the bank feed › Run | results with the Trust row; no file uploaded | RC: Run from the feed; RC: Connected fund | match |
| H11 | Two open calls, oldest first | Calls #3 and #4 open; Trust owes on both | Sync now | Call #3 records the payment; Call #4 shows it recorded on Call #3, no payment | RC: Two open calls; RC: Recorded on another call | match |
| H12 | Upload still works | connected | Run Reconciliation › Upload a statement › xlsx | results "Source: Uploaded statement"; payments as today | RC: Connected fund | match |
| H13 | Report emailed on change | H8 setup | Sync now | ops@orbit.example gets the reconciliation report | RC: Results changed | match |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E26 | Window edge | deposits dated 24/11/2026 and 23/11/2026 | Use the bank feed | 24/11 row shown; 23/11 not | RC: Deposit before the window | match |
| E27 | Earlier review row stays | Rivera kept (Likely match); Trust arrives next read | Sync now | newest results show both rows | RC: Earlier review row stays visible | match |
| E28 | No open call | Call #3 fully paid | Sync now with a new deposit | deposit kept; no new report | RC: No open call | match |
| E29 | Nothing new | H8 done | Sync now again | no new report; no email | RC: Read with nothing new | match |
| E30 | Unchanged rows, no email | H8 done | Use the bank feed again | new report; no email | RC: Results unchanged | match |
| E31 | Agent missing | no Remittance Reconciliation agent | Sync now | deposit kept; card "Set up the Remittance Reconciliation agent to match deposits"; no report | RC: Reconciliation agent not set up | match |
| E32 | Name-only wire | Rivera wire (no ORG=) | Sync now | Rivera "Likely match"; no payment | RC: Within-tolerance shortfall | match |
| E33 | Counterparty fallback | description "WIRE IN 77812", counterparty "SMITH FAMILY TRUST" | Sync now | Trust row "Likely match" with note "name from Plaid's counterparty" | RC: Same matching rules as an upload | match |
| E34 | Internal sweep | "DEPOSIT SWEEP RETURN …" $1,000,000 | Sync now | row "Internal"; not matched | RC: Internal transfer | match |
| E35 | Upload first, then feed | payment #P from upload ($250,000, 03/12/2026, `SYN-…`) | feed brings the Trust wire | Needs review "may already be recorded from an uploaded statement (payment #P)"; one payment | RC: Upload first, then feed | match |
| E36 | Feed first, then upload | H8 done | upload JPMC xlsx with the same wire (Bank Reference column) | Needs review "may already be recorded from the bank feed (payment #…)"; one payment | RC: Feed first, then upload | match |
| E37 | Re-run never doubles | H8 done | Use the bank feed | Trust "already recorded"; one payment | RC: Re-run | match |
| E38 | HTML in a narration | description `<b>SMITH</b>` | results | shown as text, not bold | RC: Same matching rules as an upload | match |
| E39 | Feed stopped in the modal | connection Needs reconnecting | open Run Reconciliation | "Use the bank feed" disabled with "Bank feed stopped — reconnect first"; Upload selected | RC: Connection needs reconnecting | match |
| E40 | No connection in the modal | no connection | open Run Reconciliation | upload only, as today | RC: Fund with no bank connection | match |
| E43 | Demo deposits for a simulated feed | H1 done | `rake plaid:demo_feed` for Call #3 | one deposit of each kind: Trust exact (recorded), Rivera $25 short (Likely match), Lee half, Harbor Lane (No match), the fund's sweep (Internal); money out and a pending one skipped (2) | RC: Bank feed deposits matched | match |
| E44 | See where a bank feed row came from | Trust wire read and matched | Dana: results header Source; the Smith row's "View deposit"; "Open connection" | Source links to the connection; popup shows the bank's description, $250,000.00 USD, ****4521, Plaid transaction id, payment reference, read time, Posted; Open connection lands on the connection page | RC: Bank feed deposits matched | match |
| E45 | Source for a user without connection rights | as E44; Sam (fund-side, not company admin) | Sam opens the tab and "View deposit" | Source is plain text; popup shows the deposit but no Open connection | RC: Bank feed deposits matched | match |

### Error cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X11 | Shortfall within no tolerance | Rivera wire with ORG= of Rivera's KYC account, $499,975 | Sync now | Rivera "Matched" + "Partial payment"; recorded as received ($499,975) under the existing auto-apply rule — the remittance keeps $25 due | RC: Within-tolerance shortfall | match |
| X12 | Feed requested with no connection | connection disconnected | direct run request with bank_feed | report blocked "This fund has no bank feed"; no payment | RC: Fund with no bank connection | match |

---

## 4. Security — Phase 4

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| S1 | Other firm's admin | Kai of Nova | direct POST link token / create for Alpha | refused, no connection | PL: User without connection rights | sec |
| S2 | Other firm's deposits never cross | Nova Fund kept deposit of $250,000 from "SMITH FAMILY TRUST" | Alpha's feed run | Alpha's results don't show Nova's deposit | RC: Same matching rules as an upload | sec |
| S3 | Fund-side non-admin direct request | Sam | direct POST create | refused | PL: User without connection rights | sec |
| S4 | Investor direct request | Trust contact | direct POST link token | refused | PL: Investor | sec |
| S5 | Webhook flood | connected bank login | 61 forged webhook messages in a minute | 61st answered 429 before any signature check; at most 60 key lookups at Plaid | PL: Unsigned or forged message | sec |
| S6 | Another fund's deposit asked for by id | Nova Partners' fund has a kept deposit | Dana requests it on Alpha's Call #3 by id | 404; nothing of the deposit shown | RC: Bank feed deposits matched | sec |

---

## Coverage

- **H:** H1–H13 (13) · **E:** E1–E45 (45) · **X:** X1–X12 (12) · **S:** S1–S6 (6) — **76 scenarios**.
- Every scenario in both specs appears in at least one row's Spec scenario column.
