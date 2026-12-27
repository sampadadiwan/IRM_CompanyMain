@funds @debt
Feature: Loan draws
  Money is lent against approved terms, and each draw is a purchase in the fund's holding.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H8, E4, E12
  Scenario: H8 E4 E12 Draws are recorded once, until nothing is left to lend
    Given today is "2027-04-20"
    And "Vela Solar" has the approved loan "15% NCD" of 80000000 from "2027-04-15" to "2030-04-15" at 15
    When I record a draw of 50000000 on "15/04/2027"
    Then the loan is "Active"
    And the loan shows Outstanding "₹5,00,00,000.00" and Left to lend "₹3,00,00,000.00"
    And the holding has 1 purchase, for 50000000
    When I save the same draw of 30000000 twice
    Then the holding has 2 purchases, for 80000000
    And the loan shows Outstanding "₹8,00,00,000.00" and Left to lend "₹0.00"
    And Record draw is no longer offered
    And the holding page opens the loan

  # E11
  Scenario: E11 A second draw part-way through a quarter earns only for its own days
    Given "Nila Foods" has the approved loan "12% loan" of 80000000 from "2027-01-01" to "2030-01-01" at 12
    And 50000000 was lent on "2027-01-01"
    When I record a draw of 30000000 on "15/02/2027"
    Then the payment due "01/04/2027" is "Not due yet" for "₹19,50,000.00"

  # E1, E2, E3
  Scenario: E1 Lending more doesn't undo a lower valuation
    Given "Nila Foods" has the approved loan "12% loan" of 80000000 from "2027-01-01" to "2030-01-01" at 12
    And 50000000 was lent on "2027-01-01"
    And the loan was valued at 90% of its face value on "2027-02-28"
    When I record a draw of 30000000 on "15/03/2027"
    Then the loan's value is "₹7,20,00,000.00"

  Scenario: E2 E3 An odd amount stays exact, and two equal draws on one day are both kept
    Given "Nila Foods" has the approved loan "12% loan" of 80000000 from "2027-01-01" to "2030-01-01" at 12
    When I record a draw of 12345678 on "31/03/2027"
    Then the holding has 1 purchase, for 12345678
    When I record a draw of 10000000 on "31/03/2027"
    And I record a draw of 10000000 on "31/03/2027"
    Then the holding has 3 purchases, for 32345678

  # X5, X6, X8, X9, X10
  Scenario Outline: <id> A draw is refused when <reason>
    Given today is "<today>"
    And "Vela Solar" has the approved loan "15% NCD" of 80000000 from "2027-04-15" to "2029-04-01" at 15
    When I try to record a draw of <amount> on "<date>"
    Then the draw is refused with "<message>"
    And nothing was lent

    Examples:
      | id  | reason             | today      | amount   | date       | message                                |
      | X5  | too much           | 2027-04-20 | 90000000 | 16/04/2027 | Only ₹8,00,00,000.00 is left to draw    |
      | X6  | the loan has ended | 2029-04-10 | 10000000 | 02/04/2029 | The loan ends on 01/04/2029            |
      | X9  | too early          | 2027-04-20 | 10000000 | 14/04/2027 | The loan starts on 15/04/2027          |
      | X10 | in the future      | 2027-04-20 | 10000000 | 21/04/2027 | The date can't be in the future        |

  Scenario: X8 Nothing can be lent before the terms are approved
    Given "Vela Solar" has the submitted loan "15% NCD" of 80000000 from "2027-04-15" to "2030-04-15" at 15
    When I send a draw of 50000000 directly
    Then I see "Approve the terms before lending"
    And nothing was lent

  Scenario: X13 A loan on a payment list is lent whole
    Given "Vela Solar" has an approved payment list for 80000000 from "2026-04-15" with 9 payments
    When I try to record a draw of 50000000 on "15/04/2026"
    Then the draw is refused with "This loan uses a payment list, so record the full ₹8,00,00,000.00"

  # H17: the loan stays in dollars; the holding and the Loan book total are in the fund's rupees
  Scenario: H17 A dollar loan in a rupee fund
    Given today is "2027-04-01"
    And one dollar is 83.0 rupees on "2027-04-01"
    And "Nila Foods" has the approved loan "12% loan" of 80000000 from "2027-04-01" to "2030-04-01" at 12
    When I record a draw of 80000000 on "01/04/2027"
    Given "Harbor Freight" has the approved dollar loan "9% note" of 1000000 from "2027-04-01" to "2029-04-01" at 9
    When I record a draw of 1000000 on "01/04/2027"
    Then the loan shows Outstanding "$1,000,000.00" and Left to lend "$0.00"
    And the holding has 1 purchase, for 83000000
    When I open the Loans tab
    Then the Loan book total outstanding is "₹16,30,00,000.00"

  # X11
  Scenario: X11 A dollar draw needs an exchange rate the fund accepts
    Given today is "2027-04-01"
    And "Harbor Freight" has the approved dollar loan "9% note" of 1000000 from "2027-04-01" to "2029-04-01" at 9
    When I try to record a draw of 1000000 on "01/04/2027"
    Then I see "No USD→INR rate on or before 01/04/2027"
    And no money is recorded as lent

  # X20: changing the purchase alone would leave the loan and the holding disagreeing
  Scenario: X20 A purchase made by a loan draw is view-only on the investment screens
    Given "Nila Foods" has the approved loan "14% NCD 2029" of 80000000 from "2026-04-01" to "2029-04-01" at 14
    When I record a draw of 80000000 on "01/04/2026"
    And I open the purchase the draw made
    Then I see "This purchase was created by a loan draw, so it can't be edited or deleted here"
    And the purchase offers no Edit, Delete or Conversion, and links to the loan
    When I try to edit and delete the purchase by direct request
    Then the holding has 1 purchase, for 80000000
    When I open the loan's holding
    Then I see "This holding belongs to a loan, so it can't be deleted here"
    When I try to delete the holding by direct request
    Then the holding has 1 purchase, for 80000000

  # X20: any other investment keeps the rules it had
  Scenario: X20 An ordinary purchase can still be edited and deleted
    Given Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Nila Foods"
    When I open Alpha Growth Fund's purchase
    Then the purchase offers Edit and Delete, with no loan note

  # H32: the loan, the holding and the unpaid payments change together
  Scenario: H32 A draw typed wrongly is corrected from the loan page
    Given "Nila Foods" has the approved loan "14% NCD 2029" of 80000000 from "2027-01-01" to "2030-01-01" at 14
    When I record a draw of 80000000 on "01/01/2027"
    And I correct the draw to 70000000 on "01/01/2027", because "Wrong amount typed"
    Then I see "Draw corrected."
    And the loan shows Outstanding "₹7,00,00,000.00" and Left to lend "₹1,00,00,000.00"
    And the holding has 1 purchase, for 70000000
    And the loan's value is "₹7,00,00,000.00"
    And the payment due "01/04/2027" is "Not due yet" for "₹24,50,000.00"
    And the loan's History shows "Wrong amount typed"

  # H33
  Scenario: H33 A draw that never happened is removed
    Given "Nila Foods" has the approved loan "14% NCD 2029" of 80000000 from "2027-01-01" to "2030-01-01" at 14
    When I record a draw of 80000000 on "01/01/2027"
    And I remove the draw, because "Sent to another borrower"
    Then I see "Draw removed."
    And the loan is "Ready to lend"
    And the loan shows Outstanding "₹0.00" and Left to lend "₹8,00,00,000.00"
    And the fund holds nothing of this loan
    And the loan's History shows "Sent to another borrower"
    When I record a draw of 80000000 on "15/01/2027"
    Then the holding has 1 purchase, for 80000000

  # X26: the repayment was split using the old figures
  Scenario: X26 A draw can't be corrected once a later repayment is recorded
    Given "Nila Foods" has the approved loan "14% NCD 2029" of 80000000 from "2026-10-01" to "2029-10-01" at 14
    And 80000000 was lent on "2026-10-01"
    And the first 1 payments are paid
    When I correct the draw to 70000000 on "01/10/2026", because "Wrong amount typed"
    Then I see "A repayment was recorded on 01/01/2027, after this draw. Reverse it first"
    And the holding has 1 purchase, for 80000000

  # H34
  Scenario: H34 Change terms says what it does before it starts
    Given "Nila Foods" has the approved loan "14% NCD 2029" of 80000000 from "2027-01-01" to "2030-01-01" at 14
    When I choose Change terms
    Then the popup says what changes, what stays, and what to use instead
    And nothing has changed on the loan yet
