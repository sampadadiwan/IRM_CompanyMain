# Worked examples H1–H9, H16–H18, E1–E12, E23–E27, X6 — openspec/changes/grid-columns-inline-settings/business-rules.md#1-table-columns--phase-1
# (X1–X5, X7–X9, X19, X20: features/security/grid_columns_inline_settings_isolation.feature)
@core
Feature: Table columns in place — reports and the Configure Grids page
  Every customisable table has a columns button next to its search box that opens the table's columns in a side
  panel; saving stores the whole list at once and reloads only the table. Configure Grids shows the same list.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is an investor named "Ravi Menon"
    And there is an investor named "Acme Family Office"
    And my firm's "Investor" form type has a text field "risk_rating"
    And the investor "Ravi Menon" has "risk_rating" set to "Low"

  # H5 — Happy path: an open report with its own columns — the panel edits the report's, not the firm's
  Scenario: Report's own columns
    Given a report "LPs by city" on "/investors" with columns "investor_name, city, category"
    When I open the "/investors?report_id={report}" page
    And I open the columns panel
    Then the columns panel should be titled "Columns of report 'LPs by city'"
    When I remove the column "city"
    And I save the columns
    Then the report's columns should be "investor_name, category"
    And the "investors" table headings should be "Stakeholder, Category"
    And my firm should have no saved "Investor" columns

  # H16 — Happy path: Configure Grids shows the same list, with Show / Edit / Delete on each saved column
  Scenario: Configure Grids page
    Given my firm's "Investor" columns are "investor_name, category, city"
    When I open Configure Grids for my firm's "Investor" form type
    Then the columns editor should list "Stakeholder, Category, City"
    And every saved column should have Show, Edit and Delete
    When I open Show for the column "city"
    Then the detail panel should show the column "City"

  # H17 — Happy path: save on the full page refreshes it; Delete removes a column at once after the popup
  Scenario: Save and delete on the full page
    Given my firm's "Investor" columns are "investor_name, category, city"
    When I open Configure Grids for my firm's "Investor" form type
    And I move the column "category" above "investor_name"
    And I save the columns
    Then my firm's "Investor" columns should be "category, investor_name, city"
    And the columns editor should list "Category, Stakeholder, City"
    When I delete the column "city" and confirm
    Then my firm's "Investor" columns should be "category, investor_name"

  # E4 — Edge case: a report without its own columns — the panel edits the firm's columns
  Scenario: Report without its own columns
    Given a report "All LPs" on "/investors" with no columns
    When I open the "/investors?report_id={report}" page
    And I open the columns panel
    Then the columns panel should be titled "Investors columns"
    When I save the columns
    Then my firm's "Investor" columns should be "investor_name, tag_list, category, investor_access_count, city"
    And the report's columns should be ""

  # E26 — Edge case: Configure Grids for a second form type of the same record type edits that one
  Scenario: Second form type
    Given my firm has "CapitalCommitment" form types tagged "Default, Feeder"
    When I open Configure Grids for my firm's "CapitalCommitment" form type tagged "Feeder"
    And I remove the column "fund_close"
    And I save the columns
    Then the "CapitalCommitment" form type tagged "Feeder" should have columns "folio_id, investor_name, investor_kyc_full_name, unit_type, committed_amount, call_amount, collected_amount, distribution_amount"
    And the "CapitalCommitment" form type tagged "Default" should have no columns

  # E27 — Edge case: Configure Grids on a report with no columns starts from the standard ones and saves to the report
  Scenario: Report page Configure Grids
    Given a report "All LPs" on "/investors" with no columns
    When I open Configure Grids for the report
    Then the columns editor should list "Stakeholder, Tags, Category, Access, City"
    When I save the columns
    Then the report's columns should be "investor_name, tag_list, category, investor_access_count, city"

  # H9 (report-builder-custom-fields) — Happy path: a Report Builder report's page offers Edit columns, which opens the builder's Columns tab
  Scenario: Report Builder report page offers Edit columns
    Given a Report Builder report "Folios with KYC risk"
    When I open the report's page
    Then the report page should offer Edit columns and no Configure Grids
    When I click Edit columns
    Then I should be on the builder's Columns tab of the report

  # H10 (report-builder-custom-fields) — Happy path: the old Configure Grids address of a Report Builder report lands on the builder, not Access Denied
  Scenario: Old Configure Grids address for a Report Builder report
    Given a Report Builder report "Folios with KYC risk"
    When I open Configure Grids for the Report Builder report
    Then I should be on the builder's Columns tab of the report

  # E11 (report-builder-custom-fields) — Edge case: a classic report keeps Configure Grids
  Scenario: Classic report keeps Configure Grids
    Given a report "All LPs" on "/investors" with no columns
    When I open the report's page
    Then the report page should offer Configure Grids and no Edit columns

  # X6 (report-builder-custom-fields) — Error case: Configure Grids for another firm's Report Builder report is refused
  Scenario: Another firm's Report Builder report refused at Configure Grids
    Given another firm has a Report Builder report "Beta folios"
    When I open Configure Grids for the other firm's Report Builder report
    Then I should not see the other firm's report builder

  # X7 (report-builder-custom-fields) — Error case: the builder address Edit columns opens is refused for another firm's report
  Scenario: Edit columns enforced at the builder
    Given another firm has a Report Builder report "Beta folios"
    When I open the builder's Columns tab for the other firm's Report Builder report
    Then I should not see the other firm's report builder
