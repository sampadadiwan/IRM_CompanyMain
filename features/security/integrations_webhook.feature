@integrations @security
Feature: Webhook endpoints — privacy and access
  A webhook message names the call and its totals, never an investor. Only a company admin of the
  firm, not CapHive support signed in as them, adds endpoints or rotates secrets.
  Worked examples: openspec/changes/integration-webhook-out/business-rules.md § 1–3 (X4, X5, X9, X10)

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # X10 — Error case: no investor data in a message
  @security @integration_stubs @rack_test
  Scenario: X10 No investor data
    Given Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And the call has 20 remittances, 13 of them paid, and Rhea Family Trust's 12500000 is pending
    And my entity has a webhook endpoint "Northwind notices" at "https://hooks.northwind.example/caphive" subscribed to "capital_remittance.paid"
    And the endpoint answers 200
    When Rhea's remittance becomes Paid
    Then the endpoint received 1 request
    And the message has the paid count 14 of 20 and does not mention "Rhea Family Trust"

  # X4 — Error case: an employee who is not a company admin can't add an endpoint
  @security @integration_stubs @rack_test
  Scenario: X4 Employee
    Given I am not a company admin
    When I post the Add endpoint form directly with "Northwind notices" at "https://hooks.northwind.example/caphive"
    Then my entity has 0 webhook endpoints

  # X5 — Error case: support signed in as the admin can't add an endpoint
  @security @integration_stubs @rack_test
  Scenario: X5 Support signed in as the admin
    When CapHive support signed in as me adds the endpoint "Northwind notices" at "https://hooks.northwind.example/caphive"
    Then support is told "Webhook endpoints can't be added while CapHive support is signed in as you."
    And my entity has 0 webhook endpoints

  # X9 — Error case: another firm's endpoint can't be opened or rotated
  @security @integration_stubs @rack_test
  Scenario: X9 Another firm
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And the other tenant "Beta Partners" has a webhook endpoint "Beta hooks" at "https://hooks.beta.example/in"
    When I visit the other tenant's connection page
    Then I am denied access
    When I post to "/integrations/webhooks/:id/rotate"
    Then the other tenant's endpoint secret is unchanged
