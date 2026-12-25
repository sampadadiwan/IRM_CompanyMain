# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# The search box is there, but its text changes nothing: FundUnitSettingsController#index does not read it.
@core
Feature: Fund unit settings list
  The fees and carry of each unit type, in every fund a user may see. The page has no filter panel.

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
    And the money lists' funds and folios have their "unit settings"

  Scenario: A company admin sorts and pages the firm's unit settings
    When I open the "/fund_unit_settings" page
    Then the page should come from the app being tested
    And the "fund_unit_settings" list should show "Growth A, Growth B, Income A, Income B" and not "Outside"
    And the row "Growth A" of the "fund_unit_settings" list should have the cells "Growth A | 1.0 | 0.5 | 19.0 | INE0010"
    And the row "Growth A" of the "fund_unit_settings" list should have the buttons "Show"
    When I sort the "fund_unit_settings" list with its "Class/Series" link
    Then the "fund_unit_settings" list should show "Growth A, Growth B, Income A, Income B" in this order
    When I sort the "fund_unit_settings" list with its "Class/Series" link
    Then the "fund_unit_settings" list should show "Income B, Income A, Growth B, Growth A" in this order
    When I set the list to 3 rows a page
    Then the "fund_unit_settings" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "fund_unit_settings" list should have 1 row
    When I open the "/fund_unit_settings?fund_id={fund}" page
    Then the "fund_unit_settings" list should show "Growth A, Growth B" and not "Income, Outside"
    And I should see the "New" button above the list

  Scenario: Change the columns
    Given my firm has no saved "FundUnitSetting" columns
    When I open the "/fund_unit_settings" page
    Then the "fund_unit_settings" table headings should be "Class/Series, Management Fee %, Setup Fee %, Carry %, ISIN"
    When I open the columns panel
    And I remove the column "setup_fee"
    And I save the columns
    Then the columns panel should close
    And the "fund_unit_settings" table headings should be "Class/Series, Management Fee %, Carry %, ISIN"
    When I open the "/fund_unit_settings" page
    Then the page should come from the app being tested
    And the "fund_unit_settings" table headings should be "Class/Series, Management Fee %, Carry %, ISIN"

  Scenario: An employee sees only the unit settings of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/fund_unit_settings" page
    Then the page should come from the app being tested
    And the "fund_unit_settings" list should show "Income A, Income B" and not "Growth, Outside"
    And the row "Income A" of the "fund_unit_settings" list should have the buttons "Show"
