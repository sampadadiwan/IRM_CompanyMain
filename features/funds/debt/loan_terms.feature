@funds @debt
Feature: Loan terms and approval
  A closed-ended debt fund records what it lent and on what terms. Terms take effect once someone with the Approver role approves them.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H1
  Scenario: H1 Loans appears under Portfolio once it is switched on
    When I open the fund's Portfolio menu
    Then the Portfolio menu lists "Investments, Loans"
    When I choose Loans from the Portfolio menu
    Then I see "No loans yet."

  # H2, H6: the whole journey, from Add loan to approved
  Scenario: H2 H6 A fixed-rate loan is prepared by Meera and approved by Rahul
    When I add the loan "14% NCD" to "Nila Foods" with these terms:
      | Loan amount | 100000000  |
      | Starts      | 01/04/2026 |
      | Matures     | 01/04/2029 |
      | Rate        | 14         |
    Then the plain words say "In total the fund receives ₹14,20,00,000.00"
    When I go to the next step
    Then the schedule has 12 payments
    And the schedule shows:
      | #  | Due on     | Interest      | Principal       | Total           |
      | 1  | 01/07/2026 | ₹35,00,000.00 | –               | ₹35,00,000.00   |
      | 12 | 01/04/2029 | ₹35,00,000.00 | ₹10,00,00,000.00 | ₹10,35,00,000.00 |
    When I send the terms for approval
    Then I see "Version 1 of the terms is waiting for approval."
    When Rahul approves the terms
    Then the loan is "Ready to lend"
    And the terms show version 1 "Active", approved by "Rahul Rao"
    And version 1 can no longer be edited

  # H7
  Scenario: H7 Rejected terms come back to Meera with the reason
    Given "Vela Solar" has the submitted loan "15% NCD" of 80000000 from "2027-04-15" to "2030-04-15" at 15
    When Rahul rejects the terms because "Maturity should be 2030"
    And I am working on loans as Meera
    And I open the loan
    Then the loan is "Draft"
    And I see "Sent back: Maturity should be 2030"

  # H9, H11
  Scenario: H9 H11 A rate change moves later payments and keeps the original beside them
    Given "Nila Foods" has the approved loan "14% NCD" of 100000000 from "2026-04-01" to "2029-04-01" at 14
    And 100000000 was lent on "2026-04-01"
    When I change the rate to 15 from "01/07/2027" and Rahul approves it
    Then the payments show:
      | Due on     | Original      | Latest        |
      | 01/07/2027 | ₹35,00,000.00 | ₹35,00,000.00 |
      | 01/10/2027 | ₹35,00,000.00 | ₹37,50,000.00 |

  # E5, X3
  Scenario: E5 X3 A half-filled draft is kept, and wrong terms are named
    When I start the loan "15% NCD" to "Vela Solar"
    And I save the loan draft
    Then I see "Draft saved."
    And the loan is "Draft"
    When I continue with the terms and enter:
      | Loan amount | 80000000   |
      | Starts      | 01/04/2026 |
      | Matures     | 01/04/2025 |
      | Rate        | 140        |
    And I press Next
    Then the terms are refused with "Maturity must be after the issue date"
    And the terms are refused with "Rate must be between 0 and 100%"

  # X4
  Scenario: X4 Anita has no Approver role, so she can't approve the terms, even directly
    Given "Vela Solar" has the submitted loan "15% NCD" of 80000000 from "2027-04-15" to "2030-04-15" at 15
    And I am working on loans as Anita
    When I open the loan
    Then I am not offered Approve
    When I send the approval directly
    Then the loan is still waiting for approval

  # H16
  Scenario: H16 Meera has the Approver role, so she can approve the terms she prepared
    Given "Vela Solar" has the submitted loan "15% NCD" of 80000000 from "2027-04-15" to "2030-04-15" at 15
    When I open the loan
    And I approve the terms myself
    Then the loan is "Ready to lend"
    And the terms show version 1 "Active", approved by "Meera Iyer"

  # H17: the currency is chosen when the loan is added
  Scenario: H17 A dollar loan can be added to a rupee fund
    Given one dollar is 83.0 rupees on "2027-04-01"
    When I start the "USD" loan "SOFR note" to "Harbor Freight"
    Then the loan is kept in "USD"

  # X12, and an instrument already in another currency
  Scenario: X12 A loan needs a holding of its own, in the instrument's currency
    Given "Nila Foods" has the dollar instrument "USD note"
    And the fund already holds "NCD Series A" of "Nila Foods"
    When I start the loan "USD note" to "Nila Foods"
    Then I see "USD note already exists in USD. Choose that currency, or another name"
    When I start the loan "NCD Series A" to "Nila Foods"
    Then I see "The fund already holds NCD Series A as an investment"
    And I can open the holding from there

  # E13
  Scenario: E13 Switching loans off hides them and switching on brings them back
    Given "Nila Foods" has the approved loan "14% NCD" of 100000000 from "2026-04-01" to "2029-04-01" at 14
    When I switch loans "off" on the fund form
    Then the fund page has no Loans
    When I switch loans "on" on the fund form
    And I open the Loans tab
    Then the Loan book lists "Nila Foods, 14% NCD"

  # E14
  Scenario: E14 A fund without the switch is unchanged
    Given Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Nila Foods"
    When I open Alpha Growth Fund
    Then the fund page has no Loans
    And its Portfolio tab shows the holding of "Nila Foods"

  # X7
  Scenario: X7 Loans can't be switched on for an open-ended fund
    Given the fund is open-ended and loans are off
    When I submit loans as on directly
    Then I see "Loans are for closed-ended funds"
    And loans are off for the fund

  # H14, H15
  Scenario: H14 H15 Tasks, notes, meetings and documents are kept on the loan
    Given "Kaveri Logistics" has the approved loan "16% loan" of 60000000 from "2026-05-14" to "2029-05-14" at 16
    When I add the task "Call the CFO" on the loan
    Then my tasks show "Call the CFO" for the loan
    When I add the note "CFO expects to pay in April" on the loan
    Then the loan's notes show "CFO expects to pay in April"
    When I add the event "Covenant review" on the loan
    Then the firm's calendar has "Covenant review" for the loan
    When I upload the loan agreement on the loan
    Then the agreement is in the loan's own folder

  # E17
  Scenario: E17 Raising the loan amount leaves more to lend
    Given "Nila Foods" has the approved loan "14% NCD" of 10000000 from "2026-04-01" to "2029-04-01" at 14
    When I record a draw of 10000000 on "01/04/2026"
    And I change the loan amount to 12000000 from "01/07/2026"
    And I send the terms for approval
    And Rahul approves the terms
    Then the loan shows Outstanding "₹1,00,00,000.00" and Left to lend "₹20,00,000.00"

  # X18
  Scenario: X18 The first lending date can't move once terms are approved
    Given "Nila Foods" has the approved loan "14% NCD" of 10000000 from "2026-04-01" to "2029-04-01" at 14
    When I try to move the first lending date to "01/07/2026"
    Then I see "The first lending date can't change once terms are approved"

  # X19
  Scenario: X19 A loan can't reuse what another fund holds
    Given Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Nila Foods"
    When I start a loan with the same borrower and name as Alpha Growth Fund's holding
    Then I see "Give this loan a different name"
    And Alpha Growth Fund's holding is still worth 10000000
