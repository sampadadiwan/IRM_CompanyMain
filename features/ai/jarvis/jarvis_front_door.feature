# add-jarvis-slow-brain phase 6 (task 6.1) — Admin › Entities › firm: the front door, the voice switch and the deep-answer allowances,
# super admins only. Worked examples: business-rules.md § 6 (H323, X329); X330 is in features/security/jarvis_slow_brain_isolation.feature.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis front door settings

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Ravi is a CapHive super admin

  # H323 — Happy path: the super admin sets the front door; the change is audited
  Scenario: Front door Jarvis
    When Ravi saves the front door "Jarvis only" for "Demo Capital" in the admin entity form
    Then "Demo Capital" has the front door "jarvis"
    And the audit trail of Demo Capital's settings shows Ravi changing the front door to "jarvis"

  # Tooltips: the form says what blank means and the ceiling, and the voice switch is the app's toggle
  Scenario: Hints on the form
    When Ravi opens the admin form for "Demo Capital"
    Then the admin form shows the deep allowance hint "Blank = default 20 (1 to 200)"
    And the admin form shows the deep allowance hint "Blank = default 50 (10 to 100)"
    And the admin form shows the voice switch as a toggle

  # X329 — Error case: the front door cannot move to Jarvis for a firm without Jarvis
  Scenario: Jarvis must be on
    Given "Demo Capital" has the front door "support_assistant" set directly
    And "Demo Capital" has Jarvis switched off
    When Ravi saves the front door "Both (window and Jarvis panel)" for "Demo Capital" in the admin entity form
    Then the save is refused with "Jarvis must be switched on for this firm first."
    And "Demo Capital" has the front door "support_assistant"
