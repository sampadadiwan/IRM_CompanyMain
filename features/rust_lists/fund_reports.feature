# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
@core
Feature: Fund reports list
  The regulatory reports of every fund a user may see, newest first. The page has no search box and no filter panel.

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
    And the money lists' funds and folios have their "reports"

  Scenario: A company admin sorts and pages the firm's reports
    When I open the "/fund_reports" page
    Then the page should come from the app being tested
    And the "fund_reports" list should show "Income Quarterly Report, Income Annual Report, Growth Quarterly Report, Growth Annual Report" in this order
    And the "fund_reports" list should show "Growth Annual Report" and not "Outside"
    And the row "Growth Annual Report" of the "fund_reports" list should have the cells "Growth Annual Report | Scheme 10 | 01/04/2025 | 11/03/2026"
    And the row "Growth Annual Report" of the "fund_reports" list should have the buttons "Show"
    And I should not see the "New Fund Report" button above the list
    When I set the list to 3 rows a page
    Then the "fund_reports" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "fund_reports" list should have 1 row
    When I open the "/fund_reports?fund_id={fund}" page
    Then the page should come from the app being tested
    And the "fund_reports" list should show "Growth Annual Report, Growth Quarterly Report" and not "Income, Outside"
    And I should see the "New Fund Report" button above the list

  Scenario: Change the columns
    Given my firm has no saved "FundReport" columns
    When I open the "/fund_reports" page
    Then the "fund_reports" table headings should be "Id, Name, Name Of Scheme, Start Date, End Date"
    When I open the columns panel
    And I remove the column "start_date"
    And I save the columns
    Then the columns panel should close
    And the "fund_reports" table headings should be "Id, Name, Name Of Scheme, End Date"
    When I open the "/fund_reports" page
    Then the page should come from the app being tested
    And the "fund_reports" table headings should be "Id, Name, Name Of Scheme, End Date"

  Scenario: An employee sees only the reports of the funds they were given, and cannot add one
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/fund_reports" page
    Then the page should come from the app being tested
    And the "fund_reports" list should show "Income Annual Report, Income Quarterly Report" and not "Growth, Outside"
    When I open the "/fund_reports?fund_id={fund}" page
    Then the "fund_reports" list should show "No fund report found" and not "Growth, Income, Outside"
    And I should not see the "New Fund Report" button above the list
