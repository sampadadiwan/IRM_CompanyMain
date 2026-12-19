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

  # ── Tasks 6.2 / 6.5: what the assistant icon opens, per front door. Business-rules § 6 (H320, E370–E372, E378, E380, E381). ──

  # E370 — Edge case: front door Both keeps the Support Assistant window as the icon; the Jarvis panel still has deep answers (Ready answers)
  Scenario: Front door Both
    When Meera opens the dashboard page
    Then the page still has the Support Assistant window and menu entry
    And the Jarvis panel still has the Ready answers button

  # E371 — Edge case: one conversation store; a deep run's question and answer are in the Support Assistant conversation the window shows
  Scenario: Same history
    Given Meera has started Jarvis
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then Meera's Support Assistant conversation holds the question and the answer from Jarvis

  # E372 — Edge case: WhatsApp stays on the Support Assistant whatever the front door is; no WhatsApp path starts a deep run
  Scenario: WhatsApp unchanged
    Then no WhatsApp code path starts a deep run

  # E378 — Edge case: with front door Jarvis the "Earlier conversations" link opens the existing window, whose conversations keep their PDF
  Scenario: Earlier conversations PDF
    Given "Quinn Lee" is a GP user at "Quiet Capital" with voice on, the front door Jarvis and a Gemini key
    And Meera has started Jarvis
    When Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    Then the earlier conversation downloads as the existing PDF transcript

  # E380 — Edge case: set back to the Support Assistant, the icon is the window again and Jarvis's history is in its conversation
  Scenario: Back to Support Assistant
    Given "Quinn Lee" is a GP user at "Quiet Capital" with voice on, the front door Jarvis and a Gemini key
    And Meera has started Jarvis
    And Meera routes "Why is Kotak's fee different?"
    And Meera clicks Dig deeper on the offer
    And Quiet Capital is set back to the Support Assistant front door
    When Quinn opens the dashboard page
    Then the page still has the Support Assistant window and menu entry
    And Meera's Support Assistant conversation holds the question and the answer from Jarvis

  # E381 — Edge case: 3 ready and 40 delivered runs; any page's launcher badge costs one query on deep runs and says 3
  Scenario: Query budget, launcher
    Given Meera has 3 ready and 40 delivered deep runs
    Then the launcher badge costs 1 query on deep runs per page

  # E377 — Edge case: with voice ON the typed text goes to Gemini (the console path) and is only routed; no quick run is started (typed mode, task 6.5)
  Scenario: Voice on, typed
    Given Meera has started Jarvis
    When Meera routes "Who is late on Call 4?"
    Then the route is type "A" from "rules"
    And no deep run exists

  # Design D46 — at session start Jarvis says "N answers ready" only when some are waiting; the count is the launcher badge's own
  Scenario: Answers ready at session start
    Given Meera has 3 ready and 2 delivered deep runs
    When a session instruction is rendered for Meera
    Then the rendered instruction says "3 answers ready"

  Scenario: Nothing ready, nothing said
    Given Meera has 0 ready and 2 delivered deep runs
    When a session instruction is rendered for Meera
    Then the instruction does not mention ready answers
