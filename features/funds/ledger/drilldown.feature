@funds
Feature: Fund ledger — drill-down, income by tax type and Excel
  Every figure a ledger statement shows can be opened to the transactions behind it; income and gains are summed by
  tax type for AIF pass-through; the Excel download carries both.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2 (H18, H19, E40–E44)
  Amounts are in ₹ lakh; the screen shows rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records

  # H18 — Happy path: a read-only user opens the Bank figure and sees every transaction behind it, totalling it
  @javascript
  Scenario: H18 Bank drill-down
    Given an account entry "Non Deal Expense" "Bank Charges" of "0.05" on "2026-06-30"
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    And Priya has read-only access to Alpha AIF I
    When I open the statement set as Priya
    And I click the "HDFC Current A/c 0123" figure for the balance column
    Then the drill-down popup totals "₹30,23,000.00" with 8 lines

  # H19 — Happy path: a realised gain tagged LTCG appears under LTCG
  Scenario: H19 Income by tax type
    Given "Realised gain on investments" has tax type "ltcg"
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    Then the tax summary shows "LTCG" of "20" for the period

  # E40 — Edge case: a figure made of many entries pages them; the total is still the figure
  Scenario: E40 Drill-down paging
    Given 450 interest entries of "0.01" each in Q1 FY27
    When I open the drill-down of "Interest income" for the balance column, page 1
    Then the drill-down shows 200 lines of 450, 3 pages
    And the drill-down total is "4.5"

  # E41 — Edge case: the year-to-date column's legs start at the financial year start
  Scenario: E41 YTD drill-down
    When I open the drill-down of "Professional fees" for the ytd column, page 1
    Then every drill-down line is dated on or after "2026-04-01"
    And the drill-down total is "2"

  # E42 — Edge case: an income account without a tax type is "Not tagged"
  Scenario: E42 Untagged income
    Given "Realised gain on investments" has tax type "ltcg"
    And "Change in unrealised gain" has tax type "unrealised"
    And an account entry "Interest" "Bank Interest" of "1.20" on "2026-06-30"
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    Then the tax summary shows "Not tagged" of "1.2" for the period

  # E43 — Edge case: a tax type is only for income and gain accounts
  Scenario: E43 Tax type on an expense is refused
    Given "Professional fees" has tax type "ltcg"
    Then the tax type is refused with "Tax type is only for income and gain accounts"

  # E44 — Edge case: the Excel download carries the Trial balance (H36), Ledger and Income by tax type sheets
  Scenario: E44 Excel sheets
    Given a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    Then the Excel download has the sheets "Balance Sheet | Profit & Loss | Statement of Changes in Partner | Checks | Trial balance | Ledger | Income by tax type"

  # E54 — Edge case: an entry dated on the go-live eve isn't in the figure, so it isn't in the drill-down either
  Scenario: E54 Go-live-eve entry left out of the drill-down
    Given an account entry "Interest" "Bank Interest" of "1" on "2026-03-31"
    When I open the drill-down of "Interest income" for the balance column, page 1
    Then the drill-down shows 0 lines of 0, 1 pages

  # E59 — Edge case: a one-account drill-down reads only what feeds that account. Drawdown receivable is fed by the
  #       drawdown recipe alone (no mapping rule, no settles-against mirror), so its popup runs no account_entries
  #       query; Interest income reads only the Interest entries. The Excel sheet's shared, unfiltered queries give
  #       every account the same legs.
  Scenario: E59 Drill-down queries are narrowed to the account
    Given an account entry "Interest" "Bank Interest" of "1.20" on "2026-06-30"
    And an account entry "Non Deal Expense" "Bank Charges" of "0.05" on "2026-06-30"
    When I open the drill-down of "Drawdown receivable" for the balance column, counting the account_entries queries
    Then the drill-down ran 0 account_entries queries
    When I open the drill-down of "Interest income" for the balance column, counting the account_entries queries
    Then the drill-down ran 1 account_entries queries
    And each of them reads only entry type "Interest"
    And every account's Excel legs match its drill-down for the balance column
