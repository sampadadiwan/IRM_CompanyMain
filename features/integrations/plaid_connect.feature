@integrations @integration_stubs
Feature: Plaid bank feed — connecting a fund's bank account
  A company admin connects a USD fund's own bank account through Plaid from a capital call's Reconciliation tab
  (Bank feed card). Scenarios use CapHive's simulated Link and the in-process Plaid mock: nothing reaches Plaid.
  Worked examples: openspec/changes/plaid-bank-feed/business-rules.md § 1

  Background:
    Given Orbit Capital has Alpha Growth Fund I with Call #3 for the bank feed

  # H1 — Happy path: Admin connects the fund's bank
  Scenario: H1 Admin connects the fund's bank
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I connect a simulated bank sharing "4521"
    Then I should see "Chase · ****4521 connected"
    And the Bank feed card says "Connected to Chase · ****4521"
    And Alpha Growth Fund I has a Connected Plaid connection "Chase · ****4521 (simulated)"
    And the connection reads accounts "4521"
    And a security event "integration.connected" is recorded
    And the first read of the bank feed has run

  # H2 — Happy path: Sync now (on the connection page, opened from the card)
  Scenario: H2 Sync now
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I open the bank feed connection and click Sync now
    Then a new read of the bank feed completed

  # H3 — Happy path: Reconnect after the bank asks
  Scenario: H3 Reconnect after the bank asks
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And the bank feed needs reconnecting
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I reconnect the bank feed from the card
    Then I should see "Chase · ****4521 reconnected"
    And the bank feed is Connected again with no error
    And a security event "integration.reconnected" is recorded

  # E1 — Edge case: Non-USD fund
  Scenario: E1 Non-USD fund
    Given Orbit Capital also has an INR fund "Rupee Fund" with a call
    And I am logged in as Dana for the bank feed
    When I open the Reconciliation tab of "Rupee Fund"'s call
    Then the Bank feed card says "Bank feeds need a USD fund on the US site"
    And there is no Connect bank button

  # E2 — Edge case: Plaid off for the firm
  Scenario: E2 Plaid off for the firm
    Given Plaid is not enabled for Orbit Capital
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card says "isn't enabled for your firm"
    And the Bank feed card does not offer "Connect bank account"

  # E3 — Edge case: Site without Plaid credentials
  Scenario: E3 Site without Plaid credentials
    Given Plaid is not set up on this site
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card offers "Try a simulated bank"
    And the Bank feed card does not offer "Connect bank account"

  # E4 — Edge case: Same account again (from a second USD fund: a connected fund's card offers no Connect)
  Scenario: E4 Same account again
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And Orbit Capital also has a USD fund "Beta Growth Fund II" with a call
    And I am logged in as Dana for the bank feed
    When I open the Reconciliation tab of "Beta Growth Fund II"'s call
    And I connect a simulated bank sharing "4521"
    Then I should see "is already connected to Alpha Growth Fund I"
    And Orbit Capital has 1 Plaid connection

  # E41 — Edge case: Account already feeding another fund (each fund banks on its own account; one account never feeds two)
  Scenario: E41 Account already feeding another fund
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And Orbit Capital also has a USD fund "Beta Growth Fund II" with a call
    And I am logged in as Dana for the bank feed
    When I open the Reconciliation tab of "Beta Growth Fund II"'s call
    And I open the simulated bank
    Then the simulated bank shows account "4521" connected to "Alpha Growth Fund I"
    And the simulated bank ticks only account "7788"
    When I share "4521, 7788" and approve
    Then I should see "Chase ****4521 is already connected to Alpha Growth Fund I"
    And Orbit Capital has 1 Plaid connection
    When I open the Reconciliation tab of "Beta Growth Fund II"'s call
    And I open the simulated bank
    And I share "7788" and approve
    Then "Beta Growth Fund II" has a Connected Plaid connection "Chase · ****7788 (simulated)"
    And Orbit Capital has 2 Plaid connections

  # E42 — Edge case: Simulators console sets up the next fund (the first USD fund with no feed, on the first free account)
  Scenario: E42 Simulators console gives the next fund its own account
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And Orbit Capital also has a USD fund "Beta Growth Fund II" with a call
    And I am logged in as Dana for the bank feed
    When I click Create simulated connection on my Simulators page's "plaid" tab
    Then I should see "Created Chase · ****7788 (simulated)"
    And "Beta Growth Fund II" has a Connected Plaid connection "Chase · ****7788 (simulated)"

  # E5 — Edge case: Popup cancelled
  Scenario: E5 Popup cancelled
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I open the simulated bank and cancel
    Then I should see "Connection cancelled"
    And Orbit Capital has 0 Plaid connections

  # E6 — Edge case: Two accounts chosen
  Scenario: E6 Two accounts chosen
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I connect a simulated bank sharing "4521, 7788"
    Then Alpha Growth Fund I has a Connected Plaid connection "Chase · ****4521, ****7788 (simulated)"
    And the connection reads accounts "4521, 7788"

  # E7 — Edge case: Reconnect while healthy (no button; the endpoint also refuses a healthy connection)
  Scenario: E7 Reconnect while healthy
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    Then the Bank feed card does not offer "Reconnect"

  # E8 — Edge case: Webhook address and user id given to Plaid
  Scenario: E8 Webhook address and user id given to Plaid
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I connect a simulated bank sharing "4521"
    Then Plaid was given the webhook address and Dana's user number, not her email

  # X1 — Error case: Fund user without connection rights
  Scenario: X1 Fund user without connection rights
    Given Sam Lee works on Alpha Growth Fund I without being a company admin
    And I am logged in as Sam
    When I visit Call #3's page
    Then there is no Connect bank button

  # X2 — Error case: Support signed in as the admin
  Scenario: X2 Support signed in as the admin
    When CapHive support signed in as Dana posts a bank connection for Alpha Growth Fund I
    Then support's bank connection is refused with "Bank connections can't be made while CapHive support is signed in as you"

  # X3 — Error case: Investor
  Scenario: X3 Investor
    Given I am logged in as the Trust contact
    When I visit Call #3's page
    Then there is no Bank feed card

  # X4 — Error case: Plaid refuses the token exchange
  Scenario: X4 Plaid refuses the token exchange
    Given I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I connect the simulated "Platypus Bank (simulated failure)" sharing "4521"
    Then I should see "Plaid couldn't finish connecting. Try again."
    And Orbit Capital has 0 Plaid connections

  # X5 — Error case: Access key never shown
  Scenario: X5 Access key never shown
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And I am logged in as Dana for the bank feed
    When I open "Call #3"'s Reconciliation tab
    And I open the bank feed connection
    Then the bank's access token is nowhere on the page or in the audit trail
