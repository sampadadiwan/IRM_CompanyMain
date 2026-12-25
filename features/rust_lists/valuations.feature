# The Valuations list, on either app (see funds.feature for how to run it).
@core
Feature: Valuations list
  The prices of the firm's instruments, the newest first, with sort links, a filter, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the company "Acme Robotics" has the valuations "February price, March price, April price"

  Scenario: The firm's valuations, sorted and filtered
    Given another firm has the valuation "Someone Elses price"
    And the company "Acme Robotics" has the market price "Exchange price"
    When I open the "/valuations" page
    Then the page should come from the app being tested
    And the "valuations" table headings should be "Name, Valuation Date, Per Share Value, Currency, Source, Price Type"
    And the "valuations" list should have the rows "Exchange price, April price, March price, February price" in this order
    And the row "March price" of the "valuations" list should have the buttons "Show"
    When I sort the "valuations" list with its "Valuation Date" link
    Then the "valuations" list should have the rows "February price, March price, April price, Exchange price" in this order
    When I sort the "valuations" list with its "Valuation Date" link
    Then the "valuations" list should have the rows "Exchange price, April price, March price, February price" in this order
    When I open the "/valuations?filter=true" page
    And I filter the list where "source" "cont" "market"
    Then the "valuations" list should have the rows "Exchange price" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "valuations" list should have the rows "February price, March price, April price, Exchange price" in any order
    And the page should come from the app being tested

  Scenario: Change the columns
    Given my firm has no saved "Valuation" columns
    When I open the "/valuations" page
    And I open the columns panel
    And I remove the column "price_type"
    And I add the column "Synthetic"
    And I save the columns
    Then the "valuations" table headings should include "Synthetic"
    When I open the "/valuations" page
    Then the page should come from the app being tested
    And the "valuations" table headings should be "Name, Valuation Date, Per Share Value, Currency, Source, Synthetic"

  # Valuations have no access rights of their own: everybody in the firm sees them all
  Scenario: An employee sees every valuation of the firm, a page at a time
    Given another firm has the valuation "Someone Elses price"
    And the company "Beta Foods" has the valuations "V1, V2, V3, V4, V5, V6, V7, V8"
    And I am signed in as a plain employee of my firm
    When I open the "/valuations" page
    Then the page should come from the app being tested
    And the "valuations" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "valuations" list should have 1 row
    When I open the "/valuations?per_page=20" page
    Then the page should come from the app being tested
    And the "valuations" list should have the rows "February price, March price, April price, V1, V2, V3, V4, V5, V6, V7, V8" in any order
    And the row "March price" of the "valuations" list should have the buttons "Show"
