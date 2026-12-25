# The Allocations list (/allocations), on Rails or with RUST=true on the Rust app: see funds.feature.
# The page has no search box. Not here: the bulk actions (features/security/bulk_actions_authorization.feature).
@core @secondaries
Feature: Allocations list
  The list shows which seller's offer was matched with which buyer's interest, in the sales a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company;currency=INR"
    And the user has role "company_admin"
    And my firm has the sales "Spring Sale, Winter Sale"
    And the sale "Spring Sale" has these offers:
      | investor     | seller     | quantity | price | approved |
      | Alpha Seller | Asha Rao   | 1000     | 200   | yes      |
      | Beta Seller  | Bharat Sen | 1000     | 210   | yes      |
    And the sale "Winter Sale" has these offers:
      | investor     | seller     | quantity | price | approved |
      | Gamma Seller | Gita Nair  | 1000     | 220   | yes      |
    And the sale "Spring Sale" has these interests:
      | investor     | buyer        | quantity | price |
      | Alpha Buyer  | Acme Buying  | 1000     | 300   |
    And the sale "Winter Sale" has these interests:
      | investor     | buyer        | quantity | price |
      | Beta Buyer   | Cedar Buying | 1000     | 300   |
    And these allocations are made:
      | seller     | buyer        | quantity | notes  |
      | Asha Rao   | Acme Buying  | 100      | first  |
      | Bharat Sen | Acme Buying  | 300      | second |
      | Gita Nair  | Cedar Buying | 200      | third  |

  Scenario: A company admin reads, sorts and filters
    Given another firm has the sales "Someone Elses Sale"
    And the sale "Someone Elses Sale" has these offers:
      | investor       | seller   | quantity | price | approved |
      | Outside Seller | Otto Out | 1000     | 200   | yes      |
    And the sale "Someone Elses Sale" has these interests:
      | investor      | buyer          | quantity | price |
      | Outside Buyer | Outside Buying | 1000     | 300   |
    And these allocations are made:
      | seller   | buyer          | quantity | notes   |
      | Otto Out | Outside Buying | 400      | outside |
    When I open the "/allocations" page
    Then the page should come from the app being tested
    And the "allocations" table headings should be "Offer, Offer Investor, Offer Price, Offer Quantity, Interest, Interest Investor, Interest Price, Interest Quantity, Allocation Quantity, Allocation Price, Allocation Amount, Notes, Verified"
    And the "allocations" list should have the rows "Asha Rao, Bharat Sen, Gita Nair" in any order
    And in the "allocations" list the row "Asha Rao" should have "Acme Buying" under "Interest"
    And the row "Asha Rao" of the "allocations" list should have the buttons "Show, Edit"
    When I sort the "allocations" list with its "Allocation Quantity" link
    Then the "allocations" list should have the rows "Asha Rao, Gita Nair, Bharat Sen" in this order
    When I sort the "allocations" list with its "Allocation Quantity" link
    Then the "allocations" list should have the rows "Bharat Sen, Gita Nair, Asha Rao" in this order
    # A heading of a linked record sorts too
    When I sort the "allocations" list with its "Offer" link
    Then the "allocations" list should have the rows "Asha Rao, Bharat Sen, Gita Nair" in this order
    When I open the "/allocations?filter=true" page
    And I filter the sales list where "notes" "cont" "third"
    Then the "allocations" list should have the rows "Gita Nair" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "allocations" list should have the rows "Asha Rao, Bharat Sen, Gita Nair" in any order
    When I open the allocations of the sale "Spring Sale"
    Then the page should come from the app being tested
    And the "allocations" list should have the rows "Asha Rao, Bharat Sen" in any order

  Scenario: Change the columns, and more allocations than fit on one page
    Given 9 more allocations are made from "Asha Rao" to "Acme Buying"
    When I open the "/allocations" page
    Then the "allocations" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "allocations" list should have 2 rows
    When I open the "/allocations" page
    And I open the columns panel
    And I remove the column "notes"
    And I remove the column "interest_price"
    And I save the columns
    Then the "allocations" table headings should be "Offer, Offer Investor, Offer Price, Offer Quantity, Interest, Interest Investor, Interest Quantity, Allocation Quantity, Allocation Price, Allocation Amount, Verified"
    When I open the "/allocations" page
    Then the page should come from the app being tested
    And the "allocations" table headings should be "Offer, Offer Investor, Offer Price, Offer Quantity, Interest, Interest Investor, Interest Quantity, Allocation Quantity, Allocation Price, Allocation Amount, Verified"

  Scenario: An employee sees only the allocations of the sales they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the sale "Spring Sale" to me with the permissions "read"
    When I open the "/allocations" page
    Then the page should come from the app being tested
    And the "allocations" list should have the rows "Asha Rao, Bharat Sen" in any order
    And the row "Asha Rao" of the "allocations" list should have the buttons "Show"
