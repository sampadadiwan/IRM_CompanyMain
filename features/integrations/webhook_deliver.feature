@integrations
Feature: Webhook endpoints receive CapHive's events, signed
  Each subscribed event is POSTed as JSON to the firm's HTTPS address with a delivery id that is the
  same on every retry and an HMAC-SHA256 signature over the time and the body. Slow receivers are
  retried, refusing ones need reconnecting, and private addresses are never reached.
  Real addresses are stubbed; DNS answers come from webhook_stubs.rb.
  Worked examples: openspec/changes/integration-webhook-out/business-rules.md § 2, § 3

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And my entity has a webhook endpoint "Northwind notices" at "https://hooks.northwind.example/caphive" subscribed to "capital_call.approved"

  # H2 — Happy path: one signed POST per event
  @integration_stubs @rack_test
  Scenario: H2 Call approved
    Given the endpoint answers 200
    When Raj approves the call
    Then the endpoint received 1 request
    And the message is a "capital_call.approved" with headers Event, Delivery and Signature
    And its signature verifies with the secret
    And the message names the call "Q3 2026 Drawdown" and the fund "Alpha Growth Fund I"
    And "Northwind notices" has 1 "Capital call approved" entry "Delivered"

  # H3 — Happy path: Send test message posts a ping
  @integration_stubs @rack_test
  Scenario: H3 Test message
    Given the endpoint answers 200
    When I send a test message on the endpoint
    Then I should see "Test message sent"
    And the message is a "ping" with headers Event, Delivery and Signature
    And its signature verifies with the secret
    And "Northwind notices" has 1 "Test message" entry "Delivered"

  # E2 — Edge case: a 503 is retried with the same delivery id
  @integration_stubs @rack_test
  Scenario: E2 Retried, then delivered
    Given the endpoint answers 503 once, then 200
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Delivered" after 2 attempts
    And every request carried the same delivery id

  # E3 — Edge case: Retry-After is honoured
  @integration_stubs @rack_test
  Scenario: E3 Rate limited
    Given the endpoint answers 429 with Retry-After 60 once, then 200
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Delivered" after 2 attempts
    And the retry waited at least 60 seconds

  # E1 — Edge case: the address is checked again before every delivery
  @integration_stubs @rack_test
  Scenario: E1 Address turns private
    Given the endpoint answers 200
    And "hooks.northwind.example" now resolves to "10.0.0.7"
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Failed" with detail "The address resolves to a private network"
    And the endpoint received nothing
    And the connection "Northwind notices" is "connected"

  # X6 — Error case: 410 means stop — Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X6 Gone
    Given the endpoint answers 410
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Failed"
    And the connection "Northwind notices" is "needs_reconnect"
    And "Meera" gets 1 "needs_reconnect" alert

  # X7 — Error case: another 4xx fails the delivery only
  @integration_stubs @rack_test
  Scenario: X7 Rejected
    Given the endpoint answers 400
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Failed" with detail "The endpoint rejected it (400)"
    And the connection "Northwind notices" is "connected"

  # X8 — Error case: a redirect is never followed
  @integration_stubs @rack_test
  Scenario: X8 Redirect
    Given the endpoint redirects to "https://elsewhere.example/hook"
    When Raj approves the call
    Then "Northwind notices" has 1 "Capital call approved" entry "Failed" with detail "The endpoint redirected; give CapHive the final address"
    And the redirect was not followed
    And the connection "Northwind notices" is "connected"

  # E5 — Edge case: inside the 24-hour overlap, both secrets sign
  @integration_stubs @rack_test
  Scenario: E5 Rotation overlap
    Given the secret was rotated 1 hour ago
    And the endpoint answers 200
    When Raj approves the call
    Then the message carries 2 signatures: "new and old"

  # E6 — Edge case: after 24 hours only the new secret signs
  @integration_stubs @rack_test
  Scenario: E6 Overlap ends
    Given the secret was rotated 25 hours ago
    And the endpoint answers 200
    When Raj approves the call
    Then the message carries 1 signature: "new only"
