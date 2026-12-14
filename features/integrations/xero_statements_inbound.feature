@integrations
Feature: Xero · fund books for statements-only funds — From Xero
  Each closed month's movement of the From Xero accounts becomes fund-level account entries under the mapped rule,
  dated the month end, so the financial statements pick them up through the rules. A corrected month replaces
  exactly the entries the sync wrote; entries people made are never touched, and never counted twice.
  Worked examples: openspec/changes/xero-statements-funds/business-rules.md § 2

  Background:
    Given Alpha AIF I is set up for the ledger
    And the entity has integrations switched on
    And the statements rules for Xero are set up
    And I am logged in as Meera for the ledger
    And Alpha AIF I has a simulated Xero for its books
    And the standard statements mapping

  # H4 — Happy path: one entry per rule key, plus the balancing entry
  @integration_stubs @rack_test
  Scenario: H4 Monthly entries
    When the Xero sync runs
    Then last month has the Xero entries "Non Deal Expense · Audit Fees=50,000, Interest · Interest income=8,000, Xero · Clearing=42,000"
    And the month before last has Xero entries

  # H5 — Happy path: the statements read them through the existing rules, and still balance
  @integration_stubs @rack_test
  Scenario: H5 Statements pick them up
    When the Xero sync runs
    Then the statements for last month show "Professional fees=50,000, Interest income=8,000, Xero clearing=42,000"
    And the statements' Balance check passed

  # E3 — Edge case: a corrected month updates the same entries in place
  @integration_stubs @rack_test
  Scenario: E3 Corrected month
    Given the Xero sync runs
    And the Xero entry ids are noted
    And Xero account "404" has "55,000" last month
    When the Xero sync runs again
    Then last month has the Xero entries "Non Deal Expense · Audit Fees=55,000, Interest · Interest income=8,000, Xero · Clearing=47,000"
    And the Xero entries keep their ids
    And no Xero entry was soft-deleted

  # E4 — Edge case: nothing changed, nothing written
  @integration_stubs @rack_test
  Scenario: E4 Nothing changed
    Given the Xero sync runs
    And the Xero entry ids are noted
    When the Xero sync runs again
    Then the newest Xero sync wrote 0
    And the Xero entries keep their ids

  # E5 — Edge case: an account set back to Not mapped loses its entry
  @integration_stubs @rack_test
  Scenario: E5 Unmapped later
    Given the Xero sync runs
    And Xero account "270" is set to Not mapped
    When the Xero sync runs again
    Then last month has the Xero entries "Non Deal Expense · Audit Fees=50,000, Xero · Clearing=50,000"

  # E6 — Edge case: an entry someone made under another rule is never touched
  @integration_stubs @rack_test
  Scenario: E6 People's entries untouched
    Given someone in CapHive enters "Non Deal Expense · Bank Charges" of "3,000" last month
    And the Xero sync runs
    And Xero account "404" has "55,000" last month
    When the Xero sync runs again
    Then the entry someone entered is unchanged
    And last month has the Xero entries "Non Deal Expense · Audit Fees=55,000, Interest · Interest income=8,000, Xero · Clearing=47,000"

  # E7 — Edge case: an account that flips its sign gets the entry flipped, so the statement shows Xero's figure
  @integration_stubs @rack_test
  Scenario: E7 Flipped account
    Given "Professional fees" flips its sign
    When the Xero sync runs
    Then last month has the Xero entries "Non Deal Expense · Audit Fees=-50,000, Interest · Interest income=8,000, Xero · Clearing=42,000"
    And the statements for last month show "Professional fees=50,000"

  # X7 — Error case: people already entered the rule's figure for the month — refused, so it isn't counted twice
  @integration_stubs @rack_test
  Scenario: X7 Would count twice
    Given someone in CapHive enters "Non Deal Expense · Audit Fees" of "50,000" last month
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Non Deal Expense · Audit Fees already has entries made in CapHive for this month, so Xero's figure would be counted twice"
    And last month has no Xero entries
    And the month before last has Xero entries
    And the entry someone entered is unchanged

  # X8 — Error case: a change into locked statements is refused
  @integration_stubs @rack_test
  Scenario: X8 Locked statements
    Given the Xero sync runs
    And the statements for last month are locked
    And Xero account "404" has "55,000" last month
    When the Xero sync runs again
    Then the newest Xero sync is "Failed" with detail containing "are locked; unlock them to bring Xero's change in"
    And last month has the Xero entries "Non Deal Expense · Audit Fees=50,000, Interest · Interest income=8,000, Xero · Clearing=42,000"

  # X9 — Error case: an any-name rule would write a name another rule claims
  @integration_stubs @rack_test
  Scenario: X9 Name another rule claims
    Given the mapping rule "Interest" "Interest income" sends entries to "Professional fees"
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Interest · Interest income has a rule of its own"
    And last month has no Xero entries

  # X10 — Error case: the mapped rule was removed; the other accounts still sync
  @integration_stubs @rack_test
  Scenario: X10 Rule removed
    Given the rule "Interest · (any name)" is removed
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "270 Interest income: its mapping rule was removed"
    And last month has the Xero entries "Non Deal Expense · Audit Fees=50,000, Xero · Clearing=50,000"

  # X13 — Error case: the rule's entries are reported as a running total — the statements would ignore Xero's movements
  @integration_stubs @rack_test
  Scenario: X13 Running-total rule
    Given a running total "Non Deal Expense · Audit Fees" of "10,000" at the end of 6 months ago
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Non Deal Expense · Audit Fees is reported as a running total in CapHive"
    And last month has no Xero entries

  # X11 — Error case: Xero refuses CapHive's access
  @integration_stubs @rack_test
  Scenario: X11 Access refused
    Given a fault "refused" is set for "every" call
    When the Xero sync runs
    Then the Xero connection is "needs_reconnect"
    And "Meera" gets 1 "needs_reconnect" alert
