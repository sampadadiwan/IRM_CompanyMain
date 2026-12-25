# The list pages the Rust app (irm-rs) draws, checked in the browser. The same file runs on either app:
#   Rails: bundle exec cucumber features/rust_lists/funds.feature
#   Rust:  RUST=true bundle exec cucumber features/rust_lists/funds.feature
@core
Feature: Funds list
  The Funds list shows the funds a user may see, with search, sorting, filters, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has funds "Growth Fund I, Income Fund, Venture Fund"

  Scenario: The list shows my firm's funds
    Given another firm has a fund "Someone Elses Fund"
    When I open the "/funds" page
    Then the page should come from the app being tested
    And the "funds" table headings should be "Name, Category, Tag List, Committed, Collected, Distributed"
    And the "funds" list should have the rows "Growth Fund I, Income Fund, Venture Fund" in any order
    And the "funds" list should link each name to its record

  Scenario: Search
    When I open the "/funds" page
    And I search the DataTables list for "income"
    Then the "funds" list should show only "Income Fund"
    When I clear the DataTables search
    Then the "funds" list should have the rows "Growth Fund I, Income Fund, Venture Fund" in any order

  Scenario: Sort by name, both ways
    When I open the "/funds" page
    And I sort the "funds" list by "Name"
    Then the "funds" list should have the rows "Growth Fund I, Income Fund, Venture Fund" in this order
    When I sort the "funds" list by "Name"
    Then the "funds" list should have the rows "Venture Fund, Income Fund, Growth Fund I" in this order

  Scenario: Filter, then clear the filter
    When I open the "/funds?filter=true" page
    And I filter the list where "name" "cont" "Income"
    Then the page should come from the app being tested
    And the "funds" list should have the rows "Income Fund" in any order
    When I clear the list filter
    Then the page should come from the app being tested
    And the "funds" list should have the rows "Growth Fund I, Income Fund, Venture Fund" in any order

  Scenario: Change the columns
    Given my firm has no saved "Fund" columns
    When I open the "/funds" page
    And I open the columns panel
    And I remove the column "category"
    And I add the column "Currency"
    And I save the columns
    Then the "funds" table headings should include "Currency"
    When I open the "/funds" page
    Then the page should come from the app being tested
    And the "funds" table headings should be "Name, Tag List, Committed, Collected, Distributed, Currency"

  Scenario: More funds than fit on one page
    Given my firm has 9 more funds
    When I open the "/funds" page
    Then the "funds" list should have 10 rows
    When I go to page 2 of the list
    Then the "funds" list should have 2 rows

  Scenario: A company admin may add funds
    When I open the "/funds" page
    Then I should see the "New Fund" button above the list
    And the row "Income Fund" of the "funds" list should have the buttons "Show, Dashboard, Sign In Report"

  Scenario: An employee sees only the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/funds" page
    Then the page should come from the app being tested
    And the "funds" list should have the rows "Income Fund" in any order
    And the row "Income Fund" of the "funds" list should have the buttons "Show, Dashboard, Sign In Report"
    And I should not see the "New Fund" button above the list

  # The Rust app draws the lists for a firm's own staff only; it hands every other kind of user to Rails
  Scenario: An investor sees only the funds opened to them, without the firm's reports
    Given I am signed in as an investor who was given the fund "Venture Fund"
    When I open the "/funds" page
    Then the page should come from Rails
    And the "funds" list should have 1 row
    And the row "Venture Fund" of the "funds" list should have the buttons "Show"
    And I should not see the "New Fund" button above the list
