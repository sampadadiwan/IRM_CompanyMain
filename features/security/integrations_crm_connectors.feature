@integrations @security
Feature: HubSpot and Dynamics 365 — isolation and sign-in safety
  Worked examples: openspec/changes/crm-connectors-hubspot-dynamics/business-rules.md (X7, X13–X16);
  read-back: openspec/changes/crm-two-way-read-back/business-rules.md (X1, X2)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has investors "Rhea Family Trust"

  # X13 — Error case: another firm's admin can't change this firm's HubSpot connection
  @security @integration_stubs @rack_test
  Scenario: X13 Another firm's connection
    Given my entity has a simulated HubSpot connection
    When an admin of another firm posts Suggest, Send all figures and a field mapping to my HubSpot connection
    Then every one of those requests is refused
    And nothing changed on the HubSpot connection

  # X14 — Error case: an employee can't change the firm's Dynamics 365 connection
  @security @integration_stubs @rack_test
  Scenario: X14 Employee
    Given my entity has a simulated Dynamics 365 connection
    When an employee of my firm posts Suggest, Send all figures and a field mapping to my Dynamics 365 connection
    Then every one of those requests is refused
    And nothing changed on the Dynamics 365 connection

  # X7 — Error case: an org URL that isn't a Dynamics 365 host is refused before any redirect
  @security @integration_stubs @rack_test
  Scenario: X7 Org URL not Dynamics
    When I try to connect Dynamics 365 with the org URL "https://evil.example.com"
    Then I am not sent to Microsoft and I am told "Enter your Dynamics 365 org URL, like https://yourorg.crm.dynamics.com"

  # X15 — Error case: HubSpot's token lookup is logged without the token
  @security @integration_stubs @rack_test
  Scenario: X15 Token never logged
    Given HubSpot is not set up in this region
    When I try a simulated HubSpot connection and allow it
    Then the HubSpot connection "HubSpot · Simulated portal (simulated)" is connected with a company per investor
    And the API log shows HubSpot's token lookup without the token

  # X16 — Error case: a reconnect that signs in to another portal is refused; the connection keeps its grant
  @security @integration_stubs @rack_test
  Scenario: X16 Reconnect to another portal
    Given my entity has a HubSpot connection to portal 4417012 that needs reconnecting
    When I reconnect it signing in to portal 999
    Then the page says "That sign-in is for a different HubSpot account (Portal 999). Sign in to Portal 4417012 to reconnect."
    And the HubSpot connection keeps its grant

  # X1 (crm-two-way-read-back) — Error case: another firm's admin can't switch off Put right edits or resend all
  @security @integration_stubs @rack_test
  Scenario Outline: Read-back X1 Another firm's connection
    Given my entity has a simulated <crm> connection
    When an admin of another firm switches Put right edits off and resends all figures on my <crm> connection
    Then every one of those requests is refused
    And Put right edits is still on and nothing was resent on the <crm> connection

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # X2 (crm-two-way-read-back) — Error case: an employee can't switch off Put right edits or resend all
  @security @integration_stubs @rack_test
  Scenario Outline: Read-back X2 Employee
    Given my entity has a simulated <crm> connection
    When an employee of my firm switches Put right edits off and resends all figures on my <crm> connection
    Then every one of those requests is refused
    And Put right edits is still on and nothing was resent on the <crm> connection

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |
