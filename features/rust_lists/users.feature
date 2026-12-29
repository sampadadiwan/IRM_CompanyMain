# The firm's Users list. It has no filter panel, and the browser pages it
# Runs on either app: bundle exec cucumber features/rust_lists/users.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Users list
  The Users list shows everyone who signs in to the firm. What a user may do with each row depends on their role.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my name on the core lists is "Meera Shah"
    And the core lists have these colleagues:
      | first name | last name | role          | tags    |
      | Zoya       | Khan      | company_admin | finance |
      | Asha       | Rao       | employee      | ops     |

  Scenario: A company admin sees the firm's users, sorts and searches them
    Given another firm has the colleague "Outsider"
    When I open the "/users" page
    Then the page should come from the app being tested
    And the "users" table headings should be "First name, Last name, Roles, Tags, Entity"
    And the "users" list should have the rows "Meera, Zoya, Asha" in any order
    And the "users" list should link each name to its record
    And the row "Zoya" of the "users" list should say "Khan, Company Admin, finance"
    And the row "Asha" of the "users" list should have the buttons "Show, Edit, Fund Access"
    And I should see the "New User" button above the list
    When I sort the "users" list by "First name"
    Then the "users" list should have the rows "Asha, Meera, Zoya" in this order
    When I sort the "users" list by "First name"
    Then the "users" list should have the rows "Zoya, Meera, Asha" in this order
    When I search the DataTables list for "finance"
    Then the "users" list should show only "Zoya"
    When I clear the DataTables search
    Then the "users" list should have the rows "Meera, Zoya, Asha" in any order

  Scenario: Change the columns
    Given my firm has no saved "User" columns
    When I open the "/users" page
    And I open the columns panel
    And I remove the column "tag_list"
    And I add the column "Email"
    And I save the columns
    Then the "users" table headings should include "Email"
    When I open the "/users" page
    Then the page should come from the app being tested
    And the "users" table headings should be "First name, Last name, Roles, Entity, Email"

  Scenario: An employee sees their colleagues, and may open and edit only themselves
    Given I am signed in as a plain employee of my firm
    And my name on the core lists is "Kabir Das"
    When I open the "/users" page
    Then the page should come from the app being tested
    And the "users" list should have the rows "Meera, Zoya, Asha, Kabir" in any order
    And the row "Kabir" of the "users" list should have the buttons "Show, Edit"
    And the row "Asha" of the "users" list should have no buttons
    And I should not see the "New User" button above the list
    And there should be no columns button
