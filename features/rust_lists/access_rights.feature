# The firm-wide Access Rights list. The tab on a fund, its forms and buttons: features/core/access_rights.feature, access_right_form_popup.feature
# Runs on either app: bundle exec cucumber features/rust_lists/access_rights.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Access Rights list
  The Access Rights list shows who was given what in the firm, with search and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my name on the core lists is "Meera Shah"
    And my firm has funds "Banyan Fund, Cedar Fund, Acacia Fund"
    And the core lists have these stakeholders:
      | name           | category      | city | tags |
      | Banyan Trust   | Lead Investor | Pune |      |
    And the core lists have these access rights:
      | to                         | for         |
      | stakeholder: Banyan Trust  | Banyan Fund |
      | category: Co-Investor      | Cedar Fund  |

  # A right on a fund is copied to the fund's Data Room folder, so each one shows as two rows
  Scenario: A company admin sees every access right of the firm and searches them
    Given another firm has given a category access to its fund "Outsiders Fund"
    And the search box can find every "AccessRight"
    When I open the "/access_rights" page
    Then the page should come from the app being tested
    And the "access_rights_table" table headings should be "Access To, Access Type, Metadata, For, Granted By"
    And the "access_rights_table" list should have the rows "Banyan Trust, Banyan Trust, Co-Investor, Co-Investor" in any order
    And the row "Banyan Fund" of the "access_rights_table" list should say "Banyan Trust, Fund, Meera Shah"
    And the row "Banyan Fund" of the "access_rights_table" list should have the buttons "Delete"
    When I search the table for "Banyan"
    Then the "access_rights_table" list should have the rows "Banyan Trust, Banyan Trust" in any order

  # The Rust app leaves the list to Rails when one of its rights is a user's or has permissions: the rule for Edit is not in Rust
  Scenario: A right given to a user can be edited
    Given the core lists have these access rights:
      | to             | for         |
      | user: Asha Rao | Acacia Fund |
    When I open the "/access_rights" page
    Then the page should come from Rails
    And the "access_rights_table" list should have the rows "Banyan Trust, Banyan Trust, Co-Investor, Co-Investor, Asha Rao, Asha Rao" in any order
    And the row "Acacia Fund" of the "access_rights_table" list should have the buttons "Edit, Delete"

  # Without a record to list the rights of, Rails refuses anyone but a company admin
  Scenario: An employee may not open the firm-wide list
    Given I am signed in as a plain employee of my firm
    When I open the "/access_rights" page
    Then I should be denied the page

  Scenario: More access rights than fit on one page
    Given my firm has 4 more funds
    And the core lists give the category "Family Office" every extra fund
    When I open the "/access_rights" page
    Then the page should come from the app being tested
    And the "access_rights_table" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "access_rights_table" list should have 2 rows
