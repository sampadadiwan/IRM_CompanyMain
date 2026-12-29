@funds @debt
Feature: Loan collections
  Money received is matched to what each borrower owed. Interest is the fund's income, principal reduces the loan and the holding.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H18 — Happy path: tax the borrower withheld counts as paid
  Scenario: H18 Paid net of TDS
    Given today is "2027-04-01"
    And Nila has its sample loan
    When I open Record receipt for Nila Foods
    Then the receipt form is filled with 3500000
    When I enter cash 3150000 and TDS 350000
    Then the receipt preview says "₹35,00,000.00 is added to the fund’s income. This counts the ₹3,50,000.00 of tax withheld."
    When I save the receipt
    Then the payment due "01/04/2027" is "on time" for "₹35,00,000.00"
    And the receipts list shows TDS "₹3,50,000.00"
    And the loan made income of 3500000 tagged Actual

  # H19 — Happy path: paid in full, late
  Scenario: H19 Paid late in full
    Given Kaveri has its sample loan
    When I record a receipt of 2400000 for Kaveri Logistics
    Then the payment due "14/02/2027" is "45 days late" for "₹24,00,000.00"
    And nothing is overdue on the loan

  # H21 — Happy path: the oldest payment first, and the split shown before saving
  Scenario: H21 One receipt, three dues
    Given Orion has its sample loan
    When I open Record receipt for Orion Textiles
    Then the receipt form is filled with 5400000
    When I enter cash 4000000 and TDS 0
    Then the receipt preview says "₹14,00,000.00 stays overdue, from 12/03/2027"
    When I save the receipt
    Then the first 2 payments are still "Paid"
    And the loan says "₹14,00,000.00 has been overdue for 19 days"

  # H22 — Happy path: the last principal closes the loan and empties the holding
  Scenario: H22 Loan repaid
    Given "Tara Pharma" has the approved loan "12% NCD" of 50000000 from "2026-03-31" to "2027-03-31" at 12
    And 50000000 was lent on "2026-03-31"
    And the first 3 payments are paid
    When I record a receipt of 1500000 for Tara Pharma
    Then the holding has units for 50000000
    When I open Record receipt for Tara Pharma
    Then the receipt form is filled with 50000000
    And the receipt preview says "The loan is repaid and closes."
    When I save the receipt
    Then the loan is "Closed"
    And the holding has units for 0
    And Record receipt is no longer offered

  # H23 — Happy path: a reversal undoes the income and the due, and keeps both rows
  Scenario: H23 Reversal
    Given today is "2027-04-01"
    And Nila has its sample loan
    When I record a receipt of 3500000 for Nila Foods
    Then the loan made income of 3500000 tagged Actual
    Given today is "2027-04-05"
    When I reverse the last receipt, because "Wrong loan"
    Then the loan says "₹35,00,000.00 has been overdue for 4 days"
    And the loan made no income
    And the receipts list shows it as reversed, "Wrong loan"
    And the loan's History shows "Wrong loan"

  # H23 — the units a sale took off come back, and a closed loan opens again
  Scenario: H23 Reversing a repayment gives the holding its units back
    Given "Tara Pharma" has the approved loan "12% NCD" of 50000000 from "2026-03-31" to "2027-03-31" at 12
    And 50000000 was lent on "2026-03-31"
    And the first 3 payments are paid
    When I record a receipt of 51500000 for Tara Pharma
    Then the loan is "Closed"
    When I reverse the last receipt, because "Bounced cheque"
    Then the loan is "Active"
    And the holding has units for 50000000
    And the holding has no realised gain

  # H25 — Happy path: a dollar receipt becomes rupee income at that day's rate
  Scenario: H25 Dollar receipt
    Given today is "2027-07-01"
    And one dollar is 83.0 rupees on "2027-04-01"
    And one dollar is 84.0 rupees on "2027-07-01"
    And "Harbor Freight" has the approved dollar loan "10% note" of 1000000 from "2027-04-01" to "2029-04-01" at 10
    And 1000000 was lent on "2027-04-01"
    When I open Record receipt for Harbor Freight
    Then the receipt preview says "$25,000.00 is added to the fund’s income as ₹21,00,000.00, at 84.00"
    When I save the receipt
    Then the payment due "01/07/2027" is "on time" for "$25,000.00"
    And the loan made income of 2100000 tagged Actual
    And the receipts list shows income "at 84.00"

  # H22, H25 — principal repaid in dollars: the holding's gain is the change in the rate
  Scenario: H25 Dollar principal repaid early
    Given today is "2027-07-01"
    And one dollar is 83.0 rupees on "2027-04-01"
    And one dollar is 84.0 rupees on "2027-07-01"
    And "Harbor Freight" has the approved dollar loan "10% note" of 1000000 from "2027-04-01" to "2029-04-01" at 10
    And 1000000 was lent on "2027-04-01"
    When I open Record receipt for Harbor Freight
    And I enter cash 525000 and TDS 0
    And I choose "Early repayment" for the extra
    Then the receipt preview says "The holding may show a gain or loss on it, from the change in the exchange rate"
    When I save the receipt
    Then the holding has units for 500000
    And the holding has a realised gain of 500000
    When I reverse the last receipt, because "Recorded twice"
    Then the holding has units for 1000000
    And the holding has no realised gain

  # H26, H28 — Happy path: penal interest is suggested with its working, and can be waived
  Scenario: H26 H28 Penal interest is charged, then cancelled
    Given Kaveri has its sample loan
    When I open Add a charge
    Then the suggested charge is "₹5,917.81", worked out as "₹24,00,000.00 × 2% × 45 days ÷ 365"
    When I add the charge, because "Late payment of the 14/02/2027 interest"
    Then the payment due "31/03/2027" is "Penal interest" for "₹5,917.81"
    When I cancel the charge, because "Waived as goodwill"
    Then the payments have no charge
    And the loan's History shows "Waived as goodwill"

  # H27 — Happy path: a revenue share is one more payment, and income only when it is received
  Scenario: H27 Revenue share
    Given Nila has its sample loan
    When I open Add a charge
    And I add a "Revenue share" charge of 3000000 due "30/06/2027", because "1% of revenue above ₹100 crore"
    Then the payment due "30/06/2027" is "Revenue share" for "₹30,00,000.00"
    And the payment due "01/07/2027" is "Not due yet" for "₹35,00,000.00"
    And the loan made no income
    Given today is "2027-06-30"
    When I record a receipt of 3000000 against the payment due "30/06/2027"
    Then the loan made income of 3000000 tagged Actual

  # H29 — Happy path: a file of receipts is checked, then saved together
  Scenario: H29 Upload receipts
    Given Kaveri has its sample loan
    And Orion has its sample loan
    When I upload these receipts:
      | Borrower         | Loan          | Received on | Cash    | Tax withheld | Bank reference | Excess |
      | Kaveri Logistics |               | 31/03/2027  | 2160000 | 240000       | HDFC-1         |        |
      | Orion Textiles   | 18% term loan | 30/03/2027  | 1800000 |              | HDFC-2         |        |
      | Orion Textiles   | 18% term loan | 31/03/2027  | 1800000 |              | HDFC-3         |        |
    Then the upload shows row 2 paying "₹24,00,000.00 of the payment due 14/02/2027"
    And the upload shows row 3 paying "₹18,00,000.00 of the payment due 12/09/2026"
    And the upload shows row 4 paying "₹18,00,000.00 of the payment due 12/12/2026"
    And 0 receipts are recorded
    When I save the uploaded receipts
    Then 3 receipts are recorded
    And "Kaveri Logistics" has nothing overdue
    And "Orion Textiles" has 1800000 overdue

  # E20 — Edge case: the days already charged aren't charged again
  Scenario: E20 Second penal charge
    Given Kaveri has its sample loan
    When I open Add a charge
    And I add the charge, because "Late payment of the 14/02/2027 interest"
    Given today is "2027-04-15"
    When I open Add a charge
    Then the suggested charge is "₹1,972.60", worked out as "₹24,00,000.00 × 2% × 15 days ÷ 365"

  # E21 — Edge case: new terms rebuild the scheduled payments only
  Scenario: E21 Charge survives new terms
    Given Nila has its sample loan
    When I open Add a charge
    And I add a "Other fee" charge of 100000 due "15/04/2027", because "Valuer's fee"
    And I change the rate to 15 from "01/04/2027" and Rahul approves it
    Then the payment due "15/04/2027" is "Other fee" for "₹1,00,000.00"
    And the payment due "01/07/2027" is "Not due yet" for "₹37,50,000.00"

  # E22 — Edge case: what is left stays late from its own date
  Scenario: E22 Part payment
    Given Kaveri has its sample loan
    When I record a receipt of 1500000 for Kaveri Logistics
    Then the loan says "₹9,00,000.00 has been overdue for 45 days"
    And the payment due "14/02/2027" is "part paid" for "₹24,00,000.00"

  # E23 — Edge case: paying a newer payment doesn't hide the older one
  Scenario: E23 Newest paid first
    Given Orion has its sample loan
    When I record a receipt of 1800000 against the payment due "12/03/2027"
    Then the loan says "₹36,00,000.00 has been overdue for 200 days"

  # E25 — Edge case: the extra waits on account, and is used later
  Scenario: E25 Excess kept
    Given Nila has its sample loan
    When I open Record receipt for Nila Foods
    And I enter cash 3700000 and TDS 0
    And I choose "Keep on account" for the extra
    And I save the receipt
    Then the loan offers "₹2,00,000.00" on account for the next payment
    And the loan made income of 3500000 tagged Actual
    Given today is "2027-07-01"
    When I use the money on account
    Then the payment due "01/07/2027" is "Part paid" for "₹2,00,000.00"
    And the loan made income of 3700000 tagged Actual
    And nothing is left on account
    When I try to reverse the receipt of "31/03/2027"
    Then the reversal is refused with "Money this receipt put on account has been used since"

  # E26 — Edge case: early repayment makes the loan, and later interest, smaller
  Scenario: E26 Early repayment
    Given Nila has its sample loan
    When I open Record receipt for Nila Foods
    And I enter cash 13500000 and TDS 0
    And I choose "Early repayment" for the extra
    Then the receipt preview says "Later payments are worked out again on the smaller loan"
    When I save the receipt
    Then the loan shows Outstanding "₹9,00,00,000.00" and Left to lend "₹0.00"
    And the payment due "01/07/2027" is "Not due yet" for "₹31,50,000.00"
    And the holding has units for 90000000
    When I reverse the last receipt, because "Typed on the wrong loan"
    Then the loan shows Outstanding "₹10,00,00,000.00" and Left to lend "₹0.00"
    And the payment due "01/07/2027" is "Not due yet" for "₹35,00,000.00"

  # E26 — a payment list can't be worked out again
  Scenario: E26 Early repayment is refused for a payment list
    Given "Vela Solar" has an approved payment list for 80000000 from "2026-09-30" with 9 payments
    And 80000000 was lent on "2026-09-30"
    When I open Record receipt for Vela Solar
    And I enter cash 5000000 and TDS 0
    And I choose "Early repayment" for the extra
    Then the receipt is refused with "This loan uses a payment list"

  # E27 — Edge case: early, never a minus
  Scenario: E27 Paid before the date
    Given today is "2027-03-30"
    And Nila has its sample loan
    When I record a receipt of 3500000 for Nila Foods
    Then the payment due "01/04/2027" is "2 days early" for "₹35,00,000.00"

  # E28 — Edge case: the same form sent twice is one receipt
  Scenario: E28 Double click
    Given Kaveri has its sample loan
    When I send the same receipt of 2400000 twice
    Then 1 receipt is recorded
    And the loan made income of 2400000 tagged Actual

  # H39 — each payment shows its receipts beneath
  Scenario: H39 The loan page says what is late, and which receipts paid each payment
    Given Kaveri has its sample loan
    When I open the loan
    Then the loan says "₹24,00,000.00 has been overdue for 45 days"
    And I am offered Record receipt
    When I record a receipt of 1500000 for Kaveri Logistics
    And I record a receipt of 900000 for Kaveri Logistics
    Then the payment due "14/02/2027" is "Paid" for "₹15,00,000.00 on 31/03/2027"
    And the payment due "14/02/2027" is "Paid" for "₹9,00,000.00 on 31/03/2027"

  # X21 — Error case: a reference already recorded is named with its row
  Scenario: X21 Receipt already recorded
    Given Nila has its sample loan
    When I open Record receipt for Nila Foods
    And I enter the bank reference "HDFC-1182"
    And I save the receipt
    And I upload these receipts:
      | Borrower    | Loan         | Received on | Cash    | Tax withheld | Bank reference | Excess |
      | Nila Foods  | 14% NCD 2029 | 31/03/2027  | 3500000 |              | HDFC-1182      |        |
    Then the receipts file is refused with "Row 2: HDFC-1182 is already recorded for Nila Foods"
    And 4 receipts are recorded

  # X22, X25 — Error cases: nothing is saved
  Scenario Outline: <id> A receipt is refused when <reason>
    Given Kaveri has its sample loan
    When I try to record a receipt of <amount> on "<date>"
    Then the receipt is refused with "<message>"
    And 0 receipts are recorded

    Examples:
      | id  | reason                         | amount  | date       | message                              |
      | X22 | the date is in the future      | 2400000 | 01/04/2027 | Receipt date can't be in the future  |
      | X25 | cash and TDS are both zero     | 0       | 31/03/2027 | Enter the amount received            |
      | G9  | nothing had been lent by then  | 2400000 | 13/11/2026 | The loan was first lent on 14/11/2026 |

  # X23 — Error case: a charge needs a reason
  Scenario: X23 Charge without a reason
    Given Kaveri has its sample loan
    When I open Add a charge
    And I press Add charge
    Then the charge is refused with "Say why this is owed"
    And the payments have no charge

  # X24 — Error case: a charge money was received against stays
  Scenario: X24 Cancel a part-paid charge
    Given Kaveri has its sample loan
    When I open Add a charge
    And I add the charge, because "Late payment of the 14/02/2027 interest"
    And I open a second tab on the loan
    And 2000 of the charge is received meanwhile
    And I cancel the charge there, because "Waived as goodwill"
    Then the cancellation is refused with "Money has been received against this. Reverse the receipt first"

  # X17 — read-only staff can see the loan, and can't change it by any route
  Scenario: Read-only staff can't record, charge or upload
    Given Kaveri has its sample loan
    And I am working on loans as Dev
    When I open the loan
    Then Record receipt is no longer offered
    When I send a receipt and a charge by direct request
    Then 0 receipts are recorded
    And the payments have no charge

  # E26 — nothing is left to charge interest on, so no later rate is asked for
  Scenario: E26 A floating loan repaid early asks for no more rates
    Given SOFR is 4.3% on "2026-12-30"
    And "Harbor Foods" has the approved loan "Floating loan" of 10000000 from "2026-12-31" to "2029-12-31" on SOFR plus 5.5
    And 10000000 was lent on "2026-12-31"
    When I open Record receipt for Harbor Foods
    And I enter cash 10245000 and TDS 0
    And I choose "Early repayment" for the extra
    And I save the receipt
    Then the loan is "Closed"
    When today is "2027-07-05"
    And the morning loan job runs
    And I open the loans Overview
    Then "Harbor Foods" no longer needs attention

  # X20: what a receipt made is view-only too, and each screen says why and what to do instead
  Scenario: X20 Income and a sale made by a loan receipt are view-only on the investment screens
    Given "Tara Pharma" has the approved loan "12% NCD" of 50000000 from "2026-03-31" to "2027-03-31" at 12
    And 50000000 was lent on "2026-03-31"
    And the first 3 payments are paid
    When I open Record receipt for Tara Pharma
    And I save the receipt
    And I open the income the receipt made
    Then I see "This income was created by a loan receipt, so it can't be edited or deleted here"
    And the income offers no Edit or Delete, and links to the loan
    When I try to edit and delete the income by direct request
    Then the loan made income of 1500000 tagged Actual
    When I open the income list of the loan's holding
    Then the list shows a lock that explains it, and no Edit
    When I open the sale the receipt made
    Then I see "This sale was created by a loan receipt, so it can't be edited or deleted here"
    And the sale offers no Edit or Delete, and links to the loan
    When I try to delete the sale by direct request
    Then the holding has units for 0

  # X20: a sale typed or imported against a loan's holding is refused, with the way to do it
  Scenario: X20 A sale can't be recorded by hand against a loan's holding
    Given Nila has its sample loan
    When I start a sale of the loan's holding on the investment form
    Then I see "Only what-if (proforma) entries can be saved here"
    When I press Save on the investment form
    Then I see "This investment is a loan, so a sale can't be recorded here"
    And the holding has units for 100000000
    When a sale of the loan's holding is imported
    Then the import row is refused with the same explanation
    And the holding has units for 100000000
    When I convert the loan's purchase by direct request
    Then the holding has units for 100000000
    When I type a purchase on the loan's holding, then edit it into a sale

  # X20, E13: with loans switched off the rows stay locked, and the page says what to do about it
  Scenario: X20 The explanation stays when loans are switched off
    Given Nila has its sample loan
    When Loans are switched off for the fund
    And I open the purchase the draw made
    Then I see "It was made by a loan, and loans are switched off for this fund"
    And the purchase has no Edit or Delete

  # X20: the other ways the loan and its holding could be pulled apart, each refused with the reason
  Scenario: X20 A purchase can't be typed, imported or converted into a loan's holding
    Given Nila has its sample loan
    When I start a purchase of the loan's holding on the investment form
    And I press Save on the investment form
    Then I see "This investment is a loan, so a purchase can't be recorded here"
    When a purchase of the loan's holding is imported
    Then the import row is refused, naming Record draw
    When I convert another investment of the fund into the loan by direct request
    Then I see "so nothing can be converted into it"
    And the holding has units for 100000000

  # X20
  Scenario: X20 A borrower or instrument can't be deleted or split while a loan uses it
    Given Nila has its sample loan
    When I open the loan's instrument
    Then Delete is greyed out, and its tooltip says why
    When I open the loan's borrower
    Then Delete is greyed out, and its tooltip says why
    When I try to delete the instrument and the borrower by direct request
    Then the holding has units for 100000000
    When I open New Stock Adjustment for the borrower
    Then I see "A loan's units follow the money lent"
    When I try to split the loan's instrument by direct request
    Then I see "This instrument is a loan, so its units can't be split or combined"
    And the holding has units for 100000000

  # X20
  Scenario: X20 A borrower with a loan can't be merged away, but can be the one kept
    Given Nila has its sample loan
    And the firm has a duplicate stakeholder "Nila Foods Ltd"
    When I open the stakeholder merge page
    Then the borrower can't be chosen as the defunct one, and the tooltip says why
    When I try to merge the borrower away by direct request
    Then I see "so it can't be merged into another stakeholder"
    And the holding has units for 100000000
    When "Nila Foods Ltd" is merged into the borrower
    Then the holding has units for 100000000
