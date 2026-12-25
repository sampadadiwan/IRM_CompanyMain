# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
@core
Feature: Fund formulas list
  The formulas of every fund a user may see. jQuery DataTables sorts, searches and pages them in the page.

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
    And the money lists' funds and folios have their "formulas"

  Scenario: A company admin finds, sorts and filters the firm's formulas
    When I open the "/fund_formulas" page
    Then the page should come from the app being tested
    And the "fund_formulas" list should show "Growth Management Fee, Growth Carry, Income Management Fee, Income Carry" and not "Outside"
    And the row "Growth Carry" of the "fund_formulas" list should have the cells "2 | Growth Carry | GenerateAccountEntry (accounting) | 0 | Allocation | No"
    And the row "Growth Carry" of the "fund_formulas" list should have the buttons "Show, Edit"
    When I sort the "fund_formulas" list by "Name"
    Then the "fund_formulas" list should show "Growth Carry, Growth Management Fee, Income Carry, Income Management Fee" in this order
    When I sort the "fund_formulas" list by "Name"
    Then the "fund_formulas" list should show "Income Management Fee, Income Carry, Growth Management Fee, Growth Carry" in this order
    When I search the DataTables list for "income carry"
    Then the "fund_formulas" list should show only "Income Carry"
    When I open the "/fund_formulas?filter=true" page
    And I filter the list where "name" "cont" "Carry"
    Then the "fund_formulas" list should show "Growth Carry, Income Carry" and not "Management Fee, Outside"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "fund_formulas" list should have 4 rows

  Scenario: Change the columns
    When I open the "/fund_formulas" page
    Then the "fund_formulas" table headings should be "Sequence, Name, For, Formula, Entry Type, Enabled"
    When I open the columns panel
    And I remove the column "formula"
    And I add the column "Rule Type"
    And I save the columns
    Then the columns panel should close
    And the "fund_formulas" table headings should be "Sequence, Name, For, Entry Type, Enabled, Rule Type"
    When I open the "/fund_formulas" page
    Then the page should come from the app being tested
    And the "fund_formulas" table headings should be "Sequence, Name, For, Entry Type, Enabled, Rule Type"

  Scenario: An employee sees only the formulas of the funds they were given, and cannot change them
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/fund_formulas" page
    Then the page should come from the app being tested
    And the "fund_formulas" list should show "Income Management Fee, Income Carry" and not "Growth, Outside"
    And the row "Income Carry" of the "fund_formulas" list should have the buttons "Show"
    When I open the "/fund_formulas?fund_id={fund}" page
    Then the page should come from the app being tested
    And the "fund_formulas" list should show "No records found" and not "Growth, Income, Outside"
