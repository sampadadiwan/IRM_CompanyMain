# The Stakeholders list. The columns panel itself (reorder, rename, search kept): features/core/grid_columns_inline_settings_panel.feature
# Runs on either app: bundle exec cucumber features/rust_lists/investors.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Stakeholders list
  The Stakeholders list shows the stakeholders a user may see, with search, sorting, filters, columns and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these stakeholders:
      | name           | category      | city   | tags  |
      | Banyan Trust   | Lead Investor | Pune   | north |
      | Cedar Partners | Co-Investor   | Mumbai | west  |
      | Acacia Capital | Lead Investor | Delhi  | north |

  Scenario: A company admin sees the firm's stakeholders, sorts, searches and filters them
    Given another firm has the core stakeholder "Someone Elses Stakeholder"
    And the search box can find every "Investor"
    When I open the "/investors" page
    Then the page should come from the app being tested
    And the "investors" table headings should be "Stakeholder, Tags, Category, Access, City"
    And the "investors" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order
    And the "investors" list should link each name to its record
    And the row "Banyan Trust" of the "investors" list should say "north, Lead Investor, Pune"
    And the row "Banyan Trust" of the "investors" list should have the buttons "Show, Edit, Dashboard"
    And I should see the "Onboard" button above the list
    When I sort the "investors" list with its "Stakeholder" link
    Then the "investors" list should have the rows "Acacia Capital, Banyan Trust, Cedar Partners" in this order
    When I sort the "investors" list with its "Stakeholder" link
    Then the "investors" list should have the rows "Cedar Partners, Banyan Trust, Acacia Capital" in this order
    When I open the "/investors" page
    And I search the table for "Cedar"
    Then the "investors" list should have the rows "Cedar Partners" in any order
    When I open the "/investors?filter=true" page
    And I filter the list where "city" "eq" "Delhi"
    Then the "investors" list should have the rows "Acacia Capital" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "investors" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order

  Scenario: Change the columns
    Given my firm has no saved "Investor" columns
    When I open the "/investors" page
    And I open the columns panel
    And I remove the column "tag_list"
    And I save the columns
    Then the "investors" table headings should be "Stakeholder, Category, Access, City"
    When I open the "/investors" page
    Then the page should come from the app being tested
    And the "investors" table headings should be "Stakeholder, Category, Access, City"

  Scenario: An employee sees only the stakeholders they were given
    Given I am signed in as a plain employee of my firm
    And I was given "read" access to the stakeholder "Cedar Partners"
    And I was given "read, update" access to the stakeholder "Acacia Capital"
    When I open the "/investors" page
    Then the page should come from the app being tested
    And the "investors" list should have the rows "Cedar Partners, Acacia Capital" in any order
    And the row "Cedar Partners" of the "investors" list should have the buttons "Show, Dashboard"
    And I should not see the "Onboard" button above the list
    And there should be no columns button

  Scenario: More stakeholders than fit on one page
    Given the core lists have 9 more stakeholders
    When I open the "/investors" page
    Then the "investors" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "investors" list should have 2 rows
