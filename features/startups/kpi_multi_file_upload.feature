# frozen_string_literal: true

Feature: KPI multi-file upload
  As a fund admin I want to upload multiple KPI workbooks per report
  As a portco user I want to see per-file validation and coverage
  So that KPIs from several sources can be merged into a single report

  # Reference: openspec/changes/kpi-multi-file-upload-enhancements/tasks.md

  Background:
    Given there is a user "first_name=FundAdmin" for an entity "name=VentureFund;entity_type=Investment Fund"
    And the fund entity has KPIs enabled
    And there is an existing portfolio company "name=TestStartup;category=Portfolio Company"
    And the portfolio company has an approved portco user "first_name=PortCoUser"
    And the target KPIs are "Revenue, EBITDA"

  # ─────────────────────────────────────────────────────────
  # 1. Client-side file upload on the New page (D7)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_add_file
  Scenario: Fund admin uploads a file on the New KPI report page (client-side mode)
    Given I am logged in as the fund admin
    When I open the New KPI report page for "TestStartup"
    And I go to the "Upload & Validate KPIs" step of the KPI report wizard
    And I upload a KPI XLSX via the multi-file upload
    Then the file list should show 1 file
    And a hidden field for the file should exist in the form

  # ─────────────────────────────────────────────────────────
  # 2. Multiple client-side file uploads on the New page
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_add_file
  Scenario: Fund admin uploads multiple files on the New page (client-side mode)
    Given I am logged in as the fund admin
    When I open the New KPI report page for "TestStartup"
    And I go to the "Upload & Validate KPIs" step of the KPI report wizard
    And I upload a KPI XLSX via the multi-file upload
    And I upload a second KPI XLSX with valid date headers
    Then the file list should show 2 files

  # ─────────────────────────────────────────────────────────
  # 3. Remove a file from the Edit page (server-side remove)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_remove_file @rack_test
  Scenario: Fund admin removes a KPI file and remaining files are renumbered
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has 2 KPI workbook files attached
    And I am logged in as the fund admin
    When I remove KPI file 1 from the report
    Then the KPI report should have 1 KPI file
    And the remaining file should have position 1

  # ─────────────────────────────────────────────────────────
  # 4. Reorder files on the Edit page
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_reorder @rack_test
  Scenario: Fund admin reorders KPI files and positions are updated
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has 3 KPI workbook files attached
    And I am logged in as the fund admin
    When I reorder the KPI files to reverse order
    Then the KPI files should be in reverse order

  # ─────────────────────────────────────────────────────────
  # 5. Max files limit (E2)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_max_files @rack_test
  Scenario: Adding more files than the max limit is rejected
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has the maximum number of KPI files attached
    And I am logged in as the fund admin
    When I attempt to add another KPI file to the report
    Then the add should be rejected with a max files error

  # ─────────────────────────────────────────────────────────
  # 6. Batch confirm dialog — shows once per batch, not per file (T14)
  #    Note: confirm dialog fires client-side before the server POST, so we can
  #    verify the dialog was triggered even though fake cache JSON won't persist
  #    to the DB. The rack_test scenario 13 already tests actual file creation.
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_batch_confirm
  Scenario: Confirm dialog fires once per batch when existing KPIs would be re-extracted
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has existing extracted KPIs
    And I am logged in as the fund admin
    When I open the KPI report for "TestStartup" as of "2026-06-30"
    And I go to the "Upload & Validate KPIs" step of the KPI report wizard
    And I upload a KPI XLSX with valid date headers and accept the confirm dialog
    Then the confirm dialog should have been accepted

  # ─────────────────────────────────────────────────────────
  # 7. Edit button tooltip text (T15)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_tooltip @rack_test
  Scenario: Edit button tooltip says "date or file" not "date of file"
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And I am logged in as the fund admin
    When I view the KPI report for "TestStartup" as of "2026-06-30"
    Then the Edit button tooltip should contain "date or file"
    And the Edit button tooltip should not contain "date of file"

  # ─────────────────────────────────────────────────────────
  # 8. Validation panel with tabs for multi-file (UI rendering)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_validation_tabs @rack_test
  Scenario: Multi-file validation shows tab-per-file layout with per-file coverage
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has 2 KPI workbook files with validation results
    And I am logged in as the fund admin
    When I view the KPI report for "TestStartup" as of "2026-06-30"
    Then the validation panel should have 2 file tabs

  # ─────────────────────────────────────────────────────────
  # 9. Collapsible panels — View raw file and How we read your file (accordion)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_accordion
  Scenario: View raw file and How we read your file are mutually exclusive accordion panels
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has a valid KPIs workbook attached
    And I am logged in as the fund admin
    When I open the KPI report for "TestStartup" as of "2026-06-30"
    And I go to the Validate KPIs wizard step
    Then I should see a "View raw file" collapse button
    And I should see a "How we read your file" collapse button
    And the View raw file and How we read your file sections should share an accordion parent

  # ─────────────────────────────────────────────────────────
  # 10. Per-file compact coverage (badge table with KPIs and Periods)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_coverage
  Scenario: Per-file coverage shows compact badge table with KPIs found/missing
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has a valid KPIs workbook attached
    And I am logged in as the fund admin
    When I open the KPI report for "TestStartup" as of "2026-06-30"
    And I go to the Validate KPIs wizard step
    Then the per-file coverage should show a "File coverage" header
    And the per-file coverage should show a KPIs row with badges
    And the per-file coverage should show a Periods row with badges

  # ─────────────────────────────────────────────────────────
  # 11. Portco user sees multi-upload controller on magic link page
  #     Note: actual file upload on the Edit page requires real Shrine cache (server-side mode).
  #     This scenario verifies the multi-upload controller is wired up on the magic link page.
  #     Server-side add is tested by rack_test scenario 13.
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_magic_link
  Scenario: Multi-upload controller is present on the magic link edit page
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "link_sent"
    When I open the KPI report edit page as the portco user via a valid signed link
    And I go to the "Upload & Validate KPIs" step of the KPI report wizard
    Then the multi-upload controller should be active on the page

  # ─────────────────────────────────────────────────────────
  # 12. Portco user cannot add files after submission (locked)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_locked @rack_test
  Scenario: Add file endpoint is refused for a submitted report when called by portco
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "submitted"
    And I am logged in as the portco user
    When I attempt to add a KPI file to the submitted report
    Then the portco should be refused file upload

  # ─────────────────────────────────────────────────────────
  # 13. Fund admin can still add files to a submitted report
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_fund_edit @rack_test
  Scenario: Fund admin can add files to a submitted report
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "submitted"
    And I am logged in as the fund admin
    When I add a KPI file to the report as fund admin
    Then the KPI report should have 1 KPI file

  # ─────────────────────────────────────────────────────────
  # 14. Reorder with tampered document ids is rejected
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_reorder @rack_test
  Scenario: Reorder with injected document ids is rejected
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has 2 KPI workbook files attached
    And I am logged in as the fund admin
    When I attempt to reorder KPI files with injected document ids
    Then the reorder should be rejected

  # ─────────────────────────────────────────────────────────
  # 15. Remove last file resets the validation panel (E7)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_remove_file @rack_test
  Scenario: Removing the last KPI file clears the validation result
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "draft_saved"
    And the KPI report has 1 KPI workbook file attached with validation
    And I am logged in as the fund admin
    When I remove the last KPI file from the report
    Then the KPI report should have 0 KPI files
    And the KPI report validation result should be cleared

  # ─────────────────────────────────────────────────────────
  # 16. Status does NOT change due to multi-file upload (pre-existing behavior)
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_status @rack_test
  Scenario: Adding a file on the Edit page does not change the report status
    Given a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "link_sent"
    And I am logged in as the fund admin
    When I add a KPI file to the report as fund admin
    Then the KPI report for "TestStartup" should have status "link_sent"

  # ─────────────────────────────────────────────────────────
  # 17. Cross-file period: error downgraded when another file has the period
  # ─────────────────────────────────────────────────────────
  @kpi_multi_file @kpi_cross_file_period @rack_test
  Scenario: Period mismatch error is downgraded to warning when another file covers the period
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    And the KPI report has a quarterly file and a yearly-only file attached
    And I am logged in as the fund admin
    When the multi-file validation runs
    Then the yearly-only file should have a period warning not an error
    And the aggregate verdict should be ok
    And the warning message should mention another file covers the period

  @kpi_multi_file @kpi_cross_file_period @rack_test
  Scenario: Period mismatch stays an error when no file has the requested period
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    And the KPI report has two yearly-only files attached
    And I am logged in as the fund admin
    When the multi-file validation runs
    Then both files should have a period error
    And the aggregate verdict should not be ok

  # ─────────────────────────────────────────────────────────
  # Notes on browser vs rack_test coverage:
  #   - Scenarios 1-2 test client-side upload on the New page (no server POST needed).
  #   - Scenarios 9-10 test validation UI on the Edit page (pre-attached files, no upload).
  #   - Scenario 6 tests the confirm dialog (fires before the server POST).
  #   - Scenario 11 tests the multi-upload controller is wired up on the magic link page.
  #   - Server-side add/remove/reorder on the Edit page is covered by rack_test scenarios.
  #   - Full end-to-end Uppy → Shrine → server upload is exercised via manual testing.
  # ─────────────────────────────────────────────────────────
