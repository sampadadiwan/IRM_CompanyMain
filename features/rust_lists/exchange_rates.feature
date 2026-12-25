# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: adding a rate (features/step_definitions/funds/exchange_rate.rb).
@core
Feature: Exchange rates list
  The firm's exchange rates: the latest of each pair, or all of them, of one source or of any. The columns are fixed, and there is no filter panel.
  Everyone in the firm sees them all.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And these exchange rates for the money lists:
      | firm            | from | to  | rate | as of      | source |
      | my firm         | USD  | INR | 81.5 | 2026-01-10 | manual |
      | my firm         | USD  | INR | 84.5 | 2026-02-10 | manual |
      | my firm         | EUR  | INR | 91.5 | 2026-02-11 | market |
      | Outside Capital | GBP  | INR | 99.5 | 2026-02-12 | manual |

  Scenario: A company admin finds, sorts and narrows the firm's rates
    When I open the "/exchange_rates" page
    Then the page should come from the app being tested
    And the "exchange_rates" table headings should be "From, To, Rate, As Of, Latest, Source, Rate Type, Fund"
    And the "exchange_rates" list should have the rows "USD, EUR" in any order
    And the row "USD" of the "exchange_rates" list should have the cells "USD | INR | 84.5 | 10/02/2026 | Yes | Manual | Reference | All funds"
    And the row "USD" of the "exchange_rates" list should have the buttons "Show, Reverse, Generate Tracking Amounts"
    And there should be no columns button
    When I sort the "exchange_rates" list by "From"
    Then the "exchange_rates" list should have the rows "EUR, USD" in this order
    When I sort the "exchange_rates" list by "From"
    Then the "exchange_rates" list should have the rows "USD, EUR" in this order
    When I search the DataTables list for "market"
    Then the "exchange_rates" list should show only "EUR"
    When I press "Market" above the money list
    Then the "exchange_rates" list should have the rows "EUR" in any order
    And the page should come from the app being tested
    When I press "Show All" above the money list
    Then the "exchange_rates" list should have the rows "USD, USD, EUR" in any order
    And the page should come from the app being tested
    And the row "81.5" of the "exchange_rates" list should have the buttons "Show, Reverse"

  Scenario: An employee sees all the firm's rates
    Given I am signed in as a plain employee of my firm
    When I open the "/exchange_rates" page
    Then the page should come from the app being tested
    And the "exchange_rates" list should have the rows "USD, EUR" in any order
    And the row "USD" of the "exchange_rates" list should have the buttons "Show, Reverse, Generate Tracking Amounts"
