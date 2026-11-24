Feature: Simulated HubSpot and Dynamics 365
  Each CRM's simulator answers with the vendor's URLs, shapes and errors, so the connector is fully usable with no
  real account. Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has investors "Rhea Family Trust, Orion Pension"

  # H13 — Happy path: a simulated HubSpot sign-in through CapHive's copy of HubSpot's consent page
  @integrations @rack_test
  Scenario: H13 Simulated HubSpot sign-in
    Given HubSpot is not set up in this region
    When I try a simulated HubSpot connection and allow it
    Then the HubSpot connection "HubSpot · Simulated portal (simulated)" is connected with a company per investor

  # H14 — Happy path: fundraising marks a deal Closed won in the console; Sync now fetches it
  @integrations @rack_test
  Scenario: H14 Mark Closed won in the console
    Given my entity has a simulated HubSpot connection
    When I mark "Zeta — Fund II" won in the HubSpot console
    And I click Sync now on the HubSpot connection
    Then the HubSpot review list holds "Zeta — Fund II"

  # E14 — Edge case: HubSpot's properties in CapHive's common description
  @integrations @rack_test
  Scenario: E14 HubSpot describe shape
    Given my entity has a simulated HubSpot connection
    When the HubSpot client describes "p_caphive_commitment"
    Then the described HubSpot field "caphive_id" is an external id of type "string"
    And the described HubSpot field "paid" has type "double"
    And the described HubSpot field "caphive_note" has type "string"
