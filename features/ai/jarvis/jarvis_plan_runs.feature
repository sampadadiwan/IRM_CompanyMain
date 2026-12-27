# What happens once a plan is approved: Stop, failures, a restart, a lost job, and the checks before each step. The setup and the stand-in
# steps are those of jarvis_plans.feature; a file of its own so that parallel runs share the work. Gemini is never called.
# Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @javascript
Feature: Jarvis plan runs

  Background:
    Given Demo Capital has the outbox on
    And "Arjun Rao" is a company admin of "Demo Capital"
    # Meera last: this step makes the person it adds the one who acts
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H9, H5 — Stop between steps, then finish
  Scenario: Stopping a plan and finishing it later
    Given the stand-in step waits after it is saved
    When Meera asks Jarvis for a plan:
      | action      | details |
      | slow_task   | First   |
      | create_task | Second  |
      | create_task | Third   |
    And Meera opens her plan
    And Meera presses "Approve 3 steps" on the plan
    And Meera presses "Stop after this step" on the plan
    Then the plan popup shows "2 steps won't happen"
    When Meera confirms Stop in the popup
    And the stand-in step goes on
    Then the plan card shows "Stopped: 1 of 3 done"
    And there is no task "Second"
    When Meera presses "Finish the rest" on the plan
    And Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And there is 1 task "First"
    And there is 1 task "Third"

  # D5 — a failure stops the plan, and what was done stays
  Scenario: A step fails partway
    When Meera asks Jarvis for a plan:
      | action       | details |
      | create_task  | First   |
      | failing_task | Second  |
      | create_task  | Third   |
    And Meera opens her plan
    And Meera presses "Approve 3 steps" on the plan
    Then the plan card shows "The file could not be saved."
    And the plan card shows "Stopped: 1 of 3 done"
    And there is 1 task "First"
    And there is no task "Third"
    When Meera opens the page "/jarvis_plans"
    Then the plans list shows "Stopped: 1 of 3 done"

  # E6 — the server went down between two steps; the job starts again and goes on from there
  Scenario: The server goes down partway
    Given the server goes down while the plan runs
    When Meera asks Jarvis for a plan:
      | action           | details |
      | interrupted_task | First   |
      | create_task      | Second  |
    And Meera opens her plan
    And Meera presses "Approve 2 steps" on the plan
    Then there is 1 task "First"
    And there is no task "Second"
    When the plan's job runs again
    Then the plan card shows "2 of 2 done"
    And there is 1 task "First"
    And there is 1 task "Second"

  # E6 — the job never comes back: the open page says so by itself, and only what is left is offered
  Scenario: The plan's job is lost
    Given the server goes down while the plan runs
    When Meera asks Jarvis for a plan:
      | action           | details |
      | interrupted_task | First   |
      | create_task      | Second  |
    And Meera opens her plan
    And Meera presses "Approve 2 steps" on the plan
    Then there is 1 task "First"
    When nothing has been heard from the plan for 11 minutes
    And Meera presses "Finish the rest" on the plan
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And there is 1 task "First"
    And there is 1 task "Second"

  # E7 — the plan is approved from a second tab, and the job is started twice
  Scenario: Nothing is done twice
    When Meera asks Jarvis for a plan:
      | action      | details |
      | create_task | First   |
    And Meera opens her plan
    And Meera opens her plan in a second tab
    And Meera presses "Approve 1 step" on the plan
    And the plan card shows "1 of 1 done"
    And the plan's job runs again
    And Meera goes to the second tab
    And a plain click is sent for the plan
    Then the plan card shows "already been approved"
    And there is 1 task "First"

  # X4, X5 — and again before each step, once it is running
  Scenario Outline: <what> while the plan runs
    Given the stand-in step waits after it is saved
    When Meera asks Jarvis for a plan:
      | action      | details |
      | slow_task   | First   |
      | create_task | Second  |
    And Meera opens her plan
    And Meera presses "Approve 2 steps" on the plan
    Then there is 1 task "First"
    When <change>
    And the stand-in step goes on
    Then the plan stopped because "<answer>"
    And there is no task "Second"
    And there is no task "Pay someone else"

    Examples:
      | what                | change                                       | answer                               |
      | A step was altered  | step 2 of the plan is altered                | doesn't match what you approved      |
      | Jarvis was shut off | CapHive switches Jarvis off for Demo Capital | You no longer have access to do this |
