# The Deals list, on either app (see funds.feature for how to run it). The grid is sorted and searched in the browser.
# Not repeated here: changing the grid's columns and remembering the view, in features/startups/deals/deal_index_grid_view.feature.
@core
Feature: Deals list
  The deals a user may see, as cards or as a grid.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the deals "Alpha Round, Bravo Round, Charlie Round"

  Scenario: The firm's deals as cards, then as a grid that is sorted and searched
    Given another firm has the deal "Someone Elses Round" with the investor "Other Investor"
    When I open the "/deals" page
    Then the deal cards should be "Alpha Round, Bravo Round, Charlie Round" and come from the app being tested
    And I should see the "New Deal" button above the list
    When I follow the tag "Tag2" on a deal card
    Then the deal cards should be "Bravo Round" and come from the app being tested
    When I choose the grid view of the deals
    And I open the "/deals" page
    Then the page should come from the app being tested
    And the "deals" table headings should be "Name, Amount, Status, Start Date, End Date, Tags"
    And the "deals" list should have the rows "Alpha Round, Bravo Round, Charlie Round" in any order
    And the "deals" list should link each name to its record
    And the row "Bravo Round" of the "deals" list should have the buttons "View"
    When I sort the "deals" list by "Amount"
    Then the "deals" list should have the rows "Alpha Round, Bravo Round, Charlie Round" in this order
    When I sort the "deals" list by "Amount"
    Then the "deals" list should have the rows "Charlie Round, Bravo Round, Alpha Round" in this order
    When I search the DataTables list for "bravo"
    Then the "deals" list should show only "Bravo Round"

  Scenario: Filter the grid, then clear the filter
    When I open the "/deals" page
    And I choose the grid view of the deals
    And I open the "/deals?filter=true" page
    And I filter the list where "name" "cont" "Alpha"
    Then the "deals" list should have the rows "Alpha Round" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "deals" list should have the rows "Alpha Round, Bravo Round, Charlie Round" in any order
    And the page should come from the app being tested

  Scenario: An employee sees only the deals they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the deal "Charlie Round" to look only
    When I open the "/deals" page
    Then the deal cards should be "Charlie Round" and come from the app being tested
    And I should see the "New Deal" button above the list
