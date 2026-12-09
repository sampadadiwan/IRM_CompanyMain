@financial_statements @funds
Feature: Financial statements on the fund page — Financials ▾ Statements
  The fund page's Financials dropdown holds Ratios and Statements. Statements embeds the Financial
  Statements pages themselves, with their own tabs (Statements · Accounts, + Close the period and Journal vouchers with the ledger on, and ⚙ Setup).
  Switching those tabs stays inside the pane and keeps the fund page's URL; anything else in them
  (opening a statement set, editing a rule) opens the full page, as in the fund page's other tabs.

  # FT1 — Happy path: the pane shows the Statements tab with the fund's statement sets; the fund
  # page keeps its URL and the standalone heading is not repeated
  Scenario: Statements tab embedded in the fund page
    Given Alpha Fund I is set up for financial statements
    And the fund has statement accounts:
      | name              | type    |
      | Professional fees | expense |
      | Cash              | asset   |
      | Contributions     | capital |
    And the mapping rules:
      | entry_type         | name         | account           |
      | Non Deal Expense   | Audit Fees   | Professional fees |
      | Cash               | Bank Balance | Cash              |
      | Capital Remittance | Contribution | Contributions     |
    And fund-level entries:
      | entry_type         | name         | date       | amount  |
      | Capital Remittance | Contribution | 2026-01-15 | 500,000 |
      | Cash               | Bank Balance | 2026-01-15 | 500,000 |
      | Non Deal Expense   | Audit Fees   | 2026-05-15 | 30,000  |
      | Cash               | Bank Balance | 2026-05-15 | -30,000 |
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    And I am logged in as Meera
    When I open Financials ▾ Statements on the fund page
    Then the embedded "Statements" tab is active
    And the embedded statements list shows the statement set
    And the embedded pages have no "Financial Statements ·" heading
    And I am still on the fund page
    # FT4 — leaving: opening a set is a full page, as in the fund page's other tabs
    When I open the statement set from the embedded list
    Then I am on the statement set

  # FT2 — Edge case: switching tabs inside the pane swaps only the pane and keeps the fund page's URL
  Scenario: Switching to Accounts inside the pane
    Given Alpha Fund I is set up for financial statements
    And the fund has statement accounts:
      | name              | type    |
      | Professional fees | expense |
    And I am logged in as Meera
    When I open Financials ▾ Statements on the fund page
    And I click the embedded "Accounts" tab
    Then the embedded "Accounts" tab is active
    And the embedded pages show "Profit & Loss"
    And I am still on the fund page

  # FT3 — Edge case: a fund that is not set up shows the set-up choices in the pane
  Scenario: Not set up yet
    Given Alpha Fund I is not set up for financial statements
    And I am logged in as Meera
    When I open Financials ▾ Statements on the fund page
    Then the embedded pages show "Set up by hand"
    And I am still on the fund page

  # FT5 — Access: read-only access to the fund sees the pages but cannot set them up
  Scenario: Read-only user sees the pages without Set up
    Given Alpha Fund I is not set up for financial statements
    And Priya has read-only access to the fund
    And I am logged in as Priya
    When I open Financials ▾ Statements on the fund page
    Then the embedded pages show "Ask a user with edit access"

  # FT6 — Tab bar: Ratios, Statements and (on firms with units enabled) Units are grouped under Financials
  Scenario: Financials dropdown
    Given Alpha Fund I is set up for financial statements
    And I am logged in as Meera
    When I visit the fund page
    Then the fund page's "Financials" menu lists "Ratios, Statements, Units"
