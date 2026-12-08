@integrations
Feature: Xero · fund books for statements-only funds — To Xero, no echo, reconcile
  Each closed month's total of every To Xero mapping rule, as the statements compute it, is posted as one Xero
  manual journal against the Xero clearing account; later only the difference. Xero's own figures never go back.
  Worked examples: openspec/changes/xero-statements-funds/business-rules.md § 3

  Background:
    Given Alpha AIF I is set up for the ledger
    And the entity has integrations switched on
    And the statements rules for Xero are set up
    And I am logged in as Meera for the ledger
    And Alpha AIF I has a simulated Xero for its books
    And the balancing rule is "" and Xero "899"
    And Xero account "300" maps "To Xero" to the rule "Capital · Contributions"

  # H6 — Happy path: the rule's month total as one posted manual journal (capital: a credit)
  @integration_stubs @rack_test
  Scenario: H6 Monthly manual journal
    Given someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    When the Xero sync runs
    Then Xero's manual journal 1 for last month is "Alpha AIF I" with lines "300=-100000, 899=100000"

  # E8 — Edge case: a later change posts only the difference
  @integration_stubs @rack_test
  Scenario: E8 Difference only
    Given someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    And the Xero sync runs
    And someone in CapHive enters "Capital · Contributions" of "20,000" last month
    When the Xero sync runs again
    Then Xero's manual journal 2 for last month is "correction 1" with lines "300=-20000, 899=20000"
    And Xero's manual journal 1 for last month is "Alpha AIF I" with lines "300=-100000, 899=100000"

  # E9 — Edge case: nothing new, nothing posted
  @integration_stubs @rack_test
  Scenario: E9 Nothing again
    Given someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    And the Xero sync runs
    When the Xero sync runs again
    Then Xero has 1 manual journal

  # E10 — Edge case: a running total is sent as the month's change (asset: a debit)
  @integration_stubs @rack_test
  Scenario: E10 Running total
    Given Xero account "090" maps "To Xero" to the rule "Bank · HDFC"
    And a running total "Bank · HDFC" of "5,00,000" at the end of 2 months ago
    And a running total "Bank · HDFC" of "6,50,000" at the end of 1 month ago
    When the Xero sync runs
    Then Xero's manual journal 1 for last month is "Alpha AIF I" with lines "090=150000, 899=-150000"

  # E11 — Edge case: Xero's own figures never go back to Xero
  @integration_stubs @rack_test
  Scenario: E11 No echo
    Given Xero account "404" maps "From Xero" to the rule "Non Deal Expense · Audit Fees"
    And someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    And the Xero sync runs
    When the Xero sync runs again
    Then Xero has 1 manual journal
    And no manual journal line is on Xero account "404"
    And last month has the Xero entries "Non Deal Expense · Audit Fees=50,000"

  # X12 — Error case: a month Xero has locked fails alone
  @integration_stubs @rack_test
  Scenario: X12 Period locked in Xero
    Given someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    And Xero's period lock date is the end of last month
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Xero refused it: The document date cannot be before the period lock date."
    And Xero has 0 manual journals
    And the Xero connection is "connected"

  # H7 — Happy path: both sides agree, by mapping rule
  @integration_stubs @rack_test
  Scenario: H7 Reconcile
    Given Xero account "404" maps "From Xero" to the rule "Non Deal Expense · Audit Fees"
    And someone in CapHive enters "Capital · Contributions" of "1,00,000" last month
    And the Xero sync runs
    When I open the Reconcile tab
    Then the Reconcile tab says "Statements mode" with a "Mapping rule" column
    And the Reconcile tab shows 0 differences
