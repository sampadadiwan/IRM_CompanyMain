# The Offers list (/offers), on Rails or with RUST=true on the Rust app: see funds.feature.
# Not here: the search box, which asks the search server (Elasticsearch): the tests have none.
@core @secondaries
Feature: Offers list
  The list shows what sellers offer in the secondary sales a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company;currency=INR"
    And the user has role "company_admin"
    And my firm has the sales "Spring Sale, Winter Sale"
    And the sale "Spring Sale" has these offers:
      | investor     | seller     | quantity | price | approved |
      | Alpha Seller | Asha Rao   | 100      | 200   | yes      |
      | Beta Seller  | Bharat Sen | 300      | 210   | no       |
    And the sale "Winter Sale" has these offers:
      | investor     | seller     | quantity | price | approved |
      | Gamma Seller | Gita Nair  | 200      | 220   | no       |

  Scenario: A company admin reads, sorts and filters
    Given another firm has the sales "Someone Elses Sale"
    And the sale "Someone Elses Sale" has these offers:
      | investor       | seller   | quantity | price | approved |
      | Outside Seller | Otto Out | 400      | 200   | yes      |
    When I open the "/offers" page
    Then the page should come from the app being tested
    And the "offers" table headings should be "Investor, User, Quantity, Price, Allocation Quantity, Allocation Amount, Approved, Verified, Updated At"
    And the "offers" list should have the rows "Alpha Seller, Beta Seller, Gamma Seller" in any order
    And in the "offers" list the row "Alpha Seller" should have "Yes" under "Approved"
    And in the "offers" list the row "Beta Seller" should have "No" under "Approved"
    # Only an approved offer can be completed
    And the row "Alpha Seller" of the "offers" list should have the buttons "Show, Complete Offer Details"
    And the row "Beta Seller" of the "offers" list should have the buttons "Show"
    When I sort the "offers" list with its "Quantity" link
    Then the "offers" list should have the rows "Alpha Seller, Gamma Seller, Beta Seller" in this order
    When I sort the "offers" list with its "Quantity" link
    Then the "offers" list should have the rows "Beta Seller, Gamma Seller, Alpha Seller" in this order
    When I open the "/offers?filter=true" page
    And I filter the list where "full_name" "cont" "Gita"
    Then the "offers" list should have the rows "Gamma Seller" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "offers" list should have the rows "Alpha Seller, Beta Seller, Gamma Seller" in any order
    # One sale's offers, with what may be done for that sale
    When I open the offers of the sale "Spring Sale"
    Then the page should come from the app being tested
    And the "offers" list should have the rows "Alpha Seller, Beta Seller" in any order
    And I should see the "New Offer" button above the list

  Scenario: Change the columns, and more offers than fit on one page
    Given the sale "Spring Sale" has 9 more offers of "Alpha Seller"
    When I open the "/offers" page
    Then the "offers" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "offers" list should have 2 rows
    When I open the "/offers" page
    And I open the columns panel
    And I remove the column "user"
    And I add the column "Full Name"
    And I save the columns
    Then the "offers" table headings should include "Full Name"
    When I open the "/offers" page
    Then the page should come from the app being tested
    And the "offers" table headings should be "Investor, Quantity, Price, Allocation Quantity, Allocation Amount, Approved, Verified, Updated At, Full Name"

  Scenario: An employee sees only the offers of the sales they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the sale "Spring Sale" to me with the permissions "read"
    When I open the "/offers" page
    Then the page should come from the app being tested
    And the "offers" list should have the rows "Alpha Seller, Beta Seller" in any order
    # Looking only: the approved offer is not theirs to complete
    And the row "Alpha Seller" of the "offers" list should have the buttons "Show"
