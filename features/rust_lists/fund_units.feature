# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: pages, the default order, and search and sort across pages (features/funds/fund_unit_pagination.feature).
# The Rust app draws one fund's units (fund_id); it leaves the list of all funds to Rails.
@core
Feature: Fund units list
  The units each folio holds. The columns are fixed: no columns button.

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
    And the money lists' funds and folios have their "fund units"

  Scenario: A company admin sorts, searches and filters a fund's units
    When I open the "/fund_units?fund_id={fund}" page
    Then the page should come from the app being tested
    And the "fund_units" table headings should be "Unit Type, Folio Id, Issue Date, Quantity, Price, Premium, Amount, Reason"
    And the "fund_units" list should show "GR1, GR2, GR3" and not "IN1, ZZ9"
    And the row "GR1" of the "fund_units" list should have the cells "Growth A | GR1 | 11/01/2026 | 1,000.0 | ₹100.00 | ₹5.00 | ₹1,05,000.00 | Allotment to GR1"
    And the row "GR1" of the "fund_units" list should have the buttons "Show"
    When I sort the "fund_units" list with its "Quantity" link
    Then the "fund_units" list should show "GR1, GR2, GR3" in this order
    When I sort the "fund_units" list with its "Quantity" link
    Then the "fund_units" list should show "GR3, GR2, GR1" in this order
    When I search the fund units list for "GR2"
    Then the "fund_units" list should show "GR2" and not "GR1, GR3"
    When I open the "/fund_units?fund_id={fund}&filter=true" page
    And I filter the money list where "reason" "cont" "GR3"
    Then the "fund_units" list should show "GR3" and not "GR1, GR2, IN1"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "fund_units" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    And the page should come from Rails

  Scenario: An employee sees only the units of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/fund_units" page
    Then the page should come from Rails
    And the "fund_units" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "IN1" of the "fund_units" list should have the buttons "Show"
    When I open the "/fund_units?fund_id={fund}" page
    Then the page should come from the app being tested
    And the "fund_units" list should have 0 rows
