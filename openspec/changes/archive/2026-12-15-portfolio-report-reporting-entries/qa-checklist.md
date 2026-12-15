# Reporting Account Entries in Portfolio Reports — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E), so a failure maps
> straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging (India) |
| Accounts | A user who can already generate portfolio reports (Portfolio Reports › "Bulk Generate (Legacy)") |
| Second entity | A user in a different entity, for C4 |
| Fund | One INR fund with three portfolio companies (A, B, C), each with an investment dated before 30 Sep 2026; a second fund in which only A has invested |
| Figures | Fund › Account Entries › import (or ask a developer to create), all dated **30 Sep 2026** and marked **Reporting**, with no investor/commitment: Amount Invested for A 50 Cr, B 30 Cr, C 10 Cr (parent = the company); Deal Expense for A 0.3 Cr and 0.1 Cr; fund-level Management Fee 2 Cr; fund-level Audit Fee 1.5 Cr and 0.5 Cr; Amount Invested for A in the second fund 20 Cr. Alternatively run the fund's allocation for 30 Sep 2026 and use the figures it produces |
| Template field text | Ask a developer for the exact field text (e.g. `=<fund>_data.reporting.amount_invested.money_amount`, where `<fund>` is the fund's name in lower case with underscores). Add it to a **copy** of the report's Word template (Alt+F9 shows field codes) and upload the copy. Don't edit the production template |
| Background work | "Generate Report" queues the run; wait for the run's summary notification, then open the company's Documents › Portfolio Reports |
| Report period | 1 Jul 2026 – 30 Sep 2026, unless a row says otherwise |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | The company's own figure | Template copy has `=<fund>_data.reporting.amount_invested.money_amount` | 1. Portfolio Reports › "Bulk Generate (Legacy)" 2. Select A, Preview, pick the report and the copy, enter the period 3. "Generate Report" 4. Open A's report | "₹50,00,00,000.00" | | |
| ☐ | H2 | The fund's figure | Copy has `=<fund>_data.reporting_fund.management_fee.money_amount` | As H1 | "₹2,00,00,000.00" | | |
| ☐ | H3 | The field prints in the generated document | Same as H1 | As H1 | The amount appears exactly where the field was placed; the rest of the report is unchanged | | |
| ☐ | H4 | Consolidated: each company's line | Consolidated template copy with `=f.reporting.amount_invested.money_amount` and `=f.reporting_fund.management_fee.money_amount` inside the companies' fund rows | 1. Generate with the consolidated (cover/summary) report included, for A and B | A's row: "₹50,00,00,000.00" and "₹2,00,00,000.00"; B's row: "₹30,00,00,000.00" | | |
| ☐ | H5 | Consolidated: fund total over the selected companies | Consolidated copy with `=t.reporting.amount_invested.money_amount` and `=t.reporting_fund.amount_invested.money_amount` inside the fund totals | As H4 | "₹80,00,00,000.00" (A + B) and "₹90,00,00,000.00" (A + B + C) | | |
| ☐ | H6 | Consolidated: fund figure on the total | Consolidated copy with `=t.reporting_fund.management_fee.money_amount` in the fund totals | As H4 | "₹2,00,00,000.00" | | |
| ☐ | H7 | Consolidated document shows the lines' fields | Same copy as H4 | As H4, open the combined document | Each company's row shows its own amount (A 50 Cr, B 30 Cr) | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Two funds | Copy has the H1 field for both funds | As H1 | 50 Cr under the first fund, 20 Cr under the second | | |
| ☐ | E2 | Another company's figure not shown | H1 copy | As H1 | A's report shows 50 Cr, not B's 30 Cr | | |
| ☐ | E3 | Per-investor split not counted | Add a 5 Cr Amount Invested for A **with** an investor/commitment, 30 Sep | As H1, with the H1 and `reporting_fund.amount_invested` fields | 50 Cr and 90 Cr — the 5 Cr is not added | | |
| ☐ | E4 | Fund figures with one name are added | Copy has `=<fund>_data.reporting_fund.audit_fee.money_amount` | As H1 | "₹2,00,00,000.00" (1.5 Cr + 0.5 Cr) | | |
| ☐ | E5 | Fund-wide figure | Copy has `=<fund>_data.reporting_fund.amount_invested.money_amount` | As H1 | "₹90,00,00,000.00" | | |
| ☐ | E6 | A figure dated the day before | Add Exit Cost 1 Cr for A dated **29 Sep**; copy has the `exit_cost` field | As H1 (to 30 Sep) | Field blank | | |
| ☐ | E7 | A figure dated the day after | Exit Cost 1 Cr for A dated **1 Oct** instead | As H1 | Field blank | | |
| ☐ | E8 | An accounting figure | Exit Cost 1 Cr for A dated 30 Sep, marked **Accounting** | As H1 | Field blank in both `reporting` and `reporting_fund` | | |
| ☐ | E9 | No figures for the end date | H1 copy | As H1, but end date **31 Aug 2026** | Field blank; the report is still produced | | |
| ☐ | E10 | Company figures with one name are added | Copy has `reporting.deal_expense` | As H1 | "₹40,00,000.00" (0.3 + 0.1 Cr) | | |
| ☐ | E11 | Same name, different types | Add fund-level Other Cost as Expense 1 Cr, **then** as Portfolio Allocation 3 Cr, 30 Sep; copy has `reporting_fund.other_cost` | As H1 | "₹3,00,00,000.00" (the one added last) | | |
| ☐ | E12 | Only one company has the figure | Consolidated copy has `t.reporting.deal_expense` | As H4 | "₹40,00,000.00" (A's only) | | |
| ☐ | E13 | A fund with no figures | Delete the second fund's figure; copy has the H1 field for the second fund | As H1 | Blank under the second fund; report produced | | |
| ☐ | E14 | Speed: company report | Ask a developer | Automated read-count check; manually: A's report takes about as long as before the release | No visible slowdown | | |
| ☐ | E15 | Speed: consolidated report | Ask a developer | Automated read-count check; manually: the consolidated run for A, B, C takes about as long as before | No visible slowdown | | |
| ☐ | E16 | A name with punctuation | Add fund figure "Fees: Q3, Setup;" 1 Cr, 30 Sep; copy has `reporting_fund.fees_q3_setup` | As H1 | "₹1,00,00,000.00" | | |

## Error Cases

N/A — design.md has no error cases: missing figures print blank (E6–E9, E13); a failed read fails the
report the same way any report failure does today (see C1).

---

## UI Journeys

N/A — no screen changes; the only interface is the Word template's field text (Test Setup).

---

## Role Sweep

No new screen or action. Confirm as a regression:

| ID | Screen / action | User who could generate portfolio reports before | User who could not | Other-entity user |
|---|---|---|---|---|
| R1 | Portfolio Reports › "Bulk Generate (Legacy)" › "Generate Report" | ✓ works as before | ✗ refused as before | ✗ refused |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | The run's existing summary notification arrives as before; no new email | | |
| ☐ | C2 | Dates on changed screens | N/A — no screen changes | | |
| ☐ | C3 | Narrow / mobile width | N/A — no screen changes | | |
| ☐ | C4 | Tenant isolation | The other entity's user cannot generate or open these reports, even with a direct link; the reports show only this entity's figures | | |
| ☐ | C5 | Regression | With the **unmodified** templates, the company report and the consolidated pages are unchanged | | |
| ☐ | C6 | Empty states | N/A — no lists or panels | | |
| ☐ | C8 | Direct link without the role | N/A — no new screen or action | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action | | |
| ☐ | C10 | Maker can't approve own change | N/A — nothing approved | | |
| ☐ | C11 | Names with HTML | With a fund figure named `<b>Fee</b>` dated 30 Sep, the H1 report still generates and nothing in it renders as HTML | | |
| ☐ | C12 | Security events | N/A — no privileged action | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| Shrikant (reported to the agent) | `4a8afba552` (branch `date-as-any-date-field`, staging release 20261215115243) | Staging | 2026-12-15 | Validated on staging; individual checklist rows were not recorded | None reported |
