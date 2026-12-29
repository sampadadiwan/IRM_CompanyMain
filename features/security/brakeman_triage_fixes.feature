@security @core
Feature: Faults found by the 2026-12 Brakeman triage stay fixed
  docs/security/brakeman_triage_2026_12.md. BT1 page links, BT2 report links, BT3 rule checks,
  BT4 entity merge.

  Background:
    Given there is a user "first_name=Asha" for an entity "name=Triage Capital;entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is a fund "name=Triage Fund I;currency=INR" for the entity

  # BT1-1 — a crafted frame value in the address stays text inside the page number links
  Scenario: BT1-1 A crafted frame value cannot add markup to the access rights page links
    Given the fund has 12 access rights
    And I am signed in as the current user
    When I open the fund's access rights with a crafted frame value
    Then the crafted markup is not on the page
    And the page number links carry the crafted value as plain text

  # BT1-2 — the normal frame name is unchanged and page 2 still loads inside it
  @javascript
  Scenario: BT1-2 Page 2 of the access rights still opens
    Given the fund has 12 access rights
    And I am signed in as the current user
    When I open the fund's access rights
    And I click page 2 of the list
    Then I see the remaining access rights

  # BT2-1 — a report address that would run a script is shown as text, never as a link
  Scenario: BT2-1 A javascript report address is not clickable
    Given the fund has a report called "Quarter Pack"
    And I am signed in as the current user
    When I change the report address to "javascript:alert(1)"
    And I open the report
    Then there is no script link on the page
    When I browse all the reports
    Then there is no script link on the page

  # BT2-2 — an ordinary report address still links as before
  Scenario: BT2-2 A normal report address is still a link
    Given the fund has a report called "Quarter Pack"
    And I am signed in as the current user
    When I change the report address to "/funds?units=true"
    And I open the report
    Then the report name links to the report address

  # BT3-1 — staff with no access to the fund get nothing back about its capital call
  @rack_test
  Scenario: BT3-1 A rule check is refused for staff without access to the fund
    Given the fund has a saved capital call
    And there is an employee "Nina" with no access to the fund
    And the employee without access is signed in
    When a rule check is sent for the capital call
    Then the rule check is refused as not found
    When a rule check is sent for a new allocation run on the fund
    Then the rule check is refused as not found

  # BT3-2 — the company admin still gets an answer
  @rack_test
  Scenario: BT3-2 A rule check still answers the company admin
    Given the fund has a saved capital call
    And I am signed in as the current user
    When a rule check is sent for the capital call
    Then the rule check answers
    When a rule check is sent for a new allocation run on the fund
    Then the rule check answers

  # BT4-1 — support merges two entities and lands on the kept one
  Scenario: BT4-1 Merging two entities ends on the kept entity
    Given the user has role "support"
    And there are two investor entities "Old Name LLP" and "New Name LLP"
    And I am signed in as the current user
    When I merge "Old Name LLP" into "New Name LLP" on the merge screen
    Then I see that the merge completed for "New Name LLP"

  # BT5-1 — a HEAD request only looks at the merge screens, it never runs the merge
  @rack_test
  Scenario: BT5-1 A HEAD request to a merge screen does not run the merge
    Given the user has role "support"
    And I am signed in as the current user
    When a HEAD request is sent to the two merge screens
    Then both answer without trying to merge

  # BT3-3 — staff who were given the fund still get an answer
  @rack_test
  Scenario: BT3-3 A rule check still answers an employee with access to the fund
    Given the fund has a saved capital call
    And there is an employee "Ravi" with no access to the fund
    And the employee is given read access to the fund
    And the employee without access is signed in
    When a rule check is sent for the capital call
    Then the rule check answers

  # BT3-4 — any employee may run a ratio template, so any employee gets its warnings
  @rack_test
  Scenario: BT3-4 A rule check for a ratio template still answers an ordinary employee
    Given the fund has a saved ratio run template
    And there is an employee "Nina" with no access to the fund
    And the employee without access is signed in
    When a rule check is sent for the ratio run template
    Then the rule check answers

  # BT3-5 — a posted id cannot swap in another firm's call after the permission check
  @rack_test
  Scenario: BT3-5 A posted id does not read another firm's capital call
    Given the default validation rules are seeded
    And the fund has a saved capital call
    And another firm has a capital call for the investor "Hidden Harbour LP"
    And I am signed in as the current user
    When a rule check is sent for the capital call with the other firm's id in the form values
    Then the rule check answers
    And the answer does not name "Hidden Harbour LP"
