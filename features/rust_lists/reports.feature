# The Reports page, as cards and as a table. The browser sorts, searches and pages the table; there is no filter panel or columns button
# Runs on either app: bundle exec cucumber features/rust_lists/reports.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Reports list
  The Reports page shows the firm's saved reports and CapHive's. An AI draft is shown only to the user who made it.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these reports:
      | name            | of           | category | tags  | description      |
      | Banyan Report   | me           | Funds    | north | Funds of Banyan  |
      | Cedar Report    | Asha Rao     | Calls    | south | Calls of Cedar   |
      | Acacia Report   | CapHive      | Funds    | east  | Funds for all    |
      | Colleague Draft | Asha Rao     | AI draft |       | Not ready        |
      | My Draft        | me           | AI draft |       | Nearly ready     |
      | Outsiders Report | another firm | Funds   |       | Not ours         |

  Scenario: The report cards, and one category of them
    When I open the "/reports" page
    Then the page with the heading "All Reports" should come from the app being tested
    And the report cards should be "Banyan Report, Cedar Report, Acacia Report, My Draft"
    And the report card "Cedar Report" should offer "Show, Edit, Configure Grid" in its menu
    And the report card "Acacia Report" should offer "Show" in its menu
    When I open the "/reports?category=Funds" page
    Then the page with the heading "All Reports" should come from the app being tested
    And the report cards should be "Banyan Report, Acacia Report"

  # The Rust app draws the cards only and leaves the table to Rails
  Scenario: The reports as a table, sorted and searched
    When I open the "/reports?no_card=true" page
    Then the page should come from Rails
    And the "reports" table headings should be "Name, Category, Tags, Description"
    And the "reports" list should have the rows "Banyan Report, Cedar Report, Acacia Report, My Draft" in any order
    And the "reports" list should link each name to its record
    And the row "Cedar Report" of the "reports" list should have the buttons "Show, Edit"
    And the row "Acacia Report" of the "reports" list should have the buttons "Show"
    When I sort the "reports" list by "Name"
    Then the "reports" list should have the rows "Acacia Report, Banyan Report, Cedar Report, My Draft" in this order
    When I sort the "reports" list by "Name"
    Then the "reports" list should have the rows "My Draft, Cedar Report, Banyan Report, Acacia Report" in this order
    When I search the DataTables list for "south"
    Then the "reports" list should show only "Cedar Report"

  Scenario: An employee sees the firm's reports, without the drafts of others
    Given I am signed in as a plain employee of my firm
    When I open the "/reports?no_card=true" page
    Then the page should come from Rails
    And the "reports" list should have the rows "Banyan Report, Cedar Report, Acacia Report" in any order
    And the row "Banyan Report" of the "reports" list should have the buttons "Show, Edit"
