# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: a fund's Ratios tab with its headline cards, the pivot and the scenarios table (features/funds/ledger/fund_ratio.feature).
@core
Feature: Fund ratios list
  The ratios worked out for every fund a user may see, newest date first.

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
    And the money lists' funds and folios have their "ratios"

  Scenario: A company admin finds, sorts and pages the firm's ratios
    Given the search server knows the "FundRatio" records
    When I open the "/fund_ratios" page
    Then the page should come from the app being tested
    And the "fund_ratios" list should show "Income Cover, Income Yield, Growth Cover, Growth Yield" in this order
    And the "fund_ratios" list should show "Growth Yield, Growth Cover, Income Yield, Income Cover" and not "Outside"
    And the row "Growth Yield" of the "fund_ratios" list should have the cells "Growth Fund | Fund | Growth Yield | 4.0 x | 11/03/2026 | Default"
    And the row "Growth Yield" of the "fund_ratios" list should have the buttons "Show"
    When I sort the "fund_ratios" list with its "Name" link
    Then the "fund_ratios" list should show "Growth Cover, Growth Yield, Income Cover, Income Yield" in this order
    When I sort the "fund_ratios" list with its "Name" link
    Then the "fund_ratios" list should show "Income Yield, Income Cover, Growth Yield, Growth Cover" in this order
    When I search the table for "Cover"
    Then the "fund_ratios" list should show "Growth Cover, Income Cover" and not "Yield"
    When I search the table for ""
    Then the "fund_ratios" list should show "Growth Yield, Growth Cover, Income Yield, Income Cover" and not "Outside"
    When I set the list to 3 rows a page
    Then the "fund_ratios" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "fund_ratios" list should have 1 row

  Scenario: Filter through the panel, then clear
    When I open the "/fund_ratios?filter=true" page
    And I filter the money list where "name" "cont" "Yield"
    Then the "fund_ratios" list should show "Growth Yield, Income Yield" and not "Cover, Outside"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "fund_ratios" list should show "Growth Yield, Growth Cover, Income Yield, Income Cover" and not "Outside"

  Scenario: Change the columns
    Given my firm has no saved "FundRatio" columns
    When I open the "/fund_ratios" page
    Then the "fund_ratios" table headings should be "For, Type, Name, Display Value, On, Scenario"
    When I open the columns panel
    And I remove the column "scenario"
    And I add the column "Latest"
    And I save the columns
    Then the columns panel should close
    And the "fund_ratios" table headings should be "For, Type, Name, Display Value, On, Latest"
    When I open the "/fund_ratios" page
    Then the page should come from the app being tested
    And the "fund_ratios" table headings should be "For, Type, Name, Display Value, On, Latest"

  Scenario: An employee sees only the ratios of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/fund_ratios" page
    Then the page should come from the app being tested
    And the "fund_ratios" list should show "Income Yield, Income Cover" and not "Growth, Outside"
    And the row "Income Yield" of the "fund_ratios" list should have the buttons "Show"
