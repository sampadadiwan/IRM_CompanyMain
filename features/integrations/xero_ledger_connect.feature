@integrations
Feature: Xero · fund books — connecting and mapping
  A company admin connects a ledger fund to its Xero organisation from ⚙ Setup and maps each Xero account
  to one of the fund's ledger accounts with a direction (From Xero / To Xero), with a clearing account each side.
  Worked examples: openspec/changes/xero-fund-ledger-sync/business-rules.md § 1

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set
    And the ledger is on
    And the entity has integrations switched on
    And Alpha AIF I has a ledger account "Xero clearing" of type "liability"
    And I am logged in as Meera for the ledger

  # H1 — Happy path: connect from ⚙ Setup; the first sync lists Xero's accounts
  @integration_stubs @rack_test
  Scenario: H1 Connect
    When I connect a simulated Xero from Setup
    Then Alpha AIF I has a Xero connection "Xero · Alpha AIF I (simulated)" owned by the fund
    When the Xero sync runs
    Then the Mapping tab lists 6 Xero accounts Not mapped

  # H2 — Happy path: map with directions and choose the clearing accounts
  @integration_stubs @rack_test
  Scenario: H2 Map with directions
    Given Alpha AIF I has a simulated Xero for its books
    When I choose the clearing accounts "Xero clearing (liability)" and Xero "899 CapHive clearing" on the Mapping tab
    And I set Xero account "404" to "From Xero → Professional fees" on the Mapping tab
    And I set Xero account "270" to "From Xero → Interest income" on the Mapping tab
    And I set Xero account "300" to "To Xero → Unit capital contributed" on the Mapping tab
    Then the clearing accounts are saved as "Xero clearing" and "899"
    And Xero account "404" is mapped "From Xero" to "Professional fees"
    And Xero account "270" is mapped "From Xero" to "Interest income"
    And Xero account "300" is mapped "To Xero" to "Unit capital contributed"

  # E1 — Edge case: no Xero for a fund whose ledger is off (and, since xero-statements-funds, whose financial
  # statements aren't set up either — with statements set up it connects in statements mode from the Statements tab)
  @integration_stubs @rack_test
  Scenario: E1 Ledger off
    Given the ledger is not on
    And Alpha AIF I has no financial statements settings
    Then there is no Xero card on Setup
    When I post a simulated Xero connect for Alpha AIF I directly
    Then the request is refused and no Xero connection is made

  # X1 — Error case: one ledger account can't go both ways on a connection
  @integration_stubs @rack_test
  Scenario: X1 Same account both ways
    Given Alpha AIF I has a simulated Xero for its books
    And the Xero books are mapped: "404" From Xero to "Professional fees", "270" From Xero to "Interest income"
    When I set Xero account "090" to "To Xero → Professional fees" on the Mapping tab
    Then the mapping answer says "Professional fees already receives from Xero on this connection"
    And Xero account "090" is Not mapped

  # X2 — Error case: the Xero clearing account can't be mapped
  @integration_stubs @rack_test
  Scenario: X2 Clearing mapped
    Given Alpha AIF I has a simulated Xero for its books
    And the clearing accounts are "Xero clearing" and Xero "899"
    When I set Xero account "899" to "From Xero → Bank and custody charges" on the Mapping tab
    Then the mapping answer says "899 is the Xero clearing account; it can't be mapped"
    And Xero account "899" is Not mapped

  # integration-portfolio-scale H2 — Happy path: a second fund copies the first fund's mapping; ledger accounts
  # paired by name, clearing accounts carried over; an account the second fund lacks is reported
  @integration_stubs @rack_test
  Scenario: H3 Copy the mapping of another fund
    Given Alpha AIF I has a simulated Xero for its books
    And the clearing accounts are "Xero clearing" and Xero "899"
    And the Xero books are mapped: "404" From Xero to "Professional fees", "270" From Xero to "Interest income"
    And Alpha AIF II keeps its books in CapHive with accounts "Professional fees, Xero clearing" and a simulated Xero
    When I copy the mapping of Alpha AIF I on Alpha AIF II's Mapping tab
    Then I should see "1 account copied from Xero · Alpha AIF I (simulated)"
    And I should see "Not copied (no matching ledger account here): 270 Interest income"
    And Alpha AIF II's Xero account "404" is mapped "From Xero" to its "Professional fees"
    And Alpha AIF II's clearing accounts are "Xero clearing" and "899"
