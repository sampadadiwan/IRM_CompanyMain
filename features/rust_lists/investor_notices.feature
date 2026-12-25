# The Investor Notices (/investor_notices), on Rails or with RUST=true on the Rust app: see funds.feature.
# A plain table: no search, sorting, filter, columns button or pages.
@core
Feature: Investor notices list
  The list shows a company admin the notices the firm made for its investors.

  Scenario: A company admin sees the firm's notices; an employee is refused
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the investor notices "Office closed, New address"
    And another firm has the investor notices "Someone Elses Notice"
    When I open the "/investor_notices" page
    Then the page should come from the app being tested
    And the "investor_notices" table headings should be "Owner, Title, Start Date, End Date, Active"
    And the "investor_notices" list should show "Office closed, New address" and not "Someone Elses Notice"
    And in the "investor_notices" list the row "Office closed" should have "Yes" under "Active"
    And the row "Office closed" of the "investor_notices" list should have the buttons "Show"
    And there should be no columns button
    Given I am signed in as a plain employee of my firm
    When I open the "/investor_notices" page
    Then I am denied access
    And I should not see "Office closed"
