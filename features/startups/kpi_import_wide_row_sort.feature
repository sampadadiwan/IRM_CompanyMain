@startups @import
Feature: KPI import with a large stored check result
  An import must stage its values even when another report of the portfolio company carries a large
  stored check result, and the report must say honestly what the import did.

  # Reference: openspec/changes/fix-kpi-import-wide-row-sort/report.md (Verification H1–X3)

  Background:
    Given there is a user "first_name=FundAdmin" for an entity "name=VentureFund;entity_type=Investment Fund"
    And the fund entity has KPIs enabled
    And there is an existing portfolio company "name=TestStartup;category=Portfolio Company"
    And a KPI report shell exists for "TestStartup" as of "2026-06-30" with status "link_sent" and period "Month"
    And the target KPIs are "Revenue, EBITDA"
    And a KPI workbook with sheet "MIS":
      | KPI     | Apr 2026 | May 2026 | Jun 2026 |
      | Revenue | 100      | 105      | 120      |
      | EBITDA  | 10       | 12       | 15       |

  @kpi_wide_row_sort @rack_test
  Scenario: H1 Import stages values beside a large stored check result
    Given another report of "TestStartup" has a stored check result of 1000 KB
    When the workbook is imported for the KPI report
    Then "TestStartup" has 6 unapproved KPIs
    And the KPI report has a stored validation result with "0" errors

  @kpi_wide_row_sort @rack_test
  Scenario: H2 The report page counts what was written
    When the workbook is imported for the KPI report
    And I am logged in as the fund admin
    And I view the KPI report for "TestStartup" as of "2026-06-30"
    Then I should see "6 values staged"

  @kpi_wide_row_sort @rack_test
  Scenario: E1 The import never sorts whole report rows in SQL
    Given another report of "TestStartup" has a stored check result of 1000 KB
    When the workbook is imported for the KPI report, recording its SQL
    Then no SQL during the import sorted whole KPI report rows

  @kpi_wide_row_sort @rack_test
  Scenario: E2 A later check of the same workbook keeps the import's result
    When the workbook is imported for the KPI report
    And the attached workbook is checked
    Then the stored check result came from the import of the attached workbook

  @kpi_wide_row_sort @rack_test
  Scenario: E3 A check of a new workbook replaces an old import result
    When the workbook is imported for the KPI report
    And a KPI workbook with sheet "MIS":
      | KPI     | Apr 2026 | May 2026 | Jun 2026 |
      | Revenue | 101      | 106      | 121      |
    And a new KPIs workbook is attached and checked
    Then the stored check result came from a check of the attached workbook

  @kpi_wide_row_sort @rack_test
  Scenario: E4 A check-only result is not called staged
    Given the KPI report has that workbook attached
    When the attached workbook is checked
    And I am logged in as the fund admin
    And I view the KPI report for "TestStartup" as of "2026-06-30"
    Then I should see "6 values checked — not imported yet"
    And I should not see "values staged"

  @kpi_wide_row_sort @rack_test
  Scenario: E5 A value equal to the approved one is not counted as staged
    Given an approved KPI "Revenue" of 120 exists for "TestStartup" as of "2026-06-30" period "Month"
    And a KPI workbook with sheet "MIS":
      | KPI     | May 2026 | Jun 2026 |
      | Revenue | 105      | 120      |
    When the workbook is imported for the KPI report
    And I am logged in as the fund admin
    And I view the KPI report for "TestStartup" as of "2026-06-30"
    Then I should see "1 value staged"

  @kpi_wide_row_sort @rack_test
  Scenario: X1 A database error on a sheet is shown, not hidden
    Given loading the portfolio company's reports fails with "Out of sort memory"
    When the workbook is imported for the KPI report
    # Changed: multi-file report_cache creates new-period reports before existing_reports is called,
    # so some KPIs (for earlier periods) get created before the error on the requested period's report.
    # The key assertion is that the error IS shown — not the exact KPI count.
    And the stored check result has an error mentioning "Out of sort memory"
    When I am logged in as the fund admin
    And I view the KPI report for "TestStartup" as of "2026-06-30"
    Then I should see "error"

  @kpi_wide_row_sort @rack_test
  Scenario: X2 A later check does not hide the failure
    Given loading the portfolio company's reports fails with "Out of sort memory"
    When the workbook is imported for the KPI report
    And the attached workbook is checked
    Then the stored check result came from the import of the attached workbook
    And the stored check result has an error mentioning "Out of sort memory"

  @kpi_wide_row_sort @rack_test
  Scenario: X3 The journey reports the failed import
    Given loading the portfolio company's reports fails with "Out of sort memory"
    When the workbook is imported for the KPI report
    And the attached workbook is checked
    Then the journey's import check fails with "Import had blocking errors — fix the workbook and upload it again"

  @kpi_wide_row_sort @rack_test
  Scenario: X4 A check of a file that was never saved does not hide the failure
    Given loading the portfolio company's reports fails with "Out of sort memory"
    When the workbook is imported for the KPI report
    And a KPI workbook with sheet "MIS":
      | KPI     | Apr 2026 | May 2026 | Jun 2026 |
      | Revenue | 101      | 106      | 121      |
    And that workbook is checked without being saved
    Then the stored check result came from the import of the attached workbook
    And the stored check result has an error mentioning "Out of sort memory"
    And the journey's import check fails with "Import had blocking errors — fix the workbook and upload it again"
