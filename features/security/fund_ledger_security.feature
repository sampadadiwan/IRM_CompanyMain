@funds @security
Feature: Fund ledger — security
  Every ledger action is refused at the endpoint for users without access, another firm's users, and
  attempts to set fields the form doesn't edit.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#5-security--all-phases

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set

  # X5 — Error case: a system account can't point at another firm's account, even by a direct request
  @security @rack_test
  Scenario: X5 Assigning Bank to another firm's account is refused
    Given Omar is an admin of Silver Partners with fund Silver Fund I
    And the system account update names Silver Fund I's account
    And I am logged in as Meera for the ledger
    When I send a direct PATCH to "the Bank system account"
    Then the Bank system account still points at "HDFC Current A/c 0123"

  # X19 — Error case: a read-only user can't change a system account
  @security @rack_test
  Scenario: X19 Priya can't change a system account
    Given Priya has read-only access to Alpha AIF I
    And I am logged in as Priya for the ledger
    When I send a direct PATCH to "the Bank system account"
    Then the ledger request is refused

  # X19 — Happy pair: the read-only user can view the ledger's state on ⚙ Setup (Close the period sends her there while
  #       the ledger is off)
  @security @rack_test
  Scenario: X19-H Priya can view the ledger on Setup
    Given Priya has read-only access to Alpha AIF I
    And I am logged in as Priya for the ledger
    When I send a direct GET to "Close the period"
    Then I see the ledger status says "Off"

  # X20 — Error case: status and approver can't be set from the form
  @security @rack_test
  Scenario: X20 Mass-assigning approval is ignored
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And I am logged in as Meera for the ledger
    When I send a direct PATCH to "the journal"
    Then the journal is still a draft described "Changed"

  # X21 — Error case: another firm's admin can't reach the ledger pages
  @security @rack_test
  Scenario Outline: X21 Omar is refused <target>
    Given Omar is an admin of Silver Partners with fund Silver Fund I
    And I am logged in as Omar for the ledger
    When I send a direct <verb> to "<target>"
    Then the ledger request is refused

    Examples:
      | verb | target            |
      | GET  | Close the period  |
      | GET  | the Setup page    |
      | GET  | How CapHive records events |
      | GET  | the journals list |
      | POST | switch on         |

  # X22 — Error case: a read-only user sees journals but can't create one
  @security @rack_test
  Scenario: X22 Priya can't create a journal
    Given Priya has read-only access to Alpha AIF I
    And I am logged in as Priya for the ledger
    When I send a direct POST to "new journal"
    Then the ledger request is refused

  # X21 — Error case: another firm's admin can't open a ledger statement's drill-down
  @security @rack_test
  Scenario: X21 Omar is refused the drill-down
    Given Alpha AIF I has its Q1 FY27 records
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    And Omar is an admin of Silver Partners with fund Silver Fund I
    And I am logged in as Omar for the ledger
    When I send a direct GET to the drill-down of "HDFC Current A/c 0123"
    Then the ledger request is refused

  # X23 — Error case: another firm's admin can't open the Transactions page
  @security @rack_test
  Scenario: X23 Omar is refused the Transactions page
    Given Omar is an admin of Silver Partners with fund Silver Fund I
    And I am logged in as Omar for the ledger
    When I send a direct GET to "the Transactions page"
    Then the ledger request is refused

  # X24 — Error case: an entity without the Fund ledger permission can't open the Transactions page
  @security @rack_test
  Scenario: X24 No Fund ledger permission
    Given the entity does not offer the fund ledger
    And I am logged in as Meera for the ledger
    When I send a direct GET to "the Transactions page"
    Then the ledger request is refused

  # X24 — Happy pair: read-only access to the fund is enough to open it (it changes nothing)
  @security @rack_test
  Scenario: X24-H Priya can open the Transactions page
    Given Priya has read-only access to Alpha AIF I
    And I am logged in as Priya for the ledger
    When I send a direct GET to "the Transactions page"
    Then the Transactions page says the ledger is off

  # X25 — Error case: another firm's admin can't start the Excel download; and the job itself checks access again when
  #       it runs, so someone who can't see the fund by then gets no file
  @security @rack_test
  Scenario: X25 Omar is refused the Transactions download
    Given Omar is an admin of Silver Partners with fund Silver Fund I
    And I am logged in as Omar for the ledger
    When I send a direct POST to "download the Transactions"
    Then the ledger request is refused
    When the Transactions download job runs for Omar
    Then the download job refused it
    And no Transactions download was made

  # X16 — Error case: another firm's fund can't be the source of a copy
  @security @rack_test
  Scenario: X16 Copying from Silver Fund I is refused
    Given Omar is an admin of Silver Partners with fund Silver Fund I
    And Golden Capital has a fund "Alpha AIF II" with no statement accounts
    When Meera sends a direct request to copy the chart of "Silver Fund I" into "Alpha AIF II"
    Then the ledger request is refused
