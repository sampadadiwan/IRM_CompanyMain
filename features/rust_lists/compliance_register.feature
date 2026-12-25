# The compliance register (/compliance/register), on Rails or with RUST=true on the Rust app: see funds.feature.
# Not here: the filter by status that replaces the tabs, assigning, explaining and approving (features/funds/compliance).
@core
Feature: Compliance register list
  The register lists the failed checks of the funds a user may see, in an Open, a Closed and an All tab.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm monitors the funds "Growth Fund I, Income Fund" with the pack "House Rules"
    And the compliance register holds:
      | fund          | check            | status      | opened days ago |
      | Growth Fund I | fa_single_sector | open        | 3               |
      | Income Fund   | fa_ic_note       | in_progress | 9               |
      | Income Fund   | fa_concentration | closed      | 20              |

  Scenario: A company admin reads, sorts, searches, filters and changes tabs
    Given another firm monitors the funds "Someone Elses Fund" with the pack "Outside Rules"
    And the compliance register holds:
      | fund               | check      | status | opened days ago |
      | Someone Elses Fund | fa_ic_note | open   | 1               |
    When I open the "/compliance/register" page
    Then the page should come from the app being tested
    And the "compliance_register_items" table headings should be "Fund, Pack, Check, Opened, Fix by, Assigned to, Status"
    And the "compliance_register_items" list should show "Single-sector limit, IC note for every investment" and not "Someone Elses Fund, Fund agreement concentration"
    # The newest first
    And the "compliance_register_items" list should show "Growth Fund I, Income Fund" in this order
    And the row "Growth Fund I" of the "compliance_register_items" list should have the buttons "View"
    # Sort, both ways
    When I sort the "compliance_register_items" list with its "Fund" link
    Then the "compliance_register_items" list should show "Growth Fund I, Income Fund" in this order
    When I sort the "compliance_register_items" list with its "Fund" link
    Then the "compliance_register_items" list should show "Income Fund, Growth Fund I" in this order
    # The search box reads the fund's name and the check
    When I search the table for "Income"
    Then the "compliance_register_items" list should show "Income Fund" and not "Growth Fund I"
    # The other tabs load when they are opened
    When I switch the register to "Closed"
    Then the "compliance_register_items" list should show "Fund agreement concentration" and not "Single-sector limit, IC note for every investment"
    When I switch the register to "All"
    Then the "compliance_register_items" list should show "Single-sector limit, IC note for every investment, Fund agreement concentration" and not "Someone Elses Fund"
    # The filter keeps the tabs
    When I open the "/compliance/register?filter=true" page
    And I filter the list where "check_key" "cont" "single"
    Then the "compliance_register_items" list should show "Single-sector limit" and not "IC note for every investment"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "compliance_register_items" list should show "Single-sector limit, IC note for every investment" and not "Someone Elses Fund"

  Scenario: Change the columns, and more closed items than fit on one page
    Given the compliance register holds 11 closed items of the fund "Growth Fund I"
    When I open the "/compliance/register" page
    And I open the columns panel
    And I remove the column "pack_name"
    And I add the column "Closed Reason"
    And I save the columns
    Then the "compliance_register_items" table headings should include "Closed Reason"
    When I open the "/compliance/register" page
    Then the page should come from the app being tested
    And the "compliance_register_items" table headings should be "Fund, Check, Opened, Fix by, Assigned to, Status, Closed Reason"
    When I switch the register to "Closed"
    Then the "compliance_register_items" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "compliance_register_items" list should have 2 rows

  Scenario: An employee sees only the items of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/compliance/register" page
    Then the page should come from the app being tested
    And the "compliance_register_items" list should show "IC note for every investment" and not "Growth Fund I"
    And the "compliance_register_items" list should have 1 row
    And the row "Income Fund" of the "compliance_register_items" list should have the buttons "View"
