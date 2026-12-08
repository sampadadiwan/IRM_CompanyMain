@funds
Feature: Journey approve step shows what the viewer can do
  On "Approve call" and "Approve distribution" the journey panel shows the viewer's own options, from the same
  rules and words as the Actions menu: Approve, a greyed Approve with the reason, Request approval, or nothing.
  Worked examples H9–H11, E15, E19–E22, X9–X11 in openspec/changes/capital-call-journey-fixes/business-rules.md#4-approve-step-per-viewer--phase-2
  (cast: Ravi = approver who didn't prepare · Meera = approver who prepared · Anil = editor without the Approver
  role · Vikram = view only)

  Background:
    Given the firm "Nilgiri Capital" has maker-checker on
    And the capital call journeys of "Nilgiri Capital" are seeded
    And the capital distribution journeys of "Nilgiri Capital" are seeded

  # H9 — Happy path: an approver who didn't prepare the call gets Approve, which runs the Actions menu's Approve
  Scenario: H9 An approver approves the call from the panel
    Given "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Ravi" opens the call "Q4 2026 Drawdown"
    Then the journey panel shows Approve that clicks "capital_call_approve_btn"
    And the journey panel shows no Request approval

  # H10 — Happy path: the same on a distribution
  Scenario: H10 An approver approves the distribution from the panel
    Given "Meera" created the distribution "Tea Estates Exit"
    And the review tasks of the distribution "Tea Estates Exit" are marked reviewed
    And the journey of the distribution "Tea Estates Exit" is on "Approve distribution"
    When "Ravi" opens the distribution "Tea Estates Exit"
    Then the journey panel shows Approve that clicks "capital_distribution_approve_btn"

  # H11 — Happy path: an editor without the Approver role gets Request approval, which asks the checkers
  Scenario: H11 An editor requests approval from the panel
    Given "Ravi" and "Priya" can approve "Q4 2026 Drawdown"
    And "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Anil" opens the call "Q4 2026 Drawdown"
    Then the journey panel shows Request approval for the call "Q4 2026 Drawdown"
    And the journey panel shows no approve control except Request approval
    When "Anil" requests approval of the call "Q4 2026 Drawdown" from the panel
    Then "Anil" sees the flash "Approval requested from"

  # E15 — Edge case: a distribution's other steps keep their message and button
  Scenario: E15 The distribution's next step is unchanged
    Given "Meera" created the distribution "Tea Estates Exit"
    And the review tasks of the distribution "Tea Estates Exit" are marked reviewed
    And "Ravi" approved the distribution "Tea Estates Exit"
    And the journey of the distribution "Tea Estates Exit" is on "Mark payments completed"
    When "Ravi" opens the distribution "Tea Estates Exit"
    Then the journey panel says "Mark payments completed"
    And the journey panel action is "Mark Payments Completed" clicking "capital_distribution_payments_completed_btn"

  # E19 — Edge case: the call's preparer, an approver, sees a greyed Approve with the menu's reason and Request approval
  Scenario: E19 The preparer sees a greyed Approve on the call
    Given "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Meera" opens the call "Q4 2026 Drawdown"
    Then the journey panel shows a greyed Approve with the Actions menu's reason for "Q4 2026 Drawdown"
    And the journey panel shows Request approval for the call "Q4 2026 Drawdown"

  # E20 — Edge case: the same on a distribution
  Scenario: E20 The preparer sees a greyed Approve on the distribution
    Given "Meera" created the distribution "Tea Estates Exit"
    And the review tasks of the distribution "Tea Estates Exit" are marked reviewed
    And the journey of the distribution "Tea Estates Exit" is on "Approve distribution"
    When "Meera" opens the distribution "Tea Estates Exit"
    Then the journey panel shows a greyed Approve with the Actions menu's reason for the distribution "Tea Estates Exit"

  # E21 — Edge case: setting off, an editor without the Approver role sees "Needs the Approver role"
  Scenario: E21 Setting off, a non-approver sees why on the call
    Given the firm "Nilgiri Capital" has maker-checker off
    And "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Anil" opens the call "Q4 2026 Drawdown"
    Then the journey panel shows a greyed Approve saying "Needs the Approver role"
    And the journey panel shows no Request approval

  # E22 — Edge case: the same on a distribution
  Scenario: E22 Setting off, a non-approver sees why on the distribution
    Given the firm "Nilgiri Capital" has maker-checker off
    And "Meera" created the distribution "Tea Estates Exit"
    And the review tasks of the distribution "Tea Estates Exit" are marked reviewed
    And the journey of the distribution "Tea Estates Exit" is on "Approve distribution"
    When "Anil" opens the distribution "Tea Estates Exit"
    Then the journey panel shows a greyed Approve saying "Needs the Approver role"

  # X9 — Error case: a view-only user sees the status line and no approve control
  Scenario: X9 A view-only user sees no approve control
    Given "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Vikram" opens the call "Q4 2026 Drawdown"
    Then the journey panel says "Approve call"
    And the journey panel shows no approve control

  # X10 — Error case: the greyed Approve is a disabled button, so clicking it submits nothing
  Scenario: X10 The greyed Approve can't be submitted
    Given "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    When "Meera" opens the call "Q4 2026 Drawdown"
    Then the journey panel shows a greyed Approve with the Actions menu's reason for "Q4 2026 Drawdown"
    And the greyed Approve is not inside a form

  # X11 — Error case: a second request within the hour is refused by the existing throttle
  Scenario: X11 Request approval twice within the hour
    Given "Ravi" and "Priya" can approve "Q4 2026 Drawdown"
    And "Meera" created the call "Q4 2026 Drawdown"
    And the call "Q4 2026 Drawdown" doesn't send notices
    And the journey of the call "Q4 2026 Drawdown" is on "Approve call"
    And "Anil" requests approval of the call "Q4 2026 Drawdown" from the panel
    When "Anil" requests approval of the call "Q4 2026 Drawdown" from the panel
    Then "Anil" sees the flash "Approvers were already asked at"
