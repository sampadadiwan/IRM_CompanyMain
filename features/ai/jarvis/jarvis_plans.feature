# Jarvis suggests tasks and notes as one plan; the person approves the plan on screen, once. Gemini is never called: plans are asked for as
# the panel posts tool calls, and every step after that is done on the real screen. The runner's steps that fail, wait or need a passkey are
# stand-ins (JarvisPlanWorld), as no task or note action does.
# Worked examples H1-H9, E1-E7, X1-X10: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @javascript
Feature: Jarvis plans

  Background:
    Given Demo Capital has the outbox on
    And "Arjun Rao" is a company admin of "Demo Capital"
    # Meera last: this step makes the person it adds the one who acts
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H1, X9 — a request changes nothing until the button is pressed
  Scenario: One click approves a task, a change and a note
    Given Meera has a task "Send the Q3 pack" due "2027-01-15"
    When Meera asks Jarvis for a plan:
      | action      | details             | assigned_to | due_date   | task             |
      | create_task | Call Arora Holdings | Arjun       | 2027-02-01 |                  |
      | update_task |                     |             | 2027-01-31 | Send the Q3 pack |
      | create_note | The GP asked today  |             |            |                  |
    Then Jarvis hears "Now tell the user in one or two sentences what the steps will do"
    And Jarvis hears "You cannot approve it"
    And there is no task "Call Arora Holdings"
    When Meera opens her plan
    Then the plan card shows "No investor is emailed"
    And the plan card shows "as Jarvis heard it"
    When Meera presses "Approve 3 steps" on the plan
    Then the plan card shows "3 of 3 done"
    And Arjun has the task "Call Arora Holdings" due "2027-02-01"
    And the task "Send the Q3 pack" is due "2027-01-31"
    And Meera has the note "The GP asked today"

  # H3 — a correction makes a new version, and the old card can't be approved
  Scenario: Changing a plan by asking
    When Meera asks Jarvis for a plan:
      | action      | details             | due_date   |
      | create_task | Call Arora Holdings | 2027-02-01 |
    And Meera opens her plan
    And Meera asks Jarvis to change step 1 to due "2027-02-15"
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "This card is out of date"
    And there is no task "Call Arora Holdings"
    When Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And the task "Call Arora Holdings" is due "2027-02-15"

  # H4, X2 — the pencil and the cross
  Scenario: Changing and removing steps on the card
    When Meera asks Jarvis for a plan:
      | action      | details             |
      | create_task | Call Arora Holdings |
      | create_note | Not needed          |
    And Meera opens her plan
    And Meera changes step 1 to ""
    Then the plan popup shows "What to do is needed"
    When Meera changes step 1 to "Call Arora before noon"
    Then the plan card shows "Changed"
    When Meera removes step 2 from the plan
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And there is a task "Call Arora before noon"
    And there is no note "Not needed"

  # E1 — something moved between the card and the click
  Scenario: The record changed after the card was made
    Given Meera has a task "Send the Q3 pack" due "2027-01-15"
    When Meera asks Jarvis for a plan:
      | action      | due_date   | task             |
      | update_task | 2027-01-31 | Send the Q3 pack |
    And Meera opens her plan
    And the task "Send the Q3 pack" becomes due "2027-01-20"
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "Something changed after this card was made"
    And the plan card shows "20/01/2027"
    And the task "Send the Q3 pack" is due "2027-01-20"

  # H4 — a step that went stale is shown, and does not stop another from being changed
  Scenario: Changing one step while another can't be done
    Given Meera has a task "Send the Q3 pack" due "2027-01-15"
    When Meera asks Jarvis for a plan:
      | action        | details             | task             |
      | complete_task |                     | Send the Q3 pack |
      | create_task   | Call Arora Holdings |                  |
    And Meera opens her plan
    And the task "Send the Q3 pack" is gone
    And Meera changes step 2 to "Call Arora before noon"
    Then the plan card shows "That task was not found"
    And the plan card shows "Change or remove the step in red first."
    When Meera removes step 1 from the plan
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And there is a task "Call Arora before noon"

  # X8, X10, H6 — a risky step makes it a passkey plan
  Scenario: A plan that needs a passkey
    When Meera asks Jarvis for a plan:
      | action      | details |
      | create_task | First   |
      | risky_task  | Second  |
    And Meera opens her plan
    Then the plan card shows "Passkey needed: step 2 emails investors."
    When a plain click is sent for the plan
    Then the plan card shows "This plan needs your passkey"
    When Meera presses "Approve 2 steps with passkey" on the plan
    Then the plan popup shows "Add a passkey"
    Given Meera has a passkey "MacBook Touch ID"
    When Meera opens her plan
    And Meera presses "Approve 2 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "2 of 2 done"
    And there is 1 task "Second"

  # X4, X5 — checked again when it is approved
  Scenario Outline: <what> before the plan runs
    When Meera asks Jarvis for a plan:
      | action      | details |
      | create_task | First   |
    And Meera opens her plan
    And <change>
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "<answer>"
    And there is no task "First"

    Examples:
      | what                | change                                          | answer                          |
      | A step was altered  | the plan's stored step is altered               | doesn't match what you were shown |
      | Jarvis was shut off | CapHive switches Jarvis off for Demo Capital    | Jarvis can't make changes for you |

  # X6 — only the person who asked
  Scenario: A colleague opens the plan
    When Meera asks Jarvis for a plan:
      | action      | details |
      | create_task | First   |
    And Arjun opens Meera's plan
    Then Arjun sees "Not found"
    When Arjun tries to approve Meera's plan
    Then Arjun sees "Not found"
    When Arjun tries to dismiss Meera's plan
    Then Arjun sees "Not found"
    And there is no task "First"

  # H1, X9 — from the panel: the card lands there, and Jarvis is told how it ended
  Scenario: Approving on the Jarvis panel
    Given Meera opens the dashboard with Jarvis and starts it
    And the fake Gemini will suggest the task "Call Arora Holdings"
    When Meera holds the mic button and lets go
    And Meera presses "Approve 1 step" on the plan
    Then Jarvis is told "Plan update: Done: Create a task."
    And there is 1 task "Call Arora Holdings"
