# Deals by plan: what the card says a move sets off, what is saved, and what is refused.
# The tool calls are posted as the panel posts them; Gemini is never called. Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @javascript
Feature: Jarvis plans for deals

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital uses deals
    And the deal "Northwind" with the investor "Arora Holdings"
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H14, D3 — a deal and its first investor, one click
  Scenario: A new deal with an investor in it
    Then Jarvis is offered "move_deal_stage"
    And every lookup the actions name is one Jarvis has
    And Jarvis is not offered "record_loan_draw"
    When Meera asks Jarvis to prepare:
      | action            | name       | in deal | investor       | amount    |
      | create_deal       | Eastgate   |         |                | 200000000 |
      | add_deal_investor |            | step 1  | Arora Holdings | 50000000  |
    And Meera opens her plan
    Then the plan card shows "Create the deal Eastgate"
    And the plan card shows "Add Arora Holdings to Eastgate"
    And the plan card shows "They get no access to the deal and are not emailed."
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And the deal "Eastgate" is for 200000000, with "Arora Holdings" at its first step

  # H15 — moving on: the step left is done, and the new one's tasks are made. A click is enough: nobody is emailed
  Scenario: Moving an investor to a later step
    Given the deal step "Business Plan" gives the tasks "Read the plan, Call the founders"
    When Meera asks Jarvis to prepare:
      | action          | deal investor  | to_step       |
      | move_deal_stage | Arora Holdings | Business Plan |
    And Meera opens her plan
    Then the plan card shows "Pre Term Sheet Memo is marked as done."
    And the plan card shows "Information Memorandum is skipped, and stays not done."
    And the plan card shows "2 tasks of that step are given to you: Read the plan and Call the founders."
    When Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And "Arora Holdings" is at the deal step "Business Plan"
    And the deal step "Pre Term Sheet Memo" of "Arora Holdings" is done
    And the deal step "Information Memorandum" of "Arora Holdings" is not done
    And there is a task "Call the founders"

  # H16, D6 — the same action needs the passkey where the step emails the investor
  Scenario: A step that emails the investor needs the passkey
    Given the deal step "Information Memorandum" emails the investor
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action          | deal investor  |
      | move_deal_stage | Arora Holdings |
    And Meera opens her plan
    Then the plan card shows "The investor's contacts are emailed that they moved to Information Memorandum."
    And the plan card shows "Passkey needed: step 1 emails the investor."
    When Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And "Arora Holdings" is at the deal step "Information Memorandum"

  # E19 — the step starts emailing the investor after the card was made: the click is not enough any more
  Scenario: A step starts emailing the investor while the card is open
    When Meera asks Jarvis to prepare:
      | action          | deal investor  |
      | move_deal_stage | Arora Holdings |
    And Meera opens her plan
    And the deal step "Information Memorandum" emails the investor
    And Meera presses "Approve 1 step" on the plan
    Then the plan card shows "Passkey needed: step 1 emails the investor."
    And "Arora Holdings" is at the deal step "Pre Term Sheet Memo"

  # H17 — a step's own values, and marking the step they are on
  Scenario: Marking a step as done
    When Meera asks Jarvis to prepare:
      | action               | deal investor  | deal_step              | done | due_date   |
      | update_deal_activity | Arora Holdings | Information Memorandum |      | 2027-05-20 |
      | update_deal_activity | Arora Holdings | Pre Term Sheet Memo    | yes  |            |
    And Meera opens her plan
    Then the plan card shows "Arora Holdings moves on to Information Memorandum."
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And the deal step "Pre Term Sheet Memo" of "Arora Holdings" is done
    And "Arora Holdings" is at the deal step "Information Memorandum"

  # E20 — refused at planning, with what to do instead
  Scenario: Moves that can't be made
    Given the deal step "Pre Term Sheet Memo" needs a document from "Arora Holdings"
    When Meera asks Jarvis to prepare:
      | action          | deal investor  |
      | move_deal_stage | Arora Holdings |
    Then Jarvis hears "Pre Term Sheet Memo can't be marked as done"
    When Meera asks Jarvis to prepare:
      | action          | deal investor  | to_step   |
      | move_deal_stage | Arora Holdings | Signature |
    Then Jarvis hears "Northwind has no step called Signature."
    When Meera asks Jarvis to prepare:
      | action            | in deal   | investor       |
      | add_deal_investor | Northwind | Arora Holdings |
    Then Jarvis hears "Arora Holdings is already in Northwind."
    Given deals at Demo Capital must have a "Sector"
    When Meera asks Jarvis to prepare:
      | action      | name     | amount    |
      | create_deal | Eastgate | 200000000 |
    Then Jarvis hears "Sector"
    And no plan exists
