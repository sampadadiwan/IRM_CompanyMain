@funds @debt
Feature: Loans: covenants
  What borrowers promised, tested on its dates. A person records every result, and a breach only suggests Watch.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H47
  Scenario: H47 A result within the limit passes, and the next test is set
    Given Nila has its sample loan
    When I add this covenant to the loan of "Nila Foods":
      | Name            | Yearly cash to loan payments |
      | Must be         | At least                     |
      | Limit           | 1.25                         |
      | Warn from       | 1.4                          |
      | First test date | 31/03/2027                   |
    And I record 1.62 for the covenant "Yearly cash to loan payments"
    Then the covenant "Yearly cash to loan payments" is "Pass", with "0.37x of room left"
    And its next step says "Next test 30/06/2027"

  # H48. Kaveri's first payment is in, so only the covenant can cause the suggestion
  Scenario: H48 A breach suggests Watch and sets a date to fix it
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31", with 15 days to fix a breach
    And no Watch suggestion or waiver request is left on the loan of "Kaveri Logistics"
    When I open the result popup of the covenant "Net debt"
    And I type the figure 4.3
    Then the popup says the result will be "Breach", "0.3x over"
    When I save the covenant result
    Then the covenant "Net debt" is "Breach", with "0.3x over"
    And its next step says "Fix by 15/04/2027"
    And the Credit tab suggests Watch, because "Covenant breached on 31/03/2027: Net debt"
    And the Overview lists "CapHive suggests Watch" for "Kaveri Logistics"
    And the loan of "Kaveri Logistics" is still performing

  # H49. The Watch suggested for the breach goes once it is waived
  Scenario: H49 An approved waiver covers the breach until its end date
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31", with 15 days to fix a breach
    And 4.3 was recorded for the covenant "Net debt"
    When I ask for a waiver of "Net debt" to "30/06/2027" because "One-off fleet purchase"
    Then the covenant "Net debt" is "Breach", with "0.3x over"
    And its next step says "A waiver to 30/06/2027 is waiting for approval"
    When Rahul approves the covenant waiver
    Then the covenant "Net debt" is "Waived to 30/06/2027", with "0.3x over"
    And its next step says "Waived: One-off fleet purchase"
    And the results of "Net debt" are:
      | Test date  | Figure | Result               |
      | 31/03/2027 | 4.3x   | Waived to 30/06/2027 |
    And the result of "Net debt" is still stored as a breach
    And no Watch suggestion or waiver request is left on the loan of "Kaveri Logistics"

  # H50
  Scenario: H50 A figure close to the limit is an early warning
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 3.5 from "2027-03-31", warning from 3.15
    When I record 3.2 for the covenant "Net debt"
    Then the covenant "Net debt" is "Early warning", with "0.3x of room left"

  # H51
  Scenario: H51 The approved KPI is filled in, and counts only when Meera saves it
    Given Nila has its sample loan
    And the loan of "Nila Foods" has the covenant "Debt cover" of at least 1.25 from "2027-03-31", filled in from the KPI "DSCR"
    And "Nila Foods" has an approved KPI report for "2027-03-31" with "DSCR" of 1.62
    When I open the result popup of the covenant "Debt cover"
    Then the figure is filled in with "1.62", from "approved KPI report for 31/03/2027"
    And no result is recorded for "Debt cover"
    When I save the covenant result
    Then the covenant "Debt cover" is "Pass", with "0.37x of room left"
    And the results of "Debt cover" name the KPI report for "31/03/2027"

  # H51: an older figure would pass a test it says nothing about
  Scenario: H51 A KPI of another date is named but not filled in
    Given Nila has its sample loan
    And the loan of "Nila Foods" has the covenant "Debt cover" of at least 1.25 from "2027-03-31", filled in from the KPI "DSCR"
    And "Nila Foods" has an approved KPI report for "2026-12-31" with "DSCR" of 1.62
    When I open the result popup of the covenant "Debt cover"
    Then the figure is empty, and the popup says "The latest is for 31/12/2026, so it isn’t filled in"

  # H51: the figure is for people who may see KPIs
  Scenario: H51 Someone who can't see KPIs isn't shown one
    Given Nila has its sample loan
    And the loan of "Nila Foods" has the covenant "Debt cover" of at least 1.25 from "2027-03-31", filled in from the KPI "DSCR"
    And "Nila Foods" has an approved KPI report for "2027-03-31" with "DSCR" of 1.62
    And Meera can't see KPIs
    When I open the result popup of the covenant "Debt cover"
    Then the figure is empty, and the popup says nothing about a KPI

  # H52. Accepted nine days early: the next date still counts from the date promised
  Scenario: H52 A promised document counts once a person accepts it
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the "document" promise "Audited accounts", due "yearly" from "2027-06-29"
    And the loan of "Kaveri Logistics" has the file "Audited accounts 2026-27"
    And today is "2027-06-20"
    When I answer "Accepted" for the covenant "Audited accounts" with the file "Audited accounts 2026-27"
    Then the covenant "Audited accounts" is "Met"
    And its next step says "Next due 29/06/2028"

  # H53
  Scenario: H53 A promise is confirmed with its evidence
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the "confirmation" promise "No new borrowing", due "quarterly" from "2027-03-31"
    And the loan of "Kaveri Logistics" has the file "Debt statement March 2027"
    When I answer "Kept" for the covenant "No new borrowing" with the file "Debt statement March 2027"
    Then the covenant "No new borrowing" is "Kept"
    And the results of "No new borrowing" link the file "Debt statement March 2027"

  # E43. The limit of the test date decides
  Scenario: E43 A limit that steps down is used from its date
    Given today is "2028-06-30"
    And Kaveri has its sample loan
    When I add this covenant to the loan of "Kaveri Logistics":
      | Name            | Net debt   |
      | Must be         | At most    |
      | Limit           | 4.0        |
      | New limit       | 3.5        |
      | New limit from  | 01/04/2028 |
      | First test date | 31/03/2028 |
      | Days to fix     | 15         |
    And I record 3.7 for the covenant "Net debt"
    And I record 3.7 for the covenant "Net debt"
    Then the covenant "Net debt" is "Breach", with "0.2x over"
    And the results of "Net debt" are:
      | Test date  | Limit then   | Result |
      | 30/06/2028 | At most 3.5x | Breach |
      | 31/03/2028 | At most 4.0x | Pass   |

  # E44
  Scenario: E44 A waiver covers one result, not the next test
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31", with 15 days to fix a breach
    And 4.3 was recorded for the covenant "Net debt"
    And Rahul approved a waiver of "Net debt" to "2027-06-30"
    And today is "2027-06-30"
    When I record 4.2 for the covenant "Net debt"
    Then the covenant "Net debt" is "Breach", with "0.2x over"
    And the results of "Net debt" are:
      | Test date  | Figure | Result               |
      | 30/06/2027 | 4.2x   | Breach               |
      | 31/03/2027 | 4.3x   | Waived to 30/06/2027 |

  # E45, S17. The Watch suggestion and the waiver request had only the wrong figure to stand on
  Scenario: E45 A corrected result counts, and the old one stays
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31", with 15 days to fix a breach
    And 4.3 was recorded for the covenant "Net debt"
    And Meera asked for a waiver of "Net debt" to "2027-06-30"
    When I correct the result of "Net debt" to 3.9 without a reason
    Then the covenant result is refused with "Say in the note why the result is changing"
    When I correct the result of "Net debt" to 3.9 because "Audited figure"
    Then the covenant "Net debt" is "Pass", with "0.1x of room left"
    And the results of "Net debt" are:
      | Test date  | Figure | Result          |
      | 31/03/2027 | 3.9x   | Pass            |
      | 31/03/2027 | 4.3x   | Breach Replaced |
    And no Watch suggestion or waiver request is left on the loan of "Kaveri Logistics"

  # E46
  Scenario: E46 A figure exactly at the limit passes
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31"
    When I record 4.0 for the covenant "Net debt"
    Then the covenant "Net debt" is "Pass", with "Exactly at the limit"

  # E50. On the test date itself there is still time
  Scenario: E50 A test date that passes with no result is missing, not a pass
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-06-30"
    When today is "2027-06-30"
    And the morning loan job runs
    Then no result is recorded for "Net debt"
    When today is "2027-07-01"
    And the morning loan job runs
    And I open the covenants of the loan of "Kaveri Logistics"
    Then the covenant "Net debt" is "Result missing"
    And its next step says "Next test 30/09/2027"
    When I record 3.8 for the covenant "Net debt"
    Then the covenant "Net debt" is "Pass", with "0.2x of room left"

  # X34
  Scenario: X34 A figure that isn't available is never a pass
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31"
    When I say "Net debt" can't be tested, with the note ""
    Then the covenant result is refused with "Say in the note why it can't be tested"
    When I say "Net debt" can't be tested, with the note "Accounts not sent yet"
    Then the covenant "Net debt" is "Can't be tested"
    And its next step says "Accounts not sent yet"
    And the Overview lists "Net debt can't be tested" for "Kaveri Logistics"

  # S15 (credit brief, section 8): one early warning is watched, two running suggest Watch
  Scenario: S15 Two early warnings running suggest Watch
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2026-12-31", warning from 3.6
    When I record 3.7 for the covenant "Net debt"
    Then no Watch suggestion or waiver request is left on the loan of "Kaveri Logistics"
    When I record 3.8 for the covenant "Net debt"
    Then the covenant "Net debt" is "Early warning", with "0.2x of room left"
    And the Overview lists "CapHive suggests Watch" for "Kaveri Logistics"

  # S7. Old results keep the limit they were judged by
  Scenario: S7 After a result, a limit changes only from a later date
    Given Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31"
    And 3.8 was recorded for the covenant "Net debt"
    When I raise the first limit of "Net debt" to 5.0 by direct request
    Then the first limit of "Net debt" is still 4.0
    When I add a limit of 5.0 from "31/03/2027" to the covenant "Net debt"
    Then the covenant is refused with "Results up to 31/03/2027 are recorded, so a new limit must start after that"

  # Evidence is looked up among the loan's own files, whatever the form sends
  Scenario: A file of another loan can't be used as evidence
    Given Nila has its sample loan
    And the loan of "Nila Foods" has the file "Nila accounts"
    And Kaveri has its sample loan
    And the loan of "Kaveri Logistics" has the "document" promise "Audited accounts", due "yearly" from "2027-06-29"
    When I accept the file "Nila accounts" for "Audited accounts" by direct request
    Then no result is recorded for "Audited accounts"
