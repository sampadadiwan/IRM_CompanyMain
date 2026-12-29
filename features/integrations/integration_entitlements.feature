@integrations
Feature: Each integration switched on per firm
  CapHive support switches each integration on for a firm (Admin › Entities › Enabled integrations), separately from
  Integrations itself. One that is off is still listed so people know it exists, with Ask to enable, and can still be
  tried as a simulated connection; real connections of it stop until it is back on, keeping their settings and history.
  Worked examples: openspec/changes/integration-entitlements/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H1 — Happy path: an integration that is off is listed with Ask to enable, not a connect button
  @integration_stubs @rack_test
  Scenario: H1 Off but listed
    Given "teams" is switched off for my firm
    And my firm has saved Slack app details
    When I open the Integrations page
    Then the "teams" card says "Not enabled for your firm" with Ask to enable and no connect button
    And the "slack" card has a connect button

  # H2 — Happy path: Ask to enable emails CapHive support and the card shows who asked
  @integration_stubs @rack_test
  Scenario: H2 Ask to enable
    Given "teams" is switched off for my firm
    When I open the Integrations page
    And I ask to enable "teams"
    Then I should see "Request sent. CapHive will let you know when Microsoft Teams is enabled."
    And CapHive support gets 1 email "Alpha Capital asks to enable Microsoft Teams" replying to Meera
    And the "teams" card says "Requested by Meera Shah on"

  # E3 — Edge case: asking again within the week sends nothing
  @integration_stubs @rack_test
  Scenario: E3 Asked twice
    Given "teams" is switched off for my firm
    And I asked to enable "teams" 2 days ago
    When I post Ask to enable "teams" directly
    Then CapHive support gets 0 emails "Alpha Capital asks to enable Microsoft Teams" replying to Meera

  # H3 — Happy path: once switched on, the card connects
  @integration_stubs @rack_test
  Scenario: H3 Switched on
    Given "teams" is switched off for my firm
    And "teams" is switched on for my firm
    When I open the Integrations page
    Then the "teams" card has a connect button

  # E1 — Edge case: a real connection of an integration switched off gets nothing; back on, it resumes
  @integration_stubs @rack_test
  Scenario: E1 Existing connection switched off
    Given Alpha has the fund "Alpha Growth Fund I" with call "Q3 2026 Drawdown" of 250000000 INR due on "2026-12-15"
    And my entity has a Slack connection to "#fund-ops" subscribed to "capital_call.approved"
    And Slack accepts webhook messages
    And "slack" is switched off for my firm
    When Raj approves the call
    Then "Slack · #fund-ops" has no Activity entries
    When I open the connection "Slack · #fund-ops"
    Then I should see "Slack isn't enabled for your firm, so nothing is sent or fetched."
    And the health is "Not enabled"

  # E2 — Edge case: a fetch of a real connection switched off is skipped
  @integration_stubs @rack_test
  Scenario: E2 Fetch skipped
    Given my entity has portfolio companies "Rhea Tech"
    And "Rhea Tech" has a real Xero connection
    And "xero" is switched off for my firm
    When a Xero fetch runs
    Then the newest pass is "skipped" with "Xero not enabled for your firm"

  # E4 — Edge case: a simulated connection can still be tried while the integration is off
  @integration_stubs @rack_test
  Scenario: E4 Simulated still allowed
    Given "teams" is switched off for my firm
    When I open the Integrations page
    And I click "Try a simulated connection" on the "teams" card
    And I add the simulated channel "#try-out"
    Then the connection "#try-out (simulated)" is "connected"
    When I send a test message on the endpoint
    Then I should see "Test message sent"

  # X1 — Error case: a real Teams channel can't be added directly while Teams is off
  @integration_stubs @rack_test
  Scenario: X1 Add directly while off
    Given "teams" is switched off for my firm
    When I post the Add Teams channel form directly with "#fund-ops"
    Then my entity has 0 Teams channels

  # X2 — Error case: a sign-in can't be started directly while the integration is off
  @integration_stubs @rack_test
  Scenario: X2 Sign-in directly while off
    Given "slack" is switched off for my firm
    When I post a Slack connect directly
    Then I am sent back with "Slack isn't enabled for your firm."
    And no request left CapHive

  # X3 — Error case: a founder's real link stops working while Xero is off
  @integration_stubs @rack_test
  Scenario: X3 Founder link while off
    Given my entity has portfolio companies "Rhea Tech"
    And a Xero connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    And "xero" is switched off for my firm
    When the founder opens the link and starts
    Then the founder sees "This link has expired. Ask Alpha Capital for a new one."

  # X4 — Error case: only the firm's company admins ask, not support signed in as them
  @integration_stubs @rack_test
  Scenario: X4 Support can't ask
    Given "teams" is switched off for my firm
    When CapHive support signed in as me posts Ask to enable "teams"
    Then CapHive support gets 0 emails "Alpha Capital asks to enable Microsoft Teams" replying to Meera

  # H4 — Happy path: each integration has an About page — what it does, its details, the firm's connections
  @integration_stubs @rack_test
  Scenario: H4 About page
    Given my entity has a Slack connection to "#fund-ops"
    When I open the Integrations page
    And I click "Slack" on the "slack" card
    Then the About page shows "Enabled for your firm" and "Posts CapHive's business events to a Slack channel"
    And the About details list "Sends to Slack" and the events "Capital call approved, Investor payment received in full, Distribution approved"
    And the About page lists the connection "Slack · #fund-ops"
    And the About page offers "Connect"

  # H5 — Happy path: an integration that is off has its page too, with Ask to enable
  @integration_stubs @rack_test
  Scenario: H5 About page while off
    Given "xero_ledger" is switched off for my firm
    When I open the About page of "xero_ledger"
    Then the About page shows "Not enabled for your firm" and "Keeps a fund's books in CapHive and Xero in step"
    And the About details list "Fetches from Xero · fund books" and "Each fund (from its Ledger page)"
    When I ask to enable it from the About page
    Then I should see "Request sent. CapHive will let you know when Xero · fund books is enabled."

  # X5 — Error case: an unknown integration is not found; an employee can't open the page
  @integration_stubs @rack_test
  Scenario: X5 About page access
    When I open the About page of "nosuch"
    Then the page is not found
    Given I am not a company admin
    When I open the About page of "slack"
    Then I am denied access

  # X6 — Error case: with Tally off, a real Tally connection can't be made by naming the company
  @integration_stubs @rack_test
  Scenario: X6 Tally while off
    Given my entity has portfolio companies "Rhea Tech"
    And "tally" is switched off for my firm
    When I post a Tally connection for "Rhea Tech" named "Rhea Tech Pvt Ltd" directly
    Then I should see "isn't enabled for your firm."
    And "Rhea Tech" has no Tally connection
