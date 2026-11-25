# Salesforce Connector: Business Rules (H/E/X)

> **Audience:** Product, QA, developers. Every row becomes exactly one Cucumber scenario.
> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Specs](specs/)

---

## Contents

- [How to read this](#how-to-read-this)
- [Shared setup](#shared-setup)
- [1. Scheduled fetch (connector-neutral)](#1-scheduled-fetch-connector-neutral)
- [2. Matches and review](#2-matches-and-review)
- [3. Salesforce connector](#3-salesforce-connector)
- [4. Simulated Salesforce](#4-simulated-salesforce)
- [5. Showcase](#5-showcase)
- [Coverage](#coverage)

---

## How to read this

```mermaid
flowchart LR
    P1["Phase 1<br/>§1 Scheduled fetch"] --> P2["Phase 2<br/>§4 Simulated Salesforce<br/>§3 Salesforce connector"]
    P2 --> P3["Phase 3<br/>§2 Matches and review<br/>§5 Showcase"]
```

- **ID legend:** **H** happy path · **E** edge case · **X** error case. IDs run across the file.
- **Spec short names:** **PP** = integrations/pull-passes, **CM** = integrations/crm-matching,
  **SF** = integrations/salesforce, **SH** = integrations/showcase.
- **Test fetcher:** a stand-in pull connector defined only in Cucumber support (as in
  `integration-connections` D13). It returns scripted external records and can be told to fail.
- **Simulated Salesforce:** connector scenarios run the real client against the simulated org
  (design D10). Only sign-in and session renewal against Salesforce's real hosts are WebMock stubs.
- § 1 replaces the rows `integration-connections` deferred (its H8, H9, E13–E18, E20, E21, X8–X10).

---

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; sub-domain `alpha` |
| Entity | Beta Partners | Integrations on |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee (fund operations) |
| Fund | Alpha Growth Fund I | INR; 20 commitments, 20 investors |
| Fund | Alpha Growth Fund II | INR; empty |
| Investor | Rhea Family Trust | commitment RHEA-01: committed 5,00,00,000, called 1,25,00,000, paid 0 |
| Investor | Nadia Holdings | none yet |
| Salesforce org | alpha.my.salesforce.com (simulated) | Accounts named like the 20 investors, plus "Orion" twice; CapHive commitment object installed |
| Opportunity | Nadia — Fund II | Account Nadia Holdings, INR 2,00,00,000, close Nov 18, 2026 |
| Clock | Nov 20, 2026 10:00 IST | |

---

## 1. Scheduled fetch (connector-neutral)

Feature: `features/integrations/pull_passes.feature` unless stated. Uses the Test fetcher.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Due connection fetched | Test fetcher connection; last fetch 09:00; interval 60 min; 3 external records | Sweep at 10:01 | One pass: Completed, read 3, written 3 | PP: Due connection | pull_passes |
| H2 | Match created then reused | Fetcher returns external C-1 for Rhea | Two fetches, the second with a changed name | One match (Rhea ↔ C-1, origin external); second counts written 1 | PP: Second fetch updates instead of duplicating | pull_passes |
| E1 | Not yet due | Last fetch 09:30 | Sweep at 10:01 | No pass | PP: Not yet due | pull_passes |
| E2 | Unhealthy skipped | Three due connections: Paused, Needs reconnecting, Disconnected | Sweep | No passes | PP: Unhealthy connections are skipped | pull_passes |
| E3 | Sync now while running | A pass running since 10:00 | Meera clicks Sync now at 10:05 | Second entry Skipped "Already running"; first unaffected | PP: Sync now while a fetch is running | pull_passes |
| E4 | Abandoned fetch | A pass started 09:29 never finished | Sync now at 10:00 | New pass runs and Completes | PP: Abandoned fetch | pull_passes |
| E5 | Unchanged skipped | C-1 matched with fingerprint F | Fetch returns C-1 identical | skipped 1, written 0 | PP: Unchanged record is skipped | pull_passes |
| E6 | Ours not read back | Fetcher pushed Rhea → C-9 (origin caphive) | Fetch returns C-9 | Not imported; skipped 1 | PP: CapHive's own records are not read back | pull_passes |
| E7 | Temporary failure then success | Fetcher fails once "server error" | Pass with retries | One entry Completed, attempts 2 | PP: Temporary failure then success | pull_passes |
| E8 | Feature-off firm skipped | Gamma's flag off; its fetcher connection due | Sweep | No pass for Gamma | PP: Due connection (skip half) | pull_passes |
| E25 | Unexpected error ends the entry | Fetcher raises an error no connector expects (a bug) | Pass runs | Entry Failed "Something went wrong. CapHive has been told."; not retried; claim released; the failure clock starts, so a bug that keeps failing reaches Sync failing (design review defect 2) (found on the dev DB: a missing class left deliveries Running) | PP: Retries exhausted (unexpected half) | pull_passes |
| E26 | Abandoned entry failed by the sweep | A delivery entry Running with no progress for 3 hours (worker killed) | Sweep | Entry Failed "Something went wrong. CapHive has been told." | PP: Abandoned fetch (run half) | pull_passes |
| X1 | Retries exhausted | Fetcher fails every attempt | All retries used | Failed "Test fetcher was unavailable"; Connected; first-failure set | PP: Retries exhausted | pull_passes |
| X2 | Access refused | Fetcher raises access refused | Pass | Failed "Test fetcher refused CapHive's access"; no retry; Needs reconnecting; one alert | PP: Access refused | pull_passes |
| X3 | External id already matched | C-1 matched to Rhea | Fetch returns C-1 claiming investor Nadia | No second match; failed 1 "C-1 is already matched to another record" | PP: External id already matched to another record | pull_passes |
| X4 | Matches belong to one firm | Beta's connection has a match for C-1 | Alpha's fetch returns C-1 | Not found; Alpha makes its own | PP: Matches belong to one firm | features/security/integrations_salesforce.feature |

---

## 2. Matches and review

Feature: `features/integrations/crm_matching.feature` unless stated. Simulated Salesforce.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H3 | Suggest and confirm | 20 investors, 20 same-named Accounts | Suggest matches; Confirm | 20 suggested, none saved before Confirm; "20 investors matched" | CM: Suggestions confirmed | crm_matching |
| H4 | Pick an Account | Rhea unmatched; Account "Rhea Family Trust Pvt Ltd" | Pick Account, search "Rhea", choose it | Rhea matched to it | CM: Suggestions confirmed | crm_matching |
| E9 | Ambiguous name | Investor "Orion"; two Accounts "Orion" | Suggest | No suggestion for Orion | CM: Ambiguous name not suggested | crm_matching |
| E10 | Unmatch stops sending | Rhea matched | Unmatch; Rhea pays | Nothing sent for Rhea; Activity "1 not matched" | CM: Unmatch | crm_matching |
| E27 | Messages after in-page actions (real browser) | 20 suggestions shown | Confirm in a real browser (Turbo stream) | "20 investors matched" shown in the page's alert area; the grid shows 20 Matched (found in the UI review: stream answers didn't show messages) | CM: Suggestions confirmed | crm_matching |
| X5 | Account already matched | Account A matched to Rhea | Pick A for Nadia | "That Salesforce Account is already matched to Rhea Family Trust." | CM: Account already matched | crm_matching |
| H5 | Item appears | Nadia — Fund II won | Fetch | Review: 1 item "Nadia — Fund II · INR 2,00,00,000 · Nov 18, 2026" | CM: Item appears once | crm_matching |
| H6 | Accept as new investor | H5 | Accept: new investor (email required, as on the investor screen), Fund II, 2,00,00,000, NADIA-01 | Investor Nadia Holdings + commitment (onboarding not completed); item Accepted by Meera; Opportunity linked to the commitment; Nadia matched to its Account | CM: Accept creates investor and commitment | crm_matching |
| H7 | Accept onto an existing investor | Item for Account "Rhea Family Trust" | Accept: existing Rhea, Fund II, 1,00,00,000, RHEA-02 | Only a commitment created; Rhea matched | CM: Accept onto an existing investor | crm_matching |
| E11 | Fetched twice, listed once | H5 done | Second fetch (same stamp) | Still 1 item | CM: Item appears once | crm_matching |
| E12 | Dismissed stays dismissed | Item dismissed | Fetched again unchanged | Still Dismissed | CM: Dismiss | crm_matching |
| E13 | Dismissed returns on change | Item dismissed | Amount changed in Salesforce; fetch | Back to To review | CM: Dismiss | crm_matching |
| E14 | Changed after accept | H6 done | Amount changed to 2,50,00,000; fetch | "Changed in Salesforce since you accepted it"; commitment unchanged at 2,00,00,000 | CM: Changed after accept | crm_matching |
| X6 | Folio already used | RHEA-01 exists in Fund I | Accept onto Fund I with folio RHEA-01 | Nothing created; the commitment rule's message shown; item still pending | CM: Accept refused by the commitment's rules | crm_matching |
| X14 | Opportunity already linked | The opportunity is linked to another commitment | Accept it onto an investor | Nothing created; "This Salesforce Opportunity is already linked to another commitment."; item still pending (design review defect 3) | CM: Accept refused by the commitment's rules | crm_matching |
| X7 | Another firm's item | Beta admin | POST Accept for Alpha's item | Refused; nothing created | CM: Another firm's item | features/security/integrations_salesforce.feature |
| X8 | Non-admin | Raj (employee) | POST Accept, Dismiss, Confirm matches directly | All refused | CM: Another firm's item (role half) | features/security/integrations_salesforce.feature |

---

## 3. Salesforce connector

Feature: `features/integrations/salesforce.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H8 | Connect (real sign-in, stubbed) | Region credentials set | Meera connects; Salesforce grants token, refresh token, instance `https://alpha.my.salesforce.com` | Connected "Salesforce · alpha.my.salesforce.com"; security event integration.connected | SF: Connect | salesforce |
| H9 | Payment updates the record | Rhea matched | Rhea's remittance becomes Paid (1,25,00,000) | CapHive_Commitment__c CH-<id>: Paid 1,25,00,000, Unfunded 3,75,00,000; Activity Delivered "1 sent" | SF: Payment updates figures | salesforce |
| H10 | Call approved updates 20 | 20 matched | Call approved on Fund I | 20 records upserted in 1 request; "20 sent" | SF: Call approved updates every LP of the fund | salesforce |
| H11 | Send all figures | 20 matched, none sent | Send all figures | 20 sent; records exist with CapHive links on `alpha` | SF: Payment updates figures | salesforce |
| H12 | Won opportunity fetched | Nadia won | Sync now | Review item with name, account, amount, currency, close date, owner | SF: Won opportunity fetched | salesforce |
| H13 | Admins alerted once per fetch | 3 opportunities won | Fetch | One alert "3 won opportunities to review in Salesforce" to each admin | SF: Won opportunity fetched | salesforce |
| E15 | Unchanged not sent | H11 done | Send all figures again | 0 sent, 20 skipped | SF: Unchanged figures | salesforce |
| E16 | Unmatched counted | 19 matched | Call approved | 19 sent; "1 not matched" | SF: Unmatched investor | salesforce |
| E17 | Session expired, renewed | Access token expired | Rhea pays | 401 then renewal then success; Delivered; admin sees nothing | SF: Session expired, renewed | salesforce |
| E18 | API limit low | Org at 92% of daily calls | Sweep due | Skipped "Salesforce API limit low (8% left)" | SF: Limit low | salesforce |
| E19 | Request limit exceeded, retried | First answer 403 REQUEST_LIMIT_EXCEEDED | Rhea pays | Delivered, attempts 2 | SF: Limit low (temporary half) | salesforce |
| E20 | Not won ignored | An opportunity changes stage to Negotiation | Fetch | No item; read 0 | SF: Opportunity not won | salesforce |
| E21 | Only since the last fetch | Nadia fetched at 11:00 | Fetch at 12:00 with no changes | read 1 (the boundary record — the cursor is inclusive, D6), written 0, skipped 1; still 1 item | SF: Won opportunity fetched | salesforce |
| E22 | Two renewals at once | Two deliveries hit 401 together | Both renew | One call to the token endpoint; both delivered | SF: Session expired, renewed | salesforce |
| X9 | Renewal refused | Refresh token revoked (invalid_grant) | Rhea pays | Failed "Salesforce refused CapHive's access"; Needs reconnecting; one alert | SF: Renewal refused | salesforce |
| X10 | Object not installed | Org lacks CapHive_Commitment__c | Send all figures | Failed "Install the CapHive commitment object in Salesforce first"; still Connected; Matches tab says so | SF: Object not installed | salesforce |
| X11 | Field rejected | Field Paid__c rejected (fault) | Rhea pays | Failed "Salesforce rejected field Paid__c"; Connected | SF: Field rejected | salesforce |

---

## 4. Simulated Salesforce

Feature: `features/integrations/simulated_salesforce.feature` unless stated.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H14 | Mark Closed Won, Sync now | Simulated connection; opportunity "Zeta — Fund II" open | Console › Opportunities › Mark Closed Won; connection › Sync now | Zeta in Review; API log shows the SOQL query | SF: Mark Closed Won in the console | simulated_salesforce |
| E23 | SOQL outside the subset | — | The client sends `SELECT COUNT() FROM Account` | 400 `[{"errorCode":"MALFORMED_QUERY",…}]` | SF: A simulated Salesforce runs the real connector | simulated_salesforce |
| E24 | Paged results | 450 won opportunities | Fetch | 3 pages via `nextRecordsUrl`; 450 items | SF: Won opportunity fetched | simulated_salesforce |
| X12 | Never the network | Simulated connection | Connect, push, fetch | No request left CapHive | SF: Simulated connect and push | features/security/integrations_salesforce.feature |
| X13 | Bad token | — | Request with an unknown token | 401 `INVALID_SESSION_ID` | SF: A simulated Salesforce runs the real connector | simulated_salesforce |

---

## 5. Showcase

Feature: `features/integrations/showcase.feature`.

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H15 | LP pays → CRM updated | Showcase prepared (with simulated Salesforce) | Run all `lp_pays_to_crm` | passed: LPs matched, payment recorded, delivery run, record shows Paid | SH: LP pays → CRM updated | showcase |
| H16 | Opportunity won → draft LP | as H15 | Run all `won_opportunity_to_draft_lp` | passed: won opportunity fetched, accepted into Showcase Fund I, investor + commitment linked | SH: Opportunity won → draft LP | showcase |

---

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Scheduled fetch | 2 | 10 | 4 | pull_passes, security/integrations_salesforce (X4) |
| 2 Matches and review | 5 | 7 | 4 | crm_matching, security (X7, X8) |
| 3 Salesforce connector | 6 | 8 | 3 | salesforce |
| 4 Simulated Salesforce | 1 | 2 | 2 | simulated_salesforce, security (X12) |
| 5 Showcase | 2 | 0 | 0 | showcase |
| **Total** | **16** | **27** | **13** | **56 scenarios** |

Spec scenarios covered: PP 12/12, CM 11/11, SF 12/12, SH 2/2.
