@integrations
Feature: The shared CRM layer — HubSpot and Dynamics 365 beside Salesforce
  Each CRM connector brings its own defaults and words; the catalogue, Fields tab and mapping check use them.
  Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: without the region's apps, both CRMs are listed and offer a simulated connection
  @integration_stubs @rack_test
  Scenario: H1 Listed, not set up
    Given HubSpot is not set up in this region
    And Dynamics 365 is not set up in this region
    When I open the Integrations page
    Then the systems "hubspot, dynamics" are not set up in this region, with a simulated connection offered

  # E1 — Edge case: each connection starts from its own CRM's default mapping
  @integration_stubs @rack_test
  Scenario: E1 Each CRM's defaults
    Given my entity has investors "Rhea Family Trust"
    And my entity has a simulated Salesforce connection
    And my entity has a simulated HubSpot connection
    And my entity has a simulated Dynamics 365 connection
    Then the Fields tabs show:
      | Salesforce   | CapHive_Commitment__c | IsWon = true          |
      | HubSpot      | p_caphive_commitment  | dealstage = closedwon |
      | Dynamics 365 | cap_commitment        | statecode = 1         |

  # X1 — Error case: the mapping check names the CRM
  @integration_stubs @rack_test
  Scenario: X1 Check names the CRM
    Given my entity has a simulated HubSpot connection
    When I load the fields of "nope_object" on the HubSpot Fields tab
    Then the Fields tab says "HubSpot has no object nope_object"
