Feature: Fund ledger — usability: market terms, the Overview, quick fill and day book periods
  The ledger names things in each market's accounting words (India: Day book, Journal vouchers, Bank, TDS payable;
  US: Journal report, Journal entries, Cash, Withholding tax payable), chosen by the deployment's APP_LOCALE. The
  ledger's pages share one sub-nav (Overview · Day book · Journal vouchers · Settings). The Overview lists what Switch
  on still needs with a Fix link each, sets every missing system account or many offset accounts in one go, and walks
  the period close. The journal form fills common payments, and the day book jumps to a period in one click.
  Guide: docs/user_guides/fund_ledger_user_guide.md (Terms in India and the US; The Overview and closing a period).
  Amounts are in ₹ lakh unless a step says rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And I am logged in as Meera for the ledger

  # U1 — Happy path: on the India site (APP_LOCALE "en") the ledger's pages and accounts carry India's words
  @rack_test
  Scenario: U1 India site names the ledger pages
    Given the ledger system accounts are set
    And the opening balance is approved
    And the ledger is on
    When I open the Ledger tab
    Then the ledger sub-nav shows "Overview, Day book, Journal vouchers, Settings"
    And the system account row "bank" is labelled "Bank"
    And the system account row "tds_payable" is labelled "TDS payable"

  # U2 — Edge case: on the US site (APP_LOCALE "en-US") the same pages use US words; the fund's own account names
  #      (HDFC Current A/c 0123) don't change
  @rack_test @us_terms
  Scenario: U2 US site uses US words
    Given the ledger system accounts are set
    And the opening balance is approved
    And the ledger is on
    And the site uses US terms
    When I open the Ledger tab
    Then the ledger sub-nav shows "Overview, Journal report, Journal entries, Settings"
    And the system account row "bank" is labelled "Cash"
    And the system account row "tds_payable" is labelled "Withholding tax payable"
    And the system account row "bank" shows "HDFC Current A/c 0123"

  # U3 — Edge case: Switch on is greyed out and the reason is listed under it, with a Fix link to the step that fixes it
  @rack_test
  Scenario: U3 What Switch on still needs is listed with Fix links
    Given the ledger system accounts are set
    When I open the Ledger tab
    Then the blocker list names "Approve the opening balance first" with a Fix link to "#fl_setup_opening"

  # U4 — Happy path: Create all sets every missing system account — the fund's own "Drawdown receivable" (asset) is
  #      used as it is; Bank, Contributions and Distributions don't exist yet and are created
  @rack_test
  Scenario: U4 Create all uses same-named accounts and creates the rest
    When I open the Ledger tab
    And I click Create all system accounts
    Then the "drawdown_receivable" system account is the existing account "Drawdown receivable"
    And the "bank" system account is a new "asset" account "Bank"
    And the "contributions" system account is a new "capital" account "Contributions"
    And I see "used your existing Drawdown receivable as system accounts"

  # U5 — Happy path: two expense accounts without an offset account get the Bank in one click (All to <bank>)
  @rack_test
  Scenario: U5 Offset accounts for several accounts at once
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    And the account "Legal fees" of type "expense" has no settles-against rule
    When I open the Ledger tab
    And I click "All to HDFC Current A/c 0123" in the offset accounts popup
    Then "Directors' fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And "Legal fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"

  # U6 — Edge case: one row picks a payable, the other is left at "—" and stays without an offset account
  @rack_test
  Scenario: U6 A row left blank is left as it is
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    And the account "Legal fees" of type "expense" has no settles-against rule
    When I open the Ledger tab
    And I choose "Payables" as the offset account of "Directors' fees" and save
    Then "Directors' fees" of "Alpha AIF I" settles against "Payables"
    And "Legal fees" of "Alpha AIF I" has no offset account

  # U7 — Edge case: the opening balance is dated the day before the ledger start date, so its button waits for that date
  @rack_test
  Scenario: U7 Enter opening balance waits for the ledger start date
    Given the ledger start date is not set
    When I open the Ledger tab
    Then Enter opening balance is greyed out

  # U8 — Happy path: Quick fill "Management fee paid" puts Management fee payable on the debit line and the Bank on the
  #      credit line; typing 4,72,000 in the first Debit copies it to the second Credit, and the form says what it does
  @javascript
  Scenario: U8 Quick fill a management fee payment
    Given the ledger system accounts are set
    When I open a new journal voucher
    And I click Quick fill "Management fee paid"
    And I type "472000" in the first line's Debit
    Then the second line's Credit is "472000"
    And the description is "Management fee paid to the manager"
    And the effect line names "Management fee payable goes down" and "HDFC Current A/c 0123 goes down"
    And the balance line says "Balanced"

  # U9 — Happy path: the day book's "This financial year" sets From to the fund's April year start and To to today
  @rack_test
  Scenario: U9 Day book period in one click
    Given Alpha AIF I has its Q1 FY27 records
    And the ledger is on
    When I open the Transactions page with no filters
    And I click the Day book period "This financial year"
    Then the Day book shows from the financial year start to today

  # U10 — Edge case: with the ledger on and setup done, Setup stays open and This period says no statements exist yet
  @rack_test
  Scenario: U10 This period card before any statements
    Given the ledger system accounts are set
    And the opening balance is approved
    And the ledger is on
    When I open the Ledger tab
    Then the setup card is open
    And the period card says "No statements since 01/04/2026 yet"
