@security @funds
Feature: Reviewing "Create remittances" and Generate Remittances can't be reached without the rights
  Both are refused, even by a direct request, to a view-only user, a user of another firm and an investor.
  Worked examples X12–X16 in openspec/changes/capital-call-journey-fixes/business-rules.md#6-security--phase-1
  (Vikram = view only, Kiran of Kaveri Partners = another firm, Arun = an investor of the fund)

  Background:
    Given the capital call journeys of "Nilgiri Capital" are seeded
    And "Meera" created the call "Q4 2026 Drawdown"
    And a remittance of the call "Q4 2026 Drawdown" is deleted

  # X12 — Error case: a view-only user's direct review is refused and records nothing
  Scenario: X12 A view-only user can't review step 1
    When "Vikram" sends a review of "Create remittances" on the call "Q4 2026 Drawdown" directly
    Then "Vikram" is refused with Access Denied
    And "Create remittances" of the call "Q4 2026 Drawdown" has no review

  # X13 — Error case: a view-only user's direct Generate Remittances is refused and creates nothing
  Scenario: X13 A view-only user can't generate remittances
    When "Vikram" sends Generate Remittances for the call "Q4 2026 Drawdown" directly
    Then "Vikram" is refused with Access Denied
    And no remittance was created on the call "Q4 2026 Drawdown"

  # X14 — Error case: a user of another firm can't review the call's step 1
  Scenario: X14 Another firm can't review step 1
    When "Kiran" sends a review of "Create remittances" on the call "Q4 2026 Drawdown" directly
    Then "Kiran" is refused with Access Denied
    And "Create remittances" of the call "Q4 2026 Drawdown" has no review

  # X15 — Error case: a user of another firm can't generate the call's remittances
  Scenario: X15 Another firm can't generate remittances
    When "Kiran" sends Generate Remittances for the call "Q4 2026 Drawdown" directly
    Then "Kiran" is refused with Access Denied
    And no remittance was created on the call "Q4 2026 Drawdown"

  # X16 — Error case: an investor of the fund can't review step 1
  Scenario: X16 An investor can't review step 1
    When "Arun" sends a review of "Create remittances" on the call "Q4 2026 Drawdown" directly
    Then "Arun" is refused with Access Denied
    And "Create remittances" of the call "Q4 2026 Drawdown" has no review
