@integrations @notification
Feature: Xero — connect a portfolio company's books
  A founder connects through a link (no CapHive account), or an admin connects directly; Xero's
  organisations are chosen after sign-in. Run against the simulated Xero (real hosts stubbed in H4).
  Worked examples: openspec/changes/xero-connector/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"

  # H1 — Happy path: the admin sends the founder a connect link
  @integration_stubs @rack_test
  Scenario: H1 Link sent
    When I send a simulated Xero connect link for "Rhea Tech" to "kiran@rheatech.in"
    Then I should see "Connect link sent to kiran@rheatech.in (valid until"
    And "kiran@rheatech.in" receives one email with a connect link
    And the link for "Rhea Tech" was sent by Meera

  # H2 — Happy path: the founder connects through the link (one organisation)
  @integration_stubs @rack_test
  Scenario: H2 Founder connects
    Given a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and allows Xero with "One organisation"
    Then the founder sees "Rhea Tech's Xero is connected. You can close this page."
    And "Rhea Tech" has a Xero connection to "Simulated Xero organisation", connected via the link
    And the link is used
    And a security event "integration.connected" is recorded via the connect link

  # H3 — Happy path: the founder picks one of two organisations
  @integration_stubs @rack_test
  Scenario: H3 Choose among two
    Given a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and allows Xero with "Two organisations (to try choosing)"
    And the founder picks "Simulated Xero holdings"
    Then the founder sees "Rhea Tech's Xero is connected. You can close this page."
    And "Rhea Tech" has a Xero connection to "Simulated Xero holdings", connected via the link

  # H4 — Happy path: an admin connects directly (Xero's real hosts stubbed)
  @integration_stubs @rack_test
  Scenario: H4 Admin connects directly
    When I connect Xero for "Rhea Tech" myself and Xero grants the organisation "Rhea Tech Pvt Ltd"
    Then "Rhea Tech" has a Xero connection to "Rhea Tech Pvt Ltd", connected by Meera

  # E1 — Edge case: an expired link
  @integration_stubs @rack_test
  Scenario: E1 Expired link
    Given a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    And the link is 8 days old
    When the founder opens the link
    Then the founder sees "This link has expired. Ask Alpha Capital for a new one."
    And "Rhea Tech" has no Xero connection

  # E2 — Edge case: a used link
  @integration_stubs @rack_test
  Scenario: E2 Used link
    Given a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    And the founder opened the link and allowed Xero with "One organisation"
    When the founder opens the link
    Then the founder sees "This link has expired. Ask Alpha Capital for a new one."

  # E4 — Edge case: cancelled at Xero; the link still works
  @integration_stubs @rack_test
  Scenario: E4 Cancelled at Xero
    Given a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and cancels at Xero
    Then the founder sees "Connection cancelled. Nothing was saved."
    And "Rhea Tech" has no Xero connection
    And the link can still be used

  # X1 — Error case: the organisation is already connected to another company of the firm
  @integration_stubs @rack_test
  Scenario: X1 Organisation already connected
    Given "Orbit Labs" has a simulated Xero connection
    And a simulated Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    When the founder opens the link and allows Xero with "One organisation"
    Then the founder sees "That Xero organisation is already connected to Orbit Labs."
    And "Rhea Tech" has no Xero connection
