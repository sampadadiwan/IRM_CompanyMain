# frozen_string_literal: true

# End-to-end scenarios for KPI multi-file upload covering the full lifecycle:
# FM and portco upload flows, status transitions, parser report creation,
# cumulation after approval, and close-report behavior.
#
# Reference: openspec/changes/kpi-multi-file-import-fix/design.md

Feature: KPI multi-file upload end-to-end
  As a fund admin I want to upload single or multiple KPI workbooks
  As a portco user I want to upload files and submit via magic link
  So that the full upload → import → approve → cumulate → close lifecycle works

  Background:
    Given there is a user "first_name=FundAdmin" for an entity "name=VentureFund;entity_type=Investment Fund"
    And the fund entity has KPIs enabled
    And there is an existing portfolio company "name=TestStartup;category=Portfolio Company"
    And the portfolio company has an approved portco user "first_name=PortCoUser"
    And the portfolio company has cumulate mappings for "Revenue, Operating Expenses, Net Income, Income Tax Expense"
    And the portfolio company has forward_fill mappings for "Cash and Cash Equivalents, Other Assets, Total Liabilities, Equity"

  # ═══════════════════════════════════════════════════════════
  # A. FM FLOW — STATUS TRANSITIONS
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # A1. Create with files → draft_saved (not shell_created)
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_fm_status @rack_test
  Scenario: FM creating a report with files transitions to draft_saved
    Given I am logged in as the fund admin
    When I create a KPI report for "TestStartup" as of "2026-03-31" with period "Quarter" and upload a workbook
    Then the KPI report for "TestStartup" should have status "draft_saved"

  # ─────────────────────────────────────────────────────────
  # A2. Create without files → stays shell_created
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_fm_status @rack_test
  Scenario: FM creating a report without files stays at shell_created
    Given I am logged in as the fund admin
    When I create a KPI report shell for "TestStartup" as of "2026-03-31" with period "Quarter"
    Then the KPI report for "TestStartup" should have status "shell_created"

  # ─────────────────────────────────────────────────────────
  # A3. FM upload on New page is effectively a submit (fund workflow)
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_fm_status @rack_test
  Scenario: FM report with files and no portco upload enabled becomes submitted
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved" and portco upload disabled
    When the fund admin saves the report with files attached
    Then the KPI report for "TestStartup" should have status "submitted"

  # ═══════════════════════════════════════════════════════════
  # B. PORTCO FLOW — STATUS TRANSITIONS
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # B1. Portco save → draft_saved (from link_sent)
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_portco_status @rack_test
  Scenario: Portco saving a report transitions from link_sent to draft_saved
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "link_sent"
    And the report has portco upload enabled
    When the portco user saves the report via magic link with files
    Then the KPI report for "TestStartup" should have status "draft_saved"

  # ─────────────────────────────────────────────────────────
  # B2. Portco submit → submitted
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_portco_status @rack_test
  Scenario: Portco submitting a report transitions to submitted
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    And the report has portco upload enabled
    And the KPI report has 1 KPI workbook file attached
    When the portco user submits the report via magic link
    Then the KPI report for "TestStartup" should have status "submitted"

  # ─────────────────────────────────────────────────────────
  # B3. Status never regresses on re-save
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_portco_status @rack_test
  Scenario: Re-saving a submitted report does not regress status
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And the report has portco upload enabled
    When the fund admin re-saves the report
    Then the KPI report for "TestStartup" should have status "submitted"

  # ═══════════════════════════════════════════════════════════
  # C. PARSER — REPORT CREATION FROM WORKBOOKS
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # C1. Single consolidated file creates correct report set
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_parser @rack_test
  Scenario: Consolidated file with 3 sheets creates Quarter + Year reports
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    When a consolidated workbook with IS, BS, CF sheets is imported for "TestStartup"
    Then KPI reports should exist for "TestStartup" with periods "Quarter, Year"
    And all parser-created KPIs should have source "upload"
    And all parser-created KPIs should have status "unapproved"

  # ─────────────────────────────────────────────────────────
  # C2. Multiple separate files create correct report set
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_parser @rack_test
  Scenario: Three separate files create Quarter + Year reports (no Month)
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    When separate IS, BS, CF workbooks are imported for "TestStartup"
    Then KPI reports should exist for "TestStartup" with periods "Quarter, Year"
    And all parser-created KPIs should have source "upload"

  # ─────────────────────────────────────────────────────────
  # C3. Quarter reports from multi-column workbook
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_parser @rack_test
  Scenario: Multi-column workbook creates one report per detected quarter
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    When a workbook with columns for Q1 FY26, Q2 FY26, Q3 FY26, Q4 FY26 is imported
    Then there should be 4 Quarter reports for "TestStartup"
    And each Quarter report should have as_of dates "2025-06-30, 2025-09-30, 2025-12-31, 2026-03-31"

  # ═══════════════════════════════════════════════════════════
  # D. CUMULATION — YTD REPORTS AFTER APPROVAL
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # D1. No YTD reports before approval
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_cumulation @rack_test
  Scenario: Cumulation job creates no YTD reports when KPIs are unapproved
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with imported quarterly KPIs
    And all KPIs are unapproved
    When the cumulation job runs for "TestStartup"
    Then no YTD period reports should exist for "TestStartup"

  # ─────────────────────────────────────────────────────────
  # D2. YTD reports created after approval
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_cumulation @rack_test
  Scenario: Cumulation job creates YTD reports after KPIs are approved
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with imported quarterly KPIs
    And all quarterly KPIs for "TestStartup" are approved
    When the cumulation job runs for "TestStartup"
    Then YTD period reports should exist for "TestStartup"
    And all YTD KPIs should have source "auto_cumulation"
    And all YTD KPIs should have status "approved"

  # ─────────────────────────────────────────────────────────
  # D3. Year report gets additional cumulated KPIs
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_cumulation @rack_test
  Scenario: Year report gains auto-cumulated KPIs alongside parser-created ones
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with imported quarterly and yearly KPIs
    And all KPIs for "TestStartup" are approved
    When the cumulation job runs for "TestStartup"
    Then the Year report for "TestStartup" should have both upload and auto_cumulation KPIs

  # ─────────────────────────────────────────────────────────
  # D4. Parity: consolidated and separate files produce same total after approval
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_cumulation @rack_test
  Scenario: Consolidated and separate files produce same YTD count after approval
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with imported quarterly KPIs
    And all KPIs for "TestStartup" are approved
    When the cumulation job runs for "TestStartup"
    Then the number of YTD reports should be 4

  # ═══════════════════════════════════════════════════════════
  # E. CLOSE REPORT (mark_reviewed)
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # E1. Close report transitions submitted → reviewed
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_close @rack_test
  Scenario: Close report transitions status from submitted to reviewed
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And the report has unapproved KPIs
    When the fund admin closes the report
    Then the KPI report for "TestStartup" should have status "reviewed"

  # ─────────────────────────────────────────────────────────
  # E2. Close report approves all pending KPIs
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_close @rack_test
  Scenario: Close report approves all unapproved KPIs
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And the report has 4 unapproved KPIs
    When the fund admin closes the report
    Then all KPIs for the report should be approved
    And the close notice should mention "4 KPIs approved"

  # ─────────────────────────────────────────────────────────
  # E3. Close report with pre-approved KPIs shows 0 approved
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_close @rack_test
  Scenario: Close report with all KPIs already approved shows 0 newly approved
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And all KPIs for the report are already approved
    When the fund admin closes the report
    Then the KPI report for "TestStartup" should have status "reviewed"
    And the close notice should mention "0 KPIs approved"

  # ─────────────────────────────────────────────────────────
  # E4. Close report triggers cumulation
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_close @rack_test
  Scenario: Close report triggers cumulation and creates YTD reports
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And the report has unapproved quarterly KPIs with cumulate mappings
    When the fund admin closes the report
    And the cumulation job runs for "TestStartup"
    Then YTD period reports should exist for "TestStartup"

  # ═══════════════════════════════════════════════════════════
  # F. IMPORT JOB — PER-FILE PROCESSING
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # F1. Each file processed independently
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_import @rack_test
  Scenario: Multi-file import processes each file independently
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    And the KPI report has 2 KPI workbook files attached
    When the import job runs for the KPI report
    Then each file should be processed by a separate KpiWorkbookReader
    And KPIs from both files should be merged into the same report

  # ─────────────────────────────────────────────────────────
  # F2. File failure does not block other files
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_import @rack_test
  Scenario: One file failing import does not prevent other files from processing
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "draft_saved"
    And the KPI report has a valid workbook and an invalid workbook attached
    When the import job runs for the KPI report
    Then KPIs from the valid file should be imported
    And the invalid file error should be recorded

  # ═══════════════════════════════════════════════════════════
  # G. GRID VIEW — YTD VISIBILITY
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # G1. YTD KPIs don't show in "View Unapproved" filter
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_grid @rack_test
  Scenario: YTD auto-cumulated KPIs are not shown when filtering by unapproved
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" with approved quarterly KPIs and YTD cumulated KPIs
    When I view the KPI grid for "TestStartup" filtered by unapproved
    Then the YTD cumulated KPIs should not appear in the grid
    And the grid should show 0 unapproved KPIs

  # ═══════════════════════════════════════════════════════════
  # H. FULL LIFECYCLE — END TO END
  # ═══════════════════════════════════════════════════════════

  # ─────────────────────────────────────────────────────────
  # H1. FM flow: create → upload → submit → approve → cumulate → close
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_lifecycle @rack_test
  Scenario: FM full lifecycle from create to close with multi-file upload
    Given I am logged in as the fund admin
    When I create a KPI report for "TestStartup" as of "2026-03-31" with period "Quarter" and upload a workbook
    Then the KPI report for "TestStartup" should have status "draft_saved"
    # Import creates KPIs across Q1-Q4 quarterly reports from the workbook columns
    When the import job runs for the KPI report
    And all quarterly KPIs for "TestStartup" are approved by the fund admin
    And the cumulation job runs for "TestStartup"
    Then YTD period reports should exist for "TestStartup"
    When the fund admin closes the report
    Then the KPI report for "TestStartup" should have status "reviewed"

  # ─────────────────────────────────────────────────────────
  # H2. Portco flow: link_sent → upload → draft_saved → submitted → reviewed
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_lifecycle @rack_test
  Scenario: Portco full lifecycle from link to close
    Given a KPI report shell exists for "TestStartup" as of "2026-03-31" with status "link_sent"
    And the report has portco upload enabled
    When the portco user saves the report via magic link with files
    Then the KPI report for "TestStartup" should have status "draft_saved"
    When the portco user submits the report via magic link
    Then the KPI report for "TestStartup" should have status "submitted"
    When I am logged in as the fund admin
    And all KPIs for the report are approved by the fund admin
    And the fund admin closes the report
    Then the KPI report for "TestStartup" should have status "reviewed"

  # ─────────────────────────────────────────────────────────
  # H3. Partial rejection flow
  # ─────────────────────────────────────────────────────────
  @kpi_e2e @kpi_lifecycle @rack_test
  Scenario: FM rejects some KPIs and report stays submitted until close
    Given I am logged in as the fund admin
    And a KPI report exists for "TestStartup" as of "2026-03-31" with status "submitted"
    And the report has 4 unapproved KPIs
    When the fund admin rejects 2 KPIs and approves 2 KPIs
    Then the KPI report for "TestStartup" should have status "submitted"
    When the fund admin closes the report
    Then the KPI report for "TestStartup" should have status "reviewed"
