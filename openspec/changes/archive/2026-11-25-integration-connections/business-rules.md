# Integration Connections: Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Connections and health (Phase 1)](#1-connections-and-health--phase-1)
- [2. Access and isolation (Phase 1)](#2-access-and-isolation--phase-1)
- [3. Activity, passes and matched records (Phase 2)](#3-activity-passes-and-matched-records--phase-2)
- [4. Business events (Phase 3)](#4-business-events--phase-3)
- [5. Slack messages (Phase 3)](#5-slack-messages--phase-3)
- [6. Built-in data feeds (Phase 1)](#6-built-in-data-feeds--phase-1)
- [7. Simulators (Phase 1)](#7-simulators--phase-1)
- [8. Simulators page (Phase 1)](#8-simulators-page--phase-1)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    subgraph P1["Phase 1"]
        G1["1 Connections and health"]
        G2["2 Access and isolation"]
        G6["6 Built-in data feeds"]
    end
    subgraph P2["Phase 2"]
        G3["3 Activity, passes,<br/>matched records"]
    end
    subgraph P3["Phase 3"]
        G4["4 Business events"]
        G5["5 Slack messages"]
    end
    G1 --> S1["connections"]
    G2 --> S1
    G6 --> S1
    G3 --> S2["sync-runs"]
    G4 --> S3["events"]
    G5 --> S4["slack"]
```

- **ID legend:** **H** = happy path · **E** = edge case · **X** = error (exception) case. IDs run
  across the whole file and never restart per section.
- **Spec scenario** column: `<spec short name>: <scenario name>`. Short names: **CN** =
  integrations/connections, **SR** = integrations/sync-runs, **EV** = integrations/events,
  **SL** = integrations/slack.
- **Feature** column: the planned Cucumber file. All Slack HTTP calls are WebMock stubs; no
  test reaches Slack.
- **Test fetcher**: a stand-in fetching connector registered only in the Cucumber support
  files (never in app code), so passes and matched records are tested before Salesforce or
  Xero exist. See [design card ⑤](design.md#⑤-activity-log-and-passes).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations **on**, sub-domain `alpha` |
| Entity | Beta Partners | Integrations **on**, has its own Slack connection "Slack · #beta-ops" |
| Entity | Gamma Ventures | Integrations **off** |
| User | Meera Shah | Alpha, company admin |
| User | Kiran Rao | Alpha, company admin (second admin) |
| User | Raj Iyer | Alpha, employee, not company admin, can approve calls |
| User | Bo Lee | Beta, company admin |
| User | Priya (support) | CapHive support, can sign in as Meera |
| Fund | Alpha Growth Fund I | Alpha, currency INR |
| Capital call | Q3 2026 Drawdown | Alpha Growth Fund I, call amount INR 25,00,00,000, due Dec 15, 2026, not approved, 20 remittances (13 Paid, 7 Pending) |
| Remittance | Rhea Family Trust | on Q3 2026 Drawdown, Pending, due INR 1,25,00,000 |
| Distribution | Q3 2026 Income | Alpha Growth Fund I, gross INR 4,20,00,000, not approved |
| Slack stub | oauth.v2.access | returns team "Alpha Capital" (T0ALPHA), channel "#fund-ops" (C0FUND), webhook URL `https://hooks.slack.com/services/T0ALPHA/B01/xyz`, token `xoxb-test-1` |
| Slack stub | webhook | 200 "ok" unless a row says otherwise |
| Connection | Slack · #fund-ops | Alpha, Connected, subscribed to "Capital call approved" and "Investor payment received in full" (when a row says "Alpha's Slack connection") |
| Connection | Test fetcher · Demo | Alpha, Connected, interval 60 minutes (rows in section 3 only) |
| Clock | 20 Nov 2026 10:00 IST | unless a row moves it |

---

## 1. Connections and health (Phase 1)

### Happy path

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Integrations page | Meera; Alpha has no connections | She opens Settings › Integrations | Slack card with **Connect**; Salesforce, Dynamics 365, HubSpot, Xero cards "Coming soon" with no button; table says "No connections yet. Connect a system below to get started." | CN: Catalogue shown | features/integrations/connections.feature |
| H2 | Connect Slack | Meera on Integrations | She clicks Connect on Slack, Slack stub returns code `c1` with the state, token exchange succeeds | Connection "Slack · #fund-ops", workspace "Alpha Capital", Connected, connected by Meera; flash "Slack connected to #fund-ops"; security event "Integration connected" (Slack, Meera) | CN: Successful connect; SL: Channel chosen; CN: Connect recorded | features/integrations/connections.feature |
| H3 | Second Slack connection | Alpha's Slack connection exists | Meera connects Slack again; stub returns channel "#deals" (C0DEALS) | Two connections: "Slack · #fund-ops" and "Slack · #deals", each Connected | CN: Several connections to one system | features/integrations/connections.feature |
| H4 | Pause and resume | Alpha's Slack connection, Connected | Meera chooses Actions › Pause, then Resume | After Pause: badge Paused, banner "Paused by Meera Shah on 20/11/2026. Nothing is sent or fetched while paused."; no request to Slack. After Resume: Connected, flash "Slack (#fund-ops) resumed" | CN: Event while paused (pause half) | features/integrations/connections.feature |
| H5 | Disconnect | Alpha's Slack connection with 3 activity entries | Meera chooses Disconnect and confirms "Disconnect Slack (#fund-ops)? CapHive will delete its access and stop all syncing. The activity history is kept." | Slack `auth.revoke` called with `xoxb-test-1`; stored access is empty; badge Disconnected; Activity still lists 3 entries; flash "Slack (#fund-ops) disconnected. Its activity history is kept."; security event "Integration disconnected" | CN: Disconnect; SL: Disconnect Slack | features/integrations/connections.feature |
| H6 | Reconnect keeps configuration | Alpha's Slack connection Needs reconnecting, subscribed to 2 events, 4 activity entries | Meera clicks Reconnect on the banner and allows in Slack (new token `xoxb-test-2`) | Same connection (same id) Connected; stored token `xoxb-test-2`; still 2 events ticked; 4 activity entries; security event "Integration reconnected" | CN: Reconnect after access was removed | features/integrations/connections.feature |

### Edge cases

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Cancel on Slack | Meera clicked Connect | Slack returns `error=access_denied` with the state | No connection; flash "Connection cancelled. Nothing was saved." | CN: Cancelled on the other system | features/integrations/connections.feature |
| E2 | State older than 10 minutes | Meera clicked Connect at 10:00 | Callback arrives at 10:11 with a valid code | No connection; no token exchange call; flash "That connection link has expired or isn't yours. Please click Connect again." | CN: Expired or foreign state value | features/integrations/connections.feature |
| E3 | State replayed | Meera connected successfully with state S | The same callback URL (state S, code `c1`) is opened again | No second connection; same expired message | CN: Expired or foreign state value | features/integrations/connections.feature |
| E4 | State started by another admin | Kiran clicked Connect (state K) | Meera, signed in, opens the callback with state K | No connection; same expired message | CN: Expired or foreign state value | features/integrations/connections.feature |
| E5 | Revoke fails at Slack | Alpha's Slack connection | Meera disconnects; `auth.revoke` returns HTTP 500 | Still Disconnected; stored access empty; flash as H5 | CN: Revoke fails at the other system | features/integrations/connections.feature |
| E6 | Alert once per transition | Alpha's Slack connection Connected | Slack refuses 4 deliveries in a row (`no_service`) | Becomes Needs reconnecting on the first; Meera and Kiran each get exactly 1 email and 1 bell alert | CN: Repeated refusals | features/integrations/connections.feature |
| E7 | Sync failing after 24 hours | Alpha's Slack connection, first failure at 19 Nov 09:00, no success since | The sweep runs at 20 Nov 09:01 | Sync failing (amber); Meera and Kiran each get 1 alert "Alpha Capital's Slack connection has been failing since 19/11/2026"; a second sweep sends nothing | CN: Failures for 24 hours | features/integrations/connections.feature |
| E8 | Recovery is silent | Connection Sync failing | Next delivery succeeds | Connected; first-failure time cleared; no alert sent | CN: Recovery from Sync failing | features/integrations/connections.feature |
| E9 | Slack not configured in this region | No Slack app credentials for the region | Meera opens Integrations | Slack card shows "Not set up in this region", no Connect button; posting to its connect URL is refused | CN: Catalogue shown | features/integrations/connections.feature |
| E50 | Try a simulated connection from the card | No Slack credentials; Meera may simulate | Clicks "Try a simulated connection" on the Slack card | The simulated Slack permission page opens (integration-simulated-systems H1) | CN: Catalogue shown | features/integrations/connections.feature |
| E10 | Connect again after Disconnect | Alpha's Slack connection Disconnected | Meera clicks Connect on Slack and allows | A new connection is created; the disconnected one stays listed as Disconnected with its history; no Reconnect offered on it | CN: Disconnect | features/integrations/connections.feature |
| E34 | Owner kind not accepted | Slack accepts only the firm as owner | A connection is requested with Alpha Growth Fund I as owner (crafted request) | Refused; no connection | CN: Owner kind not accepted by the connector | features/integrations/connections.feature |
| E35 | Owner from another firm | Test fetcher accepts funds | A connection is requested for Alpha with Beta's fund as owner | Refused; no connection | CN: Owner from another firm | features/security/integrations_access.feature |
| E11 | Support may pause | Priya signed in as Meera | She pauses Alpha's Slack connection | Paused; banner names Meera Shah (the user), audit shows support | CN: Support pauses a connection as a client | features/security/integrations_access.feature |

### Error cases

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Token exchange refused | Meera clicked Connect | Callback with a code; `oauth.v2.access` returns `{"ok":false,"error":"invalid_code"}` | No connection; flash "Slack didn't accept the sign-in. Please click Connect again." | CN: Sign-in code rejected by the other system | features/integrations/connections.feature |
| X2 | Needs reconnecting alert wording | Alpha's Slack connection | A delivery gets HTTP 404 `no_service` | Needs reconnecting; banner "Slack refused CapHive's access on 20/11/2026. Reconnect to resume."; alert text "Alpha Capital's Slack connection needs to be reconnected" linking to the connection | CN: Access refused by the other system; CN: Alert wording | features/integrations/connections.feature |

---

## 2. Access and isolation (Phase 1)

| # | Scenario | Given | When | Then (what the user sees, who is alerted) | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X3 | Feature off | User at Gamma Ventures (no Integrations, no market data), company admin | Opens `/integration_connections` directly and POSTs to Slack connect | Both refused (access denied); no menu entry | CN: Firm with the feature off | features/security/integrations_access.feature |
| X4 | Employee without admin role | Raj | Opens Integrations; POSTs pause to Alpha's Slack connection directly | Both refused; connection unchanged | CN: Employee without admin role | features/security/integrations_access.feature |
| X5 | Other firm's admin | Bo (Beta) | Opens Alpha's connection by id; POSTs disconnect to it | Both refused; Alpha's connection unchanged and not revealed | CN: Other firm's admin | features/security/integrations_access.feature |
| X6 | Support connects as client | Priya signed in as Meera | Clicks Connect on Slack; POSTs Reconnect on a Needs reconnecting connection | Both refused with "Connections can't be made while CapHive support is signed in as you."; no Slack redirect | CN: Support clicks Connect as a client | features/security/integrations_access.feature |
| X7 | Unknown system | Meera | POSTs connect for system `acme` | Refused (not found); no connection | CN: Unknown system requested | features/security/integrations_access.feature |
| E12 | Background work skips feature-off firms | Gamma had a Slack connection before Integrations was switched off; a call is approved at Gamma | Event fires and the sweep runs | No delivery, no activity entry for Gamma | CN: Background work skips firms with the feature off | features/integrations/events.feature |

---

## 3. Activity, passes and matched records (Phase 2)

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H7 | Activity list | Alpha's Slack connection with 30 entries, newest at 10:42 | Meera opens Activity | 25 rows newest first (first row 10:42), page 2 has 5; columns Time, Event, Result, Detail | SR: Activity list | features/integrations/sync_runs.feature |
| H8 | Scheduled pass runs when due | Test fetcher last pass 09:00, interval 60 min | Scheduler runs at 10:01 | One pass entry: Completed, read 3, written 3 | SR: Due connection | features/integrations/pull_passes.feature (built as salesforce-connector § 1 H1) |
| H9 | Match created then reused | Test fetcher returns external "Contact C-1" for investor Rhea Family Trust | Two passes; the second with a changed name | One matched record (Rhea ↔ C-1, origin external); second pass counts written 1, matched records still 1 | SR: Second exchange updates instead of duplicating | features/integrations/pull_passes.feature (built as salesforce-connector § 1 H2) |
| E13 | Not yet due | Test fetcher last pass 09:30 | Scheduler at 10:01 | No pass entry | SR: Not yet due | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E1) |
| E14 | Unhealthy connections skipped | Three Test fetcher connections: Paused, Needs reconnecting, Disconnected; all due | Scheduler runs | No pass entries for any of them | SR: Due connection (skip half) | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E2) |
| E15 | Sync now while running | A pass started at 10:00, still running | Meera clicks Sync now at 10:05 | Second entry Skipped "Already running"; first unaffected | SR: Sync now while a pass is running | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E3) |
| E16 | Abandoned pass | A pass started 09:29 never finished | Meera clicks Sync now at 10:00 | New pass runs and Completes | SR: Abandoned pass | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E4) |
| E17 | Unchanged record skipped | Rhea ↔ C-1 matched with fingerprint F | Pass returns C-1 with identical data | Counts skipped 1, written 0 | SR: Unchanged record is skipped | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E5) |
| E18 | CapHive's own record not read back | Test fetcher pushed Rhea → created C-9 (origin caphive) | A fetching pass returns C-9 | Not imported as a new investor; counted skipped | SR: CapHive's own writes are not read back as new | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E6) |
| E19 | Queue hand-off lost | A delivery entry Queued at 09:45, never picked up | Sweep at 10:00 | Queued again; delivered exactly once; entry Delivered | SR: Queue hand-off lost | features/integrations/sync_runs.feature |
| E20 | Transient failure then success | Test fetcher pass raises "server error" once, then succeeds | Pass runs with retries | One entry, Completed, attempts 2 | SR: Rate limited, then delivered | features/integrations/pull_passes.feature (built as salesforce-connector § 1 E7) |
| E21 | Matches belong to one firm | Beta's connection has a match for external C-1 | Alpha's Test fetcher looks up C-1 | Not found; Alpha creates its own match | SR: Matches belong to one firm | features/security/integrations_salesforce.feature (salesforce-connector X4) |
| X8 | Retries exhausted | Test fetcher pass raises "server error" on every attempt | All retries used (about 30 minutes) | Entry Failed "Test fetcher was unavailable"; connection first-failure time set, still Connected | SR: Retries exhausted | features/integrations/pull_passes.feature (built as salesforce-connector § 1 X1) |
| X9 | Access refused in a pass | Test fetcher raises "access refused" | Pass runs | Entry Failed "Test fetcher refused CapHive's access"; no retry; connection Needs reconnecting; one alert | SR: Retries exhausted (refusal half); CN: Access refused by the other system | features/integrations/pull_passes.feature (built as salesforce-connector § 1 X2) |
| X10 | External id already matched to another record | C-1 matched to Rhea | Pass returns C-1 claiming to be investor "Nadia Holdings" | No second match; counted failed with "C-1 is already matched to another record" in Detail | SR: Second exchange updates instead of duplicating (uniqueness) | features/integrations/pull_passes.feature (built as salesforce-connector § 1 X3) |
| X11 | Failed entry explains why | Alpha's Slack connection | Delivery refused (HTTP 403 `invalid_token`) | Entry Failed, Detail "Slack refused CapHive's access" | SR: Failed entry explains why | features/integrations/sync_runs.feature |

---

## 4. Business events (Phase 3)

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H10 | Call approved reaches every subscribed connection | Alpha has "Slack · #fund-ops" and "Slack · #deals", both subscribed to Capital call approved | Raj approves Q3 2026 Drawdown | Exactly one delivery per connection (2 entries, both Delivered) | EV: Call approved; EV: Two subscribed connections | features/integrations/events.feature |
| H11 | Remittance becomes Paid | Alpha's Slack connection | Raj records Rhea's full payment (Pending → Paid) | One "Investor payment received in full" delivery | EV: Remittance becomes Paid | features/integrations/events.feature |
| H12 | Distribution approved | Alpha's Slack connection subscribed to Distribution approved | Raj approves Q3 2026 Income | One "Distribution approved" delivery | EV: Call approved (distribution variant) | features/integrations/events.feature |
| H13 | Events tab | Alpha's Slack connection (new) | Meera opens Events, ticks two, saves | 3 events listed with descriptions, all off at first; "Events saved"; reload shows two on | EV: Events listed for a connection | features/integrations/events.feature |
| E22 | Approved call edited | Q3 2026 Drawdown approved, 1 delivery already | Raj edits its notes and saves | No new delivery | EV: Approved call edited | features/integrations/events.feature |
| E23 | Approval rolled back | Approval save raises inside the transaction | | No delivery, no entry | EV: Change rolled back | features/integrations/events.feature |
| E24 | Paid, reversed, Paid again | Rhea Paid (1 delivery) | Payment deleted (→ Pending), then re-recorded (→ Paid) | 2 deliveries in total | EV: Remittance Paid then reversed then Paid again | features/integrations/events.feature |
| E25 | Two saves in one transaction | Approval and a later update of the same call happen in one transaction | Transaction commits | Exactly 1 delivery | EV: Call approved | features/integrations/events.feature |
| E26 | No subscribers | Alpha's only connection is not subscribed to Distribution approved | Q3 2026 Income approved | No entry, nothing queued | EV: No subscribers | features/integrations/events.feature |
| E27 | Paused connection | Alpha's Slack connection Paused, subscribed | Call approved | One entry Skipped "Paused"; no request to Slack | CN: Event while paused | features/integrations/events.feature |
| E28 | Needs reconnecting or Disconnected | Two subscribed connections: one Needs reconnecting, one Disconnected | Call approved | No entries for either | EV: Two subscribed connections (unhealthy half) | features/integrations/events.feature |
| E29 | Unknown event in the form | Meera | Saves events with `subscribed_events[]=fund.deleted` plus one real event | Only the real event saved | EV: Unknown event submitted | features/integrations/events.feature |
| E30 | Payload has no investor data | Alpha's Slack connection, investor details off | Rhea's remittance becomes Paid | Stored payload and Slack body contain the call, fund, "14 of 20"; not "Rhea Family Trust" nor "1,25,00,000" | EV: Payment received payload; SL: Default message has no investor details | features/integrations/events.feature |
| X12 | Queue unavailable at approval | Enqueueing raises (Redis down) | Raj approves the call | Approval saved and shown as approved; entry Queued; after the sweep at +10 min it is Delivered | EV: Queue unavailable at approval | features/integrations/events.feature |
| X13 | Other firm's connection | Beta's "#beta-ops" subscribed to Capital call approved | Alpha's call approved | Beta gets no entry | EV: Other firm's connection | features/security/integrations_access.feature |

---

## 5. Slack messages (Phase 3)

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H14 | Call approved message | Alpha's Slack connection | Q3 2026 Drawdown approved | Webhook body text: "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026." with bold call and fund names and an "Open in CapHive" link to the call on `alpha` | SL: Call approved message | features/integrations/slack.feature |
| H15 | Paid count message | 13 of 20 Paid | Rhea becomes Paid | Text ends "14 of 20 investors paid." | SL: Paid count message | features/integrations/slack.feature |
| H16 | Distribution message | Subscribed to Distribution approved | Q3 2026 Income approved | "Distribution Q3 2026 Income approved for Alpha Growth Fund I: INR 4,20,00,000." | SL: Call approved message (distribution format) | features/integrations/slack.feature |
| H17 | Test message | Alpha's Slack connection | Meera clicks Send test message | Webhook receives "CapHive is connected to this channel."; flash "Test message sent"; one entry Delivered "Test message" | SL: Test sent | features/integrations/slack.feature |
| E31 | Name with formatting characters | Fund renamed `<b>Alpha</b> & *Co*` | Call approved | Name sent as a literal text element (no mrkdwn); fallback text escapes to `&lt;b&gt;Alpha&lt;/b&gt; &amp; *Co*` | SL: Names with formatting characters | features/integrations/slack.feature |
| E32 | Rate limited then accepted | Webhook answers 429 Retry-After 1, then 200 | Call approved | One entry Delivered, attempts 2; webhook received the message once | SR: Rate limited, then delivered | features/integrations/slack.feature |
| E33 | Test message on a paused connection | Connection Paused | Meera opens the page | No Send test message button; a direct POST is refused | SL: Test sent (refusal half) | features/integrations/slack.feature |
| H18 | Payment message with investor details | Alpha's Slack connection, investor details **on**; 13 of 20 Paid | Rhea Family Trust's INR 1,25,00,000 remittance becomes Paid | Text "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid." (names bold); stored run payload still has no investor name | SL: Message with investor details | features/integrations/slack.feature |
| E36 | Switching on is confirmed and recorded | Investor details off | Meera ticks the setting, sees "Everyone in #fund-ops will see investor names and amounts, including guests and shared-channel members. Messages stay in Slack after you disconnect. Include them?", confirms | Flash "Investor names and amounts will be included in #fund-ops"; page "Investor names and amounts: On, switched on by Meera Shah on 20/11/2026"; security event "Slack investor details switched on" | SL: Switching on is recorded | features/integrations/slack.feature |
| E37 | Switching off | Investor details on | Meera switches it off; then Rhea becomes Paid | Flash "Investor names and amounts will no longer be included in #fund-ops"; message is the default (no name, no amount); security event recorded | SL: Switching off; SL: Default message has no investor details | features/integrations/slack.feature |
| E38 | Call approved unchanged with details on | Investor details on | Q3 2026 Drawdown approved | Same text as H14, no investor names | SL: Call approved message unchanged | features/integrations/slack.feature |
| X17 | Support cannot switch it on | Priya signed in as Meera | She switches the setting on (UI and a direct PATCH) | Both refused with "Investor details can't be switched on while CapHive support is signed in as you."; setting stays off | SL: Support cannot switch it on | features/security/integrations_access.feature |
| X14 | Channel archived | Webhook answers 410 `channel_is_archived` | Call approved | Entry Failed "Slack refused CapHive's access"; Needs reconnecting; one alert | SL: Channel archived | features/integrations/slack.feature |
| X15 | Test refused | Webhook answers 404 `no_service` | Meera clicks Send test message | Flash "Slack refused the message: CapHive's access was removed. Reconnect to fix this."; Needs reconnecting | SL: Test refused by Slack | features/integrations/slack.feature |
| X16 | Slack down | Webhook answers 503 on every attempt | Call approved; retries run | Entry Failed "Slack was unavailable"; still Connected; first-failure time set | SR: Retries exhausted | features/integrations/slack.feature |

---

## 6. Built-in data feeds (Phase 1)

Extra setup: Alpha has Market FX rates and Market prices on; Market Data settings: FX feed on with
`ecb`; price feed on with `nse`, `amfi`; derivatives off. Runs: ECB fx Nov 19 ok (14 loaded); NSE
prices Nov 19 partial (2 missing); NSE corp_actions Nov 19 ok; no AMFI runs. Delta Advisors:
Market FX rates on, Integrations **off**.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H19 | Feeds listed with status | Alpha as above | Meera opens Integrations | Section "Built-in data feeds": "ECB · FX rates · 19/11/2026 · Healthy · 14 loaded", "NSE · Prices · Partial · 2 missing", "AMFI · Prices · Not run yet", "NSE · Corporate actions · Healthy"; each with Settings linking to Market Data settings | CN: Feeds listed with status | features/integrations/built_in_feeds.feature |
| E39 | Only feeds in use | Alpha as above | Opens Integrations | No BSE row; no NSE F&O row | CN: Only feeds in use | features/integrations/built_in_feeds.feature |
| E40 | Not run yet | AMFI selected, no runs | Opens Integrations | AMFI row "Not run yet" | CN: Not run yet | features/integrations/built_in_feeds.feature |
| E41 | Market-data-only firm | Delta admin | Opens Integrations | Only the feeds section; no system cards, no connections table; POST connect refused | CN: Market-data-only firm | features/integrations/built_in_feeds.feature |
| E42 | Need-attention includes feeds | Alpha: Slack Connected, NSE prices Partial | Opens Integrations | Stats "need attention" = 1 | CN: Feeds listed with status | features/integrations/built_in_feeds.feature |
| E51 | Feature on, feed not switched on | Alpha has Market FX rates and Market prices on; Market Data settings select no feeds | Opens Integrations | Rows "FX rates · Not switched on" and "Prices · Not switched on", each with Settings | CN: Feeds listed with status | features/integrations/built_in_feeds.feature |
| E43 | Failed run hides raw error | ECB run Nov 20 failed, `error_message` contains a URL | Opens Integrations | "Failed · provider unavailable"; the URL is not on the page | CN: Feeds listed with status | features/integrations/built_in_feeds.feature |
| X18 | Other firm's runs | Beta's ECB run failed Nov 20 | Meera opens Alpha's Integrations | Only Alpha's ECB status (Healthy, Nov 19) | CN: Other firm's feed runs | features/security/integrations_access.feature |

---

## 7. Simulators (Phase 1)

Run as rake tasks (the features invoke the same `IntegrationSimulation` service the tasks call).
WebMock blocks all outbound requests in these scenarios.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H20 | Simulated Slack for an entity | Alpha (id 101), Integrations on | `integrations:simulate:connect[slack,101]` with `EXECUTE=1` | Connection "Slack · #simulated (simulated)", Connected, `settings.simulated` true, badge "Simulated" on the index and page; security event "Integration connected" with simulated yes | CN: Simulated Slack connection for an entity | features/integrations/simulators.feature |
| E44 | Dry run by default | Alpha | Same without `EXECUTE` | Prints "Dry run: would create Slack · #simulated (simulated) for Alpha Capital (101)"; no row, no event | CN: Dry run by default | features/integrations/simulators.feature |
| E45 | Simulated refusal and recovery | H20's connection | `simulate:fail[<id>,refused]`, then Meera reconnects from the banner | Needs reconnecting, one alert each to Meera and Kiran; Reconnect completes without leaving CapHive, back to Connected; no outbound request at any step | CN: Simulated refusal; CN: No network calls | features/integrations/simulators.feature |
| E46 | Every connector has a simulator | The catalogue | Checked | Every connectable registry entry has `simulator_class`, and that class makes no HTTP calls when connected and disconnected | CN: Every connector has one | features/integrations/simulators.feature |
| X19 | Unknown entity or system | — | `simulate:connect[slack,999999]`, and `simulate:connect[acme,101]` (both with `EXECUTE=1`) | Each stops with "No entity 999999" or "Unknown system acme"; nothing created | CN: Unknown entity or system | features/integrations/simulators.feature |

---

## 8. Simulators page (Phase 1)

Extra setup: Sam (super user, CapHive), Priya (support user, enabled support mapping for Alpha),
Omar (support user, no mapping for Alpha). Feature `features/integrations/simulators_page.feature`.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H21 | Create from the page | Sam; Alpha Integrations on | Opens Simulators, enters Alpha's id, Slack tab › Create simulated Slack connection | Tab lists "Slack · #simulated (simulated)" Connected; flash "Created Slack · #simulated (simulated) (connection …) for Alpha Capital (…)."; connected by Sam | CN: Staff create a simulated connection from the page | features/integrations/simulators_page.feature |
| H22 | Fail and recover | H21's connection; Meera is Alpha's admin | Sam clicks Refusal, then Recover | Needs reconnecting badge and 1 alert to Meera; after Recover: Connected | CN: Staff make it fail and recover | features/integrations/simulators_page.feature |
| H23 | Remove | H21's connection | Sam clicks Remove and confirms | Disconnected; flash "Slack · #simulated (simulated) disconnected." | CN: Staff remove it | features/integrations/simulators_page.feature |
| E47 | Only simulated rows | Alpha has a real "Slack · #fund-ops" and a simulated connection | Sam opens the Slack tab | Only the simulated one is listed; Slack's note "The Slack simulator signs in instantly…" shown | CN: Only simulated connections are listed | features/integrations/simulators_page.feature |
| E48 | Integrations off for the firm | Gamma (Integrations off) | Sam enters Gamma's id and creates one | Badge "Integrations is off for this firm"; connection created | CN: Integrations off for the firm | features/integrations/simulators_page.feature |
| E49 | Mapped support user | Priya | Enters Alpha's id, creates one | Created; connected by Priya | CN: Mapped support user | features/integrations/simulators_page.feature |
| H24 | Company admin simulates for own firm | Meera (company admin), Alpha Integrations on | Integrations › Simulators; creates a simulated Slack connection | Page fixed to Alpha (no entity id field); created, connected by Meera | CN: Company admin simulates for own firm | features/integrations/simulators_page.feature |
| X20 | Company admin targets another firm | Meera; Beta Partners exists | Posts create with Beta's entity id | Access Denied; Beta has no simulated connection | CN: Company admin targets another firm | features/integrations/simulators_page.feature |
| X25 | Employee without admin role | Raj (employee) | Opens /integration_simulators | Access Denied | CN: Employee without admin role | features/integrations/simulators_page.feature |
| X21 | Unknown connector tab | Sam | Opens /integration_simulators/tab/acme?entity_id=Alpha | 404 | CN: Unknown connector tab | features/integrations/simulators_page.feature |
| X22 | Unmapped support user | Omar | Enters Alpha's id; posts create for Alpha | "You can't simulate for Alpha Capital…"; post refused; nothing created | CN: Unmapped support user | features/integrations/simulators_page.feature |
| X23 | Real connection in a request | Alpha's real "Slack · #fund-ops" | Sam posts fail with its id | Flash "That is not a simulated Slack connection of Alpha Capital"; still connected | CN: Real connection named in a request | features/integrations/simulators_page.feature |
| X24 | Support signed in as a client | Priya signed in as Meera | Opens /integration_simulators | Page fixed to Alpha Capital (Meera's firm); no entity id field | CN: Support signed in as a client | features/integrations/simulators_page.feature |

---

## Coverage

> **Moved to `salesforce-connector`** (design build log 9): H8, H9, E13–E18, E20, E21, X8–X10 are built there as its § 1 (H1, H2, E1–E8, X1–X4, in `features/integrations/pull_passes.feature`).

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Connections and health | 6 | 13 | 2 | connections, security/integrations_access (E11, E35) |
| 2 Access and isolation | 0 | 1 | 5 | security/integrations_access, events (E12) |
| 3 Activity, passes, matched records | 3 | 9 | 4 | sync_runs, security/integrations_access (E21) |
| 4 Business events | 4 | 9 | 2 | events, security/integrations_access (X13) |
| 5 Slack messages | 5 | 6 | 4 | slack, security/integrations_access (X17) |
| 6 Built-in data feeds | 1 | 5 | 1 | built_in_feeds, security/integrations_access (X18) |
| 7 Simulators | 1 | 3 | 1 | simulators |
| 8 Simulators page | 4 | 3 | 6 | simulators_page |
| **Total** | **24** | **51** | **25** | **100 scenarios** |

Every spec scenario appears in at least one row's Spec scenario column:
- CN 49/49
- SR 13/13
- EV 12/12
- SL 14/14
