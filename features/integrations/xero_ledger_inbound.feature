@integrations
Feature: Xero · fund books — From Xero
  Each closed month's movements of the From Xero accounts become one ledger journal, balanced against the clearing
  account and waiting for a second person's approval. Later changes in Xero update a waiting journal, or add a
  correcting journal once it is approved. Worked examples: openspec/changes/xero-fund-ledger-sync/business-rules.md § 2

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set
    And the ledger is on
    And the entity has integrations switched on
    And Alpha AIF I has a ledger account "Xero clearing" of type "liability"
    And I am logged in as Meera for the ledger
    And Alpha AIF I has a simulated Xero for its books
    And the clearing accounts are "Xero clearing" and Xero "899"
    And the Xero books are mapped: "404" From Xero to "Professional fees", "270" From Xero to "Interest income"

  # H3 — Happy path: one balanced journal per month, approved by someone else
  @integration_stubs @rack_test
  Scenario: H3 Monthly journal
    When the Xero sync runs
    Then last month's Xero journal waits for approval with lines "Professional fees=50,000, Interest income=8,000, Xero clearing=42,000"
    And Meera can't approve it and Ravi can

  # E2 — Edge case: a waiting journal is updated in place
  @integration_stubs @rack_test
  Scenario: E2 Waiting journal updated
    Given the Xero sync runs
    And Xero account "404" has "55,000" last month
    When the Xero sync runs again
    Then there is 1 Xero journal for last month
    And last month's Xero journal waits for approval with lines "Professional fees=55,000, Interest income=8,000, Xero clearing=47,000"

  # E3 — Edge case: after approval, only the difference
  @integration_stubs @rack_test
  Scenario: E3 Correction after approval
    Given the Xero sync runs
    And the Xero journal for last month is approved by Ravi
    And Xero account "404" has "55,000" last month
    When the Xero sync runs again
    Then a correction journal "C1" waits with lines "Professional fees=5,000, Xero clearing=5,000"

  # E4 — Edge case: nothing changed, nothing written
  @integration_stubs @rack_test
  Scenario: E4 Nothing changed
    Given the Xero sync runs
    When the Xero sync runs again
    Then there is 1 Xero journal for last month
    And the newest Xero sync wrote 0

  # E5 — Edge case: months before the ledger go-live are never synced
  @integration_stubs @rack_test
  Scenario: E5 Before go-live
    Given Xero has amounts for "404" before the ledger go-live
    When the Xero sync runs
    Then no Xero journal is dated before the ledger go-live

  # E6 — Edge case: an unmapped account never moves
  @integration_stubs @rack_test
  Scenario: E6 Unmapped account
    When the Xero sync runs
    Then Xero account "412" is Not mapped
    And last month's Xero journal waits for approval with lines "Professional fees=50,000, Interest income=8,000, Xero clearing=42,000"

  # X5 — Error case: Xero refuses CapHive's access
  @integration_stubs @rack_test
  Scenario: X5 Access refused
    Given a fault "refused" is set for "every" call
    When the Xero sync runs
    Then the Xero connection is "needs_reconnect"
    And "Meera" gets 1 "needs_reconnect" alert
