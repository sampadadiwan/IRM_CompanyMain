@funds @debt
Feature: Loan income by month
  The Income tab shows what a loan earned in each month, whenever the money arrives, and how its balances moved.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H30: ₹30 lakh a quarter. The ₹5 lakh that came in April was earned by March, so April earns ₹10 lakh and no more
  Scenario: H30 A quarterly payer earns every month, and late cash isn't extra income
    Given today is "2027-04-30"
    And "Nila Foods" has the approved loan "12% loan" of 100000000 from "2026-12-31" to "2029-12-31" at 12
    And 100000000 was lent on "2026-12-31"
    And the borrower paid 2500000 on "2027-03-31"
    And the borrower paid 500000 on "2027-04-20"
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Interest earned | Received      | Interest receivable | Overdue      | Accrued       |
      | Dec 2026 | –               | –             | ₹0.00               | –            | –             |
      | Jan 2027 | ₹10,00,000.00   | –             | ₹10,00,000.00       | –            | ₹10,00,000.00 |
      | Feb 2027 | ₹10,00,000.00   | –             | ₹20,00,000.00       | –            | ₹20,00,000.00 |
      | Mar 2027 | ₹10,00,000.00   | ₹25,00,000.00 | ₹5,00,000.00        | ₹5,00,000.00 | –             |
      | Apr 2027 | ₹10,00,000.00   | ₹5,00,000.00  | ₹10,00,000.00       | –            | ₹10,00,000.00 |
      | Total    | ₹40,00,000.00   | ₹30,00,000.00 | ₹10,00,000.00       | –            | ₹10,00,000.00 |
    And "Apr 2027" is marked as so far
    And every income row adds up

  # H31: 47 of 92 days had been earned on 31/12/2026, and 45 of 89 days of the next quarter by 31/03/2027
  Scenario: H31 Opening plus earned less received is what is still to receive
    Given Kaveri has its sample loan
    When I open the loan's Income tab
    And I show income from "Jan 2027" to "Mar 2027" in "Lakhs"
    Then the income table shows:
      | Month    | Opening      | Interest earned | Received | Interest receivable | Overdue      | Accrued      |
      | Jan 2027 | ₹12.26 Lakhs | ₹8.09 Lakhs     | –        | ₹20.35 Lakhs        | –            | ₹20.35 Lakhs |
      | Feb 2027 | ₹20.35 Lakhs | ₹7.43 Lakhs     | –        | ₹27.78 Lakhs        | ₹24.00 Lakhs | ₹3.78 Lakhs  |
      | Mar 2027 | ₹27.78 Lakhs | ₹8.35 Lakhs     | –        | ₹36.13 Lakhs        | ₹24.00 Lakhs | ₹12.13 Lakhs |
      | Total    | ₹12.26 Lakhs | ₹23.87 Lakhs    | –        | ₹36.13 Lakhs        | ₹24.00 Lakhs | ₹12.13 Lakhs |
    And every income row adds up
    And interest receivable moved "₹12.26 Lakhs; ₹23.87 Lakhs; ₹0.00 Lakhs; ₹36.13 Lakhs"
    And interest receivable is "₹24.00 Lakhs due and unpaid + ₹12.13 Lakhs accrued"
    And principal moved "₹600.00 Lakhs; ₹0.00 Lakhs; ₹0.00 Lakhs; ₹600.00 Lakhs"

  Scenario: A loan with nothing lent has no income
    Given "Vela Solar" has the approved loan "15% NCD" of 80000000 from "2027-03-01" to "2030-03-01" at 15
    When I open the loan's Income tab
    Then the Income tab says "No income yet."

  # 30, 58 and 89 of 90 days, on $30,000 a quarter
  Scenario: A dollar loan's income stays in dollars
    Given one dollar is 83.0 rupees on "2027-01-01"
    And "Harbor Freight" has the approved dollar loan "12% loan" of 1000000 from "2027-01-01" to "2030-01-01" at 12
    And 1000000 was lent on "2027-01-01"
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Interest earned | Interest receivable |
      | Jan 2027 | $10,000.00      | $10,000.00          |
      | Feb 2027 | $9,333.33       | $19,333.33          |
      | Mar 2027 | $10,333.34      | $29,666.67          |
      | Total    | $29,666.67      | $29,666.67          |
    And every income row adds up

  # A charge is income when due, tax withheld is part of what was received, a reversed receipt never counted, and PIK
  # moves to the principal when its period ends
  Scenario: Fees, PIK, tax withheld and a reversed receipt
    Given today is "2027-04-30"
    And "Nila Foods" has the approved loan of 100000000 from "2026-12-31" to "2029-12-31" at 8 plus 4 PIK
    And 100000000 was lent on "2026-12-31"
    And the borrower owes a charge of 100000 on "2027-02-15"
    And the borrower paid 1900000 and withheld 200000 on "2027-03-31"
    And the borrower's payment of 500000 on "2027-04-20" was reversed
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Interest earned | PIK interest  | Fees and charges | Received      | Added to the loan | Interest receivable | Tax withheld |
      | Jan 2027 | ₹6,66,666.67    | ₹3,33,333.33  | –                | –             | –                 | ₹10,00,000.00       | –            |
      | Feb 2027 | ₹6,66,666.66    | ₹3,33,333.34  | ₹1,00,000.00     | –             | –                 | ₹21,00,000.00       | –            |
      | Mar 2027 | ₹6,66,666.67    | ₹3,33,333.33  | –                | ₹21,00,000.00 | ₹10,00,000.00     | ₹0.00               | ₹2,00,000.00 |
      | Apr 2027 | ₹6,73,333.33    | ₹3,36,666.67  | –                | –             | –                 | ₹10,10,000.00       | –            |
      | Total    | ₹26,73,333.33   | ₹13,36,666.67 | ₹1,00,000.00     | ₹21,00,000.00 | ₹10,00,000.00     | ₹10,10,000.00       | ₹2,00,000.00 |
    And every income row adds up
    And principal moved "₹0.00; ₹10,00,00,000.00; ₹10,00,000.00; ₹0.00; ₹10,10,00,000.00"

  # Principal is late too, but it is never income
  Scenario: Principal repaid late moves the principal, not the income
    Given today is "2027-04-30"
    And "Tara Pharma" has the approved loan "12% loan" of 50000000 from "2026-03-31" to "2027-03-31" at 12
    And 50000000 was lent on "2026-03-31"
    And the first 3 payments are paid
    And the borrower paid 41500000 on "2027-04-10"
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Interest earned | Received      | Interest receivable | Overdue                                         |
      | Mar 2027 | ₹5,00,000.00    | –             | ₹15,00,000.00       | ₹5,15,00,000.00 ₹5,00,00,000.00 of it is principal |
      | Apr 2027 | –               | ₹15,00,000.00 | ₹0.00               | ₹1,00,00,000.00 ₹1,00,00,000.00 of it is principal |
    And every income row adds up
    And principal moved "₹5,00,00,000.00; ₹0.00; ₹4,00,00,000.00; ₹1,00,00,000.00"

  # 31/01/2027 is a Sunday, so that payment is due on Monday 1 February: earned in January, never late. It was paid on
  # 29 January
  Scenario: A payment moved off a weekend, and paid early, stays in the months it was earned
    Given "Nila Foods" has the approved loan of 100000000 from "2026-10-31" to "2029-10-31" at 12, paid on working days
    And 100000000 was lent on "2026-10-31"
    And the borrower paid 3000000 on "2027-01-29"
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Interest earned | Received      | Interest receivable                             | Overdue | Accrued       |
      | Dec 2026 | ₹10,00,000.00   | –             | ₹20,00,000.00                                   | –       | ₹20,00,000.00 |
      | Jan 2027 | ₹10,00,000.00   | ₹30,00,000.00 | ₹0.00 ₹30,00,000.00 paid before it was due      | –       | ₹30,00,000.00 |
      | Feb 2027 | ₹10,00,000.00   | –             | ₹10,00,000.00                                   | –       | ₹10,00,000.00 |
      | Mar 2027 | ₹10,00,000.00   | –             | ₹20,00,000.00                                   | –       | ₹20,00,000.00 |
    And every income row adds up

  Scenario: Interest that waits for its rate is said to be missing
    Given the fund is a dollar fund
    And "Harbor Freight" has the approved loan "Floating loan" of 10000000 from "2027-01-01" to "2030-01-01" on SOFR plus 5.5
    And 10000000 was lent on "2027-01-01"
    When I open the loan's Income tab
    Then the Income tab warns that SOFR for "01/01/2027" is missing in 3 months

  # The same number of queries for one month and for a whole year
  Scenario: The Income tab stays inside its query budget
    Given Nila has its sample loan
    When I open the loan's Income tab
    And I count the queries for income from "Mar 2027" to "Mar 2027"
    And I count the queries for income from "Apr 2026" to "Mar 2027"
    Then the Income tab used the same number of queries both times, at most 10

  Scenario Outline: <who> can't open the Income tab
    Given Kaveri has its sample loan
    And I am working on loans as <name>
    When I ask for the address of the loan's income
    Then I am refused and see nothing of "Kaveri Logistics"
    And no income is shown

    Examples:
      | who                       | name   |
      | Someone from another firm | Vikram |
      | An investor in the fund   | Leela  |
