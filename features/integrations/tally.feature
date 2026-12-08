@integrations @notification
Feature: Tally — a portfolio company's books into KPIs from Tally's export
  TallyPrime has no cloud API: a company is connected by naming it, and its books arrive as Tally's XML export
  (Masters + Day Book), uploaded by an admin on the connection page or by the founder through a connect link. Each
  upload goes through the same Mapping tab and KPI import as Xero. The simulated Tally provides a sample export.
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 4

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And today is Nov 20, 2026
    And my entity has portfolio companies "Rhea Tech, Orbit Labs"

  # TA1 — Happy path: an admin connects by naming the company in Tally
  @integration_stubs @rack_test
  Scenario: TA1 Admin connects by name
    When I connect Tally for "Rhea Tech" naming the company "Rhea Tech Pvt Ltd"
    Then I should see "Tally connected to Rhea Tech Pvt Ltd. Upload its export to bring in the books."
    And "Rhea Tech" has a "Tally" connection to "Rhea Tech Pvt Ltd", connected by Meera
    And the connection page offers the export upload

  # TA2 — Happy path: the founder uploads the export through a link; the company comes from the export
  @integration_stubs @rack_test
  Scenario: TA2 Founder uploads through a link
    When I send a simulated "Tally" connect link for "Rhea Tech" to "kiran@rheatech.in"
    Then "kiran@rheatech.in" receives one email with a connect link
    When the founder opens the link and uploads the simulated Tally company's export
    Then the founder sees "Rhea Tech's Tally is connected. You can close this page."
    And "Rhea Tech" has a "Tally" connection to "Simulated Tally company", connected via the link
    And the link is used
    And the connection's upload pass is "Completed" with read 3

  # TA3 — Happy path: upload on the connection page, map by Tally group, Sync now: three closed months, one import
  @integration_stubs @rack_test
  Scenario: TA3 Upload, map, three closed months
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "Tally" connection with the shared amounts
    When I upload the simulated Tally company's sample export on the connection page
    Then I should see "Export received (2 files)."
    When I open the Mapping tab of the "Tally" connection
    And I click Suggest on the Mapping tab
    Then 6 "Tally" accounts are suggested
    When I confirm the mapping suggestions
    Then the "Tally" accounts are mapped:
      | Sales               | Revenue            |
      | Interest Received   | Revenue            |
      | Purchases           | COGS               |
      | Salaries            | Operating expenses |
      | Travelling Expenses | Operating expenses |
      | HDFC Bank           | Cash               |
    And the "Tally" account "Suspense A/c" is "unmapped"
    When a "Tally" fetch runs
    Then the newest "Tally" KPI import is "Tally · Rhea Tech · Aug–Oct 2026" with 12 rows
    And "Rhea Tech" has monthly reports "Aug 2026, Sep 2026, Oct 2026" with 4 unapproved KPIs each
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "unapproved"
    And "Rhea Tech" has "Operating expenses" for "Oct 2026" of 365000 "unapproved"
    And "Rhea Tech" has "Cash" for "Oct 2026" of 5800000 "unapproved"
    And "Rhea Tech" has no monthly report for "Nov 2026"

  # TA4 — Edge case: a later upload with a correction to an approved month waits beside it, unapproved
  @integration_stubs @rack_test
  Scenario: TA4 Correction in a later upload
    Given "Rhea Tech" has KPIs "Revenue, COGS, Operating expenses, Cash"
    And "Rhea Tech" has a simulated "Tally" connection with the shared amounts
    And the simulated Tally company's export was uploaded
    And the "Tally" accounts are mapped by suggestion
    And a "Tally" fetch ran
    And the "Oct 2026" KPIs of "Rhea Tech" are approved
    And the "Tally" accountant changes "Oct 2026" Sales to 1240000
    When the simulated Tally company's export was uploaded
    Then the newest "Tally" KPI import is "Tally · Rhea Tech · Oct 2026" with 1 rows
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1240000 "approved"
    And "Rhea Tech" has "Revenue" for "Oct 2026" of 1290000 "unapproved"

  # TA5 — Error case: another company's export is refused, nothing read
  @integration_stubs @rack_test
  Scenario: TA5 Another company's export
    Given "Rhea Tech" has a Tally connection to "Rhea Tech Pvt Ltd"
    When I upload the simulated Tally company's sample export on the connection page
    Then I should see "This export is for Simulated Tally company, not Rhea Tech Pvt Ltd. Export Rhea Tech Pvt Ltd from Tally."
    And the connection has no passes

  # TA6 — Error case: a file that isn't Tally's XML export, and an export without the Day Book
  @integration_stubs @rack_test
  Scenario: TA6 Not a usable export
    Given "Rhea Tech" has a simulated "Tally" connection
    When I upload a file containing "Name,Amount\nSales,100" on the connection page
    Then I should see "That file isn't a Tally XML export"
    When I upload only the simulated Tally company's Master.xml on the connection page
    Then I should see "The export has no vouchers. Export the Day Book from Tally too (see the steps)."
    And the connection has no passes

  # TA7 — Edge case: Tally's own export details are read as Tally means them
  @integration_stubs @rack_test
  Scenario: TA7 Export details
    When a Tally export with a cancelled voucher, an optional voucher, an invoice-mode sale, a foreign-currency entry and a nested group is read
    Then ledger "Sales" has 150000 for "Oct 2026"
    And ledger "Freight" of type "Indirect Expenses" has 8300 for "Oct 2026"
    And ledger "ICICI Bank" has a month-end balance of 191700 for "Oct 2026"
    And the export covers only "Oct 2026"

  # TA8 — Edge case: Sync now with nothing uploaded is skipped; Tally is never fetched on a schedule
  @integration_stubs @rack_test
  Scenario: TA8 Nothing uploaded, nothing scheduled
    Given "Rhea Tech" has a simulated "Tally" connection
    When a "Tally" fetch runs
    Then the connection has 1 pass "Skipped" with detail "No Tally export uploaded yet"
    Given the Tally connection's last pass was 3 days ago
    When the integrations sweep runs
    Then the connection has 1 pass in all

  # TA9 — Error case: the Tally company is already connected to another portfolio company of the firm
  @integration_stubs @rack_test
  Scenario: TA9 Company already connected
    Given "Orbit Labs" has a Tally connection to "Rhea Tech Pvt Ltd"
    When I connect Tally for "Rhea Tech" naming the company "rhea tech  pvt ltd"
    Then I should see "That Tally company is already connected to Orbit Labs."
    And "Rhea Tech" has no "Tally" connection
