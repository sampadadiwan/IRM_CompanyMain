@funds
Feature: Fund ledger — building a chart of accounts
  A fund's accounts can be started from the Indian AIF or VC/PE template, or copied from a sister fund. Nothing the
  fund already has is changed.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#4-chart-builder--phase-4

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set

  # H20 — Happy path: the Indian AIF template on an empty fund creates 24 accounts with every system account
  Scenario: H20 Template on an empty fund
    Given Golden Capital has a fund "Gamma AIF II" with no statement accounts
    When Meera applies the "indian_aif" template to "Gamma AIF II"
    Then the chart result is 24 created, 0 skipped, 11 system accounts set
    And "Gamma AIF II" has 24 statement accounts and 11 system accounts
    And "Bank" of "Gamma AIF II" is on the "balance_sheet" statement
    And "Professional fees" of "Gamma AIF II" settles against "Bank"

  # H21 — Happy path: copying from a sister fund brings accounts, system accounts, settles-against and mapping rules
  #       (matched to the new fund's accounts by name), not journals
  Scenario: H21 Copy from Alpha AIF I
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    And "Alpha AIF II" already has the expense account "Professional fees"
    When Meera copies the chart of "Alpha AIF I" into "Alpha AIF II"
    Then the chart result is 15 created, 1 skipped, 10 system accounts set
    And the copy result is 5 mapping rules copied and 0 skipped
    And "Management fee" of "Alpha AIF II" settles against "Management fee payable"
    And "Alpha AIF II" has the mapping rules of "Alpha AIF I" and no journals

  # H22 — Happy path: a missing system account is created from the gap list and set
  @rack_test
  Scenario: H22 Create the Drawdown receivable account
    Given Golden Capital has a fund "Gamma AIF II" with no statement accounts
    And "Gamma AIF II" already has the asset account "Bank"
    When Meera sends a direct request to create the "drawdown_receivable" account in "Gamma AIF II"
    Then "Gamma AIF II" has 2 statement accounts and 1 system accounts
    And "Drawdown receivable" of "Gamma AIF II" is on the "balance_sheet" statement

  # E30 — Edge case: accounts the fund already has are skipped
  Scenario: E30 Template skips an existing name
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    And "Alpha AIF II" already has the expense account "Professional fees"
    When Meera applies the "indian_aif" template to "Alpha AIF II"
    Then the chart result is 23 created, 1 skipped, 11 system accounts set

  # E31 — Edge case: applying the same template twice creates nothing the second time
  Scenario: E31 Template twice
    Given Golden Capital has a fund "Gamma AIF II" with no statement accounts
    When Meera applies the "indian_aif" template to "Gamma AIF II"
    And Meera applies the "indian_aif" template to "Gamma AIF II"
    Then the chart result is 0 created, 24 skipped, 0 system accounts set

  # E32 — Edge case: a system account already set is kept
  Scenario: E32 Existing Bank system account kept
    Given Golden Capital has a fund "Beta Ventures" with no statement accounts
    And "Beta Ventures" already has the asset account "Cash at SVB"
    And "Cash at SVB" is already the Bank system account in "Beta Ventures"
    When Meera applies the "vc_pe_us" template to "Beta Ventures"
    Then the Bank system account of "Beta Ventures" is "Cash at SVB"

  # E33 — Edge case: an unknown template is refused
  @rack_test
  Scenario: E33 Unknown template
    Given Golden Capital has a fund "Gamma AIF II" with no statement accounts
    When Meera sends a direct request to apply the template "../../etc/passwd" to "Gamma AIF II"
    Then the ledger request is refused

  # E34 — Edge case: names are compared ignoring case and extra spaces
  Scenario: E34 Name differing only in case and spaces
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    And "Alpha AIF II" already has the expense account "professional  fees"
    When Meera applies the "indian_aif" template to "Alpha AIF II"
    Then the chart result is 23 created, 1 skipped, 11 system accounts set

  # X15 — Error case: copying from a fund the user can only read is refused
  @rack_test
  Scenario: X15 Uma can't copy from a fund she can only read
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    And Uma can edit "Alpha AIF II" but only read "Alpha AIF I"
    When Uma sends a direct request to copy the chart of "Alpha AIF I" into "Alpha AIF II"
    Then the ledger request is refused
    And "Alpha AIF II" has 0 statement accounts and 0 system accounts
