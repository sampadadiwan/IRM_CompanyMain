# Worked examples H1–H9, H16–H18, E1–E12, E23–E27, X6 — openspec/changes/grid-columns-inline-settings/business-rules.md#1-table-columns--phase-1
# (X1–X5, X7–X9, X19, X20: features/security/grid_columns_inline_settings_isolation.feature)
@core
Feature: Table columns in place — derived and related fields
  Every customisable table has a columns button next to its search box that opens the table's columns in a side
  panel; saving stores the whole list at once and reloads only the table. Configure Grids shows the same list.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is an investor named "Ravi Menon"
    And there is an investor named "Acme Family Office"
    And my firm's "Investor" form type has a text field "risk_rating"
    And the investor "Ravi Menon" has "risk_rating" set to "Low"

  # H18 — Happy path: a derived field added in the panel shows each record's value
  Scenario: Add a derived field
    Given my firm's "Investor" columns are "investor_name, category"
    When I open the "/investors" page
    And I open the columns panel
    And I add the derived field "RM" with key "custom_fields.risk_rating"
    And I save the columns
    Then the "investors" table headings should be "Stakeholder, Category, RM"
    And the "investors" table should show "Low"

  # E1 — Edge case: a derived field is renamed and moved; its key, data type and alignment stay
  Scenario: Derived field renamed and moved
    Given my firm's "Investor" columns are "investor_name, category"
    And my firm's "Investor" columns include the derived field "Risk band" with key "custom_fields.risk_rating"
    When I open the "/investors" page
    And I open the columns panel
    And I rename the column "custom_fields.risk_rating" to "Risk"
    And I move the column "custom_fields.risk_rating" above "investor_name"
    And I save the columns
    Then my firm's derived "Investor" column should have key "custom_fields.risk_rating", data type "String", alignment "text-center", heading "Risk" at position 1

  # E10 — Edge case: a field of a related record (the commitment's investor) can be added
  Scenario: Related record field
    When I open the "/capital_commitments" page
    And I open the columns panel
    And I add the first column offered under "Investor"
    And I save the columns
    Then the column added from the related group should be saved

  # E11 — Edge case: the snapshot column is never listed
  Scenario: Snapshot column not listed
    When I open the "/capital_commitments?snapshot=true" page
    And I open the columns panel
    Then the columns editor should not list "Snapshot Date"

  # E23 — Edge case: data type and alignment set in a row's details
  Scenario: Data type and alignment
    Given my firm's "Investor" columns are "investor_name, category"
    When I open the "/investors" page
    And I open the columns panel
    And I set the column "category" to data type "Decimal" and alignment "Right"
    And I save the columns
    Then my firm's "Investor" column "category" should have data type "Decimal" and alignment "text-end"
    And the "Category" column heading of the "investors" table should be right-aligned

  # E24 — Edge case: a derived field's key is changed in its details
  Scenario: Derived key edit
    Given my firm's "Investor" columns are "investor_name"
    And my firm's "Investor" columns include the derived field "Risk band" with key "custom_fields.risk_rating"
    When I open the "/investors" page
    And I open the columns panel
    And I change the key of the derived column "custom_fields.risk_rating" to "city"
    And I save the columns
    Then my firm's derived "Investor" column should have key "city", data type "String", alignment "text-center", heading "Risk band" at position 2
