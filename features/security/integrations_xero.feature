Feature: Xero — access and isolation
  Worked examples: openspec/changes/xero-connector/business-rules.md (E3, X2–X5, X12)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"

  # E3 — Edge case: the link page shows the fund's and the company's names only, as text
  @security @integrations @rack_test
  Scenario: E3 Link page shows names only
    Given "Rhea Tech" is renamed "<b>Rhea</b> Tech"
    And a simulated Xero connect link was sent for "<b>Rhea</b> Tech" to "kiran@rheatech.in"
    When the founder opens the link
    Then the founder's page shows "Alpha Capital" and "<b>Rhea</b> Tech" as text and nothing else of the firm

  # X2 — Error case: an employee can't send connect links
  @security @integrations @rack_test
  Scenario: X2 Employee can't send links
    When an employee of my firm posts a connect link for "Rhea Tech" directly
    Then no connect link exists for "Rhea Tech"

  # X3 — Error case: a made-up token
  @security @integrations @rack_test
  Scenario: X3 Tampered token
    When someone opens a made-up connect link
    Then the founder sees "This link has expired. Ask the fund for a new one."

  # X4 — Error case: support signed in as the admin can't send links
  @security @integrations @rack_test
  Scenario: X4 Support can't send links
    When CapHive support signed in as me posts a connect link for "Rhea Tech"
    Then support is told "Connect links can't be sent while CapHive support is signed in as you."
    And no connect link exists for "Rhea Tech"

  # X5 — Error case: another firm's company
  @security @integrations @rack_test
  Scenario: X5 Another firm's company
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a portfolio company "Nova"
    When I post a connect link for "Nova" directly
    Then no connect link exists for "Nova"

  # X12 — Error case: a simulated Xero connection never reaches the network
  @security @integrations @rack_test
  Scenario: X12 Never the network
    Given "Rhea Tech" has a simulated Xero connection
    When the Xero client reads the profit and loss for last month with 2 earlier periods
    Then no request left CapHive for Xero
