# Plaid fund bank feed — Manual QA Checklist

## Contents

- [Test Setup](#test-setup) · [Happy Path](#happy-path) · [Edge Cases](#edge-cases) · [Error Cases](#error-cases) ·
  [UI Journeys](#ui-journeys) · [Role Sweep](#role-sweep) · [Cross-cutting Checks](#cross-cutting-checks) · [Sign-off](#sign-off)

ID legend: **H** happy · **E** edge · **X** error · **S** security · **J** journey step · **R** role sweep · **C** cross-cutting.
IDs H/E/X/S match [business-rules.md](business-rules.md) and the Cucumber scenarios.

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in (simulated Plaid only — no real bank) |
| Accounts | Dana Ortiz (company admin, Orbit Capital); Sam Lee (fund user); Trust contact (investor); Kai (admin, Nova Partners) |
| Second entity | Nova Partners with Nova Fund (USD) |
| Seed data | Alpha Growth Fund I (USD), Call #3 approved 01/12/2026 with Smith Family Trust $250,000 (KYC account 4417889210), Rivera $500,000, Lee $100,000; Remittance Reconciliation agent tolerance 0, auto-apply Yes, report to a mailbox you read |
| Background work | Click **Sync now** on the Bank feed card; add simulated bank transactions on Integrations › Simulators › the Plaid connection |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Connect the bank | Plaid on for Orbit | 1. Dana › Call #3 › Reconciliation 2. Try a simulated bank 3. Tick ****4521 4. Approve | "Connected to Chase · ****4521"; Activity shows a pass | | |
| ☐ | H2 | Sync now | H1 | 1. Sync now | "Reading Chase now"; a Completed Activity row | | |
| ☐ | H3 | Reconnect | Connection marked Needs reconnecting (Simulators › Fail › refused) | 1. Reconnect 2. Approve | Connected | | |
| ☐ | H4 | Deposit kept | H1; add simulated Trust wire | 1. Sync now 2. Open connection › Activity | Read 1 · Written 1 | | |
| ☐ | H5 | Bank needs sign-in | H1 | 1. Simulators › fault Refused 2. Sync now | Needs reconnecting; Dana gets "…needs to be reconnected" email | | |
| ☐ | H6 | Plaid message | developer posts a signed simulated message | — | Deposit appears without Sync now | | Developer step |
| ☐ | H7 | Disconnect | H4 | 1. Open connection › Disconnect › confirm | Disconnected; Call #3 results unchanged | | |
| ☐ | H8 | Exact wire recorded | H1, Trust wire | 1. Sync now 2. Reload Reconciliation | Trust "Matched", payment $250,000 03/12/2026; "Source: Bank feed · Chase ****4521" | | |
| ☐ | H9 | Auto-apply off | agent auto-apply No | 1. Sync now 2. Confirm | Payment only after Confirm | | |
| ☐ | H10 | Run from the feed | H4 | 1. Actions › Run Reconciliation 2. Use the bank feed 3. Run | Results with no upload | | |
| ☐ | H11 | Two open calls | Call #4 open, Trust owes on both | 1. Sync now | Recorded on Call #3; Call #4 shows recorded on Call #3 | | |
| ☐ | H12 | Upload still works | H1 | 1. Run Reconciliation › Upload a statement › xlsx | "Source: Uploaded statement" | | |
| ☐ | H13 | Report email | H8 | — | Report email to the agent's address, dates `Dec 03, 2026` | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | INR fund | Rupee Fund call | open tab | "Bank feeds need a USD fund on the US site" | | |
| ☐ | E2 | Plaid off | Plaid not enabled | open tab | "Plaid · bank feed isn't enabled for your firm…" | | |
| ☐ | E3 | No credentials (IN) | staging_in | Integrations | Plaid "Coming soon"; tab offers only "Try a simulated bank" | | |
| ☐ | E4 | Same account again | H1 | connect ****4521 again | "Chase ****4521 is already connected to Alpha Growth Fund I" | | |
| ☐ | E5 | Cancel | — | Connect › Cancel | "Connection cancelled" | | |
| ☐ | E6 | Two accounts | — | tick both › Approve | "Chase · ****4521, ****7788" | | |
| ☐ | E7 | Reconnect while healthy | Connected | (developer) direct request | refused | | |
| ☐ | E8 | Webhook address | H1 | Simulators › API calls | webhook = app URL /integrations/plaid/webhook; user id `u<n>` | | |
| ☐ | E9–E16 | Pending / out / currency / account / duplicate / mutation / interrupted | per business-rules | add simulated transactions › Sync now | as business-rules E9–E16 | | |
| ☐ | E17–E19 | Message burst / unknown / paused | developer | — | as business-rules | | |
| ☐ | E20 | Consent ending | simulated consent in 5 days | Sync now twice | "Reconnect before …"; one email | | |
| ☐ | E21–E22 | Withdrawn | per business-rules | Sync now | row gone / "Chase withdrew a deposit already recorded as payment #… — check it" | | |
| ☐ | E23–E25 | Disconnect while down / switched off / revoked | per business-rules | — | as business-rules | | |
| ☐ | E26–E40 | Matching edges | per business-rules | — | as business-rules (exact messages: "Set up the Remittance Reconciliation agent to match deposits", "may already be recorded from an uploaded statement (payment #…)", "may already be recorded from the bank feed (payment #…)", "Bank feed stopped — reconnect first") | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Fund user | Sam | open tab | no Connect button | | |
| ☐ | X2 | Support as Dana | support session | Connect bank | "Bank connections can't be made while CapHive support is signed in as you" | | |
| ☐ | X3 | Investor | Trust contact | open call | no Bank feed card | | |
| ☐ | X4 | Exchange refused | fault on exchange | Approve | "Plaid couldn't finish connecting. Try again." | | |
| ☐ | X5 | Token hidden | H1 | view source of connection page | no access token | | |
| ☐ | X6–X8 | Forged messages | developer | — | 401 | | |
| ☐ | X9–X10 | Plaid down / rejects | faults | Sync now | retried / Failed, still Connected | | |
| ☐ | X11 | Shortfall | Rivera ORG wire $499,975 | Sync now | not recorded automatically | | |
| ☐ | X12 | Feed without connection | developer direct run | — | "This fund has no bank feed" | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Call #3 › Reconciliation | open | ① Bank feed card with ⓘ | | |
| ☐ | J1.2 | card | hover ⓘ | "Reads posted deposits only…" | | |
| ☐ | J1.3 | card | Connect | simulated Plaid page | | |
| ☐ | J1.4 | card | after Approve | ② status + last read | | |
| ☐ | J1.5 | card | Sync now | ③ flash, reload | | |
| ☐ | J1.6 | card | Open connection | ④ connection page | | |
| ☐ | J1.7 | results | read | ⑤ Source line | | |
| ☐ | J1.8 | results | read | ⑥ Recorded | | |

## Role Sweep

| ID | Screen / action | Company admin | Fund user | Investor | Other-entity admin |
|---|---|---|---|---|---|
| R1 | See Bank feed card | full | status only | none | none (404 on call) |
| R2 | Connect / Reconnect / Disconnect | ✓ | ✗ | ✗ | ✗ |
| R3 | Run Reconciliation › Use the bank feed | ✓ (if can run) | ✓ (if can run) | ✗ | ✗ |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails (needs reconnect, consent, withdrawn, report) | dated `Dec 17, 2026` style | | |
| ☐ | C2 | Dates on card and source line | `03/12/2026` (en) | | |
| ☐ | C3 | Narrow width | card buttons wrap | | |
| ☐ | C4 | Tenant isolation | Kai sees none of Alpha's feed | | |
| ☐ | C5 | Regression | Upload reconciliation as before | | |
| ☐ | C6 | Empty states | card "Not connected…" text | | |
| ☐ | C7 | Looks like CapHive | card like Xero fund books card | | |
| ☐ | C8 | Direct link without role | refused | | |
| ☐ | C9 | Support as client | connect refused; security event shows support | | |
| ☐ | C10 | Maker/approver | N/A — no new money approval; auto-apply unchanged | | |
| ☐ | C11 | HTML in names | narration `<b>X</b>` shows as text | | |
| ☐ | C12 | Security events | integration.connected / reconnected / disconnected listed | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
