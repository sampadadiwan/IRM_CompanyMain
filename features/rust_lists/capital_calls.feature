# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: a fund's own Calls tab with its cards and buttons (features/core/mobile_action_menu.feature opens it; Rails draws it).
@core
Feature: Capital calls list
  The calls of every fund a user may see. The page has no filter panel.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And these funds and folios for the money lists:
      | firm            | fund         | folio | stakeholder | committed |
      | my firm         | Growth Fund  | GR1   | Meera Shah  | 3000000   |
      | my firm         | Growth Fund  | GR2   | Ravi Menon  | 1000000   |
      | my firm         | Growth Fund  | GR3   | Acme Office | 2000000   |
      | my firm         | Income Fund  | IN1   | Nila Rao    | 4000000   |
      | Outside Capital | Outside Fund | ZZ9   | Zed Office  | 5000000   |
    And the money lists' funds and folios have their "capital calls"

  Scenario: A company admin finds, sorts and pages the firm's calls
    Given the search server knows the "CapitalCall" records
    When I open the "/capital_calls" page
    Then the page should come from the app being tested
    And the "capital_calls" list should show "Growth First Call, Growth Second Call, Income First Call, Income Second Call" and not "Outside"
    And the row "Growth First Call" of the "capital_calls" list should have the cells "Growth First Call | 11/02/2026 | ₹1,00,000.00 | ₹20,000.00 | ₹80,000.00 | Yes"
    And the row "Growth First Call" of the "capital_calls" list should have the buttons "View"
    When I sort the "capital_calls" list with its "Call Amount" link
    Then the "capital_calls" list should show "Growth First Call, Growth Second Call, Income First Call, Income Second Call" in this order
    When I sort the "capital_calls" list with its "Call Amount" link
    Then the "capital_calls" list should show "Income Second Call, Income First Call, Growth Second Call, Growth First Call" in this order
    When I search the table for "Income"
    Then the "capital_calls" list should show "Income First Call, Income Second Call" and not "Growth"
    When I search the table for ""
    Then the "capital_calls" list should show "Growth First Call, Growth Second Call, Income First Call, Income Second Call" and not "Outside"
    When I set the list to 3 rows a page
    Then the "capital_calls" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "capital_calls" list should have 1 row

  Scenario: Change the columns
    Given my firm has no saved "CapitalCall" columns
    When I open the "/capital_calls" page
    Then the "capital_calls" table headings should be "Name, Due Date, Call Amount, Collected Amount, Due Amount, Approved"
    When I open the columns panel
    And I remove the column "collected_amount"
    And I add the column "Call Date"
    And I save the columns
    Then the columns panel should close
    And the "capital_calls" table headings should be "Name, Due Date, Call Amount, Due Amount, Approved, Call Date"
    When I open the "/capital_calls" page
    Then the page should come from the app being tested
    And the "capital_calls" table headings should be "Name, Due Date, Call Amount, Due Amount, Approved, Call Date"

  Scenario: An employee sees only the calls of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/capital_calls" page
    Then the page should come from the app being tested
    And the "capital_calls" list should show "Income First Call, Income Second Call" and not "Growth, Outside"
    And the row "Income First Call" of the "capital_calls" list should have the buttons "View"
