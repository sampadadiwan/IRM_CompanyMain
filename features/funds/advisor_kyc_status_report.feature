Feature: Advisor KYC Status report
  The fund's staff track where each investor advisor's KYCs stand; an advisor sees their
  own rows in the same report, for all their clients and funds, from their dashboard, where a
  widget lists the rows of the fund company they picked.

  Background:
    Given Im logged in as a user "first_name=Gita" for an entity "name=Artha;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund "name=Artha Select;currency=INR" for the entity
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Kaveri Trust" with folio "K1" and a "verified" KYC
    And the report has advisor "vikram@northstar.example" of "Northstar Advisory" for client "Kaveri Trust" with folio "K1" and a "verified" KYC
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Nilgiri LLP" with folio "N1" and a "link_sent" KYC

  # Happy path: every advisor, one row per folio; a folio with two advisors counts once in Committed
  Scenario: Fund staff open the report from the fund page
    When I open Advisor KYC Status from the fund's Reports menu
    Then the advisor KYC report shows these rows
      | Meridian Wealth    | Kaveri Trust | K1 | Verified  |
      | Northstar Advisory | Kaveri Trust | K1 | Verified  |
      | Meridian Wealth    | Nilgiri LLP  | N1 | Link sent |
    And the advisor KYC report's Committed card is the total of folios "K1,N1"

  # Edge case: a Fund Advisor uses the same InvestorAdvisor model, but works for the fund company
  Scenario: Fund Advisors are left out
    Given "staffer@outside.example" is a Fund Advisor with access to the fund
    When I open Advisor KYC Status from the fund's Reports menu
    Then the advisor KYC report does not mention "staffer@outside.example"

  # Edge case: submission_status was added later and never filled in for KYCs verified before it
  Scenario: A KYC verified before submission status existed reads Verified
    Given the KYC of folio "N1" is verified but its submission status was never filled in
    When I open Advisor KYC Status from the fund's Reports menu
    Then the advisor KYC report shows these rows
      | Meridian Wealth | Nilgiri LLP | N1 | Verified |

  Scenario: Filter by KYC status
    When I open Advisor KYC Status from the fund's Reports menu
    And I filter the advisor KYC report by KYC status "Link sent"
    Then the advisor KYC report shows only folio "N1"

  # Happy path: every client and fund on one page, then one fund
  # Security: not the client's second advisor, nor a client whose access is not approved
  Scenario: An advisor opens all their clients' KYCs from the dashboard and filters by fund
    Given the fund company also has a fund "Artha Income" where "asha@meridian.example" acts for "Nilgiri LLP" on folio "N2"
    And another fund company has "asha@meridian.example" acting for "Kaveri Trust" on folio "Z9"
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Palani Foundation" with folio "P1" and a "verified" KYC
    And the fund has not approved "asha@meridian.example" for client "Palani Foundation"
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    Then the advisor KYC report shows only folios "K1,N1,N2"
    And the advisor KYC report does not mention "Northstar Advisory"
    When I filter the advisor KYC report by fund "Artha Income"
    Then the advisor KYC report shows only folios "N2"
    # The fund's own report, with every advisor, stays staff-only
    When I visit the fund's own Advisor KYC Status
    Then the fund's own Advisor KYC Status is refused

  # Edge case: access is per fund and client. Access to Kaveri in this fund and to Nilgiri in the other
  # must not add up to Kaveri's folio in the other fund
  Scenario: A client's folio in a fund the advisor has no access to stays hidden
    Given the fund company also has a fund "Artha Income" where "asha@meridian.example" acts for "Nilgiri LLP" on folio "N2"
    And client "Kaveri Trust" also has folio "K2" in "Artha Income"
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    Then the advisor KYC report shows only folios "K1,N1,N2"

  # Happy path: the dashboard widget lists only the fund company and client picked in the top bar; the report's own page has every one
  Scenario: The advisor's dashboard lists the KYCs of the picked fund company
    Given another fund company has "asha@meridian.example" acting for "Kaveri Trust" on folio "Z9"
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open the dashboard as the advisor
    # It starts on the client picked in the top bar
    Then the Advisor KYC Status widget shows only folios "K1"
    When I filter the advisor KYC report by stakeholder "Every stakeholder"
    Then the Advisor KYC Status widget shows only folios "K1,N1"
    # Filtering redraws the widget in place and keeps to the picked company
    When I filter the advisor KYC report by KYC status "Verified"
    Then the Advisor KYC Status widget shows only folios "K1"
    When I pick the fund company "Zenith Capital" on the dashboard
    Then the Advisor KYC Status widget shows only folios "Z9"
    When I visit the page with the KYCs of every fund company
    Then the advisor KYC report shows only folios "K1,N1,Z9"

  # Security: the widget is for advisors, not for the client's own users
  Scenario: A plain investor has no Advisor KYC Status on their dashboard
    Given the client "Kaveri Trust" has its own user "owner@kaveri.example"
    And I log out
    And I log in with email "owner@kaveri.example"
    When I open the dashboard
    Then the dashboard has no Advisor KYC Status widget

  # Happy path: the worst extraction result per KYC, with a filter and a link to the full report
  Scenario: Fund staff see what the document extractor found
    Given the document extractor found on the KYC of folio "K1":
      | field   | document      | value          | status   | freshness |
      | PAN     | PAN Card      | ABCDE1234F     | verified |           |
      | address | Address Proof | 12 Demo Street | mismatch | stale     |
    When I open Advisor KYC Status from the fund's Reports menu
    # A mismatch outranks the stale document; a KYC the extractor has not read says so
    Then the advisor KYC report shows these rows
      | Meridian Wealth    | K1 | Mismatch |
      | Northstar Advisory | K1 | Mismatch |
      | Meridian Wealth    | N1 | Not Run  |
    When I filter the advisor KYC report by document extraction "Mismatch"
    Then the advisor KYC report shows only folios "K1,K1"

  # Edge case: a company that does not use the extractor gets no empty columns
  Scenario: Document extraction is left out when the extractor has not run on any KYC
    When I open Advisor KYC Status from the fund's Reports menu
    Then the advisor KYC report does not mention "Document Extraction"

  # Security: the values read from the documents, and the tab that shows them, are the fund's own
  Scenario: An advisor sees the extraction result but not the values or the report tab
    Given the document extractor found on the KYC of folio "K1":
      | field   | document      | value          | status   | freshness |
      | address | Address Proof | 12 Demo Street | mismatch |           |
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    Then the advisor KYC report shows these rows
      | Kaveri Trust | K1 | Mismatch |
    And the advisor KYC report does not mention "12 Demo Street"
    And the advisor KYC report has no link to the extraction report

  # Each widget row ends with the advisor's next step, if any
  # K1 verified: nothing to do. K3, K4 are the current client's; N1, N3 another client's
  Scenario: The widget offers the advisor's next action on each KYC
    Given the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Kaveri Trust" with folio "K3" and a "draft_saved" KYC
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Kaveri Trust" with folio "K4" and a "verified" KYC
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Nilgiri LLP" with folio "N3" and a "verified" KYC
    And the KYC of folio "K4" has expired
    And the KYC of folio "N3" has expired
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    Then the widget offers these actions
      | K1 |                            |
      | K3 | Complete KYC               |
      | K4 | Updates Required           |
      | N1 | Switch & Complete KYC      |
      | N3 | Switch & Request Updates   |
    And the widget leaves out the advisor's own and the KYC detail columns

  Scenario Outline: The advisor follows an action button from the widget
    Given the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "<client>" with folio "A1" and a "<status>" KYC
    And the KYC of folio "A1" <expiry>
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    And I press "<button>" on the widget row of folio "A1"
    Then the advisor is on the "<page>" page of the KYC of folio "A1" acting for "<client>"

    Examples:
      | client       | status    | expiry      | button                   | page |
      | Kaveri Trust | link_sent | is current  | Complete KYC             | edit |
      | Nilgiri LLP  | link_sent | is current  | Switch & Complete KYC    | edit |
      | Nilgiri LLP  | verified  | has expired | Switch & Request Updates | show |

  Scenario: The advisor asks the fund for changes to a KYC from the widget
    Given the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Kaveri Trust" with folio "A1" and a "verified" KYC
    And the KYC of folio "A1" has expired
    And I log out
    And I log in with email "asha@meridian.example"
    And I switch to becoming the advisor for "Kaveri Trust"
    When I open Advisor KYC Status from the dashboard
    And I press "Updates Required" on the widget row of folio "A1"
    And I confirm the request for updates
    Then the fund is told that updates were requested for the KYC of folio "A1"
