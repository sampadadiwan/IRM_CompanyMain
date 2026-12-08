@integrations
Feature: Xero · fund books — To Xero, no echo, reconcile
  Each closed month's approved movements of the To Xero accounts are posted as one Xero manual journal against the
  Xero clearing account; later only the difference. Figures that came from Xero never go back. A month Xero has
  locked fails alone. Worked examples: openspec/changes/xero-fund-ledger-sync/business-rules.md § 3, § 4

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set
    And the ledger is on
    And the entity has integrations switched on
    And Alpha AIF I has a ledger account "Xero clearing" of type "liability"
    And I am logged in as Meera for the ledger
    And Alpha AIF I has a simulated Xero for its books
    And the clearing accounts are "Xero clearing" and Xero "899"
    And Xero account "300" goes To Xero from "Unit capital contributed"

  # H4 — Happy path: one posted manual journal for the month
  @integration_stubs @rack_test
  Scenario: H4 Monthly manual journal
    Given an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    When the Xero sync runs
    Then Xero's manual journal 1 for last month is "Alpha AIF I" with lines "300=-100000, 899=100000"

  # E7 — Edge case: a later change posts only the difference
  @integration_stubs @rack_test
  Scenario: E7 Difference only
    Given an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    And the Xero sync runs
    And an approved journal last month moves "20,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    When the Xero sync runs again
    Then Xero's manual journal 2 for last month is "correction 1" with lines "300=-20000, 899=20000"
    And Xero's manual journal 1 for last month is "Alpha AIF I" with lines "300=-100000, 899=100000"

  # E8 — Edge case: nothing new, nothing posted
  @integration_stubs @rack_test
  Scenario: E8 Nothing again
    Given an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    And the Xero sync runs
    When the Xero sync runs again
    Then Xero has 1 manual journal

  # E9 — Edge case: Xero's own figures never go back to Xero
  @integration_stubs @rack_test
  Scenario: E9 No echo
    Given the Xero books are mapped: "404" From Xero to "Professional fees", "270" From Xero to "Interest income"
    And an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    And the Xero sync runs
    And the Xero journal for last month is approved by Ravi
    When the Xero sync runs again
    Then Xero has 1 manual journal
    And no manual journal line is on Xero account "404"
    And there is 1 Xero journal for last month

  # E10 — Edge case: a journal still waiting for approval isn't sent
  @integration_stubs @rack_test
  Scenario: E10 Draft not sent
    Given a submitted journal last month moves "50,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    When the Xero sync runs
    Then Xero has 0 manual journals

  # X6 — Error case: a month Xero has locked fails alone
  @integration_stubs @rack_test
  Scenario: X6 Period locked
    Given an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    And Xero's period lock date is the end of last month
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Xero refused it: The document date cannot be before the period lock date."
    And Xero has 0 manual journals
    And the Xero connection is "connected"

  # H5 — Happy path: both sides agree after the sync
  @integration_stubs @rack_test
  Scenario: H5 Reconcile
    Given the Xero books are mapped: "404" From Xero to "Professional fees", "270" From Xero to "Interest income"
    And an approved journal last month moves "1,00,000" into "HDFC Current A/c 0123" and "Unit capital contributed"
    And the Xero sync runs
    And all the Xero journals are approved by Ravi
    When I open the Reconcile tab
    Then the Reconcile tab shows 0 differences
