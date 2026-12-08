@integrations
Feature: Showcase scenarios for HubSpot and Dynamics 365
  Prepare adds a simulated HubSpot and Dynamics 365; each CRM has an "LP pays" and a "deal won" scenario that run
  CapHive's real event, delivery, fetch and accept paths. Worked examples:
  openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 5

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # H16 — Happy path: LP pays → HubSpot updated
  @integration_stubs @rack_test
  Scenario: H16 LP pays → HubSpot
    When I run all of the scenario "lp_pays_to_hubspot"
    Then the run of "lp_pays_to_hubspot" is "passed"

  # H17 — Happy path: Deal won → draft LP (HubSpot)
  @integration_stubs @rack_test
  Scenario: H17 Deal won → draft LP (HubSpot)
    When I run all of the scenario "deal_won_to_draft_lp_hubspot"
    Then the run of "deal_won_to_draft_lp_hubspot" is "passed"

  # H18 — Happy path: LP pays → Dynamics 365 updated
  @integration_stubs @rack_test
  Scenario: H18 LP pays → Dynamics
    When I run all of the scenario "lp_pays_to_dynamics"
    Then the run of "lp_pays_to_dynamics" is "passed"

  # H19 — Happy path: Opportunity won → draft LP (Dynamics 365)
  @integration_stubs @rack_test
  Scenario: H19 Opportunity won → draft LP (Dynamics)
    When I run all of the scenario "opportunity_won_to_draft_lp_dynamics"
    Then the run of "opportunity_won_to_draft_lp_dynamics" is "passed"

  # E17 — Edge case: a firm prepared before this change prepares again and gets both CRMs, keeping the rest
  @integration_stubs @rack_test
  Scenario: E17 Prepared before HubSpot and Dynamics 365
    Given the showcase was prepared before HubSpot and Dynamics 365
    When I open the Scenarios tab
    Then I should see "Prepare again"
    When I prepare the showcase
    Then Alpha's showcase has simulated HubSpot and Dynamics 365 connections and kept its Salesforce connection
