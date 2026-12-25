# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: a fund's own Distributions tab, and search and sort after changing the columns (features/core/grid_columns_hand_built_lists.feature).
@core
Feature: Distributions list
  The distributions of every fund a user may see. All rows are on the page: jQuery DataTables sorts and searches them there.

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
    And the money lists' funds and folios have their "distributions"

  Scenario: A company admin finds, sorts and filters the firm's distributions
    When I open the "/capital_distributions" page
    Then the page should come from the app being tested
    And the "capital_distributions" list should show "Growth March Payout, Growth June Payout, Income March Payout, Income June Payout" and not "Outside"
    And the row "Growth March Payout" of the "capital_distributions" list should have the cells "Growth March Payout | 11/03/2026 | ₹3,00,000.00 | ₹2,70,000.00 | ₹0.00 | No"
    And the actions menu of the row "Growth March Payout" of the "capital_distributions" list should offer "Show, Edit, Replicate Distribution"
    When I sort the "capital_distributions" list by "Name"
    Then the "capital_distributions" list should have the rows "Growth June Payout, Growth March Payout, Income June Payout, Income March Payout" in this order
    When I sort the "capital_distributions" list by "Name"
    Then the "capital_distributions" list should have the rows "Income March Payout, Income June Payout, Growth March Payout, Growth June Payout" in this order
    When I search the DataTables list for "income march"
    Then the "capital_distributions" list should show only "Income March Payout"
    When I open the "/capital_distributions?filter=true" page
    And I filter the money list where "title" "cont" "June"
    Then the "capital_distributions" list should show "Growth June Payout, Income June Payout" and not "March, Outside"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "capital_distributions" list should have 4 rows

  Scenario: Change the columns
    Given my firm has no saved "CapitalDistribution" columns
    When I open the "/capital_distributions" page
    Then the "capital_distributions" table headings should be "Name, Distribution Date, Gross Payable, Net Payable, Distributed, Approved"
    When I open the columns panel
    And I remove the column "completed_distribution_amount"
    And I add the column "Income"
    And I save the columns
    Then the columns panel should close
    And the "capital_distributions" table headings should be "Name, Distribution Date, Gross Payable, Net Payable, Approved, Income"
    When I open the "/capital_distributions" page
    Then the page should come from the app being tested
    And the "capital_distributions" table headings should be "Name, Distribution Date, Gross Payable, Net Payable, Approved, Income"

  Scenario: An employee sees only the distributions of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/capital_distributions" page
    Then the page should come from the app being tested
    And the "capital_distributions" list should show "Income March Payout, Income June Payout" and not "Growth, Outside"
    And the actions menu of the row "Income March Payout" of the "capital_distributions" list should offer "Show"
