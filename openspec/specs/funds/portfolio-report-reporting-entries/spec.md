# funds/portfolio-report-reporting-entries Specification

## Purpose

Lets per-company and consolidated portfolio report templates print the reporting figures a fund's
allocation run produced for the report's end date — each portfolio company's own figures and the
fund's figures — per fund, without copying them by hand.

## Requirements

### Requirement: Company figures in each fund's data
For each fund in a per-company portfolio report's fund data, the system SHALL offer `reporting`:
one field per reporting figure of that portfolio company in that fund whose reporting date is the
report's end date. A company figure is a fund-level reporting figure (not split per investor)
recorded for that portfolio company. Each field SHALL give the figure's name, type and amount in
the fund's currency.

#### Scenario: A company figure for the end date
- **WHEN** the allocation run recorded Amount Invested of 50 crore for Company A in the fund on
  30 Sep 2026, and Company A's report is generated for 1 Jul 2026 to 30 Sep 2026
- **THEN** the fund's data in Company A's report offers `reporting.amount_invested` with an amount
  of 50 crore

#### Scenario: Each fund's own figures
- **WHEN** Company A has Amount Invested of 50 crore in one fund and 20 crore in a second fund on
  the end date
- **THEN** each fund's data shows its own amount: 50 crore under the first fund, 20 crore under the
  second

#### Scenario: Another company's figures are not shown
- **WHEN** the fund also recorded Amount Invested of 30 crore for Company B on the end date
- **THEN** Company A's `reporting.amount_invested` stays 50 crore

#### Scenario: Figures split per investor are not company figures
- **WHEN** the allocation run also recorded Company A's Amount Invested split per investor
- **THEN** those per-investor figures are not part of `reporting` or `reporting_fund`

### Requirement: Fund figures in each fund's data
For each fund in a per-company portfolio report's fund data, the system SHALL offer
`reporting_fund`: one field per name of the fund-level reporting figures (not split per investor)
of that fund whose reporting date is the report's end date, including figures recorded for
portfolio companies, figures with the same name and type added together — the same figures a KYC
document's fund figures show for that fund.

#### Scenario: A fund figure for the end date
- **WHEN** the fund recorded Management Fee of 2 crore on 30 Sep 2026
- **THEN** the fund's data offers `reporting_fund.management_fee` with an amount of 2 crore

#### Scenario: Fund figures with the same name are added together
- **WHEN** the fund recorded two Audit Fee figures of 1.5 crore and 0.5 crore on the end date
- **THEN** `reporting_fund.audit_fee` is 2 crore

#### Scenario: Company figures add up to a fund-wide figure
- **WHEN** the fund recorded Amount Invested of 50 crore for Company A, 30 crore for Company B and
  10 crore for Company C on the end date
- **THEN** `reporting_fund.amount_invested` is 90 crore in Company A's report

### Requirement: Only reporting figures dated the report's end date
The system SHALL use only figures marked for reporting whose reporting date equals the report's
end date. Figures dated before or after it, and figures marked for accounting, SHALL NOT be used.

#### Scenario: A figure dated the day before the end date
- **WHEN** the only Amount Invested figure for Company A is dated 29 Sep 2026 and the report ends
  30 Sep 2026
- **THEN** `reporting` has no Amount Invested field

#### Scenario: A figure dated after the end date
- **WHEN** Company A's Amount Invested figure is dated 1 Oct 2026 and the report ends 30 Sep 2026
- **THEN** `reporting` has no Amount Invested field

#### Scenario: An accounting figure
- **WHEN** a figure for Company A on the end date is marked for accounting
- **THEN** it is not part of `reporting` or `reporting_fund`

### Requirement: Field names and missing figures
Each figure's field name SHALL be its name in lower case with words joined by underscores and the
characters `:`, `,` and `;` removed, as KYC documents name their reporting fields ("Amount
Invested" → `amount_invested`). A field the fund's data does not have SHALL print blank, and the
report SHALL still be produced. `reporting` and `reporting_fund` SHALL be present for every fund in
the fund data, even when the fund has no figure for the end date.

#### Scenario: A field in the generated report
- **WHEN** Company A's report template contains a field for the fund's
  `reporting.amount_invested.amount`
- **THEN** the generated report shows 50 crore at that field

#### Scenario: A name with punctuation
- **WHEN** the fund recorded a figure named "Fees: Q3, Setup;" on the end date
- **THEN** it is offered as `reporting_fund.fees_q3_setup`

#### Scenario: No allocation for the end date
- **WHEN** the template contains a field for a figure that was not recorded for the end date
- **THEN** that field prints blank and the report is produced

### Requirement: Two figures sharing one field
Company figures with the same name and type for the same company, fund and date SHALL be added
together. When figures of different types share one field name, the field SHALL show the one
recorded last, and the other SHALL NOT be shown.

#### Scenario: Same name, same type
- **WHEN** Company A has two Deal Expense figures of 0.3 crore and 0.1 crore in the fund on the end
  date
- **THEN** `reporting.deal_expense` is 0.4 crore

#### Scenario: Same name, different types
- **WHEN** the fund recorded Other Cost as an Expense of 1 crore and, later, as a Portfolio
  Allocation of 3 crore, on the end date
- **THEN** `reporting_fund.other_cost` is 3 crore

### Requirement: Figures in the consolidated report's fund lines
In a consolidated portfolio report, each fund line of each selected company SHALL offer the same
`reporting` and `reporting_fund` fields as that fund's data in the company's own report.

#### Scenario: A company's fund line
- **WHEN** a consolidated report is generated for Company A and Company B, 1 Jul 2026 to 30 Sep 2026
- **THEN** Company A's fund line offers `reporting.amount_invested` of 50 crore and
  `reporting_fund.management_fee` of 2 crore, and Company B's offers `reporting.amount_invested` of
  30 crore

#### Scenario: A field in the generated consolidated report
- **WHEN** the consolidated template contains, inside the companies' fund lines, a field for
  `reporting.amount_invested.amount`
- **THEN** the generated document shows 50 crore on Company A's line and 30 crore on Company B's

### Requirement: Figures in the consolidated report's fund totals
Each fund total of a consolidated portfolio report SHALL offer `reporting`, where each field is the
sum of that field over the selected companies' lines in that fund, and `reporting_fund`, the
fund's figures as on the companies' lines. A company that has no such figure SHALL count as zero;
a field that no selected company has SHALL NOT be offered.

#### Scenario: Total over the selected companies
- **WHEN** a consolidated report is generated for Company A (Amount Invested 50 crore) and Company
  B (30 crore), and Company C (10 crore) is not selected
- **THEN** the fund total offers `reporting.amount_invested` of 80 crore and
  `reporting_fund.amount_invested` of 90 crore

#### Scenario: Only one company has the figure
- **WHEN** only Company A has a Deal Expense figure in the fund on the end date
- **THEN** the fund total's `reporting.deal_expense` equals Company A's

#### Scenario: Fund figures on the total
- **WHEN** the fund recorded Management Fee of 2 crore on the end date
- **THEN** the fund total offers `reporting_fund.management_fee` of 2 crore
