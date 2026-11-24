# Xero Fund Ledger Sync: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

- **H** happy · **E** edge · **X** error. Spec short name **XL** integrations/xero-ledger.
- Scenarios run against the simulated Xero (real client and provider, mock transport).

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on |
| Fund | Alpha AIF I | INR, ledger on from 1 Apr 2026 (the fund-ledger-derived shared setup); plus "Xero clearing" (liability) |
| User | Meera Shah | company admin (connects) |
| User | Ravi | company admin, approver (approves) |
| Xero | Simulated organisation | accounts 270 Interest income (OTHERINCOME), 404 Audit fees and 412 Legal fees (EXPENSE), 090 Bank (BANK), 300 Partners' capital (EQUITY), 899 CapHive clearing (CURRLIAB); 50,000 / 8,000 / 30,000 a month for 404 / 270 / 412 |

## 1. Connecting and mapping

Feature: `features/integrations/xero_ledger_connect.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H1 | Connect | Ledger on | Meera connects a simulated Xero from Ledger settings | A connection "Xero · Alpha Fund I (simulated)" owned by the fund; Mapping tab lists the 6 Xero accounts Not mapped (after the first sync) | XL: Connect | xero_ledger_connect |
| H2 | Map with directions | H1 | 404 → Audit fees From Xero, 270 → Interest income From Xero, clearing: Xero clearing / 899 | Saved; "2 From Xero, 0 To Xero" | XL: Mapping | xero_ledger_connect |
| E1 | Ledger off | Ledger off for the fund | Open Ledger settings | No Xero card; a direct connect request is refused | XL: Connect | xero_ledger_connect |
| X1 | Same account both ways | H2 | Map 090 → Audit fees To Xero | "Audit fees already receives from Xero on this connection" | XL: Mapping | xero_ledger_connect |
| X2 | Clearing mapped | H2 | Map 899 From Xero | "899 is the Xero clearing account; it can't be mapped" | XL: Mapping | xero_ledger_connect |
| X3 | Another fund's account | Beta Fund's account id | Map to it directly | Refused; mapping unchanged | XL: Mapping | security/integrations_xero_ledger |
| X4 | Support signed in | — | Connect (real) | "Connections can't be made while CapHive support is signed in as you." | XL: Connect | security/integrations_xero_ledger |

## 2. From Xero

Feature: `features/integrations/xero_ledger_inbound.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H3 | Monthly journal | H2; Xero: 404 = 50,000 and 270 = 8,000 last month | Sync runs | One journal "Xero · <Mon YYYY>" Waiting for approval: Audit fees 50,000, Interest income 8,000, Xero clearing 42,000; Meera can't approve it, Arjun can | XL: From Xero | xero_ledger_inbound |
| E2 | Waiting journal updated | H3 not approved; Xero 404 becomes 55,000 | Sync runs | The same journal now has 55,000 and clearing 47,000; no second journal | XL: Corrections | xero_ledger_inbound |
| E3 | Correction after approval | H3 approved; 404 becomes 55,000 | Sync runs | A journal "… correction 1" with Audit fees 5,000 and clearing 5,000, waiting | XL: Corrections | xero_ledger_inbound |
| E4 | Nothing changed | H3 | Sync runs again | No new journal; Activity: 0 written | XL: Corrections | xero_ledger_inbound |
| E5 | Before go-live | Months before the ledger go-live have amounts | Sync runs | No journal for them | XL: From Xero | xero_ledger_inbound |
| E6 | Unmapped account | 260 has amounts, not mapped | Sync runs | Not in any journal; Mapping shows it Not mapped with its latest amount | XL: Mapping | xero_ledger_inbound |
| X5 | Access refused | Fault refused | Sync runs | Needs reconnecting; one alert | XL: From Xero | xero_ledger_inbound |

## 3. To Xero

Feature: `features/integrations/xero_ledger_outbound.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H4 | Monthly manual journal | Capital contributions → 300 To Xero; an approved journal last month: Bank 1,00,000 / Capital contributions 1,00,000 | Sync runs | Xero has a POSTED manual journal "CapHive · <Mon YYYY>": 300 credit 1,00,000, 899 debit 1,00,000 | XL: To Xero | xero_ledger_outbound |
| E7 | Difference only | H4; another approved 20,000 in the same month | Sync runs | A second manual journal "… correction 1" for 20,000; the first is untouched | XL: To Xero | xero_ledger_outbound |
| E8 | Nothing again | H4 | Sync runs again | No new manual journal | XL: To Xero | xero_ledger_outbound |
| E9 | No echo | H3 and H4 both mapped | Sync runs twice | Inbound journals aren't posted to Xero; posted journals don't create inbound ones | XL: No echo | xero_ledger_outbound |
| E10 | Draft not sent | A submitted (not approved) journal | Sync runs | Not in the manual journal | XL: To Xero | xero_ledger_outbound |
| X6 | Period locked | Xero lock date after last month | Sync runs | The sync Failed "… Xero refused it: The document date cannot be before the period lock date."; earlier months still posted; connection Connected | XL: To Xero | xero_ledger_outbound |

## 4. Reconcile and showcase

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H5 | Reconcile | H3 approved, H4 | Open Reconcile | Each month and account shows CapHive, Xero and difference 0 | XL: Reconcile | xero_ledger_outbound |
| H6 | Showcase | Showcase prepared | Run all `fund_books_both_ways` | passed | SH: xero ledger | showcase |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Connect, map | 2 | 1 | 4 | xero_ledger_connect, security |
| 2 From Xero | 1 | 5 | 1 | xero_ledger_inbound |
| 3 To Xero | 1 | 4 | 1 | xero_ledger_outbound |
| 4 Reconcile, showcase | 2 | 0 | 0 | xero_ledger_outbound, showcase |
| **Total** | **6** | **10** | **6** | **22 scenarios** |
