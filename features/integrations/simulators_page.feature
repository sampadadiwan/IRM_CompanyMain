@integrations
Feature: Simulators page
  On one tab per connector, create simulated connections and make them fail, recover or go away. A firm's
  company admin uses it for their own firm (no entity choice). CapHive staff pick a firm by entity id:
  super users any firm, support users only firms they have an enabled support mapping for.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 8

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H21 — Happy path: a super user creates a simulated Slack connection from the page
  @integration_stubs @rack_test
  Scenario: H21 Create from the page
    Given CapHive "super" user "Sam" signs in
    When staff open the Simulators page for "Alpha Capital"
    Then the Simulators page shows a "Slack" tab
    When staff create a simulated Slack connection for "Alpha Capital"
    Then the staff page says "Created Slack · #simulated (simulated)"
    And "Alpha Capital" has 1 simulated Slack connection, connected by the staff user
    And the Slack simulator tab for "Alpha Capital" lists "Slack · #simulated (simulated)" as "Connected"

  # H22 — Happy path: a refusal alerts the firm's admins once; Recover brings it back
  @integration_stubs @rack_test
  Scenario: H22 Fail and recover
    Given CapHive "super" user "Sam" signs in
    When staff create a simulated Slack connection for "Alpha Capital"
    And staff click "Refusal" on the simulated connection of "Alpha Capital"
    Then the Slack simulator tab for "Alpha Capital" lists "Slack · #simulated (simulated)" as "Needs reconnecting"
    And "Meera" gets 1 "needs_reconnect" alert for the simulated connection
    When staff click "Recover" on the simulated connection of "Alpha Capital"
    Then the simulated connection of "Alpha Capital" is "connected"

  # H23 — Happy path: Remove disconnects the simulated connection
  @integration_stubs @rack_test
  Scenario: H23 Remove
    Given CapHive "super" user "Sam" signs in
    When staff create a simulated Slack connection for "Alpha Capital"
    And staff click "Remove" on the simulated connection of "Alpha Capital"
    Then the staff page says "Slack · #simulated (simulated) disconnected."
    And the simulated connection of "Alpha Capital" is "disconnected"

  # E47 — Edge case: only simulated connections are listed; Slack's own tab note is shown
  @integration_stubs @rack_test
  Scenario: E47 Only simulated rows
    Given my entity has a Slack connection to "#fund-ops"
    And CapHive "super" user "Sam" signs in
    When staff create a simulated Slack connection for "Alpha Capital"
    And staff open the Slack simulator tab for "Alpha Capital"
    Then the staff page shows the Slack simulator note
    And the Slack simulator tab for "Alpha Capital" does not list "Slack · #fund-ops"

  # E48 — Edge case: the firm has Integrations off — warned, but creating still works
  @integration_stubs @rack_test
  Scenario: E48 Integrations off for the firm
    Given there is a firm "Gamma Ventures" with Integrations off
    And CapHive "super" user "Sam" signs in
    When staff open the Simulators page for "Gamma Ventures"
    Then the staff page says "Integrations is off for this firm"
    When staff create a simulated Slack connection for "Gamma Ventures"
    Then "Gamma Ventures" has 1 simulated Slack connection, connected by the staff user

  # E49 — Edge case: a support user mapped to the firm may use the page for it
  @integration_stubs @rack_test
  Scenario: E49 Mapped support user
    Given the entity has "enable_support" switched on
    And CapHive "support" user "Priya" signs in
    And the support user has an enabled support mapping for "Alpha Capital"
    When staff create a simulated Slack connection for "Alpha Capital"
    Then "Alpha Capital" has 1 simulated Slack connection, connected by the staff user

  # H24 — Happy path: a firm's company admin simulates for their own firm, from the Integrations page
  @integration_stubs @rack_test
  Scenario: H24 Company admin simulates for own firm
    Then the Integrations page has a Simulators button
    And my Simulators page is fixed to "Alpha Capital"
    When I create a simulated Slack connection from my Simulators page
    Then "Alpha Capital" has 1 simulated Slack connection, connected by me

  # X20 — Error case: a company admin can't simulate for another firm, even by a crafted request
  @integration_stubs @rack_test
  Scenario: X20 Company admin targets another firm
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    When I ask my Simulators page to create a simulated Slack connection for "Beta Partners"
    Then I am denied access
    And "Beta Partners" has no simulated Slack connections

  # X25 — Error case: an employee who is not a company admin can't use the page
  @integration_stubs @rack_test
  Scenario: X25 Employee without admin role
    Given I am not a company admin
    When I open the Simulators page
    Then I am denied access

  # X21 — Error case: a connector with no simulator has no tab
  @integration_stubs @rack_test
  Scenario: X21 Unknown connector tab
    Given CapHive "super" user "Sam" signs in
    When staff open the "acme" simulator tab for "Alpha Capital"
    Then the staff request is not found

  # X22 — Error case: a support user without a mapping for the firm
  @integration_stubs @rack_test
  Scenario: X22 Unmapped support user
    Given CapHive "support" user "Omar" signs in
    When staff open the Simulators page for "Alpha Capital"
    Then the staff page says "You can't simulate for Alpha Capital"
    When staff create a simulated Slack connection for "Alpha Capital"
    Then "Alpha Capital" has no simulated Slack connections

  # X23 — Error case: a real connection named in a request is refused and unchanged
  @integration_stubs @rack_test
  Scenario: X23 Real connection in a request
    Given my entity has a Slack connection to "#fund-ops"
    And CapHive "super" user "Sam" signs in
    When staff ask the page to fail the real connection "Slack · #fund-ops"
    Then the staff page says "That is not a simulated Slack connection of Alpha Capital"
    And the connection "Slack · #fund-ops" is "connected"

  # X24 — Edge case: CapHive support signed in as a client acts as that admin — their firm only
  @integration_stubs @rack_test
  Scenario: X24 Support signed in as a client
    When CapHive support signed in as me opens the Simulators page
    Then that Simulators page is fixed to "Alpha Capital"

  # H25 — Happy path: a company admin creates a simulated Xero (owned by a portfolio company) from the tab's
  # button; the simulator picks the firm's first portfolio company (the button used to 404 without one chosen)
  @integration_stubs @rack_test
  Scenario: H25 Company admin simulates Xero from the tab
    Given my firm has a portfolio company "Simulator Portco"
    When I click Create simulated connection on my Simulators page's "xero" tab
    Then "Simulator Portco" has a simulated Xero connection, connected by me

  # E50 — Edge case: a simulated connection with finished Activity entries and account mappings can be
  # deleted outright (finished entries are read-only, so they go with one DELETE)
  @integration_stubs @rack_test
  Scenario: E50 Delete a connection with finished Activity
    Given my entity has 1 simulated Slack connections
    And the connection has a finished Activity entry and an account mapping
    When the connection is deleted
    Then the connection, its Activity entries and its account mappings are gone
