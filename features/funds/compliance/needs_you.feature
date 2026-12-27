@funds
Feature: Needs you
  Home lists what waits for this person, most urgent first, with one button per row.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 6)

  # The scenarios that set the day run in-process: a real browser drops a session made in its own past

  Background:
    Given the Horizon compliance setup

  # H17 — Happy path: Rahul decides and edits: overdue, reopened, requests, stopped, facts, in that order
  @rack_test
  Scenario: H17 Approver's list
    Given "Rahul" can also ask for changes
    And "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    And "Single-investee concentration" is with "Arjun"
    And the compliance day is "2026-12-27"
    And "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And "Horizon GIFT Opportunities" carries a pack that cannot run
    And a document of "Horizon Growth Fund I" has facts to confirm
    And I am signed in to compliance as "Rahul"
    When I open Compliance home
    Then Needs you lists, in order, "Overdue 17 days; Overdue 17 days; Reopened; New today; Stopped; Stopped; Stopped; New today"
    And Needs you says "Single-investee concentration is ₹4.23 cr over the limit"
    And Needs you says "with Arjun Test"
    And Needs you says "Minimum investment per investor: Arun Mehta is new"
    And Needs you says "1 request waits for your decision"
    And Needs you says "estimated expenses is missing"
    And Needs you says "its limit could not be worked out"
    And every Needs you row has one button

  # H18 — Happy path: nothing to do, and when the next run is
  @javascript
  Scenario: H18 Nothing to do
    Given I am signed in to compliance as "Rahul"
    When I open Compliance home
    Then the compliance page shows "Nothing needs you"
    And the compliance page shows "The next run is on"

  # E41 — Edge case: Arjun has it and it is not late: not Meera's
  @rack_test
  Scenario: E41 Assigned to someone else
    When the nightly compliance run happens on "2026-12-26"
    And "Single-investee concentration" is with "Arjun"
    And the compliance day is "2026-12-27"
    And I am signed in to compliance as "Meera"
    And I open Compliance home
    Then Needs you does not say "Single-investee concentration"

  # E42 — Edge case: Arjun's item is 22 days late: the owner sees it too
  @rack_test
  Scenario: E42 Someone else's overdue item
    When the nightly compliance run happens on "2026-11-05"
    And "Single-investee concentration" is with "Arjun"
    And the compliance day is "2026-12-27"
    And I am signed in to compliance as "Meera"
    And I open Compliance home
    Then Needs you lists, in order, "Overdue 22 days; Overdue 22 days"
    And Needs you says "with Arjun Test"

  # E43 — Edge case: 13 things to do: eight rows, then a link to each full list
  @javascript
  Scenario: E43 More than eight rows
    When the nightly compliance run happens on "2026-11-05"
    And "Meera" has 11 more duties due on "2026-11-06"
    And I am signed in to compliance as "Meera"
    And I open Compliance home
    Then Needs you shows 8 rows
    And Needs you offers to see all "Register 2, Duties 11"

  # E44 — Edge case: setup is not finished: Getting started first, then Needs you
  @javascript
  Scenario: E44 Setup not finished
    Given monitoring is off for Horizon
    And I am signed in to compliance as "Meera"
    When I open Compliance home
    Then Getting started comes before Needs you

  # E45 — Edge case: a viewer sees only what is assigned to them
  @javascript
  Scenario: E45 Viewer only
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And "Single-investee concentration" is with "Vikram"
    And I am signed in to compliance as "Vikram"
    And I open Compliance home
    Then Needs you says "Single-investee concentration"
    And Needs you does not say "Minimum investment per investor"
