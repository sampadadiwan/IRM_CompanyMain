@integrations
Feature: Simulated HubSpot and Dynamics 365
  Each CRM's simulator answers with the vendor's URLs, shapes and errors, so the connector is fully usable with no
  real account. Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has investors "Rhea Family Trust, Orion Pension"

  # H13 — Happy path: a simulated HubSpot sign-in through CapHive's copy of HubSpot's consent page
  @integration_stubs @rack_test
  Scenario: H13 Simulated HubSpot sign-in
    Given HubSpot is not set up in this region
    When I try a simulated HubSpot connection and allow it
    Then the HubSpot connection "HubSpot · Simulated portal (simulated)" is connected with a company per investor

  # H14 — Happy path: fundraising marks a deal Closed won in the console; Sync now fetches it
  @integration_stubs @rack_test
  Scenario: H14 Mark Closed won in the console
    Given my entity has a simulated HubSpot connection
    When I mark "Zeta — Fund II" won in the HubSpot console
    And I click Sync now on the HubSpot connection
    Then the HubSpot review list holds "Zeta — Fund II"

  # E14 — Edge case: HubSpot's properties in CapHive's common description
  @integration_stubs @rack_test
  Scenario: E14 HubSpot describe shape
    Given my entity has a simulated HubSpot connection
    When the HubSpot client describes "p_caphive_commitment"
    Then the described HubSpot field "caphive_id" is an external id of type "string"
    And the described HubSpot field "paid" has type "double"
    And the described HubSpot field "caphive_note" has type "string"

  # H15 — Happy path: fundraising closes an opportunity as won in the console; Sync now fetches it
  @integration_stubs @rack_test
  Scenario: H15 Close as won in the console
    Given my entity has a simulated Dynamics 365 connection
    When I mark "Zeta — Fund II" won in the Dynamics 365 console
    And I click Sync now on the Dynamics 365 connection
    Then the Dynamics 365 review list holds "Zeta — Fund II"

  # E15 — Edge case: Dataverse's table definition in CapHive's common description
  @integration_stubs @rack_test
  Scenario: E15 Dynamics describe shape
    Given my entity has a simulated Dynamics 365 connection
    When the Dynamics 365 client describes "cap_commitment"
    Then the described Dynamics 365 field "cap_caphiveid" is an external id of type "string"
    And the described Dynamics 365 field "cap_accountid" is a lookup to "Account"
    And the described Dynamics 365 field "cap_paid" has type "currency"

  # E16 — Edge case: OData the simulator doesn't implement is refused, never ignored
  @integration_stubs @rack_test
  Scenario: E16 Unsupported OData refused
    Given my entity has a simulated Dynamics 365 connection
    When the simulated Dynamics 365 is asked for opportunities with the filter "startswith(name,'Z')"
    Then it answers 400 with Dataverse's error "The function 'startswith' is not supported."

  # X12 — Error case: an unknown token is refused by both simulators; nothing reaches the network
  @integration_stubs @rack_test
  Scenario: X12 Unknown token
    Given my entity has a simulated HubSpot connection
    And my entity has a simulated Dynamics 365 connection
    When a request with an unknown token reaches the simulated HubSpot and the simulated Dynamics 365
    Then both answer 401 and no request left CapHive for either CRM
