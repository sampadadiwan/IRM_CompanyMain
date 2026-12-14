@integrations
Feature: Matches and the review list
  Investors paired with Salesforce Accounts by a person; won opportunities wait for Accept or Dismiss.
  Run against the simulated Salesforce.
  Worked examples: openspec/changes/salesforce-connector/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection

  # H3 — Happy path: suggestions, then Confirm
  @integration_stubs @rack_test
  Scenario: H3 Suggest and confirm
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then 20 showcase LPs are suggested and none are matched yet
    When I confirm the suggestions
    Then I should see "20 investors matched"
    And 20 investors are matched to Salesforce Accounts

  # E27 — Edge case: in a real browser, the message after an in-page action is shown (Turbo stream)
  @integration_stubs
  Scenario: E27 Messages after in-page actions
    When I open the Matches tab of the Salesforce connection in the browser
    And I click Suggest matches
    And I confirm the suggestions
    Then the page alert says "20 investors matched"
    And the matches grid shows 20 "Matched"

  # H4 — Happy path: pick an Account by searching
  @integration_stubs @rack_test
  Scenario: H4 Pick an Account
    Given the Salesforce org has an Account "Showcase LP 01 Pvt Ltd"
    When I search Salesforce Accounts for "Showcase LP 01 Pvt" on "Showcase LP 01"'s row
    And I pick the Account "Showcase LP 01 Pvt Ltd"
    Then I should see "Showcase LP 01 matched"
    And "Showcase LP 01" is matched to the Account "Showcase LP 01 Pvt Ltd"

  # E9 — Edge case: an ambiguous name isn't suggested
  @integration_stubs @rack_test
  Scenario: E9 Ambiguous name
    Given the Salesforce org has an Account "Showcase LP 02"
    When I open the Matches tab of the Salesforce connection
    And I click Suggest matches
    Then "Showcase LP 02" is not suggested

  # E10 — Edge case: unmatching stops sending
  @integration_stubs @rack_test
  Scenario: E10 Unmatch stops sending
    Given all showcase LPs are matched to their Salesforce Accounts
    When I unmatch "Showcase LP 20"
    And a call on Showcase Fund I is approved
    Then the newest delivery is "Delivered" with 19 sent and detail "1 not matched"

  # X5 — Error case: an Account already matched to another investor
  @integration_stubs @rack_test
  Scenario: X5 Account already matched
    Given all showcase LPs but "Showcase LP 02" are matched to their Salesforce Accounts
    When I search Salesforce Accounts for "Showcase LP 01" on "Showcase LP 02"'s row
    And I pick the Account "Showcase LP 01"
    Then I should see "That Salesforce Account is already matched to Showcase LP 01."

  # H5 — Happy path: a won opportunity appears in Review
  @integration_stubs @rack_test
  Scenario: H5 Item appears
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    When a Salesforce pass runs
    And I open the Review tab of the Salesforce connection
    Then I see the review item "Zeta — Fund II" for "Zeta Capital"

  # H6 — Happy path: accept as a new investor
  @integration_stubs @rack_test
  Scenario: H6 Accept as new investor
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When I accept "Zeta — Fund II" as a new investor "Zeta Capital" with email "ops@zeta.example" into "Showcase Fund I" for 20000000 with folio "ZETA-01"
    Then I should see "Zeta Capital and a"
    And "Zeta Capital" has a commitment "ZETA-01" in "Showcase Fund I" with onboarding not completed
    And the review item "Zeta — Fund II" is "accepted" by Meera
    And the opportunity "Zeta — Fund II" is linked to that commitment
    And "Zeta Capital" is matched to the Account "Zeta Capital"

  # H7 — Happy path: accept onto an existing investor
  @integration_stubs @rack_test
  Scenario: H7 Accept onto an existing investor
    Given the Salesforce has a won opportunity "LP 03 top-up" for the Account "Showcase LP 03"
    And a Salesforce pass ran
    When I accept "LP 03 top-up" onto "Showcase LP 03" into "Showcase Fund I" for 1000000 with folio "SHOW-03B"
    Then "Showcase LP 03" has a commitment "SHOW-03B" in "Showcase Fund I" with onboarding not completed
    And "Showcase LP 03" is matched to the Account "Showcase LP 03"

  # E11 — Edge case: fetched twice, listed once
  @integration_stubs @rack_test
  Scenario: E11 Fetched twice, listed once
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    When a Salesforce pass runs
    And a Salesforce pass runs
    Then the review list holds 1 item

  # E12 — Edge case: a dismissed item stays dismissed when unchanged
  @integration_stubs @rack_test
  Scenario: E12 Dismissed stays dismissed
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When I dismiss "Zeta — Fund II"
    And "Zeta — Fund II" is touched in Salesforce without changes
    And a Salesforce pass runs
    Then the review item "Zeta — Fund II" is "dismissed" by Meera

  # E13 — Edge case: a dismissed item returns when its amount changes
  @integration_stubs @rack_test
  Scenario: E13 Dismissed returns on change
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When I dismiss "Zeta — Fund II"
    And the amount of "Zeta — Fund II" changes to 25000000 in Salesforce
    And a Salesforce pass runs
    Then the review item "Zeta — Fund II" is "pending"

  # E14 — Edge case: a change after accept is flagged, the commitment unchanged
  @integration_stubs @rack_test
  Scenario: E14 Changed after accept
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    And I accepted "Zeta — Fund II" as a new investor "Zeta Capital" with email "ops@zeta.example" into "Showcase Fund I" for 20000000 with folio "ZETA-01"
    When the amount of "Zeta — Fund II" changes to 25000000 in Salesforce
    And a Salesforce pass runs
    And I open the Review tab of the Salesforce connection with "accepted"
    Then I should see "Changed in Salesforce since you accepted it"
    And "Zeta Capital"'s commitment "ZETA-01" is still 20000000

  # X6 — Error case: the commitment's own rules refuse (folio already used)
  @integration_stubs @rack_test
  Scenario: X6 Folio already used
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When I accept "Zeta — Fund II" as a new investor "Zeta Capital" with email "ops@zeta.example" into "Showcase Fund I" for 20000000 with folio "SHOW-01"
    Then the accept form shows an error
    And there is no investor "Zeta Capital"
    And the review item "Zeta — Fund II" is "pending"

  # X14 — Error case: the opportunity is already linked to another commitment (a message, not an error page)
  @integration_stubs @rack_test
  Scenario: X14 Opportunity already linked
    Given the Salesforce has a won opportunity "LP 03 top-up" for the Account "Showcase LP 03"
    And a Salesforce pass ran
    And the opportunity "LP 03 top-up" is already linked to another commitment
    When I accept "LP 03 top-up" onto "Showcase LP 03" into "Showcase Fund I" for 1000000 with folio "SHOW-03B"
    Then I should see "This Salesforce Opportunity is already linked to another commitment."
    And the review item "LP 03 top-up" is "pending"
    And "Showcase LP 03" has no commitment "SHOW-03B"
