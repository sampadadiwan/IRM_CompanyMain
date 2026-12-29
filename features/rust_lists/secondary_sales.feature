# The Secondary Sales list (/secondary_sales), on Rails or with RUST=true on the Rust app: see funds.feature.
# The list has no filter panel and no pages of the server's: it is sorted, searched and paged in the browser.
@core @secondaries
Feature: Secondary sales list
  The list shows the firm's secondary sales a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company;currency=INR"
    And the user has role "company_admin"
    And my firm has the sales "Autumn Sale, Spring Sale, Winter Sale"

  Scenario: A company admin reads, searches, sorts and changes the columns
    Given another firm has the sales "Someone Elses Sale"
    When I open the "/secondary_sales" page
    Then the page should come from the app being tested
    And the "secondary_sales" table headings should be "Name, Total Offered, Entity, Start Date, End Date, Min Price, Max Price, Active"
    And the "secondary_sales" list should have the rows "Autumn Sale, Spring Sale, Winter Sale" in any order
    And in the "secondary_sales" list the row "Spring Sale" should have "Yes" under "Active"
    And the row "Spring Sale" of the "secondary_sales" list should have the buttons "Show"
    And I should see the "New Secondary Sale" button above the list
    When I search the DataTables list for "winter"
    Then the "secondary_sales" list should show only "Winter Sale"
    When I clear the DataTables search
    And I sort the "secondary_sales" list by "Name"
    Then the "secondary_sales" list should have the rows "Autumn Sale, Spring Sale, Winter Sale" in this order
    When I sort the "secondary_sales" list by "Name"
    Then the "secondary_sales" list should have the rows "Winter Sale, Spring Sale, Autumn Sale" in this order
    When I open the columns panel
    And I remove the column "entity_name"
    And I save the columns
    Then the "secondary_sales" table headings should be "Name, Total Offered, Start Date, End Date, Min Price, Max Price, Active"
    When I open the "/secondary_sales" page
    Then the page should come from the app being tested
    And the "secondary_sales" table headings should be "Name, Total Offered, Start Date, End Date, Min Price, Max Price, Active"

  # The New button is asked of the role, not of the sale: every employee has it
  Scenario: An employee sees only the sales they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the sale "Spring Sale" to me with the permissions "read"
    When I open the "/secondary_sales" page
    Then the page should come from the app being tested
    And the "secondary_sales" list should have the rows "Spring Sale" in any order
    And the row "Spring Sale" of the "secondary_sales" list should have the buttons "Show"
    And I should see the "New Secondary Sale" button above the list
