Feature: Reporting account entries in portfolio reports
  The allocation run's reporting figures for the report's end date, offered per fund as
  reporting (the company's own) and reporting_fund (the fund's).
  Worked examples: openspec/changes/portfolio-report-reporting-entries/design.md#worked-examples

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Ventures;entity_type=Investment Fund"
    Given the user has role "company_admin"
    And the Inflexor quarter data
    And Company C also invested in the fund
    And the fund recorded these reporting figures:
      | for       | name            | type                 | crore |
      | Company A | Amount Invested | Portfolio Allocation | 50    |
      | Company B | Amount Invested | Portfolio Allocation | 30    |
      | Company C | Amount Invested | Portfolio Allocation | 10    |
      | Company A | Deal Expense    | Portfolio Allocation | 0.3   |
      | Company A | Deal Expense    | Portfolio Allocation | 0.1   |
      | the fund  | Management Fee  | Expense              | 2     |

  # H1 — a company figure for the end date
  # H2 — a fund figure for the end date
  # E2 — another company's figures are not shown
  # E5 — company figures add up to a fund-wide figure
  # E10 — same name, same type: added together
  Scenario: Company and fund figures for the end date
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting.amount_invested" of "50" crore
    And the report data of "Company A" shows "reporting_fund.management_fee" of "2" crore
    And the report data of "Company B" shows "reporting.amount_invested" of "30" crore
    And the report data of "Company A" shows "reporting_fund.amount_invested" of "90" crore
    And the report data of "Company A" shows "reporting.deal_expense" of "0.4" crore

  # H3 — a field in the generated report
  Scenario: A company figure in the generated report
    Given a portfolio report with the template "Reporting Figures" showing the field "inflexor_technology_discovery_fund_1_data.reporting.amount_invested.money_amount"
    When the report is run for "Company A" from "2026-07-01" to "2026-09-30" on "2026-10-02"
    Then the "Reporting Figures" report for "Company A" shows "inflexor_technology_discovery_fund_1_data.reporting.amount_invested.money_amount: ₹50,00,00,000.00"

  # E1 — each fund's own figures
  # E13 — a fund with no figures for the end date offers empty groups
  Scenario: Figures per fund
    Given a second fund "Inflexor Growth Fund" in which Company A invested 20 crore on "2026-03-01"
    And a second fund "Inflexor Opportunities Fund" in which Company A invested 5 crore on "2026-03-01"
    And the fund recorded these reporting figures:
      | for       | name            | type                 | crore | fund                 |
      | Company A | Amount Invested | Portfolio Allocation | 20    | Inflexor Growth Fund |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting.amount_invested" of "50" crore
    And the report data of "Company A" shows "reporting.amount_invested" of "20" crore in "Inflexor Growth Fund"
    And the report data of "Company A" has no reporting figures in "Inflexor Opportunities Fund"

  # E3 — figures split per investor are not company figures
  Scenario: A figure split per investor
    Given the fund recorded these reporting figures:
      | for       | name            | type                 | crore | per investor |
      | Company A | Amount Invested | Portfolio Allocation | 5     | yes          |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting.amount_invested" of "50" crore
    And the report data of "Company A" shows "reporting_fund.amount_invested" of "90" crore

  # E4 — fund figures with the same name are added together
  Scenario: Fund figures with the same name
    Given the fund recorded these reporting figures:
      | for      | name      | type    | crore |
      | the fund | Audit Fee | Expense | 1.5   |
      | the fund | Audit Fee | Expense | 0.5   |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting_fund.audit_fee" of "2" crore

  # E6 — a figure dated the day before the end date
  # E7 — a figure dated after the end date
  Scenario Outline: A figure on another date
    Given the fund recorded these reporting figures:
      | for       | name      | type                 | crore | date   |
      | Company A | Exit Cost | Portfolio Allocation | 1     | <date> |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" has no "reporting.exit_cost"

    Examples:
      | date       |
      | 2026-09-29 |
      | 2026-10-01 |

  # E8 — an accounting figure
  Scenario: An accounting figure
    Given the fund recorded these reporting figures:
      | for       | name      | type                 | crore | marked     |
      | Company A | Exit Cost | Portfolio Allocation | 1     | Accounting |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" has no "reporting.exit_cost"
    And the report data of "Company A" has no "reporting_fund.exit_cost"

  # E9 — no allocation for the end date: the field prints blank
  Scenario: A report run to a date with no allocation
    Given a portfolio report with the template "Reporting Figures" showing the field "inflexor_technology_discovery_fund_1_data.reporting.amount_invested.money_amount"
    When the report is run for "Company A" from "2026-07-01" to "2026-08-31" on "2026-10-02"
    Then the "Reporting Figures" report for "Company A" shows the field "inflexor_technology_discovery_fund_1_data.reporting.amount_invested.money_amount" blank

  # E11 — same name, different types: the type recorded last wins
  Scenario: Same name, different types
    Given the fund recorded these reporting figures:
      | for      | name       | type                 | crore |
      | the fund | Other Cost | Expense              | 1     |
      | the fund | Other Cost | Portfolio Allocation | 3     |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting_fund.other_cost" of "3" crore

  # E14 — the company report reads account entries at most twice
  Scenario: Company report read budget
    Given a second fund "Inflexor Growth Fund" in which Company A invested 20 crore on "2026-03-01"
    And the fund recorded these reporting figures:
      | for       | name            | type                 | crore | fund                 |
      | Company A | Amount Invested | Portfolio Allocation | 20    | Inflexor Growth Fund |
    When the report data of "Company A" is built for "2026-07-01" to "2026-09-30", counting account entry reads
    Then account entries were read at most 2 times

  # E16 — a name with punctuation
  Scenario: A name with punctuation
    Given the fund recorded these reporting figures:
      | for      | name             | type    | crore |
      | the fund | Fees: Q3, Setup; | Expense | 1     |
    When the company report data is built for "2026-07-01" to "2026-09-30"
    Then the report data of "Company A" shows "reporting_fund.fees_q3_setup" of "1" crore

  # H4 — a company's fund line in the consolidated report
  # H5 — the total over the selected companies; reporting_fund stays fund-wide
  # H6 — fund figures on the total
  # E12 — only one company has the figure
  Scenario: Consolidated lines and totals
    When the consolidated report data is built for "2026-07-01" to "2026-09-30"
    Then the line of "Company A" shows "reporting.amount_invested" of "50" crore
    And the line of "Company A" shows "reporting_fund.management_fee" of "2" crore
    And the line of "Company B" shows "reporting.amount_invested" of "30" crore
    And the total of "Inflexor Technology Discovery Fund 1" shows "reporting.amount_invested" of "80" crore
    And the total of "Inflexor Technology Discovery Fund 1" shows "reporting_fund.amount_invested" of "90" crore
    And the total of "Inflexor Technology Discovery Fund 1" shows "reporting_fund.management_fee" of "2" crore
    And the total of "Inflexor Technology Discovery Fund 1" shows "reporting.deal_expense" of "0.4" crore

  # H7 — a field in the generated consolidated report
  Scenario: Figures in the generated consolidated report
    Given a consolidated portfolio report with the template "Overview Figures" showing on each fund line "f.reporting.amount_invested.money_amount" and on each total "t.reporting.amount_invested.money_amount"
    When the consolidated pages are built for "Company A, Company B" from "2026-07-01" to "2026-09-30"
    Then the consolidated pages show "Company A f.reporting.amount_invested.money_amount: ₹50,00,00,000.00"
    And the consolidated pages show "Company B f.reporting.amount_invested.money_amount: ₹30,00,00,000.00"
    And the consolidated pages show "Inflexor Technology Discovery Fund 1 t.reporting.amount_invested.money_amount: ₹80,00,00,000.00"

  # E15 — the consolidated run reads account entries at most twice
  Scenario: Consolidated read budget
    Given a second fund "Inflexor Growth Fund" in which Company A invested 20 crore on "2026-03-01"
    And Company C is selected too
    When the consolidated report data is built for "2026-07-01" to "2026-09-30", counting account entry reads
    Then account entries were read at most 2 times
