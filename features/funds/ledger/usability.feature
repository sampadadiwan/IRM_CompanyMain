@funds
Feature: Fund ledger — usability: market terms, Setup, "What happened?" and day book periods
  The ledger names things in each market's accounting words (India: Journal vouchers, Bank, TDS payable;
  US: Journal entries, Cash, Withholding tax payable), chosen by the deployment's APP_LOCALE. With the ledger on, the
  Financial Statements tabs are Close the period · Statements · Journal vouchers · Accounts, with ⚙ Setup in the header
  (fund-ledger-simplify). Setup lists what Switch on still needs with a Fix link each (to the setup question —
  setup_wizard.feature), and Close the period walks the period close. The journal form starts from "What happened?",
  and the day book jumps to a period in one click.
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
    When I open the ledger Setup
    Then the Financial Statements tabs are "Close the period · Statements · Journal vouchers · Accounts"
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
    When I open the ledger Setup
    Then the Financial Statements tabs are "Close the period · Statements · Journal entries · Accounts"
    And the system account row "bank" is labelled "Cash"
    And the system account row "tds_payable" is labelled "Withholding tax payable"
    And the system account row "bank" shows "HDFC Current A/c 0123"

  # U3 — Edge case: on ⚙ Setup, Switch on is greyed out and the reason is listed under it, with a Fix link to the
  #      setup question that fixes it
  @rack_test
  Scenario: U3 What Switch on still needs is listed with Fix links
    Given the ledger system accounts are set
    When I open the ledger Setup
    Then the blocker list names "Approve the opening balance first" with a Fix link to wizard step "opening"

  # U8 — Happy path: "What happened? → Paid the manager" makes a Payment voucher with Management fee payable on the
  #      debit line and the Bank on the credit line; typing 4,72,000 in the first Debit copies it to the second Credit,
  #      and the form says what it does
  @javascript
  Scenario: U8 Paid the manager fills a management fee payment
    Given the ledger system accounts are set
    When I open a new journal voucher
    And I choose "fee_paid" under What happened?
    Then the voucher type is "payment"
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

  # U10 — Edge case: with the ledger on, ⚙ Setup's ledger card opens the setup answers (no Continue setup), and Close
  #       the period says no statements exist yet
  @rack_test
  Scenario: U10 Close the period before any statements
    Given the ledger system accounts are set
    And the opening balance is approved
    And the ledger is on
    When I open the ledger Setup
    Then Setup has a button to review the setup answers
    When I open the Close the period tab
    Then Close the period says "No statements since 01/04/2026 yet"
