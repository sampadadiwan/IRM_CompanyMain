# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: the columns panel's locked and hidden columns (features/core/grid_columns_inline_settings_panel.feature), custom field filters
# (features/core/custom_field_filter_search.feature), the grouped and AG grids.
@core
Feature: Commitments list
  The folios of every fund a user may see, sorted, searched, filtered and paged by the server.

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

  Scenario: A company admin finds, sorts, filters and pages the firm's folios
    Given the search server knows the "CapitalCommitment" records
    When I open the "/capital_commitments" page
    Then the page should come from the app being tested
    And the "capital_commitments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    And the row "GR1" of the "capital_commitments" list should have the cells "Growth Fund | GR1 | Meera Shah | Growth A | First Close | ₹30,00,000.00 | ₹15,00,000.00 | ₹7,50,000.00 | ₹3,00,000.00"
    And the row "GR1" of the "capital_commitments" list should have the buttons "Show, Edit"
    When I sort the "capital_commitments" list with its "Committed" link
    Then the "capital_commitments" list should show "GR2, GR3, GR1, IN1" in this order
    When I sort the "capital_commitments" list with its "Committed" link
    Then the "capital_commitments" list should show "IN1, GR1, GR3, GR2" in this order
    When I search the table for "Ravi"
    Then the "capital_commitments" list should show "GR2" and not "GR1, GR3, IN1"
    When I search the table for ""
    Then the "capital_commitments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    When I set the list to 3 rows a page
    Then the "capital_commitments" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "capital_commitments" list should have 1 row

  Scenario: Filter through the panel, then clear
    When I open the "/capital_commitments?filter=true" page
    And I filter the money list where "folio_id" "cont" "GR"
    Then the "capital_commitments" list should show "GR1, GR2, GR3" and not "IN1, ZZ9"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "capital_commitments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    When I filter the list to the fund "Income Fund"
    Then the "capital_commitments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"

  Scenario: Change the columns
    Given my firm has no saved "CapitalCommitment" columns
    When I open the "/capital_commitments" page
    Then the "capital_commitments" table headings should be "Fund Name, Folio, Stakeholder, Investing Entity, Unit Type, Fund Close, Committed, Called, Collected, Distributed"
    When I open the columns panel
    And I remove the column "fund_close"
    And I add the column "Percentage"
    And I save the columns
    Then the columns panel should close
    And the "capital_commitments" table headings should be "Fund Name, Folio, Stakeholder, Investing Entity, Unit Type, Committed, Called, Collected, Distributed, Percentage"
    When I open the "/capital_commitments" page
    Then the page should come from the app being tested
    And the "capital_commitments" table headings should be "Fund Name, Folio, Stakeholder, Investing Entity, Unit Type, Committed, Called, Collected, Distributed, Percentage"

  Scenario: An employee sees only the folios of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/capital_commitments" page
    Then the page should come from the app being tested
    And the "capital_commitments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "IN1" of the "capital_commitments" list should have the buttons "Show"
