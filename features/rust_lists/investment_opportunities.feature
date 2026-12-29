# The Investment Opportunities (/investment_opportunities), on Rails or with RUST=true on the Rust app: see funds.feature.
# Cards, or with view=row a table. Quick filters, a tag filter and a search narrow both.
@core
Feature: Investment opportunities list
  The page shows the opportunities a user may see, as cards or as a table.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the opportunities "Apex Foods, Bolt Motors"

  Scenario: A company admin reads the cards and the table, and changes the columns
    Given another firm has the opportunities "Someone Elses Company"
    When I open the "/investment_opportunities" page
    Then the screen with "Apex Foods" should come from the app being tested
    And the opportunity cards should be "Apex Foods, Bolt Motors" in any order
    And the Show button of the opportunity card "Apex Foods" should open "its page"
    And I should see the "New opportunity" button above the list
    When I open the "/investment_opportunities?view=row" page
    Then the page should come from the app being tested
    And the "investment_opportunities" table headings should be "Company Name, Status, Tags, Fund Raise Amount, Approved, Min Ticket Size, Last Date, Currency"
    And the "investment_opportunities" list should have the rows "Apex Foods, Bolt Motors" in any order
    And the row "Apex Foods" of the "investment_opportunities" list should have the buttons "Show"
    When I open the columns panel
    And I remove the column "tag_list"
    And I add the column "Shareable"
    And I save the columns
    Then the "investment_opportunities" table headings should include "Shareable"
    When I open the "/investment_opportunities?view=row" page
    Then the page should come from the app being tested
    And the "investment_opportunities" table headings should be "Company Name, Status, Fund Raise Amount, Approved, Min Ticket Size, Last Date, Currency, Shareable"

  Scenario: More opportunities than fit on one page
    Given my firm has the opportunities "Co 3, Co 4, Co 5, Co 6, Co 7, Co 8, Co 9, Co 10, Co 11, Co 12"
    When I open the "/investment_opportunities" page
    Then I should see 10 opportunity cards
    When I open page 2 with the list's page links
    Then I should see 2 opportunity cards
    When I open the "/investment_opportunities?view=row" page
    Then the "investment_opportunities" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "investment_opportunities" list should have 2 rows

  Scenario: An employee sees only the opportunities they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the opportunity "Bolt Motors" to me with the permissions "read"
    When I open the "/investment_opportunities" page
    Then the screen with "Bolt Motors" should come from the app being tested
    And the opportunity cards should be "Bolt Motors" in any order
    # Looking only: the preview, not the page to work on it
    And the Show button of the opportunity card "Bolt Motors" should open "the preview"
    And I should not see the "New opportunity" button above the list
    When I open the "/investment_opportunities?view=row" page
    Then the page should come from the app being tested
    And the "investment_opportunities" list should have the rows "Bolt Motors" in any order
