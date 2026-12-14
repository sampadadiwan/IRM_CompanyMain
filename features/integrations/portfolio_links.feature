@integrations @notification
Feature: Connect links to many portfolio companies
  The fund sees every portfolio company's Xero connection and link status in one place, sends links to many founders at
  once and chases the ones who haven't connected (opened but not connected, expired, never sent).
  Worked examples: openspec/changes/integration-portfolio-scale/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs, Nova Foods"
    And "Rhea Tech" has a simulated Xero connection
    And a Xero connect link was sent for "Orbit Labs" to "cfo@orbit.example"
    And the founder of "Orbit Labs" opened the link

  # H4 — Happy path: every company's status in one place
  @integration_stubs @rack_test
  Scenario: H4 Statuses
    When I open the Xero portfolio companies page
    Then the portfolio statuses are:
      | Nova Foods | Not sent    |
      | Orbit Labs | Link opened |
      | Rhea Tech  | Connected   |
    And the portfolio count "Connected" is 1

  # H5 — Happy path: links to two companies at once; the earlier link is replaced
  @integration_stubs @rack_test
  Scenario: H5 Send to many
    When I open the Xero portfolio companies page
    And I select "Orbit Labs" and "Nova Foods" with Nova's email "founder@nova.example"
    And I send the selected links
    Then I should see "2 links sent."
    And "founder@nova.example" receives one email with a connect link
    And "cfo@orbit.example" receives one email with a connect link
    And the portfolio statuses are:
      | Nova Foods | Link sent |
      | Orbit Labs | Link sent |
    And Orbit Labs' earlier link no longer works

  # E4 — Edge case: opened by the founder
  @integration_stubs @rack_test
  Scenario: E4 Opened
    Given a Xero connect link was sent for "Nova Foods" to "founder@nova.example"
    When the founder opens the link
    And I open the Xero portfolio companies page
    Then the portfolio statuses are:
      | Nova Foods | Link opened |

  # E5 — Edge case: an expired link, and the filter
  @integration_stubs @rack_test
  Scenario: E5 Expired and filter
    Given the link of "Orbit Labs" expired
    When I open the Xero portfolio companies page for "expired"
    Then the portfolio lists only "Orbit Labs" as "Link expired"

  # E6 — Edge case: a company without a valid email is reported, the others are sent
  @integration_stubs @rack_test
  Scenario: E6 Invalid email
    When I open the Xero portfolio companies page
    And I select "Orbit Labs" and "Nova Foods" with Nova's email "not-an-email"
    And I send the selected links
    Then I should see "1 link sent; no valid email for Nova Foods."

  # X3 — Error case: a connected company is skipped even when posted directly
  @integration_stubs @rack_test
  Scenario: X3 Already connected
    When I post links for "Rhea Tech" to "x@rhea.example" directly
    Then I should see "0 links sent; already connected: Rhea Tech."

  # X4 — Error case: an employee can't send links
  @integration_stubs @rack_test
  Scenario: X4 Employee
    Given I am not a company admin
    When I post links for "Nova Foods" to "founder@nova.example" directly
    Then no connect link exists for "Nova Foods"

  # X5 — Error case: another firm's company is ignored
  @integration_stubs @rack_test
  Scenario: X5 Another firm's company
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And "Beta Partners" has a portfolio company "Zeta"
    When I post links for Beta's "Zeta" to "x@zeta.example" directly
    Then no connect link exists for "Zeta"
