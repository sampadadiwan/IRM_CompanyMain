# Favorites > View All. Adding, renaming, pinning and deleting: features/core/favorites.feature
# Runs on either app: bundle exec cucumber features/rust_lists/favorites.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Favorites list
  The Favorites page shows my own favorites and those pinned for everyone in the firm. The browser sorts and searches it.

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the firm has a user "Sam" with role "employee"
    And another firm has an employee "Kai"
    And "Meera" has a favorite "My funds" for "/funds"
    And "Meera" has pinned a favorite "Our calls" for "/capital_calls"
    And "Sam" has a favorite "Sams list" for "/investors"
    And "Kai" has pinned a favorite "Their list" for "/funds"

  Scenario: A company admin may change the pinned favorites, and searches the list
    When I open the "/favorites" page
    Then the page should come from the app being tested
    And the favorites list should be:
      | title     | shown to | buttons      |
      | Our calls | Everyone | Edit, Delete |
      | My funds  | Only me  | Edit, Delete |
    When I search the DataTables list for "calls"
    Then the favorites list should be:
      | title     | shown to | buttons      |
      | Our calls | Everyone | Edit, Delete |

  Scenario: An employee may change only their own
    When I sign in as "Sam"
    And I open the "/favorites" page
    Then the page should come from the app being tested
    And the favorites list should be:
      | title     | shown to | buttons      |
      | Our calls | Everyone |              |
      | Sams list | Only me  | Edit, Delete |
