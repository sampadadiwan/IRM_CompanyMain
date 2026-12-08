@integrations
Feature: Salesforce — figures out, won opportunities in
  The real Salesforce connector, run against the simulated Salesforce (design D10); sign-in against
  Salesforce's real hosts is stubbed.
  Worked examples: openspec/changes/salesforce-connector/business-rules.md § 3

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And my entity has a simulated Salesforce connection

  # H8 — Happy path: connecting a real org (Salesforce's sign-in stubbed)
  @integration_stubs @rack_test
  Scenario: H8 Connect
    When I connect Salesforce and Salesforce grants instance "https://alpha.my.salesforce.com"
    Then the connection "Salesforce · alpha.my.salesforce.com" is "connected"
    And a security event "integration.connected" is recorded

  # H9 — Happy path: a payment updates that commitment's record
  @integration_stubs @rack_test
  Scenario: H9 Payment updates the record
    Given all showcase LPs are matched to their Salesforce Accounts
    And Showcase Fund I has an approved call with a remittance per LP
    When "Showcase LP 01"'s remittance becomes Paid
    Then Salesforce holds a CapHive commitment record for "Showcase LP 01" with CapHive's current figures
    And the newest delivery is "Delivered" with 1 sent

  # H10 — Happy path: a call approval updates every matched LP in one request
  @integration_stubs @rack_test
  Scenario: H10 Call approved updates 20
    Given all showcase LPs are matched to their Salesforce Accounts
    When a call on Showcase Fund I is approved
    Then the newest delivery is "Delivered" with 20 sent
    And Salesforce received 1 upsert request

  # H11 — Happy path: Send all figures
  @integration_stubs @rack_test
  Scenario: H11 Send all figures
    Given all showcase LPs are matched to their Salesforce Accounts
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent
    And every CapHive commitment record links to the commitment on "alpha"

  # H12 — Happy path: a won opportunity is fetched into the review list
  @integration_stubs @rack_test
  Scenario: H12 Won opportunity fetched
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    When I click Sync now on the Salesforce connection
    Then the review list holds "Zeta — Fund II" for "Zeta Capital" with amount 20000000, close date "2026-12-15" and owner "Anika Rao"

  # H13 — Happy path: one alert per fetch that adds items
  @integration_stubs @rack_test
  Scenario: H13 Admins alerted once per fetch
    Given 3 Salesforce opportunities are Closed Won
    When a Salesforce pass runs
    Then Meera gets 1 alert "3 won opportunities to review in Salesforce"

  # E15 — Edge case: unchanged figures aren't sent again
  @integration_stubs @rack_test
  Scenario: E15 Unchanged not sent
    Given all showcase LPs are matched to their Salesforce Accounts
    And all figures were sent
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 0 sent and 20 skipped

  # E16 — Edge case: an unmatched investor is counted, not sent
  @integration_stubs @rack_test
  Scenario: E16 Unmatched counted
    Given all showcase LPs but "Showcase LP 20" are matched to their Salesforce Accounts
    When a call on Showcase Fund I is approved
    Then the newest delivery is "Delivered" with 19 sent and detail "1 not matched"

  # E17 — Edge case: an expired session is renewed once, unseen
  @integration_stubs @rack_test
  Scenario: E17 Session expired, renewed
    Given all showcase LPs are matched to their Salesforce Accounts
    And the Salesforce session has expired
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" with 20 sent
    And Salesforce's token endpoint was called 1 time

  # E18 — Edge case: a fetch is skipped when the org's API allowance is low
  @integration_stubs @rack_test
  Scenario: E18 API limit low
    Given the Salesforce org has used 13800 of 15000 API calls today
    When a Salesforce pass runs
    Then the newest Salesforce pass is "Skipped" with detail "Salesforce API limit low (8% left)"

  # E19 — Edge case: Salesforce's request limit answer is retried
  @integration_stubs @rack_test
  Scenario: E19 Request limit exceeded, retried
    Given all showcase LPs are matched to their Salesforce Accounts
    And the simulated Salesforce answers "rate_limited" on the next call
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Delivered" after 2 attempts

  # E20 — Edge case: an opportunity that isn't won is ignored
  @integration_stubs @rack_test
  Scenario: E20 Not won ignored
    Given the Salesforce opportunity "Zeta — Fund II" moves to "Qualification"
    When a Salesforce pass runs
    Then the newest Salesforce pass is "Completed" with read 0
    And the review list is empty

  # E21 — Edge case: the next fetch sees only the boundary record, unchanged
  @integration_stubs @rack_test
  Scenario: E21 Only since the last fetch
    Given the Salesforce opportunity "Zeta — Fund II" is Closed Won
    And a Salesforce pass ran
    When a Salesforce pass runs
    Then the newest Salesforce pass is "Completed" with read 1, written 0, skipped 1
    And the review list holds 1 item

  # E22 — Edge case: two jobs renewing together renew once
  @integration_stubs @rack_test
  Scenario: E22 Two renewals at once
    Given the Salesforce session has expired
    When two jobs renew the Salesforce session after the same failed call
    Then Salesforce's token endpoint was called 1 time

  # X9 — Error case: renewal refused → Needs reconnecting, one alert
  @integration_stubs @rack_test
  Scenario: X9 Renewal refused
    Given all showcase LPs are matched to their Salesforce Accounts
    And the simulated Salesforce answers "refused" on every call
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Failed" with detail "Salesforce refused CapHive's access"
    And the Salesforce connection is "needs_reconnect" with 1 alert to Meera

  # X10 — Error case: the CapHive commitment object isn't installed
  @integration_stubs @rack_test
  Scenario: X10 Object not installed
    Given all showcase LPs are matched to their Salesforce Accounts
    And the Salesforce org doesn't have the CapHive commitment object
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Failed" with detail "Install the CapHive commitment object in Salesforce first"
    And the Salesforce connection is "connected"

  # X11 — Error case: a field rejected by Salesforce
  @integration_stubs @rack_test
  Scenario: X11 Field rejected
    Given all showcase LPs are matched to their Salesforce Accounts
    And the simulated Salesforce rejects field "Paid__c" on the next call
    When I click "Send all figures" on the Salesforce connection
    Then the newest delivery is "Failed" with detail "Salesforce rejected field Paid__c"
    And the Salesforce connection is "connected"
