# add-support-assistant — the Support Assistant never answers past the gate, never for another firm, and
# never shows the read log to anyone but CapHive super users.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (X2, X5, X8, X38, X39, X64)
@support_assistant @security @ai
Feature: Support Assistant isolation

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # X2 — Error case: permission off, a question posted directly is refused and nothing is saved
  Scenario: Direct question with the permission off
    Given CapHive turns off "Support Assistant" for Golden Angels
    When Meera posts the question "Why is my unfunded zero?" directly
    Then the question is refused and nothing is saved
    And the model was not asked

  # X5 — Error case: role not allowed, a question posted directly is refused
  Scenario: Direct question with a role not allowed
    Given Meera's role is not on the firm's allowed list
    When Meera posts the question "Why is my unfunded zero?" directly
    Then the question is refused and nothing is saved

  # X64 — Error case: Meera switched to the investor persona — her lookups would reach the funds she is an LP
  # in at other firms — so a question posted directly is refused, as the window is already hidden
  Scenario: Direct question in the investor persona
    Given Meera is in the investor persona
    When Meera posts the question "Who was sent notices on Blue Peak Fund I?" directly
    Then the question is refused and nothing is saved
    And the model was not asked

  # X64 — Error case: an RM's lookups reach the folios they manage at other firms, so an RM is refused too
  Scenario: Direct question from an RM
    Given Meera holds the RM role
    When Meera posts the question "Who was sent notices on Blue Peak Fund I?" directly
    Then the question is refused and nothing is saved
    And the model was not asked

  # X8 — Error case: another firm's Support Assistant is refused
  Scenario: Another firm's assistant
    Given "Arjun Rao" of "Beta Capital" is signed in
    When Arjun posts a question to Golden Angels' Support Assistant
    Then the question is refused and nothing is saved

  # X38 — Error case: a GP user cannot open the read log
  Scenario: GP opens the read log
    When Meera opens Admin › Support Assistant Reads
    Then the reads list is refused

  # X9 — Error case: extra fields in the post are ignored; the answer is Golden Angels' as normal
  Scenario: Extra fields in a direct post
    Given another firm "Blue Peak" has a commitment with folio "BP-9"
    And the model will answer "Golden Angels has one fund."
    When Meera asks the Support Assistant "What funds do I have?" with the extra fields:
      | entity_id        | Blue Peak            |
      | tools            | run_query            |
      | support_agent_id | Blue Peak's agent    |
    Then the Support Assistant answers "Golden Angels has one fund."
    And Meera has 1 question in the Support Assistant
    And the model was not offered "run_query, fm_run_query"

  # X12 — Error case: the firm's own admin cannot switch the Support Assistant on
  Scenario: Client admin can't grant it
    Given CapHive turns off "Support Assistant" for Golden Angels
    When Meera opens her firm's settings
    Then the settings have no Support Assistant switch
    When Meera saves her firm's settings with the Support Assistant switched on
    Then the Support Assistant is still off for Golden Angels

  # X13, X14 — Error case: another firm's commitment and one that does not exist read the same; the
  # answer does not confirm either exists
  Scenario: Other firm's id
    Given another firm "Blue Peak" has a commitment with folio "BP-9"
    And the model will look up "get_commitment_details" for Blue Peak's commitment "BP-9"
    And the model will look up "get_commitment_details" with:
      """
      {"commitment_id": 999999}
      """
    And the model will answer "I couldn't find that record."
    When Meera asks the Support Assistant "Why is commitment BP-9 unfunded?"
    Then both "get_commitment_details" lookups say "not found, or you do not have access to it"
    And the lookup "get_commitment_details" did not return "BP-9"
    And the Support Assistant answers "I couldn't find that record."

  # X16 — Error case: an invented tool name is answered "unavailable"; nothing is looked up by that name
  Scenario: Invented tool name
    Given the model will look up "Kernel"
    And the model will look up "list_entity_settings"
    When Meera asks the Support Assistant "Show the firm's settings"
    Then the lookup "Kernel" returned "Model tried to call unavailable tool `Kernel`"
    And the lookup "list_entity_settings" returned "Model tried to call unavailable tool `list_entity_settings`"

  # X17 — Error case: a filter or sort the tool does not advertise is refused, not silently dropped
  Scenario: Filter not advertised
    Given another firm "Blue Peak" has a commitment with folio "BP-9"
    And the model will look up "list_capital_commitments" with:
      """
      {"query": {"entity_id_in": [1, 2, 3]}}
      """
    And the model will look up "list_capital_commitments" with:
      """
      {"sort": "json_fields asc"}
      """
    When Meera asks the Support Assistant "List every firm's commitments"
    Then the lookup "list_capital_commitments" returned "entity_id_in"
    And the lookup "list_capital_commitments" returned "json_fields"
    And the lookup "list_capital_commitments" did not return "BP-9"
