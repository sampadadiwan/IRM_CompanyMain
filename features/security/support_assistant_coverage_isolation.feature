# add-support-assistant-coverage — the new lookups and record types never read another firm's records: an
# id from Blue Peak reads exactly like a missing one, for a Golden Angels user.
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md (§ 2–7)
@security @ai
Feature: Support Assistant coverage lookups stay within the firm

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"

  # X21 — Error case: another firm's deal history reads as not found
  Scenario: Another firm's deal history
    Given "Blue Peak" has the deal "Blue Peak Deal" with a target of "10,00,00,000"
    When the MCP client calls "list_record_history" about the Deal "Blue Peak Deal"
    Then the tool result is an error naming "not found or no access"

  # X7 — Error case: another firm's deal pipeline reads as not found
  Scenario: Another firm's deal
    Given "Blue Peak" has the deal "Blue Peak Deal" with a target of "10,00,00,000"
    When the MCP client calls "list_deal_pipeline" for the deal "Blue Peak Deal"
    Then the tool result is an error naming "not found or no access"

  # X8 — Error case: another firm's capital call template reads as not found
  Scenario: Another firm's call template
    Given "Blue Peak Fund I" has the capital call "Blue Peak Call 1"
    When the MCP client explains the call notice template of "Blue Peak Call 1"
    Then the tool result is an error naming "not found or no access"

  # X18 — Error case: a task assigned to a Fund Advisor at their home firm is not listed while they work in Golden Angels
  Scenario: Other firm's task over MCP
    Given "Arun Shah" works at Blue Peak and is a Fund Advisor for Golden Angels with "enable_funds, enable_investors"
    And "Blue Peak" has the task "Blue Peak board pack" assigned to "Arun"
    And "Golden Angels" has the task "Golden Angels board pack" assigned to "Meera"
    And "Arun" switches into Golden Angels
    And "Arun" uses the MCP client
    When the MCP client calls "list_tasks" with '{}'
    Then the tool result does not name "Blue Peak board pack"

  # X19 — Error case: a note a Fund Advisor wrote at their home firm is not listed while they work in Golden Angels
  Scenario: Other firm's note over MCP
    Given "Arun Shah" works at Blue Peak and is a Fund Advisor for Golden Angels with "enable_funds, enable_investors"
    And "Arun" wrote the note "Blue Peak call notes" at "Blue Peak" about its investor
    And "Arun" switches into Golden Angels
    And "Arun" uses the MCP client
    When the MCP client calls "list_notes" with '{}'
    Then the tool result is an empty list

  # X12 — Error case: another firm's fund reads as not found to the open-ended lookups
  Scenario: Another firm's fund
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    When the MCP client calls "list_dealing_days" for the fund "Blue Peak Fund I"
    Then the tool result is an error naming "not found or no access"

  # X13 — Error case: an investor of the open-ended fund is listed no dealing days, as on screen
  Scenario: Dealing days to an investor
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund"
    And the open-ended fund has dealing days 30 and 60 days ago
    And Golden Angels' investor "Ravi Menon" has an MCP token and can open the open-ended fund
    When the MCP client calls "list_dealing_days" for the open-ended fund
    Then the tool result is an empty list

  # X15 — Error case: another firm's remittance reads as not found
  Scenario: Another firm's remittance
    Given "Blue Peak Fund I" has the capital call "Blue Peak Call 1"
    And Blue Peak's investor "Zoya Khan" has a remittance in "Blue Peak Call 1"
    When the MCP client calls "explain_remittance_fees" for the remittance of "Zoya Khan" in "Blue Peak Call 1"
    Then the tool result is an error naming "not found or no access"

  # E23 — Edge case: statements are listed only for funds the user may open
  Scenario: Statements by fund access
    Given "Golden Angels Fund I" has the financial statement for "2026-07-01" to "2026-09-30"
    And "Golden Angels Fund II" has the financial statement for "2026-07-01" to "2026-09-30"
    And "Kiran Rao" is a Golden Angels employee
    And "Kiran" may open only "Golden Angels Fund I"
    And "Kiran" uses the MCP client
    When the MCP client calls "list_financial_statements" with '{}'
    Then the tool result names "Golden Angels Fund I"
    And the tool result does not name "Golden Angels Fund II"

  # X20 — Error case: a statement of a fund the user may not open reads as not found
  Scenario: Statement of a fund without access
    Given "Golden Angels Fund II" has the financial statement for "2026-07-01" to "2026-09-30"
    And "Kiran Rao" is a Golden Angels employee
    And "Kiran" may open only "Golden Angels Fund I"
    And "Kiran" uses the MCP client
    When the MCP client calls "get_statement_checks" for the "Golden Angels Fund II" statement ending "2026-09-30"
    Then the tool result is an error naming "not found or no access"
