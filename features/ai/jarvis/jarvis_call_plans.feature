# Raising, approving and sending a capital call by plan: the amounts on the card, the stop point where notices are read, and what is refused.
# The tool calls are posted as the panel posts them; Gemini is never called. Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @javascript
Feature: Jarvis plans for capital calls

  Background:
    Given Demo Capital has the outbox on
    And "Arjun Rao" is a company admin of "Demo Capital"
    # Meera last: this step makes the person it adds the one who acts
    And "Meera Iyer" is a company admin of "Demo Capital"
    And "Demo Fund II" has these commitments:
      | investor       | crore |
      | Arora Holdings | 6     |
      | Bluepeak       | 4     |
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H2 — create, notices, task and note: one click
  Scenario: Raising a call with its notices, a task and a note
    Given "Demo Fund II" has a call notice template
    When Meera asks Jarvis to prepare:
      | action                | fund         | percentage | due        | call   | details        | on     |
      | create_capital_call   | Demo Fund II | 10         | 2027-03-15 |        |                |        |
      | generate_call_notices |              |            |            | step 1 |                |        |
      | create_task           |              |            |            |        | Read the notices | step 1 |
      | create_note           |              |            |            |        | Raised for the new deal | step 1 |
    Then Jarvis hears "1,00,00,000"
    When Meera opens her plan
    Then the plan card shows "Create Call 1 on Demo Fund II"
    And the plan card shows "10% of commitment from 2 folios"
    And the plan card shows "Make 2 notices for Call 1"
    And there is no capital call "Call 1"
    When Meera presses "Approve 4 steps" on the plan
    Then the plan card shows "4 of 4 done"
    And "Call 1" is for 10000000 from 2 folios, unapproved, with 2 notices
    And nobody was emailed about "Call 1"

  # H6, H7, X10 — the second plan: approve and email, with a passkey, once the notices are read
  Scenario: Approving a call and emailing its notices
    Given "Demo Fund II" has a call notice template
    And "Demo Fund II" has the call "Call 4" with its notices made
    And Meera is an approver
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action               | call   |
      | approve_capital_call | Call 4 |
      | send_call_notices    | Call 4 |
    Then Jarvis hears "2 notices of Call 4 are not approved yet"
    When the notices of "Call 4" are approved
    And Meera asks Jarvis to prepare:
      | action               | call   | details           |
      | approve_capital_call | Call 4 |                   |
      | send_call_notices    | Call 4 |                   |
      | create_task          |        | Watch for replies |
    And Meera opens her plan
    Then the plan card shows "Passkey needed: step 1 approves the call and step 2 emails investors."
    And the plan card shows "Email Call 4's notices to 2 investors"
    When Meera presses "Approve 3 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "3 of 3 done"
    And "Call 4" is approved by "Meera Iyer"
    And the notices of "Call 4" were emailed to "Arora Holdings, Bluepeak"

  # E18 — the approval is for the call as the card describes it, its due date too
  Scenario: The due date changes while the approval card is open
    Given "Demo Fund II" has a call notice template
    And "Demo Fund II" has the call "Call 4" with its notices made
    And the notices of "Call 4" are approved
    And Meera is an approver
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action               | call   | due        |
      | update_capital_call  | Call 4 | 2027-05-20 |
      | approve_capital_call | Call 4 |            |
    Then Jarvis hears "Step 1 changes Call 4, so this belongs in a second plan"
    When Meera asks Jarvis to prepare:
      | action               | call   |
      | approve_capital_call | Call 4 |
    And Meera opens her plan
    And a colleague makes "Call 4" due "2027-06-30"
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "due 30/06/2027"
    And the call "Call 4" is not approved

  # H5, D16 — one notice made, the rest finished later without touching the first
  Scenario: Finishing the notices of a stopped plan
    Given "Demo Fund II" has a call notice template
    And only the first notice of a call gets made
    And the background work takes a while
    When Meera asks Jarvis to prepare:
      | action                | fund         | percentage | due        | call   | details          |
      | create_capital_call   | Demo Fund II | 10         | 2027-03-15 |        |                  |
      | generate_call_notices |              |            |            | step 1 |                  |
      | create_task           |              |            |            |        | Read the notices |
    And Meera opens her plan
    And Meera presses "Approve 3 steps" on the plan
    Then the plan card shows "1 of 2 notices made."
    When the background work has not moved for 6 minutes
    And the plan's job runs again
    And Meera opens her plan
    Then the plan card shows "Stopped: 1 of 3 done"
    Given notices can be made again
    When Meera presses "Finish the rest" on the plan
    Then the plan card shows "Make 1 notice for Call 1"
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And "Call 1" is for 10000000 from 2 folios, unapproved, with 2 notices
    And the first notice was made once

  # H8, D12 — no notices, no second approver: created, compared with the card, then approved
  Scenario: Raising a call without notices and approving it at once
    Given Meera is an approver
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action               | fund         | percentage | due        | call   | notices |
      | create_capital_call  | Demo Fund II | 10         | 2027-03-15 |        | no      |
      | approve_capital_call |              |            |            | step 1 |         |
    And Meera opens her plan
    And Meera presses "Approve 2 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "2 of 2 done"
    And "Call 1" is approved by "Meera Iyer"
    And nobody was emailed about "Call 1"

  # E5, D12 — the stop point
  Scenario: Making the notices and approving the call can't be one plan
    Given "Demo Fund II" has a call notice template
    And Meera is an approver
    When Meera asks Jarvis to prepare:
      | action                | fund         | percentage | due        | call   |
      | create_capital_call   | Demo Fund II | 10         | 2027-03-15 |        |
      | generate_call_notices |              |            |            | step 1 |
      | approve_capital_call  |              |            |            | step 1 |
      | send_call_notices     |              |            |            | step 1 |
    Then Jarvis hears "this belongs in a second plan"
    And no plan exists
    When Meera asks Jarvis to prepare:
      | action               | fund         | percentage | due        | call   |
      | create_capital_call  | Demo Fund II | 10         | 2027-03-15 |        |
      | approve_capital_call |              |            |            | step 1 |
    Then Jarvis hears "Approve it in a second plan, or create it with no notices"
    And no plan exists

  # E1 — a commitment is added while the card is open
  Scenario: The figures change before the approval
    When Meera asks Jarvis to prepare:
      | action              | fund         | percentage | due        | notices |
      | create_capital_call | Demo Fund II | 10         | 2027-03-15 | no      |
    And Meera opens her plan
    And "Demo Fund II" gets a commitment of 1 crore from "Iyer Ventures"
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "10% of commitment from 3 folios"
    And there is no capital call "Call 1"

  # E2, D4 — a commitment is added in the moment before the call is saved
  Scenario: The call comes out for a different amount
    Given a commitment of 1 crore from "Iyer Ventures" reaches "Demo Fund II" just before the call is saved
    When Meera asks Jarvis to prepare:
      | action              | fund         | percentage | due        | notices | details |
      | create_capital_call | Demo Fund II | 10         | 2027-03-15 | no      |         |
      | create_task         |              |            |            |         | Second  |
    And Meera opens her plan
    And Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "Call 1 is for ₹1,10,00,000.00 from 3 folios, not ₹1,00,00,000.00 from 2."
    And there is no task "Second"

  # E8, E9 — a second approver is required: create, then ask
  Scenario: The firm requires a second approver
    Given Demo Capital requires a second approver
    And Meera is an approver
    And Arjun is an approver too
    When Meera asks Jarvis to prepare:
      | action               | fund         | percentage | due        | call   | notices |
      | create_capital_call  | Demo Fund II | 10         | 2027-03-15 |        | no      |
      | approve_capital_call |              |            |            | step 1 |         |
    Then Jarvis hears "Request approval from a colleague instead."
    And no plan exists
    When Meera asks Jarvis to prepare:
      | action                | fund         | percentage | due        | call   | notices |
      | create_capital_call   | Demo Fund II | 10         | 2027-03-15 |        | no      |
      | request_call_approval |              |            |            | step 1 |         |
    And Meera opens her plan
    Then the plan card shows "Arjun Rao gets an email and an alert."
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And Arjun was asked to approve "Call 1"

  # E10 — the rule is switched on between the approval of the plan and the approve step
  Scenario: The second-approver rule is switched on while the plan runs
    Given Meera is an approver
    And Meera has a passkey "MacBook Touch ID"
    And Demo Capital starts requiring a second approver just after the call is saved
    When Meera asks Jarvis to prepare:
      | action               | fund         | percentage | due        | call   | notices |
      | create_capital_call  | Demo Fund II | 10         | 2027-03-15 |        | no      |
      | approve_capital_call |              |            |            | step 1 |         |
    And Meera opens her plan
    And Meera presses "Approve 2 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "Request approval from a colleague instead."
    And "Call 1" is for 10000000 from 2 folios, unapproved, with 0 notices

  # E11, D15 — found before step 1
  Scenario: The notice template can't be used
    Given "Demo Fund II" has a broken call notice template
    When Meera asks Jarvis to prepare:
      | action                | fund         | percentage | due        | call   |
      | create_capital_call   | Demo Fund II | 10         | 2027-03-15 |        |
      | generate_call_notices |              |            |            | step 1 |
    Then Jarvis hears "The notice template"
    And no plan exists

  # E12 — investors already emailed are not emailed again
  Scenario: Emailing the rest of the notices
    Given "Demo Fund II" has a call notice template
    And "Demo Fund II" has the call "Call 4" with its notices made
    And the notices of "Call 4" are approved
    And "Call 4" is approved and "Arora Holdings" was emailed
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action            | call   |
      | send_call_notices | Call 4 |
    And Meera opens her plan
    Then the plan card shows "Email Call 4's notices to 1 investor"
    When Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the notices of "Call 4" were emailed to "Bluepeak"

  # E4, E14 — everything missing is asked for at once; X2, D7 — and what the page refuses is refused
  Scenario: What is missing, wrong or not allowed
    When Meera asks Jarvis to prepare:
      | action              | fund         |
      | create_capital_call | Demo Fund II |
    Then Jarvis hears "Percentage called is needed"
    And Jarvis hears "Due date is needed"
    When Meera asks Jarvis to prepare:
      | action              | fund         | percentage | due        |
      | create_capital_call | Demo Fund II | 110        | 2027-03-15 |
    Then Jarvis hears "The percentage must be more than 0 and at most 100."
    Given "Demo Fund II" has the call "Call 4" with its notices made
    When Meera asks Jarvis to prepare:
      | action               | call   |
      | approve_capital_call | Call 4 |
    Then Jarvis hears "You need the Approver role"
    And no plan exists

  # Changing a call: its dates and name only
  Scenario: Moving a due date
    Given "Demo Fund II" has the call "Call 4" with its notices made
    When Meera asks Jarvis to prepare:
      | action              | call   | due        |
      | update_capital_call | Call 4 | 2027-05-20 |
    And Meera opens her plan
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And "Call 4" is due "2027-05-20"

  # Phase 2, distributions as steps
  Scenario: A new distribution with a task, then its approval
    Given Meera is an approver
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action              | fund         | title          | date       | income   | details          |
      | create_distribution | Demo Fund II | Distribution 1 | 2027-03-15 | 10000000 |                  |
      | create_task         |              |                |            |          | Check the shares |
    And Meera opens her plan
    And Meera presses "Approve 2 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "2 of 2 done"
    And "Distribution 1" pays 2 investors
    When Meera asks Jarvis to prepare:
      | action              | distribution   | change                  |
      | change_distribution | Distribution 1 | approve                 |
      | change_distribution | Distribution 1 | mark payments completed |
    Then Jarvis hears "Only one change to a distribution can be in a plan."
    When Meera asks Jarvis to prepare:
      | action              | distribution   | change  |
      | change_distribution | Distribution 1 | approve |
    And Meera opens her plan
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And "Distribution 1" is approved by Meera
    When Meera asks Jarvis to prepare:
      | action              | distribution   | change                  |
      | change_distribution | Distribution 1 | mark payments completed |
    And Meera opens her plan
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And every payment of "Distribution 1" is completed
