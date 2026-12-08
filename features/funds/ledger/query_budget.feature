@funds
Feature: Fund ledger — query budget
  Each page runs a fixed number of database queries, however many records the fund has. Expensive work (valuing the
  holdings, recalculating a locked statement) never runs for a page that doesn't show it. The budgets include the
  page layout's own queries (user, entity, menus), measured on the development database (13/11/2026) plus headroom.
  Design rule: openspec/changes/fund-ledger-derived/design.md (Query budget). Amounts are in ₹ lakh.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records
    And I am logged in as Meera for the ledger

  # QB1 — "Both sides" of one uploaded entry builds only that kind of transaction: no recipes, no holding values
  #       (before: every transaction of the range plus the valuation, about 160 queries on fund 383)
  @rack_test
  Scenario: QB1 Both sides of an uploaded entry
    Then opening "Both sides of the first uploaded entry" runs at most 25 database queries

  # QB2 — An account the valuation doesn't touch never values the holdings
  @rack_test
  Scenario: QB2 Transactions page for an expense account
    Then opening "the Transactions page for Professional fees" runs at most 45 database queries

  # QB3 — The Statements list reads each locked statement's stored "Changed since locked" result: no recalculation
  #       per row, so 4 locked statements cost what 1 does (before: one full recalculation per locked row)
  @rack_test
  Scenario: QB3 Statements list with locked statements
    Given the statement set "2025-04-01" to "2025-06-30" is locked
    And the statement set "2025-07-01" to "2025-09-30" is locked
    And the statement set "2025-10-01" to "2025-12-31" is locked
    And the statement set "2026-01-01" to "2026-03-31" is locked
    Then opening "the Statements list" runs at most 35 database queries
