# add-support-assistant — asking and answering (card ① Chat window, card ③ Assistant): the answer runs
# in a background job, shows the steps it took, and says which app version and data time it was based on.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H3, E2, E7, E9, E12, E40)
@support_assistant @ai
Feature: Support Assistant answers

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H3 — Happy path: a "why" question is answered from the data and the code, in the answer layout, with
  # the steps taken and the version line
  Scenario: A why question is answered
    Given the model will look up "list_funds"
    And the model will look up "find_definition" with:
      """
      {"name": "CapitalCommitment#unfunded_amount"}
      """
    And the model will look up "read_code" with:
      """
      {"path": "app/packs/funds/models/capital_commitment.rb", "from": 1, "to": 6}
      """
    And the model will answer:
      """
      ## Summary
      The unfunded amount is the commitment less everything called so far, so it is zero once the whole commitment is called.

      ## Key figures
      - **Committed:** ₹1,20,00,000
      - **Called:** ₹1,20,00,000
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "the commitment less everything called so far"
    And the answer says it is based on app version "test0001"
    And the answer recorded the steps "Looking up funds › Reading how the app works this out"
    And the lookup "list_funds" returned "Golden Angels Fund I"
    And the lookup "find_definition" returned "app/packs/funds/models/capital_commitment.rb:4 (method)"

  # E5 — Edge case: past the 50 lookups the question ends with an answer; it is not passed to support
  Scenario: More lookups than the limit
    Given the model will look up "list_funds" 51 times
    And the model will answer "## Summary\nThe fund has one open call."
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The fund has one open call"
    And the model was asked for its last answer
    And the conversation is not escalated

  # D7, X15 — the chat offers the MCP lookups and the code tools, never the SQL tool
  Scenario: The tools offered
    When Meera asks the Support Assistant "What funds do I have?"
    Then the model was offered "list_funds, search_code, read_code, find_definition, list_code_dir"
    And the model was not offered "fm_run_query, run_query"

  # E2 — Edge case: Ask pressed twice sends one question
  Scenario: Double submit
    When Meera presses Ask twice on "Why is my unfunded zero?"
    Then Meera has 1 question in the Support Assistant

  # E7 — Error case: the AI service fails; "Not answered" with the reason
  Scenario: The AI service fails
    Given the AI service fails
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the answer is "Not answered" with "The AI service could not answer"
    And the answer has no version line

  # X55 — Error case: the turn crashes before any answer is saved; it is closed at once as "Not answered",
  # not left on "Investigating…" until the housekeeping sweep
  Scenario: The turn crashes
    Given Meera's question "Why is call 3 open?" is waiting to be answered
    And the chat cannot be set up
    When the waiting answer runs and crashes
    Then the waiting answer reads "Something went wrong while answering. Please try again."

  # E9 — Edge case: 2,000 characters are accepted, 2,001 are refused with the question kept
  Scenario: Question length
    When Meera asks the Support Assistant a question of 2000 characters
    Then the Support Assistant answers "Answered."
    When Meera asks the Support Assistant a question of 2001 characters
    Then the question is refused with "Question is too long (2,000 characters at most)"
    And Meera has 1 question in the Support Assistant

  # E40 — Edge case: the 51st question of the day is refused
  Scenario: Daily limit
    Given Meera has asked 50 questions today
    When Meera asks the Support Assistant "One more?"
    Then the question is refused with "You've reached today's limit of 50 questions"
    And Meera has 50 questions in the Support Assistant

  # X70 — Error case: deleting the day's conversations does not give questions back
  Scenario: Deleting conversations keeps the count
    Given Meera has asked 50 questions today
    When Meera deletes all her Support Assistant conversations
    And Meera asks the Support Assistant "One more?"
    Then the question is refused with "You've reached today's limit of 50 questions"
    And Meera has 0 questions in the Support Assistant

  # E12 — Edge case: no code copy on this server; the code tools say so and the answer still comes
  Scenario: No code copy
    Given there is no code copy on this server
    And the model will look up "search_code" with:
      """
      {"query": "unfunded"}
      """
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "Answered."
    And the lookup "search_code" returned "The code is not available right now"

  # H6 — Happy path: the answer can be rated, and asking for a person escalates as before
  Scenario: Feedback and escalation
    Given the model will look up "escalate_to_human" with:
      """
      {"reason": "customer_requested", "summary": "Meera asked to talk to the support team about her unfunded amount."}
      """
    And the model will answer "I've passed this to the CapHive support team; they'll get back to you."
    When Meera asks the Support Assistant "Can I talk to someone from support?"
    Then the Support Assistant answers "I've passed this to the CapHive support team"
    And the conversation is escalated for "customer_requested"
    When Meera rates the Support Assistant's answer "positive"
    Then the Support Assistant's answer is rated "positive"

  # E42 — Edge case: a second question while one is still being answered is refused; no second turn
  Scenario: Second question while one runs
    Given Meera's question "Why is call 3 open?" is waiting to be answered
    When Meera opens the Support Assistant
    Then Meera cannot press Ask
    When Meera asks "And call 4?" from another tab
    Then the question is refused with "The last question is still being answered. Please wait for it, then ask again."
    And Meera has 1 question in the Support Assistant
    And the model was not asked

  # E45 — Edge case: a new conversation (no messages yet) can be asked straight away; Ask is never
  # drawn disabled there (found 2026-12-06: it was, because "nothing running" was written as blank)
  Scenario: Ask in a new conversation
    Given the model will answer "The management fee is 2% a year of the commitment."
    When Meera opens her dashboard
    And Meera opens the Support Assistant
    Then Meera can press Ask
    When Meera asks the Support Assistant "How is the management fee worked out for Golden Angels Fund I?"
    Then the Support Assistant answers "The management fee is 2% a year of the commitment."
    And Meera has 1 question in the Support Assistant
