# add-support-assistant-coverage — the area gate. Every MCP lookup belongs to an area of CapHive and is
# offered only when that area is open to the user: the same firm and module switches that show the area's
# screens. External AI clients (/mcp) and the Support Assistant share the one gate (McpToolRegistry.for).
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md (§ 1, § 7)
@api @ai
Feature: MCP lookups follow the firm's and the user's switches

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"

  # E1 — Edge case: Account entries off for the firm removes only the account-entry lookups
  Scenario: Account entries off hides only its lookups
    Given Golden Angels has the firm feature "enable_account_entries" off
    Then the MCP lookups do not include "list_account_entries, explain_account_entry"
    And the MCP lookups include "list_capital_calls, list_notifications"

  # X23 — Error case: a record type in a switched-off area reads like a missing record, before any query
  Scenario: Deal history in a firm without Deals
    Given "Golden Angels" has the deal "Nova Robotics Series B" with a target of "25,00,00,000"
    And Golden Angels has the firm feature "enable_deals" off
    When the MCP client calls "list_record_history" about the Deal "Nova Robotics Series B"
    Then the tool result is an error naming "not found or no access"

  # H2 — Happy path: a user with Deals in a firm with Deals gets the fund and the deal lookups
  Scenario: Meera's lookups
    Then the MCP lookups include "list_funds, list_capital_calls, list_deals, list_deal_pipeline, list_deal_steps"

  # H3 — Happy path: a user whose module access leaves out Deals gets the fund lookups and no deal lookup
  Scenario: Kiran's lookups
    Given "Kiran Rao" is a Golden Angels employee without "enable_deals"
    And "Kiran" uses the MCP client
    Then the MCP lookups include "list_funds, list_capital_calls"
    And the MCP lookups do not include "list_deals, list_deal_pipeline, list_deal_steps"

  # H5 — Happy path: lookups with no switch stay listed whatever is off
  Scenario: Ungated lookups always listed
    Given Golden Angels has the firm feature "enable_deals" off
    And "Kiran Rao" is a Golden Angels employee without "enable_deals"
    And "Kiran" uses the MCP client
    Then the MCP lookups include "list_notifications, list_tasks, list_notice_templates, explain_notice_template"

  # E2 — Edge case: the firm's switch beats the user's own bit
  Scenario: Firm without Deals
    Given Golden Angels has the firm feature "enable_deals" off
    Then the MCP lookups do not include "list_deals, list_deal_pipeline, list_deal_steps"

  # E5 — Edge case: a Fund Advisor switched in gets what their grant on the firm gives, not their home firm's switches
  Scenario: Advisor's grant decides
    Given "Arun Shah" works at Blue Peak and is a Fund Advisor for Golden Angels with "enable_funds, enable_investors"
    And "Arun" switches into Golden Angels
    And "Arun" uses the MCP client
    Then the MCP lookups include "list_funds"
    And the MCP lookups do not include "list_deals, list_deal_pipeline"

  # E6 — Edge case: a group company's admin follows the group's own switches
  Scenario: Group company
    Given an admin of the group company "Golden Group" uses the MCP client
    Then the MCP lookups include "list_deals, list_deal_pipeline"

  # X4 — Error case: a lookup the gate leaves out answers like a lookup that does not exist
  Scenario: Gated lookup called by name
    Given "Kiran Rao" is a Golden Angels employee without "enable_deals"
    And "Kiran" uses the MCP client
    Then calling "list_deal_pipeline" by name gets the same error as an unknown lookup

  # H4 — Happy path: side-letter lookups follow the firm's side-letter agent switch
  Scenario: Side letters follow the agent switch
    Then the MCP lookups do not include "list_side_letters, list_side_letter_obligations"
    When Golden Angels has the side-letter agent on
    Then the MCP lookups include "list_side_letters, list_side_letter_obligations"

  # E3 — Edge case: a firm-only feature off removes its lookups for everyone in the firm
  Scenario: Firm-only feature off
    Given Golden Angels has the firm feature "enable_evergreen_funds" off
    Then the MCP lookups do not include "list_fund_navs, list_dealing_orders, list_dealing_days, get_evergreen_terms"

  # E4 — Edge case: open-ended lookups need the firm's feature AND the user's Funds access
  Scenario: Needs both
    Given Golden Angels has the firm feature "enable_evergreen_funds" on
    And "Kiran Rao" is a Golden Angels employee without "enable_funds"
    And "Kiran" uses the MCP client
    Then the MCP lookups do not include "list_fund_navs, list_dealing_orders, list_dealing_days, get_evergreen_terms"
    When Meera uses the MCP client again
    Then the MCP lookups include "list_fund_navs, list_dealing_orders, list_dealing_days, get_evergreen_terms"

  # X16 — Error case: the fund ledger off hides the journal lookup; the statements, on Account entries, stay
  Scenario: Ledger off, statements on
    Given Golden Angels has the firm feature "enable_fund_ledger" off
    And Golden Angels has the firm feature "enable_account_entries" on
    Then the MCP lookups do not include "list_ledger_journals"
    And the MCP lookups include "list_financial_statements, get_statement_checks"
