# add-sablon-template-check phase 3 — an external AI client gets the template lookup over /mcp with a bearer
# token, the same tool the Support Assistant calls in-process; there is no fix tool.
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md (E56)
@api
Feature: MCP check_document_template

  Background:
    Given there is a user "first_name=Meera" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And there is a fund "name=Golden Angels Fund I" for the entity
    And the fund has the template "FATCA check" made from "fatca_broken"

  # E56 — Edge case: the lookup is listed and works for an external client; nothing can fix a template
  Scenario: External client checks a template
    When the MCP client posts the JSON-RPC method "tools/list"
    Then the MCP reply should list the "check_document_template" tool
    And the MCP lookups do not include "fix_document_template"
    When the MCP client checks the template "FATCA check"
    Then the tool result names "\"problem_count\":7"
    And the tool result names "=investor_kyc.custom_fields.compare_ubo_no_gteq_3:if"
    And the template "FATCA check" has a stored check from the assistant lookup
