@core
Feature: Journey screens agree with each other and confirm before acting
  The record's journey card, the full workflow page and the workflow list describe the same run,
  so they must tell the same story: a step that doesn't apply is "Not applicable" everywhere (never
  a green tick with "Pending"), the step counter counts only the steps that apply, the list names the
  current task, and a missing owner is said once. Remind, Resend email, Reset and Archive explain what
  they will do in the Immediate Actions popup instead of a browser confirm.
  Fixes J1–J4, J8 from the journey usability review (journey-ux branch).

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And the entity has an investor_kyc "name=Asha"

  # J1 — skipped step; J2 — step counter; J3 — list; J8 — Archive popup
  Scenario: A skipped step reads Not applicable on every screen, and Archive explains itself
    Given there is a journey template "KYC Journey" with steps:
      | name        | kind   | check       | skip      | owner |
      | Documents   | system | test.flag_1 |           | admin |
      | Extra check | system | test.flag_2 | test.skip | admin |
      | Final check | system | test.flag_3 |           | admin |
    And the investor_kyc "Asha" has workflow template "KYC Journey"
    And I launch the workflow for investor_kyc "Asha"
    And the investor_kyc "Asha" has flags "flag_1,skip" set
    And the journey for investor_kyc "Asha" is evaluated
    # J2 — Edge case: 3 steps, 1 skipped — the chip counts the 2 that apply ("Step 2 of 2", not "Step 3 of 3")
    When I visit the investor_kyc show page for "Asha"
    Then the journey step chip reads "Step 2 of 2"
    # J1 — Edge case: the skipped step is not drawn as done-and-pending, and says why it was skipped
    When I open the journey's workflow page from the journey card
    Then the workflow step "Extra check" shows "Not applicable"
    And the workflow step "Extra check" shows "skip is set"
    And the workflow step "Extra check" does not show "Pending"
    # Every step has an active owner, so there is nothing to warn about
    And the workflow page has no note about steps nobody is reminded about
    # J8 — Edge case: Archive confirms in the Immediate Actions popup, then archives
    When I click "Archive" on the workflow page
    Then I should see "History kept" in the confirmation dialog
    When I proceed in the confirmation dialog
    Then I should see a flash notice containing "Workflow archived."
    # J3 — Edge case: the list names the run's state in words, not "Step 3"
    When I visit the workflow instances index page
    Then the workflow list shows "Asha" with type "Investor KYC" and current task "—"

  # J3 — current task by name; J4 — missing owner said once; J8 — Reset popup on a journey
  Scenario: Steps nobody is reminded about are flagged once, and Reset says what it will do
    Given there is a journey template "KYC Journey" with steps:
      | name        | kind   | check       |
      | Documents   | system | test.flag_1 |
      | Review      | system | test.flag_2 |
      | Final check | system | test.flag_3 |
    And the investor_kyc "Asha" has workflow template "KYC Journey"
    And I launch the workflow for investor_kyc "Asha"
    And nobody is left to remind about the investor_kyc "Asha"
    And the investor_kyc "Asha" has flag "flag_1" set
    And the journey for investor_kyc "Asha" is evaluated
    # J3 — Edge case: an active run shows its current task's name
    When I visit the workflow instances index page
    Then the workflow list shows "Asha" with type "Investor KYC" and current task "Review"
    # J4 — Edge case: two remaining steps without an owner — one note at the top, quiet "No owner" on each
    When I visit the investor_kyc show page for "Asha"
    And I open the journey's workflow page from the journey card
    Then the workflow page notes nobody is reminded about "2 remaining steps"
    And no step on the workflow page says "Owner unavailable"
    And the workflow step "Review" shows "No owner"
    And the workflow step "Documents" does not show "No owner"
    # J8 — Edge case: the first step is an automatic check, so the popup promises no approver email
    When I click "Reset" on the workflow page
    Then I should see "Answers cleared" in the confirmation dialog
    And I should see "Journey re-checked" in the confirmation dialog
    And I should not see "First-step approvers emailed" in the confirmation dialog
    When I proceed in the confirmation dialog
    Then I should see a flash notice containing "Workflow reset to step 1."

  # J8 — Resend email on the journey card
  Scenario: Resend email on a sign-off step confirms before emailing
    Given there is a journey template "KYC Journey" with steps:
      | name         | kind   | check       | actors |
      | Documents    | system | test.flag_1 |        |
      | CFO sign-off | human  |             | admin  |
    And the investor_kyc "Asha" has workflow template "KYC Journey"
    And I launch the workflow for investor_kyc "Asha"
    And the investor_kyc "Asha" has flag "flag_1" set
    And the journey for investor_kyc "Asha" is evaluated
    When I visit the investor_kyc show page for "Asha"
    And I click "Resend email" on the journey card
    Then I should see "Approvers who haven't answered are emailed" in the confirmation dialog
    When I proceed in the confirmation dialog
    Then I should see a flash notice containing "Reminder emails sent to 1 pending actor(s)."
