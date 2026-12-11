Feature: KYC Doc Extractor Agent Config Persistence
  As a fund operations admin
  I want cross-verification and freshness rules to persist correctly in the agent config
  So that the agent knows which documents to compare and what age limits to enforce

  # Tests that extraction_rules JSON structure correctly stores cross-verify and
  # freshness settings. Config UI rendering is verified by the Stimulus controller;
  # these scenarios verify the data layer contract the UI depends on.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And the entity has an active employee
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Cross-verify config persists ────────────────────────────────────
  @rack_test
  Scenario: Configuring cross-verify on a rule persists after save
    Given the extractor config has a rule for "PAN Card" extracting "PAN" with cross-verify doc "CML" and prompt "Extract the PAN number from this CML"
    Then the saved extraction rules should have cross_verify_doc "CML" for target "PAN"
    And the saved extraction rules should have cross_verify_prompt "Extract the PAN number from this CML" for target "PAN"

  # ── H2: Freshness config persists ───────────────────────────────────────
  @rack_test
  Scenario: Configuring freshness check on a rule persists after save
    Given the extractor config has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    Then the saved extraction rules should have check_freshness true for target "board_res_date"
    And the saved extraction rules should have max_age_months 6 for target "board_res_date"

  # ── H3: Both features together ─────────────────────────────────────────
  @rack_test
  Scenario: Configuring both cross-verify and freshness on the same rule
    Given the extractor config has a rule for "PAN Card" extracting "PAN" with cross-verify doc "CML" and freshness max 12 months
    Then the saved extraction rules should have cross_verify_doc "CML" for target "PAN"
    And the saved extraction rules should have check_freshness true for target "PAN"
    And the saved extraction rules should have max_age_months 12 for target "PAN"

  # ── E1: Extraction-only rule has no cross-verify or freshness keys ─────
  @rack_test
  Scenario: Rule without cross-verify or freshness saves only basic fields
    Given the extractor config has a rule for "PAN Card" extracting "PAN" without cross-verify or freshness
    Then the saved extraction rules should not have cross_verify_doc for target "PAN"
    And the saved extraction rules should not have check_freshness for target "PAN"

  # ── E2: Removing a rule clears its config ──────────────────────────────
  @rack_test
  Scenario: Removing a rule removes its cross-verify and freshness config
    Given the extractor config has a rule for "PAN Card" extracting "PAN" with cross-verify doc "CML" and prompt "Extract PAN"
    When the rule for target "PAN" is removed from the config
    Then the saved extraction rules should have no rule for target "PAN"

  # ── E3: Multiple rules for same document ───────────────────────────────
  @rack_test
  Scenario: Multiple rules for the same document each keep their own config
    Given the extractor config has a rule for "PAN Card" extracting "PAN" with cross-verify doc "CML" and prompt "Extract PAN"
    And the extractor config has a rule for "PAN Card" extracting "full_name" with freshness check max 12 months
    Then the saved extraction rules should have cross_verify_doc "CML" for target "PAN"
    And the saved extraction rules should have check_freshness true for target "full_name"
