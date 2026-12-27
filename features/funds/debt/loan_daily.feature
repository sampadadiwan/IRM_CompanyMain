@funds @debt
Feature: Loans, every morning
  A job brings every loan up to date and sends staff one summary; approvers hear when terms are sent to them.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H20 — Happy path: goes overdue
  Scenario: H20 An unpaid loan is overdue the next morning
    Given today is "2027-02-14"
    And Kaveri has its sample loan
    When the morning loan job runs
    Then the loan of "Kaveri Logistics" is not overdue, with "₹24,00,000.00" next due on "14/02/2027"
    When today is "2027-02-15"
    And the morning loan job runs
    Then the loan of "Kaveri Logistics" is 1 day overdue for "₹24,00,000.00", with the next payment due on "14/05/2027"

  # E24 — Edge case: due today
  Scenario: E24 A payment due today is not overdue
    Given today is "2027-04-01"
    And Nila has its sample loan
    When the morning loan job runs
    Then the loan of "Nila Foods" is not overdue, with "₹35,00,000.00" next due on "01/04/2027"

  # E19 — Edge case: grace period. The days count from the due date; only the reminder waits
  Scenario: E19 Grace holds back the reminder, not the count
    Given today is "2027-03-13"
    And the loans person Meera is tagged FundOps
    And "Nila Foods" has a loan of 10000000 lent on "2026-12-10" at 12 with 5 days of grace
    And no emails have been sent yet
    When the morning loan job runs
    Then the loan of "Nila Foods" is 3 days overdue for "₹3,00,000.00", with the next payment due on "10/06/2027"
    And nobody was emailed about loans
    When today is "2027-03-16"
    And the morning loan job runs
    Then Meera got 1 loan email with the subject "Loans: 1 item needs attention, Mar 16, 2027"

  # H24 — Happy path: morning summary (6 items). E29 — Edge case: job repeated
  Scenario: H24 E29 Tagged staff get one summary, however often the job runs
    Given I am working on loans as Anita
    And I am working on loans as Leela
    And I am working on loans as Meera
    And the Alpha Credit Fund loans
    And the loans person Meera is tagged FundOps
    And the loans person Anita is tagged FundAccounting
    And the loans person Rahul is tagged NotFundOps
    And the loans person Leela is tagged FundOps
    And no emails have been sent yet
    When the morning loan job runs
    Then Meera got 1 loan email with the subject "Loans: 6 items need attention, Mar 31, 2027"
    And Anita got 1 loan email with the subject "Loans: 6 items need attention, Mar 31, 2027"
    And only 2 loan emails were sent
    And Meera's loan email lists 6 items, dated "Mar 31, 2027"
    When the morning loan job runs
    Then only 2 loan emails were sent
    And the loans' positions are the same as after the first run
    When I follow the "Orion Textiles: 18% term loan" link in Meera's loan email
    Then I am on the loan of "Orion Textiles"

  # E30 — Edge case: nothing to report
  Scenario: E30 No email on a quiet morning
    Given today is "2027-02-01"
    And Nila has its sample loan
    And the loans person Meera is tagged FundOps
    And no emails have been sent yet
    When the morning loan job runs
    Then nobody was emailed about loans

  # LLD › Background jobs: one bad loan doesn't stop the rest
  Scenario: A loan that can't be worked out doesn't stop the others
    Given today is "2027-02-14"
    And Orion has its sample loan
    And Kaveri has its sample loan
    And the loan of "Orion Textiles" can't be worked out
    When today is "2027-02-15"
    And the morning loan job runs
    Then the loan of "Kaveri Logistics" is 1 day overdue for "₹24,00,000.00", with the next payment due on "14/05/2027"
    And the run names the loan of "Orion Textiles" as failed, and it is reported

  # H5, E8 — an estimate ends when its period begins, and a rate recorded later is picked up
  Scenario: H5 E8 Floating payments are brought up to date
    Given today is "2027-03-20"
    And SOFR is 4.3% on "2026-12-30"
    And "Harbor Foods" has the approved loan "Floating loan" of 10000000 from "2027-01-01" to "2030-01-01" on SOFR plus 5.5
    And 10000000 was lent on "2027-01-01"
    When today is "2027-04-02"
    And the morning loan job runs
    And I open the loan
    Then the payment due "01/07/2027" is "Waiting for rate" for "–"
    Given SOFR is 4.0% on "2027-03-30"
    When the morning loan job runs
    And I open the loan
    Then the payment due "01/07/2027" is "Not due yet" for "₹2,40,138.89"
    When the morning loan job runs again
    Then no payment is written again

  # E8 — the rate arrives after the loan has left that benchmark
  Scenario: E8 A payment from before a change of terms still gets its rate
    Given today is "2027-03-20"
    And SOFR is 4.3% on "2026-12-30"
    And "Harbor Foods" has the approved loan "Floating loan" of 10000000 from "2027-01-01" to "2030-01-01" on SOFR plus 5.5
    And 10000000 was lent on "2027-01-01"
    And the loan moves to a fixed 9% from "2027-07-01"
    When today is "2027-04-02"
    And the morning loan job runs
    And I open the loan
    Then the payment due "01/07/2027" is "Waiting for rate" for "–"
    And the payment due "01/10/2027" is "Not due yet" for "₹2,25,000.00"
    When I record SOFR at 4.00 for "30/03/2027"
    And I open the loan
    Then the payment due "01/07/2027" is "Not due yet" for "₹2,40,138.89"
    And the payment due "01/10/2027" is "Not due yet" for "₹2,25,000.00"

  # H6, H16 — everyone who may approve is told, the preparer included; the decision comes back in the app
  Scenario: H6 H16 Approvers are emailed, and the preparer hears the decision
    Given I am working on loans as Anita
    And I am working on loans as Meera
    And "Vela Solar" has the approved loan "Old loan" of 10000000 from "2027-01-01" to "2030-01-01" at 12
    And no emails have been sent yet
    When I send new terms of that loan for approval, at 14 from "01/04/2027"
    Then Meera got 1 loan email with the subject "Loan terms are waiting for approval: Alpha Credit Fund I"
    And Rahul got 1 loan email with the subject "Loan terms are waiting for approval: Alpha Credit Fund I"
    And only 2 loan emails were sent
    And Rahul's loan email says "Change applies from: Apr 01, 2027"
    When Rahul rejects the terms because "Rate should be 13%"
    Then Meera is told in the app "Terms of Vela Solar: Old loan were sent back by Rahul Rao: Rate should be 13%"
    And only 2 loan emails were sent

  Scenario: H6 The preparer hears that the terms were approved
    Given "Vela Solar" has the submitted loan "15% NCD" of 10000000 from "2027-04-15" to "2030-04-15" at 15
    And no emails have been sent yet
    When Rahul approves the terms
    Then Meera is told in the app "Terms of Vela Solar: 15% NCD were approved by Rahul Rao"
    And nobody was emailed about loans
