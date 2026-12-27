@funds @debt
Feature: Loan payment schedules
  Every payment due is worked out from the terms, or read from a list the team uploads.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H3, E6: equal parts. H4: PIK. E10: month ends. E9: a Sunday
  Scenario Outline: <id> The schedule for <case>
    When I add the loan "Loan <id>" to "Nila Foods" with these terms:
      | Loan amount  | <amount>    |
      | Starts       | <starts>    |
      | Matures      | <matures>   |
      | Rate         | <rate>      |
      | Paid         | <paid>      |
      | Repaid       | <repaid>    |
      | PIK          | <pik>       |
      | Weekend      | <weekend>   |
    And I go to the next step
    Then the "<column>" column of the schedule reads "<values>"

    Examples:
      | id | case                | amount    | starts     | matures    | rate | paid               | repaid                                  | pik | weekend                       | column    | values                                                          |
      | H3 | equal parts         | 60000000  | 01/04/2027 | 01/04/2028 | 16   | Every three months | Equal parts, with each interest payment |     |                               | Interest  | ₹24,00,000.00; ₹18,00,000.00; ₹12,00,000.00; ₹6,00,000.00       |
      | E6 | rounding            | 100000000 | 01/04/2027 | 01/01/2028 | 12   | Every three months | Equal parts, with each interest payment |     |                               | Principal | ₹3,33,33,333.33; ₹3,33,33,333.33; ₹3,33,33,333.34               |
      | H4 | interest added      | 100000000 | 01/04/2027 | 01/01/2028 | 0    | Every three months | All at maturity                         | 4   |                               | Principal | –; –; ₹10,30,30,100.00                                          |
      | E9 | a Sunday            | 10000000  | 14/11/2026 | 14/05/2027 | 12   | Every three months | All at maturity                         |     | Moves to the next working day | Due on    | 15/02/2027; 14/05/2027                                          |
      | E10 | month ends         | 10000000  | 31/01/2027 | 30/04/2027 | 12   | Every month        | All at maturity                         |     |                               | Due on    | 28/02/2027; 31/03/2027; 30/04/2027                              |

  # H5, H12, E7: benchmark + spread, with the cap on the whole rate and the floor on the benchmark
  Scenario Outline: <id> A floating rate with <case>
    Given the fund is a dollar fund
    And today is "2027-04-02"
    And SOFR is <sofr>% on "2027-04-01"
    When I add the loan "SOFR loan" to "Harbor Freight" with these terms:
      | Loan amount | 10000000            |
      | Starts      | 01/04/2027          |
      | Matures     | 01/04/2028          |
      | Rate type   | Changes with a benchmark |
      | Spread      | 5.5                 |
      | Floor       | <floor>             |
      | Cap         | <cap>               |
      | Method      | Actual days ÷ 360   |
    And I go to the next step
    Then payment 1 has interest "<interest>"
    And payment 1 is not an estimate, and payment 2 is

    Examples:
      | id  | case           | sofr | floor | cap | interest    |
      | H5  | no limit met   | 4.30 | 1     |     | $247,722.22 |
      | H12 | the cap met    | 4.30 |       | 9   | $227,500.00 |
      | E7  | the floor met  | 0.40 | 1     |     | $164,305.56 |

  # E8
  Scenario: E8 A payment waits for a rate nobody has recorded, then is worked out
    Given the fund is a dollar fund
    And today is "2027-04-02"
    And "Harbor Freight" has the approved loan "SOFR loan" of 10000000 from "2027-04-01" to "2028-04-01" on SOFR plus 5.5
    When I open the loan
    Then I see "Waiting for rate: record SOFR for 01/04/2027"
    When I record SOFR at 4.30 for "01/04/2027"
    And I open the loan
    Then the payment due "01/07/2027" is "Not due yet" for "$247,722.22"

  # H10
  Scenario: H10 An uploaded payment list becomes the schedule
    When I start the loan "Irregular loan" to "Vela Solar"
    And I upload a payment list for 80000000 from "15/04/2027" with 9 payments
    Then the schedule has 9 payments
    When I send the terms for approval
    And Rahul approves the terms
    Then the loan has 9 payments
    And I see "Uploaded schedule"

  # H13
  Scenario: H13 A new list replaces only what is unpaid from its date
    Given "Vela Solar" has an approved payment list for 80000000 from "2026-04-15" with 9 payments
    And the first 3 payments are paid
    When I upload a new list from the 4th payment's date with 4 payments, and Rahul approves it
    Then the loan has 7 payments
    And the first 3 payments are still "Paid"

  # X1, X2
  Scenario Outline: <id> A payment list with <mistake> is refused
    When I start the loan "Irregular loan" to "Vela Solar"
    And I upload the payment list with <mistake>
    Then the upload says "<message>"
    And no payment list was saved

    Examples:
      | id | mistake           | message                                                                   |
      | X1 | missing principal | Principal adds up to ₹7,50,00,000.00, but the loan is ₹8,00,00,000.00       |
      | X2 | a bad date        | Row 4: 31/02/2028 isn't a date                                            |

  # E15
  Scenario: E15 Changing how often interest is paid charges no month twice
    Given "Nila Foods" has the approved monthly loan "12% loan" of 10000000 from "2026-04-01" to "2027-04-01" at 12
    When I change the payments to "Every three months" from "01/05/2026"
    Then the schedule has 5 payments
    When I send the terms for approval
    And Rahul approves the terms
    Then the payment due "01/05/2026" is "Due" for "₹1,00,000.00"
    And the payment due "01/07/2026" is "Due" for "₹2,00,000.00"
    And the interest in all payments adds up to 1200000

  # E16
  Scenario: E16 A premium that reaches a yearly return survives a second draw
    Given today is "2026-05-20"
    And "Nila Foods" has an approved loan of 10000000 from "2026-04-01" to "2027-04-01" at 12 that must return 18% a year
    When I record a draw of 5000000 on "01/04/2026"
    And I record a draw of 5000000 on "15/05/2026"
    Then the loan returns 18% a year

  # E18
  Scenario: E18 A rate typed wrongly can be corrected
    Given the fund is a dollar fund
    And today is "2027-04-02"
    And SOFR is 43.0% on "2027-04-01"
    And "Harbor Freight" has the approved loan "SOFR loan" of 10000000 from "2027-04-01" to "2028-04-01" on SOFR plus 5.5
    When I record SOFR at 4.30 for "01/04/2027"
    Then I see "Rate corrected."
    When I open the loan
    Then the payment due "01/07/2027" is "Not due yet" for "$247,722.22"
