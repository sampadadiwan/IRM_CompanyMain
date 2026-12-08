@integrations @security
Feature: Xero — access and isolation
  Worked examples: openspec/changes/xero-connector/business-rules.md (E3, X2–X5, X12)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"

  # E3 — Edge case: the link page shows the fund's and the company's names only, as text
  @security @integration_stubs @rack_test
  Scenario: E3 Link page shows names only
    Given "Rhea Tech" is renamed "<b>Rhea</b> Tech"
    And a simulated Xero connect link was sent for "<b>Rhea</b> Tech" to "kiran@rheatech.in"
    When the founder opens the link
    Then the founder's page shows "Alpha Capital" and "<b>Rhea</b> Tech" as text and nothing else of the firm

  # X2 — Error case: an employee can't send connect links
  @security @integration_stubs @rack_test
  Scenario: X2 Employee can't send links
    When an employee of my firm posts a connect link for "Rhea Tech" directly
    Then no connect link exists for "Rhea Tech"

  # X3 — Error case: a made-up token
  @security @integration_stubs @rack_test
  Scenario: X3 Tampered token
    When someone opens a made-up connect link
    Then the founder sees "This link has expired. Ask the fund for a new one."

  # X4 — Error case: support signed in as the admin can't send links
  @security @integration_stubs @rack_test
  Scenario: X4 Support can't send links
    When CapHive support signed in as me posts a connect link for "Rhea Tech"
    Then support is told "Connect links can't be sent while CapHive support is signed in as you."
    And no connect link exists for "Rhea Tech"

  # X5 — Error case: another firm's company
  @security @integration_stubs @rack_test
  Scenario: X5 Another firm's company
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a portfolio company "Nova"
    When I post a connect link for "Nova" directly
    Then no connect link exists for "Nova"

  # X12 — Error case: a simulated Xero connection never reaches the network
  @security @integration_stubs @rack_test
  Scenario: X12 Never the network
    Given "Rhea Tech" has a simulated Xero connection
    When the Xero client reads the profit and loss for last month with 2 earlier periods
    Then no request left CapHive for Xero

  # X6 — Error case: a mapping can only target this company's KPIs
  @security @integration_stubs @rack_test
  Scenario: X6 Another company's KPI
    Given "Rhea Tech" has KPIs "Revenue"
    And my entity has portfolio companies "Orbit Labs"
    And "Orbit Labs" has KPIs "Revenue"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    When I post a mapping of account "200" to "Orbit Labs"'s "Revenue" directly
    Then account "200" is "unmapped"

  # X7 — Error case: an employee can't change a mapping
  @security @integration_stubs @rack_test
  Scenario: X7 Employee maps
    Given "Rhea Tech" has KPIs "Revenue"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    When an employee of my firm posts a confirm of account "200" to "Revenue" directly
    Then account "200" is "unmapped"

  # integration-portfolio-scale X1 — Error case: a mapping is never copied from another firm's connection
  @security @integration_stubs @rack_test
  Scenario: X8 Copy from another firm's connection
    Given "Rhea Tech" has KPIs "Revenue"
    And "Rhea Tech" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    And there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a portfolio company "Nova" with a mapped Xero connection
    When I post a copy of the mapping of "Nova" directly
    Then the answer says "Choose a connection to copy from"
    And account "200" is "unmapped"

  # integration-portfolio-scale X2 — Error case: an employee can't copy a mapping
  @security @integration_stubs @rack_test
  Scenario: X9 Employee copies
    Given my entity has portfolio companies "Orbit Labs"
    And "Orbit Labs" has KPIs "Revenue"
    And "Orbit Labs" has a simulated Xero connection with the shared amounts
    And a Xero fetch ran
    And the Xero accounts are mapped by suggestion
    And "Rhea Tech" has KPIs "Revenue"
    And "Rhea Tech" has a second simulated Xero connection
    When an employee of my firm posts a copy of the mapping of "Orbit Labs" directly
    Then account "200" is "unmapped"
