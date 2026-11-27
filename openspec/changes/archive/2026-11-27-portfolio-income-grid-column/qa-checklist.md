# Portfolio Income Column on the Holdings Table — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step (J1.3 = journey 1, step 3) · **R** = Role sweep · **C** = Cross-cutting check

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
| Environment | Staging (IN) |
| Accounts | Company admin "Asha" and plain employee "Ravi" of firm A; an LP user of firm A with access to Growth Fund I |
| Second entity | Company admin of firm B (different firm) |
| Seed data | Firm A fund **Growth Fund I** (INR, portfolios on) with holdings: Acme Robotics / Equity, Beta Foods / CCPS, Gamma Health / Equity |
| Cashflows | Acme: 12,50,000 (Actual) + 2,50,000 (Actual) + 5,00,000 tagged "Projected"; Beta: 4,20,000 (Actual); Gamma: none. Add from each holding's page › Portfolio Income tab |
| Columns | Start with firm A's holdings columns **not** customised (if they are, note the current set and use "Reset to standard columns" first) |
| Background work | None |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Add the column from the panel | Signed in as Asha; columns not customised | 1. Funds › Growth Fund I › Portfolio tab. 2. Click the columns button. 3. Add a column › **Portfolio Income**. 4. Save | Table reloads with heading "Portfolio Income"; Acme Robotics shows 15,00,000; Beta Foods 4,20,000 | | |
| ☐ | H2 | Sort highest first | H1 done | 1. Click the "Portfolio Income" heading until the ▼ arrow is active | Rows: Acme Robotics, Beta Foods, Gamma Health | | |
| ☐ | H3 | Offered in Configure Grids | Signed in as Asha | 1. Open the form type for Aggregate Portfolio Investment › Configure Grids | "Portfolio Income" is in the column list | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Holding with no Actual cashflows | H1 done | 1. Look at Gamma Health's row | Portfolio Income shows 0 | | |
| ☐ | E2 | Sort lowest first | H1 done | 1. Click the heading until the ▲ arrow is active | First row Gamma Health | | |
| ☐ | E3 | Defaults unchanged | Columns not customised (before H1, or after reset) | 1. Open the Portfolio tab | Headings are exactly today's: Portfolio Company, Instrument, Current Quantity, Net Bought Amount, Sold Amount, Fmv, Unrealized Gain, Realized Gain, Avg Cost / Share — no Portfolio Income | | |
| ☐ | E4 | Not offered twice | H1 done | 1. Open the columns panel. 2. Search "Portfolio Income" in Add a column | Not offered (already listed) | | |
| ☐ | E5 | Not on the transactions grid | Signed in as Asha | 1. Open Configure Grids for Portfolio Investment. 2. Look under "Aggregate portfolio investment" | No "Portfolio Income" entry | | |
| ☐ | E6 | Employee sees the saved column | H1 done; signed in as Ravi, who has read access to Growth Fund I | 1. Open the Portfolio tab | "Portfolio Income" column shown; Acme 15,00,000; no columns button | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Forced save on the transactions grid | Developer help needed (direct request) | 1. Ask a developer to save Portfolio Investment columns with key `aggregate_portfolio_investment.portfolio_income` directly | Refused: "aggregate_portfolio_investment.portfolio_income cannot be added"; nobody is alerted | | Covered by automated test |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Fund › Portfolio tab | Open it | Holdings table with today's columns | | |
| ☐ | J1.2 | Holdings table › columns button | Click | Columns panel lists current columns | | |
| ☐ | J1.3 | Columns panel › Add a column | Pick Portfolio Income | New row "Portfolio Income" in the list | | |
| ☐ | J1.4 | Columns panel | Drag it below FMV | Order changes | | |
| ☐ | J1.5 | Columns panel › Save | Click | Panel closes; only the table reloads; confirmation shown; column after FMV | | |
| ☐ | J1.6 | Holdings table heading | Hover "Portfolio Income" | Tooltip: "Cash received from this holding (dividends, interest…): Actual cashflows only" | | |
| ☐ | J1.7 | Upload / Download › Export visible | Click | Spreadsheet includes the Portfolio Income column | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong.

| ID | Screen / action | Company admin (firm A) | Employee (firm A) | LP of firm A | Company admin (firm B) |
|---|---|---|---|---|---|
| R1 | Open the columns panel on firm A's holdings table | ✓ expected | ✗ expected (no button) | ✗ expected | ✗ expected (cannot open firm A's fund) |
| R2 | See the saved Portfolio Income column | ✓ expected | ✓ expected | Record what is shown (same as other firm columns today) | ✗ expected |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts | N/A — the feature sends none | | |
| ☐ | C2 | Dates on changed screens | N/A — no dates added | | |
| ☐ | C3 | Narrow / mobile width | At phone width the table scrolls in place, the company name stays, the new column folds like other amount columns | | |
| ☐ | C4 | Tenant isolation | Firm B's admin cannot open firm A's holdings, even with a direct URL | | |
| ☐ | C5 | Regression on modified screens | Holdings table sorts by FMV and Realized Gain as before; per-transaction (AG) grid on the dashboard looks and totals as before | | |
| ☐ | C6 | Empty states | Fund with no holdings: table shows its usual empty message | | |
| ☐ | C7 | Direct link without the role | Ravi pasting the columns-panel URL is refused | | |
| ☐ | C8 | Support signed in as a client | N/A — no privileged action | | |
| ☐ | C9 | Maker can't approve their own change | N/A — read-only figure | | |
| ☐ | C10 | Names with HTML | A company named `<b>Test</b>` shows the tags as text in the holdings table | | |
| ☐ | C11 | Security events | N/A — no privileged action | | |
| ☐ | C12 | Looks like the rest of CapHive | Column right-aligned and formatted like FMV | | |
| ☐ | C13 | No full page reloads | Saving columns reloads only the table | | |
| ☐ | C14 | Explains itself | Heading tooltip present (J1.6) | | |
| ☐ | C15 | Speed on a large entity | Holdings table of the largest test fund, sorted by Portfolio Income, opens in under ~2 s | | |
| ☐ | C16 | Currency | For a USD fund, Portfolio Income shows in USD | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
