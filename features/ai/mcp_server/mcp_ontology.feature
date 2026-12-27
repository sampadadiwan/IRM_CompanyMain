@ai
Feature: MCP tool surfaces are generated from the ontology and match their models
  As an external AI client querying CapHive over MCP
  I want the tools' advertised attributes to match what the models actually support
  So that a guessed attribute fails loudly instead of silently returning unfiltered data

  # Ransack's ignore_unknown_conditions defaults to true and this app never overrides it, so
  # a condition on an attribute a model does not expose is DROPPED, not rejected: the tool
  # returned every row the user could see and the AI client presented that as a filtered
  # answer. The hand-written descriptions had several of these -- `status` and `verified` on
  # capital calls, `rule_for` on account entries, `text` on documents, `startup`/`proforma`
  # on portfolio investments -- plus sort keys Ransack ignores (`call_amount_cents desc`).
  # Both the descriptions and the validation now come from
  # app/packs/ai/mcp_server/ontology/*.yml.

  Background:
    Given there is a user "first_name=FM-Analyst" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And the user has the company_admin role

  Scenario: An attribute the model does not have is rejected, not silently ignored
    Given there is a capital call for the entity
    When I call the list_capital_calls MCP tool with query '{"status_eq": "active"}'
    Then the MCP response should be an error mentioning "approved"
    And the MCP response should not include the capital call

  Scenario: A physical column name is rejected with the queryable attribute to use instead
    Given there is a capital call for the entity
    When I call the list_capital_calls MCP tool with query '{"call_amount_cents_gt": 100}'
    Then the MCP response should be an error mentioning "call_amount"
    And the MCP response should not include the capital call

  Scenario: A predicate the field does not support is rejected
    When I call the list_capital_calls MCP tool with query '{"due_date_matches": "2024%"}'
    Then the MCP response should be an error mentioning "not an allowed predicate"

  Scenario: A sort key Ransack would ignore is rejected instead of silently unsorted
    When I call the list_capital_calls MCP tool with sort "call_amount_cents desc"
    Then the MCP response should be an error mentioning "not a sortable field"

  Scenario: A valid query still returns rows
    Given there is a capital call for the entity
    When I call the list_capital_calls MCP tool with query '{"due_date_lteq": "2099-12-31"}'
    Then the MCP response should not be an error
    And the MCP response should include the capital call

  # AEF-M1 — Error case: list_account_entries without fund_ids is refused, never totalled over every fund
  #   Why: an all-funds read of account_entries filled the prod IN database disk (2026-12-10)
  Scenario: Account entries are never totalled across every fund over MCP
    When I call the list_account_entries MCP tool with aggregate "count" and query '{"name_cont": "Fee"}'
    Then the MCP response should be an error mentioning "fund_ids"
    And the list_account_entries tool schema should require "fund_ids"

  # AEF-M2 — Error case: the in-app Fund Assistant reaches the same data manager, which refuses it too,
  #   including a fund list that holds only blanks
  Scenario Outline: The Fund Assistant cannot total account entries across every fund
    When the Fund Assistant totals account entries with fund_ids <fund_ids>
    Then the answer should be an error mentioning "fund_ids is required"

    Examples:
      | fund_ids |
      | none     |
      | []       |
      | [null]   |

  Scenario: The generated description does not advertise attributes that do not exist
    Then the list_capital_calls tool description should not offer "status" as a filter
    And the list_capital_calls tool description should not offer "verified" as a filter

  # The drift guards. These execute what every ontology advertises against the real models,
  # so a YAML that gets ahead of the schema fails here rather than in front of a client.
  # E53 — Edge case: covers the four compliance files too (openspec/changes/compliance-trust-and-daily-use/business-rules.md)
  Scenario: Every filter the ontology advertises actually filters
    Then every filter the ontology advertises works against its model

  # The filters a lookup accepts beyond the YAML are read from the model and its belongs_to links (McpModelFilters)
  Scenario: Every filter read from a model actually filters
    Then every filter read from a model works and none names personal data

  Scenario: Every sort key the ontology advertises actually sorts
    Then every sort option the ontology advertises is honoured by Ransack

  Scenario: Every aggregate and group_by field resolves to a real column
    Then every aggregate and group_by field the ontology advertises resolves to a column

  Scenario: Every scope the ontology describes is declared on its query object
    Then every scope the ontology describes is declared on its query object

  Scenario: Descriptions only cross-reference tools that exist
    Then every tool name referenced in a description exists

  # add-support-assistant-coverage, card ① — every lookup belongs to an area of CapHive, and a catalogue or
  # area map that gets it wrong does not load (business-rules.md § 1)

  # H1 — Happy path: every lookup names an area the area map defines
  Scenario: Every lookup belongs to a known area
    Then every MCP lookup belongs to a known area

  # X1 — Error case: a lookup that declares no area is refused when the catalogue loads, naming the lookup
  Scenario: A lookup without an area is refused
    Then a catalogue file whose lookup declares no area is refused, naming the lookup

  # X2 — Error case: an area name the area map does not define is refused, naming the area
  Scenario: An unknown area is refused
    Then a catalogue file naming the area "dealz" is refused, naming the area

  # X3 — Error case: an area map naming a switch that does not exist is refused, naming the area and switch
  Scenario: An unknown switch in the area map is refused
    Then an area map naming the user switch "enable_dealz" is refused, naming the area and the switch
