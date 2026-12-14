# add-support-assistant-coverage, cards ③ and ⑦ — the Support Assistant is offered only the lookups whose
# area is open to the asking user, decided for each question; without a lookup it says it can't look those
# records up and offers escalation, never naming a switch.
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md (§ 1, § 7)
@support_assistant @ai
Feature: Support Assistant lookups follow the user's switches

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # X24 — Error case: without Deals, the assistant's instructions and answer name no area, switch or permission
  Scenario: Instructions name no switch
    Given Meera's module access leaves out "enable_deals"
    And the model will answer "I can't look up deal records for you here. Want me to pass this to CapHive support?"
    When Meera asks the Support Assistant "Why is Nova Robotics Series B stuck?"
    Then the model's instructions do not mention "enable_, module access, mcp_areas, Deals module"
    And the Support Assistant answers "I can't look up deal records for you here"

  # X5 — Error case: without Deals the model is offered no deal lookup, and says it can't look deals up here
  Scenario: Deal question without Deals
    Given Meera's module access leaves out "enable_deals"
    And the model will answer "I can't look up deal records for you here. Want me to pass this to CapHive support?"
    When Meera asks the Support Assistant "Why is Nova Robotics Series B stuck?"
    Then the model was not offered "list_deals, list_deal_pipeline, list_deal_steps"
    And the model was offered "list_funds, list_tasks"
    And the Support Assistant answers "I can't look up deal records for you here"

  # X6 — Error case: a deal lookup the model makes up is an unknown tool, and nothing is read
  Scenario: Model invents a gated call
    Given Meera's module access leaves out "enable_deals"
    And the model will look up "list_deals"
    And the model will answer "I can't look up deal records for you here."
    When Meera asks the Support Assistant "Which deals are open?"
    Then the lookup "list_deals" returned "unavailable tool"
    And nothing was written to the Support Assistant read log

  # H26 — Happy path: a pipeline lookup only reads, and the read is logged
  Scenario: Reads only, logged
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And the deal "Nova Robotics Series B" has the steps "Term sheet sent, Due diligence, Closing"
    And "Ravi Menon" is at "Term sheet sent" on the deal "Nova Robotics Series B", last contacted 15 days ago
    And the model will look up the pipeline of the deal "Nova Robotics Series B"
    And the model will answer "Ravi Menon has been at Term sheet sent for 15 days."
    When Meera asks the Support Assistant "Why is Nova Robotics Series B stuck?"
    Then the lookup "list_deal_pipeline" returned "Ravi Menon"
    And the read log has:
      | tool               | outcome | reason | flagged |
      | list_deal_pipeline | ok      |        | no      |
    And no deal, pipeline row or step was changed

  # E7 — Edge case: a switch turned on mid-conversation applies from the next question; the first answer stays
  Scenario: Feature switched on mid-conversation
    Given Golden Angels has the firm feature "enable_evergreen_funds" off
    And the model will answer "I can't look up open-ended fund records for you here."
    When Meera asks the Support Assistant "Why was Ravi's redemption only part paid?"
    Then the model was not offered "list_dealing_orders, get_evergreen_terms"
    Given Golden Angels has the firm feature "enable_evergreen_funds" on
    And the model will answer "Ravi's redemption was gated at 10%."
    When Meera asks the Support Assistant "And now?"
    Then the model was offered "list_dealing_orders, get_evergreen_terms"
    And the first question was not offered "list_dealing_orders"
    And the first answer still says "I can't look up open-ended fund records for you here."
