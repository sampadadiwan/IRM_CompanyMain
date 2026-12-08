@integrations
Feature: Adding a webhook endpoint and its signing secret
  A company admin adds an endpoint with a name and an HTTPS address. CapHive checks the address,
  shows the signing secret once and never again; rotating issues a new secret, shown once.
  Worked examples: openspec/changes/integration-webhook-out/business-rules.md § 1, § 3

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: add an endpoint; the secret is shown once
  @integration_stubs @rack_test
  Scenario: H1 Add endpoint
    When I open the Integrations page
    And I click "Add endpoint" on the "webhook" card
    And I add the endpoint "Northwind notices" at "https://hooks.northwind.example/caphive"
    Then I should see "Northwind notices added"
    And I see a signing secret starting "whsec_"
    And the connection "Northwind notices" is "connected"
    And a security event "integration.connected" is recorded
    When I open the secret page again
    Then I see no signing secret
    And I should see "This secret was already shown"

  # X1 — Error case: the address must be HTTPS
  @integration_stubs @rack_test
  Scenario: X1 Not HTTPS
    When I open the Add endpoint form
    And I add the endpoint "Northwind notices" at "http://hooks.northwind.example/caphive"
    Then I should see "The address must start with https://"
    And my entity has 0 webhook endpoints

  # X2 — Error case: private, loopback and link-local addresses are refused
  @integration_stubs @rack_test
  Scenario Outline: X2 Private address
    When I open the Add endpoint form
    And I add the endpoint "Internal" at "<address>"
    Then I should see "That address is on a private network; CapHive only posts to public internet addresses"
    And my entity has 0 webhook endpoints

    Examples:
      | address                        |
      | https://10.0.0.5/hook          |
      | https://localhost/hook         |
      | https://169.254.169.254/latest |

  # X3 — Error case: no user name or password in the address
  @integration_stubs @rack_test
  Scenario: X3 Password in the address
    When I open the Add endpoint form
    And I add the endpoint "Northwind notices" at "https://user:pass@hooks.northwind.example/x"
    Then I should see "Take the user name and password out of the address"
    And my entity has 0 webhook endpoints

  # H4 — Happy path: rotate the secret; the new one is shown once
  @integration_stubs @rack_test
  Scenario: H4 Rotate
    Given my entity has a webhook endpoint "Northwind notices" at "https://hooks.northwind.example/caphive"
    When I open the connection "Northwind notices"
    And I rotate the secret
    Then I should see "New signing secret issued. The old one keeps working for 24 hours."
    And I see a new signing secret starting "whsec_"
    And the endpoint's previous secret still signs for 24 hours
    And a security event "integration.secret_rotated" is recorded
