Feature: KYC Doc Extractor Agent Config UI
  As a fund operations admin
  I want to configure cross-verification and freshness rules on the doc extractor agent
  So that the agent knows which documents to compare and what age limits to enforce

  # The config UI extends each extraction rule row with two sub-rows:
  # 1. Cross-Verify — checkbox + document label input + prompt textarea
  # 2. Doc Age Limit — checkbox + max_age_months numeric input
  # Both sub-rows toggle visibility and serialise into json_fields via Stimulus.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And the entity has an active employee
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Cross-verify config persists ────────────────────────────────────
  Scenario: Configuring cross-verify on a rule persists after save
    Given I am on the doc extractor agent config page
    When I add an extraction rule for "PAN Card" extracting "PAN"
    And I enable cross-verify on that rule
    And I set the cross-verify document to "CML"
    And I set the cross-verify prompt to "Extract the PAN number from this CML"
    And I save the agent config
    Then the saved config should have cross_verify_doc "CML" for the PAN rule
    And the saved config should have cross_verify_prompt "Extract the PAN number from this CML" for the PAN rule

  # ── H2: Freshness config persists ───────────────────────────────────────
  Scenario: Configuring freshness check on a rule persists after save
    Given I am on the doc extractor agent config page
    When I add an extraction rule for "Board Resolution" extracting "board_res_date"
    And I enable freshness check on that rule
    And I set max age months to 6
    And I save the agent config
    Then the saved config should have check_freshness true for the board_res_date rule
    And the saved config should have max_age_months 6 for the board_res_date rule

  # ── H3: Both features together ─────────────────────────────────────────
  Scenario: Configuring both cross-verify and freshness on the same rule
    Given I am on the doc extractor agent config page
    When I add an extraction rule for "PAN Card" extracting "PAN"
    And I enable cross-verify on that rule with document "CML"
    And I enable freshness check on that rule with max age 12
    And I save the agent config
    Then the saved config should have cross_verify_doc "CML" for the PAN rule
    And the saved config should have check_freshness true for the PAN rule
    And the saved config should have max_age_months 12 for the PAN rule

  # ── E1: Extraction-only rule has no cross-verify or freshness keys ─────
  Scenario: Rule without cross-verify or freshness saves only basic fields
    Given I am on the doc extractor agent config page
    When I add an extraction rule for "PAN Card" extracting "PAN"
    And I save the agent config without enabling cross-verify or freshness
    Then the saved config for the PAN rule should not have cross_verify_doc
    And the saved config for the PAN rule should not have check_freshness

  # ── E2: Removing a rule also removes its sub-rows ──────────────────────
  Scenario: Removing a rule removes cross-verify and freshness sub-rows
    Given I am on the doc extractor agent config page
    And there is an existing rule for "PAN Card" with cross-verify enabled
    When I remove the PAN Card rule
    Then the cross-verify sub-row for PAN Card should not be visible
    And the freshness sub-row for PAN Card should not be visible

  # ── E3: Toggle cross-verify shows/hides inputs ─────────────────────────
  Scenario: Toggling cross-verify checkbox shows and hides the input fields
    Given I am on the doc extractor agent config page
    And there is an existing rule for "PAN Card"
    When I check the cross-verify checkbox for PAN Card
    Then the cross-verify document input should be visible
    And the cross-verify prompt textarea should be visible
    When I uncheck the cross-verify checkbox for PAN Card
    Then the cross-verify document input should be hidden
    And the cross-verify prompt textarea should be hidden
