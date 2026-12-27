# CapHive's per-firm switch for Jarvis making changes (JarvisChanges). Off, Jarvis answers questions and changes nothing. Gemini is never called.
# Worked examples E13, X11: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans
Feature: Jarvis making changes, on or off for a firm

  Background:
    Given Demo Capital has the outbox on
    # Meera last: this step makes the person it adds the one who acts
    And "Arjun Rao" is a company admin of "Demo Capital"
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera uses Jarvis at Demo Capital

  # D11 — off until CapHive switches it on
  @rack_test
  Scenario: Off until it is switched on
    Then a firm that has just been given Jarvis does not let it make changes

  # E13 — nothing that leads to a change is offered, and the questions still are
  @rack_test
  Scenario: Switched off, Jarvis only answers
    Given Meera has started Jarvis
    Then the declared tools include "suggest_plan"
    And the declared tools include "propose_distribution_action"
    And the declared tools include "draft_capital_call_reminders"
    When CapHive stops Jarvis making changes at Demo Capital
    Then the declared tools do not include "suggest_plan"
    And the declared tools do not include "revise_plan"
    And the declared tools do not include "propose_distribution_action"
    And the declared tools do not include "propose_new_distribution"
    And the declared tools do not include "draft_capital_call_reminders"
    And the declared tools include "list_distribution_work"
    And the declared tools include "list_capital_calls"
    And the instruction says "You can only look things up and show them."
    And the instruction does not say "suggest_plan"

  # E13, X11 — a card that was already open can't be approved, and can still be dismissed
  @javascript
  Scenario: Switched off while a plan waits
    Given Meera has started Jarvis
    When Meera asks Jarvis for a plan:
      | action      | details             |
      | create_task | Call Arora Holdings |
    And Meera opens her plan
    And CapHive stops Jarvis making changes at Demo Capital
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "Jarvis can't make changes for you."
    And there is no task "Call Arora Holdings"
    When Meera presses "Dismiss" on the plan
    Then the plan card shows "Dismissed"

  # A super admin sets it, and each change is a security event
  @rack_test
  Scenario: A super admin switches it off and on
    Given Ravi is a CapHive super admin
    When Ravi sets Jarvis making changes to off for "Demo Capital" on the admin page
    Then "Demo Capital" does not let Jarvis make changes
    And a "jarvis_changes_allowed" security event is recorded for "Demo Capital" with allowed "false"
    When Ravi sets Jarvis making changes to on for "Demo Capital" on the admin page
    Then "Demo Capital" lets Jarvis make changes
    And a "jarvis_changes_allowed" security event is recorded for "Demo Capital" with allowed "true"
