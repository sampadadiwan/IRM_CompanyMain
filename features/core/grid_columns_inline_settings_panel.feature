# Worked examples H1–H9, H16–H18, E1–E12, E23–E27, X6 — openspec/changes/grid-columns-inline-settings/business-rules.md#1-table-columns--phase-1
# (X1–X5, X7–X9, X19, X20: features/security/grid_columns_inline_settings_isolation.feature)
@core
Feature: Table columns in place — the columns panel
  Every customisable table has a columns button next to its search box that opens the table's columns in a side
  panel; saving stores the whole list at once and reloads only the table. Configure Grids shows the same list.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is an investor named "Ravi Menon"
    And there is an investor named "Acme Family Office"
    And my firm's "Investor" form type has a text field "risk_rating"
    And the investor "Ravi Menon" has "risk_rating" set to "Low"

  # H1 — Happy path: the button sits beside the search box; the panel lists the saved columns in order
  Scenario: Button and panel list
    Given my firm's "Investor" columns are "investor_name, category, city, tag_list, investor_access_count"
    When I open the "/investors" page
    Then the columns button should be beside the search box
    When I open the columns panel
    Then the columns panel should be titled "Investors columns"
    And the columns editor should list "Stakeholder, Category, City, Tags, Access"

  # H2 — Happy path: reorder, rename, remove and add, then only the table reloads with the search kept
  Scenario: Edit and save in place
    Given my firm's "Investor" columns are "investor_name, category, city, tag_list, investor_access_count"
    When I open the "/investors" page
    And I search the table for "Ravi"
    And I open the columns panel
    And I move the column "investor_access_count" above "city"
    And I rename the column "tag_list" to "Segment"
    And I remove the column "city"
    And I add the column "Risk rating"
    And I save the columns
    Then the columns panel should close
    And the "investors" table headings should be "Stakeholder, Category, Access, Segment, Risk rating"
    And the search box should still say "Ravi"
    And a saved message should say "Investors columns saved"
    And my firm's "Investor" columns should be "investor_name, category, investor_access_count, tag_list, custom_fields.risk_rating"

  # H3 — Happy path: with nothing saved the panel starts from the page's standard columns; the first save keeps them
  Scenario: First save keeps the standard columns
    Given my firm's "CapitalCall" form type has a text field "call_note"
    And my firm has no saved "CapitalCall" columns
    When I open the "/capital_calls" page
    And I open the columns panel
    Then the columns editor should list "Name, Due Date, Call Amount, Collected Amount, Due Amount, Approved"
    When I add the column "Call note"
    And I save the columns
    Then my firm's "CapitalCall" columns should be "name, due_date, call_amount, collected_amount, due_amount, approved, custom_fields.call_note"

  # H4 — Happy path: the firm has no form type for the record type; the save creates it
  Scenario: Form type created on the first save
    Given my firm has no "CapitalCall" form type
    When I open the "/capital_calls" page
    And I open the columns panel
    And I save the columns
    Then my firm's "CapitalCall" form type should exist tagged "Default" with 6 columns

  # H6 — Happy path: reset removes the saved columns; the table shows the page's standard columns
  Scenario: Reset to standard columns
    Given my firm's "Investor" columns are "investor_name, city"
    When I open the "/investors" page
    And I open the columns panel
    And I reset to the standard columns
    And I save the columns
    Then my firm should have no saved "Investor" columns
    And the "investors" table headings should be "Stakeholder, Tags, Category, Access, City"

  # H7 — Happy path: Escape closes the panel and nothing is saved
  Scenario: Cancel with Escape
    Given my firm's "Investor" columns are "investor_name, category, city"
    When I open the "/investors" page
    And I open the columns panel
    And I remove the column "city"
    And I press Escape
    Then the columns panel should close
    And my firm's "Investor" columns should be "investor_name, category, city"

  # H8 — Happy path: the firm's columns show for a colleague, who has no button
  Scenario: Firm-wide, no button for a plain employee
    Given my firm's "Investor" columns are "investor_name, city"
    And I am signed in as a plain employee of my firm
    When I open the "/investors" page
    Then the "investors" table headings should be "Stakeholder, City"
    And there should be no columns button

  # E2 — Edge case: the all-funds commitments list adds Fund Name itself (locked, not stored); Stakeholder is an ordinary row
  Scenario: Columns the page adds itself
    Given my firm has no saved "CapitalCommitment" columns
    When I open the "/capital_commitments" page
    And I open the columns panel
    Then the column "fund_name" should be locked
    And the column "investor_name" should not be locked
    When I save the columns
    Then my firm's "CapitalCommitment" columns should be "folio_id, investor_name, investor_kyc_full_name, unit_type, fund_close, committed_amount, call_amount, collected_amount, distribution_amount"

  # E3 — Edge case: an investor's commitments hide the Stakeholder column; it is flagged and kept on save
  Scenario: Saved column hidden on this page
    Given my firm's "CapitalCommitment" columns are "folio_id, investor_name, committed_amount"
    When I open the commitments of the investor "Ravi Menon"
    And I open the columns panel
    Then the column "investor_name" should be marked not shown on this page
    When I save the columns
    Then my firm's "CapitalCommitment" columns should be "folio_id, investor_name, committed_amount"

  # E5 — Edge case: a column removed by someone else while the panel is open is skipped
  Scenario: Column removed meanwhile
    Given my firm's "Investor" columns are "investor_name, category, city"
    When I open the "/investors" page
    And I open the columns panel
    And someone else removes my firm's "Investor" column "city"
    And I save the columns
    Then my firm's "Investor" columns should be "investor_name, category"

  # E6 — Edge case: the same save twice gives one set, positions 1..n
  @rack_test
  Scenario: Double save
    When I save the "Investor" columns "investor_name, city" directly twice
    Then my firm's "Investor" columns should be "investor_name, city"

  # E7 — Edge case: a cleared heading saves no override, so the standard name shows
  Scenario: Blank heading
    Given my firm's "Investor" columns are "investor_name, category"
    When I open the "/investors" page
    And I open the columns panel
    And I clear the heading of the column "category"
    And I save the columns
    Then my firm's "Investor" column "category" should have heading "Category"
    And my firm's "Investor" column "category" should store no heading override

  # E8 — Edge case: a column listed twice is saved once, at its first position
  @rack_test
  Scenario: Column listed twice
    When I save the "Investor" columns "city, investor_name, city" directly
    Then my firm's "Investor" columns should be "city, investor_name"

  # E9 — Edge case: a table inside a fund page tab reloads alone; the fund page stays
  Scenario: Table inside a tab
    Given there is a fund "Growth Fund I" with no commitments
    When I open the "/funds/{fund}" page
    And I open the columns panel
    And I remove the column "fund_close"
    And I save the columns
    Then the columns panel should close
    And I should still be on the fund page
    And my firm's "CapitalCommitment" columns should be "folio_id, investor_name, investor_kyc_full_name, unit_type, committed_amount, call_amount, collected_amount, distribution_amount"

  # E25 — Edge case: a page without a search box keeps the button at the table's corner
  Scenario: Page without a search box
    When I open the "/investors?hide_search=true" page
    Then the columns button should be at the table's corner

  # X6 — Error case: an empty list is refused in the panel; nothing is saved
  Scenario: Empty list refused
    Given my firm's "Investor" columns are "investor_name, category"
    When I open the "/investors" page
    And I open the columns panel
    And I remove every column
    And I save the columns
    Then the columns editor should say "Keep at least one column"
    And my firm's "Investor" columns should be "investor_name, category"

  # H9 — Happy path (phase 3): an AG grid has the columns button; saving reloads the grid with the new columns
  Scenario: AG grid columns
    Given my firm's "CapitalCommitment" form type has a text field "tranche"
    And my firm has no saved "CapitalCommitment" columns
    When I open the "/capital_commitments?ag=true" page
    And I open the columns panel
    And I add the column "Tranche"
    And I save the columns
    Then the columns panel should close
    And my firm's "CapitalCommitment" columns should be "folio_id, investor_name, investor_kyc_full_name, unit_type, fund_close, committed_amount, call_amount, collected_amount, distribution_amount, custom_fields.tranche"
    And the AG grid should show the column "Tranche"

  # E12 — Edge case (phase 3): an investor's commitments grid hides Stakeholder; it is flagged and kept on save
  Scenario: AG grid with column rules
    Given my firm's "CapitalCommitment" columns are "folio_id, investor_name, committed_amount"
    When I open the AG commitments grid of the investor "Ravi Menon"
    And I open the columns panel
    Then the column "investor_name" should be marked not shown on this page
    And the column "fund_name" should be locked
    When I save the columns
    Then my firm's "CapitalCommitment" columns should be "folio_id, investor_name, committed_amount"
