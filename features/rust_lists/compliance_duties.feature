# The compliance duties (/compliance/duties), on Rails or with RUST=true on the Rust app: see funds.feature.
# Not here: marking a duty done and its evidence (features/funds/compliance/manual_duties.feature).
# After a filter this page shows no Clear link (the panel is outside the part that is redrawn), so the list is opened again.
@core
Feature: Compliance duties list
  The duties list shows what people of the firm must do and prove, for the funds a user may see.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm monitors the funds "Growth Fund I, Income Fund" with the pack "House Rules"
    And these compliance duties are due:
      | fund          | duty           | period  | due in days | done |
      | Growth Fund I | fa_key_person  | FY27-Q1 | 30          | no   |
      | Income Fund   | board_minutes  | FY27-Q2 | -5          | no   |
      | Income Fund   | annual_filing  | FY27-Q3 | 40          | yes  |

  Scenario: A company admin reads, sorts, searches and filters
    Given another firm monitors the funds "Someone Elses Fund" with the pack "Outside Rules"
    And these compliance duties are due:
      | fund               | duty         | period  | due in days | done |
      | Someone Elses Fund | outside_duty | FY27-Q4 | 1           | no   |
    When I open the "/compliance/duties" page
    Then the page should come from the app being tested
    And the "compliance_duties" table headings should be "Fund, Duty, Period, Due, Owner, State"
    # The first due comes first
    And the "compliance_duties" list should show "Board minutes, Key-person event notified, Annual filing" in this order
    And the "compliance_duties" list should show "Growth Fund I" and not "Someone Elses Fund"
    And in the "compliance_duties" list the row "Board minutes" should have "Overdue" under "State"
    # Only what is still to be done can be marked done
    And the row "Board minutes" of the "compliance_duties" list should have the buttons "Mark done"
    And the row "Annual filing" of the "compliance_duties" list should have the buttons ""
    # Sort, both ways
    When I sort the "compliance_duties" list with its "Period" link
    Then the "compliance_duties" list should show "FY27-Q1, FY27-Q2, FY27-Q3" in this order
    When I sort the "compliance_duties" list with its "Period" link
    Then the "compliance_duties" list should show "FY27-Q3, FY27-Q2, FY27-Q1" in this order
    # The search box reads the duty and the period
    When I search the table for "board"
    Then the "compliance_duties" list should show "Board minutes" and not "Annual filing, Key-person event notified"
    When I open the "/compliance/duties?filter=true" page
    And I filter the list where "period_key" "eq" "FY27-Q3"
    Then the "compliance_duties" list should show "Annual filing" and not "Board minutes, Key-person event notified"
    And the page should come from the app being tested
    When I open the "/compliance/duties" page
    Then the "compliance_duties" list should show "Board minutes, Annual filing, Key-person event notified" and not "Outside duty"

  Scenario: Change the columns, and more duties than fit on one page
    Given the fund "Growth Fund I" has 9 more compliance duties
    When I open the "/compliance/duties" page
    Then the "compliance_duties" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "compliance_duties" list should have 2 rows
    When I open the "/compliance/duties" page
    And I open the columns panel
    And I remove the column "period_key"
    And I save the columns
    Then the "compliance_duties" table headings should be "Fund, Duty, Due, Owner, State"
    When I open the "/compliance/duties" page
    Then the page should come from the app being tested
    And the "compliance_duties" table headings should be "Fund, Duty, Due, Owner, State"

  Scenario: An employee sees only the duties of the funds they were given, and marks none done
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/compliance/duties" page
    Then the page should come from the app being tested
    And the "compliance_duties" list should show "Board minutes, Annual filing" and not "Key-person event notified"
    And the row "Board minutes" of the "compliance_duties" list should have the buttons ""
