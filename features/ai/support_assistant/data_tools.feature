# add-support-assistant — the data tools (card ④): the same MCP tools an external AI client gets, run
# in-process as the asking user, so they return only what she may see.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H7, H8, E14)
@rack_test @support_assistant
Feature: Support Assistant data tools

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H7 — Happy path: the tools offered are every MCP tool Meera may call, plus the code, guide,
  # past-message and escalation tools
  Scenario: Same tools as an AI client
    When Meera asks the Support Assistant "What can you look up?"
    Then the model was offered every MCP tool Meera may call
    And the model was offered "search_code, read_code, find_definition, list_code_dir, search_user_guides, search_past_messages, escalate_to_human"

  # H8 — Happy path: a lookup returns Golden Angels' rows only
  Scenario: Scoped rows
    Given Golden Angels' investor "Ravi Menon" committed to "Golden Angels Fund I" with folio "GA-7"
    And another firm "Blue Peak" has a commitment with folio "BP-9"
    And the model will look up "list_capital_commitments" with:
      """
      {}
      """
    And the model will answer:
      """
      ## Summary
      Golden Angels Fund I has one commitment.
      """
    When Meera asks the Support Assistant "List Fund I's commitments"
    Then the lookup "list_capital_commitments" returned "GA-7"
    And the lookup "list_capital_commitments" did not return "BP-9"
    And the Support Assistant answers "Golden Angels Fund I has one commitment."

  # E14 — Edge case: a tool Meera's role may not use is not offered
  Scenario: Tool not for this role
    Given the "list_funds" tool is not for Meera's role
    When Meera asks the Support Assistant "What funds do I have?"
    Then the model was not offered "list_funds"
    And the model was offered "list_capital_calls"
