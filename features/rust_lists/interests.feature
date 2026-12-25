# The Interests list (/interests), on Rails or with RUST=true on the Rust app: see funds.feature.
# The page has no search box and no columns button.
@core @secondaries
Feature: Interests list
  The list shows what buyers want in the secondary sales a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company;currency=INR"
    And the user has role "company_admin"
    And my firm has the sales "Spring Sale, Winter Sale"
    And the sale "Spring Sale" has these interests:
      | investor     | buyer        | quantity | price |
      | Alpha Buyer  | Acme Buying  | 100      | 200   |
      | Beta Buyer   | Birch Buying | 300      | 210   |
    And the sale "Winter Sale" has these interests:
      | investor     | buyer        | quantity | price |
      | Gamma Buyer  | Cedar Buying | 200      | 220   |

  Scenario: A company admin reads, sorts, filters and turns the page
    Given another firm has the sales "Someone Elses Sale"
    And the sale "Someone Elses Sale" has these interests:
      | investor      | buyer          | quantity | price |
      | Outside Buyer | Outside Buying | 400      | 200   |
    When I open the "/interests" page
    Then the page should come from the app being tested
    And the "interests" table headings should be "Buyer Entity, Stakeholder, User, Quantity, Price, Allocation quantity, Allocation Amount, Status, Verified, Created at"
    And there should be no columns button
    And the "interests" list should have the rows "Acme Buying, Birch Buying, Cedar Buying" in any order
    And in the "interests" list the row "Acme Buying" should have "Pending" under "Status"
    And the row "Acme Buying" of the "interests" list should have the buttons "Show, Change Status"
    When I sort the "interests" list with its "Quantity" link
    Then the "interests" list should have the rows "Acme Buying, Cedar Buying, Birch Buying" in this order
    When I sort the "interests" list with its "Quantity" link
    Then the "interests" list should have the rows "Birch Buying, Cedar Buying, Acme Buying" in this order
    When I open the "/interests?filter=true" page
    And I filter the sales list where "buyer_entity_name" "cont" "Cedar"
    Then the "interests" list should have the rows "Cedar Buying" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "interests" list should have the rows "Acme Buying, Birch Buying, Cedar Buying" in any order
    # One sale's interests, with what may be done for that sale
    When I open the interests of the sale "Spring Sale"
    Then the page should come from the app being tested
    And the "interests" list should have the rows "Acme Buying, Birch Buying" in any order
    And I should see the "New Interest" button above the list
    Given the sale "Winter Sale" has 9 more interests of "Gamma Buyer"
    When I open the "/interests" page
    Then the "interests" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "interests" list should have 2 rows

  Scenario: An employee sees only the interests of the sales they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the sale "Spring Sale" to me with the permissions "read"
    When I open the "/interests" page
    Then the page should come from the app being tested
    And the "interests" list should have the rows "Acme Buying, Birch Buying" in any order
    # Looking only: the status is not theirs to change
    And the row "Acme Buying" of the "interests" list should have the buttons "Show"
