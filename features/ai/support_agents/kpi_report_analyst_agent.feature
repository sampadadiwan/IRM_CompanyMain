# KPI Report Analyst: reads the documents on a portfolio company's KPI reports and saves tagged notes on the company.
# The AI's reply is set by the steps; the files are read for real (test/fixtures/files/kpi_report_analyst).
@ai
Feature: KPI Report Analyst

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has role "company_admin"
    And the KPI Report Analyst is on, with a portfolio company "Kaveri Foods" that has a KPI report

  Scenario: Notes are saved from a PDF, a scanned page and a spreadsheet, and an invented quote is not
    Given the KPI report has the file "board_pack.pdf" named "Board pack"
    And the KPI report has the file "kpis.xlsx" named "KPIs"
    When I run the KPI Report Analyst from the page of "Kaveri Foods"
    Then the notes of "Kaveri Foods" show "Largest customer has not renewed, Board pack, page 1, ai,customers"
    And the notes of "Kaveri Foods" show "Chart shows churn, page 2, please check it against the document"
    And the notes of "Kaveri Foods" show "One-off patent cost, sheet Summary, cell B14, ai,legal"
    And the notes of "Kaveri Foods" do not show "Acquired by a rival"
    When I run the KPI Report Analyst from the page of "Kaveri Foods"
    Then "Kaveri Foods" has 3 notes

  Scenario: A file that can't be read is named with the reason
    Given the KPI report has the file "locked.pdf" named "Locked pack"
    When I run the KPI Report Analyst from the page of "Kaveri Foods"
    Then the KPI Report Analyst's last run shows "Locked pack" and "The file is password-protected"
    And "Kaveri Foods" has 0 notes

  Scenario: A colleague sees the company's notes only with access to the company
    Given the KPI report has the file "kpis.xlsx" named "KPIs"
    And I run the KPI Report Analyst from the page of "Kaveri Foods"
    When a colleague with access to "Kaveri Foods" opens the notes list
    Then the notes list shows "One-off patent cost"
    When a colleague without access to "Kaveri Foods" opens the notes list
    Then the notes list does not show "One-off patent cost"

  Scenario: Reports an import made for the same date, with no documents, don't hide the board pack
    Given the KPI report has the file "kpis.xlsx" named "KPIs"
    And an import has also made "Month, YTD" reports for the same date
    When I run the KPI Report Analyst from the page of "Kaveri Foods"
    Then the notes of "Kaveri Foods" show "One-off patent cost, sheet Summary, cell B14"
