# Xero · fund books for statements-only funds: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

- **H** happy · **E** edge · **X** error. Spec short name **XS** integrations/xero-ledger (statements mode).
- Scenarios run against the simulated Xero (real client, provider, pass job; mock transport).
- "Last month" = the last closed month; amounts in ₹.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Golden Capital | Integrations on |
| Fund | Alpha AIF I | INR; financial statements set up (fund-ledger-derived shared setup accounts); **ledger off** |
| Rules (existing) | | Non Deal Expense · Audit Fees → Professional fees (expense); Non Deal Expense · Bank Charges → Bank and custody charges; Fees · (any) → Management fee; Interest · (any) → Interest income (income); Portfolio Allocation · (any) → Excluded |
| Rules (added) | | Capital · Contributions → Unit capital contributed (capital); Bank · HDFC → HDFC Current A/c 0123 (asset); Xero · Clearing → Xero clearing (liability, new) |
| Users | Meera (connects, company admin), Ravi (company admin) | |
| Xero | Simulated organisation | 270 Interest income (OTHERINCOME) 8,000/month; 404 Audit fees (EXPENSE) 50,000/month; 412 Legal fees (EXPENSE) 30,000/month; 090 Bank (BANK); 300 Partners' capital (EQUITY); 899 CapHive clearing (CURRLIAB) |
| Standard mapping | | 404 → From Xero → Non Deal Expense · Audit Fees; 270 → From Xero → Interest · (any name); balancing rule Xero · Clearing; Xero clearing 899 |

## 1. Connecting and mapping

Features: `features/integrations/xero_statements_connect.feature`, `features/security/integrations_xero_statements.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H1 | Connect from Statements | Ledger off | Meera opens Financial statements › Statements, Try a simulated Xero | Card says statements mode; connection "Xero · Alpha AIF I (simulated)" with books = statements; after the first sync the Mapping tab says "Statements mode" and lists 6 accounts Not mapped | XS: Connect | xero_statements_connect |
| H2 | Map to rules | H1 | Balancing rule "Xero · Clearing (Xero clearing)", Xero "899 CapHive clearing"; 404 → "From Xero → Non Deal Expense · Audit Fees (Professional fees)"; 270 → "From Xero → Interest · (any name) (Interest income)"; 300 → "To Xero → Capital · Contributions (Unit capital contributed)" | Saved: settings clearing_rule_id / 899; 404, 270 From Xero; 300 To Xero | XS: Mapping | xero_statements_connect |
| H3 | Copy another fund's mapping | Alpha AIF II (statements, rule Non Deal Expense · Audit Fees only, simulated Xero); H2 on Alpha AIF I | Copy the mapping of Alpha AIF I on Alpha AIF II's Mapping tab | "1 account copied …"; "Not copied (no matching mapping rule here): 270 Interest income"; II's 404 → its own Audit Fees rule; the copy list never offers a ledger-mode connection | XS: Mapping | xero_statements_connect |
| E1 | Neither ledger nor statements | Ledger off, no financial statements settings | Open Statements; post a connect directly | No Xero card; refused; no connection | XS: Connect | xero_statements_connect, xero_ledger_connect E1 |
| E2 | Ledger fund unchanged | Ledger on | Open Statements; connect from the Ledger tab | No card on Statements; the connection has no "books" (ledger mode) | XS: Mode | xero_statements_connect |
| X1 | Same rule both ways | 404 From Xero → Audit Fees | 090 → "To Xero → Non Deal Expense · Audit Fees (…)" | "Non Deal Expense · Audit Fees already receives from Xero on this connection"; 090 Not mapped | XS: Mapping | xero_statements_connect |
| X2 | Balancing rule mapped | Balancing rule Xero · Clearing | 404 → "From Xero → Xero · Clearing (Xero clearing)" | "That rule is the balancing rule; it can't be mapped"; 404 Not mapped | XS: Mapping | xero_statements_connect |
| X3 | Another fund's rule | Beta Fund (another firm) has a rule | PATCH 404 → in:<Beta rule id> | Refused; 404 Not mapped | XS: Mapping | security |
| X4 | Excluded rule | Portfolio Allocation · (any) is Excluded | PATCH 404 → in:<that rule> | Refused; 404 Not mapped | XS: Mapping | security |
| X5 | Another fund's balancing rule | Beta's rule | POST clearing with its id | "That isn't one of Alpha AIF I's mapping rules"; settings unchanged | XS: Mapping | security |
| X6 | Support signed in | Ledger off | Support (signed in as Meera) connects for real | "Connections can't be made while CapHive support is signed in as you." | XS: Connect | security |

## 2. From Xero

Feature: `features/integrations/xero_statements_inbound.feature`. Background: H1 + the standard mapping.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H4 | Monthly entries | Xero: 404 = 50,000, 270 = 8,000 last month | Sync runs | Last month's Xero entries, dated the month end, notes "From Xero · …": Non Deal Expense · Audit Fees = 50,000; Interest · Interest income = 8,000; Xero · Clearing = 42,000 (income 8,000 credit − expense 50,000 debit → 42,000 owed) | XS: From Xero | xero_statements_inbound |
| H5 | Statements pick them up | H4 | Calculate last month | Professional fees 50,000; Interest income 8,000; Xero clearing 42,000; Balance check passed | XS: From Xero | xero_statements_inbound |
| E3 | Corrected month | H4; Xero 404 becomes 55,000 | Sync runs | Same entry ids: Audit Fees 55,000, clearing 47,000; still 3 entries; nothing soft-deleted | XS: Corrections | xero_statements_inbound |
| E4 | Nothing changed | H4 | Sync runs again | 0 written; entries unchanged | XS: Corrections | xero_statements_inbound |
| E5 | Unmapped later | H4; 270 set to Not mapped | Sync runs | Interest entry removed; clearing 50,000 | XS: Corrections | xero_statements_inbound |
| E6 | People's entries untouched | Someone entered Non Deal Expense · Bank Charges 3,000 last month; H4; 404 becomes 55,000 | Sync runs | Their entry unchanged (not deleted, 3,000) | XS: Corrections | xero_statements_inbound |
| E7 | Flipped account | Professional fees flips its sign | Sync runs | Entry Audit Fees = −50,000; the statements show Professional fees 50,000 | XS: From Xero | xero_statements_inbound |
| X7 | Would count twice | Someone entered Non Deal Expense · Audit Fees 50,000 last month | Sync runs | Sync Failed: "Non Deal Expense · Audit Fees already has entries made in CapHive for this month, so Xero's figure would be counted twice…"; no Xero entry last month; earlier months written | XS: Never twice | xero_statements_inbound |
| X8 | Locked statements | H4; statements for last month locked; 404 becomes 55,000 | Sync runs | Failed "…statements for … are locked; unlock them to bring Xero's change in"; Audit Fees still 50,000 | XS: Never twice | xero_statements_inbound |
| X9 | Name another rule claims | Rule Interest · Interest income → Professional fees exists | Sync runs | Failed "Interest · Interest income has a rule of its own…"; no entries last month | XS: Mapping | xero_statements_inbound |
| X10 | Rule removed | Interest · (any) deleted after mapping | Sync runs | Failed "270 Interest income: its mapping rule was removed…"; Audit Fees still written | XS: Mapping | xero_statements_inbound |
| X11 | Access refused | Fault refused | Sync runs | Needs reconnecting; one alert | XS: From Xero | xero_statements_inbound |
| X13 | Running-total rule | Someone reports Non Deal Expense · Audit Fees as a running total (10,000, six months ago) | Sync runs | Failed "Non Deal Expense · Audit Fees is reported as a running total in CapHive, and Xero sends monthly movements…" (the statements read only running-total rows for a pair that has them, so Xero's movements would vanish); no entries last month | XS: Never twice | xero_statements_inbound |

## 3. To Xero

Feature: `features/integrations/xero_statements_outbound.feature`. Background: H1; 300 → To Xero → Capital · Contributions; Xero clearing 899.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H6 | Monthly manual journal | Someone entered Capital · Contributions 1,00,000 last month | Sync runs | Xero: POSTED "CapHive F<id> · <Mon YYYY> · Alpha AIF I": 300 −1,00,000 (credit, capital), 899 +1,00,000 | XS: To Xero | xero_statements_outbound |
| E8 | Difference only | H6; another 20,000 entered | Sync runs | Journal 2 "… correction 1": 300 −20,000, 899 +20,000; journal 1 untouched | XS: To Xero | xero_statements_outbound |
| E9 | Nothing again | H6 | Sync runs again | Still 1 manual journal | XS: To Xero | xero_statements_outbound |
| E10 | Running total | 090 → To Xero → Bank · HDFC; running totals 5,00,000 (end of 2 months ago), 6,50,000 (end of last month) | Sync runs | Last month's journal: 090 +1,50,000 (debit, asset), 899 −1,50,000 — the change, not the balance | XS: To Xero | xero_statements_outbound |
| E11 | No echo | Also 404 From Xero → Audit Fees; H6 | Sync runs twice | 1 manual journal; no line on 404; last month still has its 2 Xero entries | XS: No echo | xero_statements_outbound |
| X12 | Period locked in Xero | H6; Xero lock date = end of last month | Sync runs | Failed "Xero refused it: The document date cannot be before the period lock date."; 0 journals; connection Connected | XS: To Xero | xero_statements_outbound |
| H7 | Reconcile | 404 From Xero; H6; sync | Open Reconcile | "Statements mode"; "Mapping rule" column; 0 differences | XS: Reconcile | xero_statements_outbound |

## 4. Mode

Feature: `features/integrations/xero_statements_mode.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| E12 | Ledger switched on later | H1 + standard mapping; the ledger is switched on | Sync runs | Failed "Alpha AIF I's ledger is on now, and this connection brings Xero in as account entries…"; no entries; Mapping tab and Ledger card warn | XS: Mode | xero_statements_mode |
| E13 | Reconnect keeps the mode; connect again changes it | E12 | Meera reconnects; then disconnects and connects from the Ledger tab | After reconnect still statements mode (still stopped); the new connection is in ledger mode and its Mapping tab offers ledger accounts | XS: Mode | xero_statements_mode |
| E14 | Ledger connection, ledger off later | Ledger on; connected from the Ledger tab; ledger switched off | Open Statements | Card shows "Ledger mode … nothing syncs while it is off"; a sync reads no month | XS: Mode | xero_statements_mode |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Connect, map | 3 | 2 | 6 | xero_statements_connect, security/integrations_xero_statements |
| 2 From Xero | 2 | 5 | 6 | xero_statements_inbound |
| 3 To Xero, reconcile | 2 | 4 | 1 | xero_statements_outbound |
| 4 Mode | 0 | 3 | 0 | xero_statements_mode |
| **Total** | **7** | **14** | **13** | **34 scenarios** |
