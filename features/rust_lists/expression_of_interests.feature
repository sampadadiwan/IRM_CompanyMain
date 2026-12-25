# The Expressions of Interest (/expression_of_interests), on Rails or with RUST=true on the Rust app: see funds.feature.
# The page has no filter panel: it is sorted, searched and paged in the browser.
@core
Feature: Expressions of interest list
  The list shows which investors want to take part in the opportunities a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the opportunities "Apex Foods, Bolt Motors"
    And the opportunity "Apex Foods" of my firm has expressions of interest from "Alpha Partners, Beta Partners"
    And the opportunity "Bolt Motors" of my firm has expressions of interest from "Gamma Partners"

  Scenario: A company admin reads, searches, sorts and changes the columns
    Given another firm has the opportunities "Someone Elses Company"
    And the opportunity "Someone Elses Company" of another firm has expressions of interest from "Outside Partners"
    When I open the "/expression_of_interests" page
    Then the page should come from the app being tested
    And the "expression_of_interests" table headings should be "Created By, Stakeholder, Amount, Approved, Verified, Data Room Access, Allocation Percentage, Allocation Amount"
    And the "expression_of_interests" list should show "Alpha Partners, Beta Partners, Gamma Partners" and not "Outside Partners"
    And in the "expression_of_interests" list the row "Alpha Partners" should have "No" under "Approved"
    And the row menu of "Alpha Partners" in the "expression_of_interests" list should offer "Show, Show Data Room"
    When I search the DataTables list for "gamma"
    Then the "expression_of_interests" list should show only "Gamma Partners"
    When I clear the DataTables search
    And I sort the "expression_of_interests" list by "Stakeholder"
    Then the "expression_of_interests" list should show "Alpha Partners, Beta Partners, Gamma Partners" in this order
    When I sort the "expression_of_interests" list by "Stakeholder"
    Then the "expression_of_interests" list should show "Gamma Partners, Beta Partners, Alpha Partners" in this order
    # One opportunity's interests, which can be added to
    When I open the interests in the opportunity "Apex Foods"
    Then the page should come from the app being tested
    And the "expression_of_interests" list should show "Alpha Partners, Beta Partners" and not "Gamma Partners"
    And I should see the "New Interest" button above the list
    When I open the "/expression_of_interests" page
    And I open the columns panel
    And I remove the column "created_by_name"
    And I add the column "Investor Email"
    And I save the columns
    Then the "expression_of_interests" table headings should include "Investor Email"
    When I open the "/expression_of_interests" page
    Then the page should come from the app being tested
    And the "expression_of_interests" table headings should be "Stakeholder, Amount, Approved, Verified, Data Room Access, Allocation Percentage, Allocation Amount, Investor Email"

  Scenario: An approver may approve; an employee sees only the opportunities they were given
    Given the user has role "approver"
    When I open the "/expression_of_interests" page
    Then the page should come from the app being tested
    And the row menu of "Alpha Partners" in the "expression_of_interests" list should offer "Show, Approve, Show Data Room"
    Given I am signed in as a plain employee of my firm
    And my firm opened the opportunity "Apex Foods" to me with the permissions "read"
    When I open the "/expression_of_interests" page
    Then the page should come from the app being tested
    And the "expression_of_interests" list should show "Alpha Partners, Beta Partners" and not "Gamma Partners"
    And the row menu of "Alpha Partners" in the "expression_of_interests" list should offer "Show"
