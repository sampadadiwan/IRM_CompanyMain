# What Jarvis may not put in a plan. Nothing here reaches a screen: the answer goes to the model. Gemini is never called.
# Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @rack_test
Feature: Jarvis plan refusals

  Background:
    Given Demo Capital has the outbox on
    And "Arjun Rao" is a company admin of "Demo Capital"
    And "Arjun Mehta" is a company admin of "Demo Capital"
    # Meera last: this step makes the person it adds the one who acts
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # E3, E4, E14, X1 and values an action does not take
  Scenario: Requests that become a question or a refusal
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "create_task", "values": {"details": "Call Arora", "assigned_to": "Arjun"}}]}
    Then the answer for the model says "Which Arjun: Arjun Mehta or Arjun Rao?"
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "create_task", "values": {"assigned_to": "me"}}]}
    Then the answer for the model says "What to do is needed. If a value is missing"
    # Every gap in every step comes back together, so the user is asked once
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "create_task", "values": {"assigned_to": "Arjun"}}, {"action": "create_note", "values": {}}]}
    Then the answer for the model says "What to do is needed. Which Arjun: Arjun Mehta or Arjun Rao? Step 2: "
    And the answer for the model says "ask the user for ALL of it in ONE short question"
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "delete_task", "values": {"task_id": "1"}}]}
    Then the answer for the model says "there is no action delete_task"
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "create_task", "values": {"details": "Call Arora", "entity_id": "1"}}]}
    Then the answer for the model says "create_task does not take entity_id"
    And no plan exists

  # H4, D3 — "step 2" goes on meaning the same step when others go, and a step that needs a removed one goes with it
  Scenario: Steps that need another step
    When Jarvis calls "suggest_plan" with {"steps": [{"action": "create_note", "values": {"details": "Note"}}, {"action": "background_task", "values": {"details": "Call Arora"}}, {"action": "background_task", "values": {"details": "Call Bluepeak"}}]}
    And Jarvis calls "revise_plan" with {"remove": [1], "add": [{"action": "follow_up", "values": {"task_id": "step 2"}}]}
    Then the plan says "3. Follow up | Follow up on Call Arora"
    When Jarvis calls "revise_plan" with {"remove": [1], "changes": [{"step": 3, "values": {"task_id": "step 1"}}]}
    Then the answer for the model says "Step 3 needs step 1, which would be removed."
    When Jarvis calls "revise_plan" with {"remove": [1]}
    Then the answer for the model says "Step 3 went too: it needed a step you removed."
    And the plan says "1. Create a task | \"Call Bluepeak\""

  # X2 — blanking is removal
  Scenario: Clearing a value
    Given Meera has a task "Send the Q3 pack" due "2027-01-15"
    When Jarvis is asked to clear the text of the task "Send the Q3 pack"
    Then the answer for the model says "can't be cleared"
    And no plan exists

  # Another firm's record reads like a missing one
  Scenario: A task of another firm
    Given another firm has a task "Secret"
    When Jarvis is asked to complete the task "Secret"
    Then the answer for the model says "That task was not found"
    And no plan exists

  # An id is checked like a name: the card must be able to say who gets the task
  Scenario: A task for someone outside the firm
    When Jarvis is asked to give CapHive support a task
    Then the answer for the model says "that person is not at your firm"
    And no plan exists

  # X7
  Scenario: CapHive support signed in as Meera
    Then CapHive support signed in as Meera has no plan tools
