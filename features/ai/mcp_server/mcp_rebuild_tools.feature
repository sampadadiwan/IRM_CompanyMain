# add-jarvis-slow-brain phase 4 — the two rebuild tools, called over /mcp as an external AI client calls them (the Support Assistant and
# Jarvis's deep runs get the same tools in-process). Both only read: arithmetic on stored values, never the formula run again.
# Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 4 (H314, H315, E352, E354–E356, X319).
# Amounts are shown in the money format of the ledger (western grouping here: 3,150,000.00 rupees is the design's ₹31,50,000.00).
@api @ai
Feature: MCP rebuild tools

  Background:
    Given there is a user "first_name=Meera" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token

  Scenario: Both tools are offered to external clients
    When the MCP client posts the JSON-RPC method "tools/list"
    Then the MCP reply should list the "recompute_account_entry" tool
    And the MCP reply should list the "explain_commitment_balance" tool

  # E356 — Ontology drift guard: the two new ontologies are loaded and every filter, sort and aggregate they advertise works
  # (the full ~1400-condition sweep lives in mcp_ontology.feature; running the same steps here fails this file when a rebuild YAML drifts)
  Scenario: The rebuild ontologies pass the drift guard
    Then the ontology includes "account_entry_recompute" and "commitment_balance"
    And every filter the ontology advertises works against its model
    And every sort option the ontology advertises is honoured by Ransack

  # H314 — Happy path: the fee is worked out again from its stored rate, base and days, less the adjustment
  Scenario: Ledger entry rebuilt
    Given Kotak's Q3 fee entry of 3150000 rupees was recorded from 2.25% of 56,00,00,000 rupees for 92 days less an adjustment
    When the MCP client rebuilds Kotak's fee entry
    Then the tool result names "0.0225 × ₹560,000,000.00 × 92 ÷ 365 = ₹3,175,890.41"
    And the tool result names "₹-25,890.41"
    And the rebuilt entry reads "₹3,150,000.00" for recomputed, "₹3,150,000.00" for recorded and "₹0.00" for difference
    And the rebuilt entry has 2 lines

  # E355 — Edge case: the entry says more than its own breakdown gives; the difference is shown
  Scenario: Rebuild differs from the record
    Given Kotak's Q3 fee entry of 3160000 rupees was recorded from 2.25% of 56,00,00,000 rupees for 92 days less an adjustment
    When the MCP client rebuilds Kotak's fee entry
    Then the rebuilt entry reads "₹3,150,000.00" for recomputed, "₹3,160,000.00" for recorded and "₹-10,000.00" for difference

  # E354 — Edge case: a formula shape the tool does not recognise is not guessed at
  Scenario: Formula shape not recognised
    Given Kotak's Q3 fee entry was recorded from a formula with nested conditions
    When the MCP client rebuilds Kotak's fee entry
    Then the tool result names "can't rebuild this entry"
    And the rebuilt entry was not rebuilt

  Scenario: Nothing recorded to rebuild from
    Given Kotak's Q3 fee entry has no breakdown recorded
    When the MCP client rebuilds Kotak's fee entry
    Then the rebuilt entry was not rebuilt
    And the tool result names "recorded no values"

  # E352 — Edge case: a rebuild is a handful of queries, not one per line
  Scenario: Query budget
    Given Kotak's Q3 fee entry of 3150000 rupees was recorded from 2.25% of 56,00,00,000 rupees for 92 days less an adjustment
    When the MCP client rebuilds Kotak's fee entry
    Then that lookup runs at most 4 database queries

  # X319 — Error case: another firm's entry reads as not found
  Scenario: Rebuild of an entry the user cannot see
    Given Blue Peak has a fee entry of 3150000 rupees
    When the MCP client rebuilds Blue Peak's fee entry
    Then the tool result is an error naming "not found or no access"

  # H315 — Happy path: called is both calls, collected only the verified one, uncalled committed less called
  Scenario: Commitment balance
    Given Arora Holdings committed 25000000 rupees to Fund II, called 8000000 rupees verified in Call 3 and 8500000 rupees unverified in Call 4
    When the MCP client explains Arora's commitment balance
    Then the balance reads committed "₹25,000,000.00", called "₹16,500,000.00", collected "₹8,000,000.00" and uncalled "₹8,500,000.00"
    And the balance lists 2 remittances
    And the tool result names "Call 4"

  # (same rule as the scenario above) — Error case: another firm's commitment reads as not found
  Scenario: Balance of a commitment the user cannot see
    Given Blue Peak has a commitment of 10000000 rupees
    When the MCP client explains Blue Peak's commitment balance
    Then the tool result is an error naming "not found or no access"
