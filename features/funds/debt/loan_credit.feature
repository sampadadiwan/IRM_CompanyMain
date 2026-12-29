@funds @debt
Feature: Loan status: Watch, Default and back to Performing
  CapHive suggests a status and a person decides. Interest stops counting as income while a loan is in default.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4

  Background:
    Given today is "2026-12-11"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H54: due 12/09/2026 and unpaid; 11/12/2026 is day 90. Running the job again suggests nothing new
  Scenario: H54 Default is suggested on day 90, and only suggested
    Given Orion is lent as in the sample, with no value recorded
    When the morning loan job runs
    And the morning loan job runs again
    Then the Watchlist suggests "Default" once for "Orion Textiles", because "90 days overdue on 11/12/2026, unpaid since 12/09/2026: ₹18,00,000.00"
    And the credit status of "Orion Textiles" is "Performing"

  # E47: 10/12/2026 is day 89. It is past 30 days, so Watch is suggested
  Scenario: E47 No default is suggested on day 89
    Given today is "2026-12-10"
    And Orion is lent as in the sample, with no value recorded
    When the morning loan job runs
    Then the Watchlist suggests "Watch" once for "Orion Textiles", because "89 days overdue on 10/12/2026, unpaid since 12/09/2026: ₹18,00,000.00"

  # A dismissed suggestion doesn't come back for the same payment as another Default; Watch is a different question
  Scenario: H54 A dismissed default isn't suggested again
    Given Orion is lent as in the sample, with no value recorded
    When the morning loan job runs
    And I dismiss the suggested status of "Orion Textiles", because "The bank confirmed the transfer for Monday"
    And the morning loan job runs again
    Then the Watchlist suggests "Watch" once for "Orion Textiles", because "90 days overdue on 11/12/2026"

  # H55: 18,00,000.00 unpaid + 18,00,000 × 90 ÷ 91 = 17,80,219.78 accrued
  Scenario: H55 Default takes back the interest never received, and the borrower still owes it
    Given Orion is lent as in the sample, with no value recorded
    When I ask to mark "Orion Textiles" as Default from "11/12/2026", because "90 days without a payment"
    Then the default popup had shown "₹18,00,000.00", "₹17,80,219.78" and "₹35,80,219.78" reversed
    And the credit status of "Orion Textiles" is "Performing"
    When Rahul approves the status asked for on "Orion Textiles"
    And I open the loan
    Then the "Accrued interest" card of the loan shows "₹0.00"
    And the "Overdue" card of the loan shows "₹18,00,000.00"
    When I open the loan's Income tab
    Then the Income tab explains that interest stopped on "11/12/2026"
    And the income table shows:
      | Month    | Opening       | Interest earned | Received | Reversed      | Interest receivable | Overdue       | Accrued       |
      | Nov 2026 | ₹27,89,010.99 | ₹5,93,406.59    | –        | –             | ₹33,82,417.58       | ₹18,00,000.00 | ₹15,82,417.58 |
      | Dec 2026 | ₹33,82,417.58 | ₹1,97,802.20    | –        | ₹35,80,219.78 | ₹0.00               | ₹18,00,000.00 | –             |
    And every income row adds up

  # E48: due 14/02/2027 is 90 days late on 15/05/2027. The payment of 14/05/2027 is late by then too
  Scenario: E48 A suggested default goes as soon as everything overdue is paid
    Given today is "2027-05-15"
    And Kaveri has its sample loan
    When the morning loan job runs
    Then the Watchlist suggests "Default" once for "Kaveri Logistics", because "90 days overdue on 15/05/2027"
    When I record a receipt of 4800000 for Kaveri Logistics
    Then the Watchlist no longer lists "Kaveri Logistics"
    And the loan's History shows "All overdue payments were received"

  # E49: held on 20/12/2026 = 8 of 90 days = 1,60,000. December then earns 12 days = 2,40,000 on top of the cash
  Scenario: E49 After a return, interest counts from the approval date
    Given Orion is lent as in the sample, with no value recorded
    When I ask to mark "Orion Textiles" as Default from "11/12/2026", because "90 days without a payment"
    And Rahul approves the status asked for on "Orion Textiles"
    Given today is "2026-12-20"
    And I am working on loans as Meera
    When I record a receipt of 3600000 for Orion Textiles
    Then the Watchlist suggests "Return to performing" once for "Orion Textiles", because "Nothing is overdue any more"
    When I ask for "Orion Textiles" to return to performing, because "Everything overdue was paid"
    And Rahul approves the status asked for on "Orion Textiles"
    Then the credit status of "Orion Textiles" is "Performing"
    Given today is "2027-01-31"
    And I am working on loans as Meera
    When I open the loan's Income tab
    Then the income table shows:
      | Month    | Opening       | Interest earned | Received      | Reversed      | Interest receivable | Overdue       | Accrued       |
      | Nov 2026 | ₹27,89,010.99 | ₹5,93,406.59    | –             | –             | ₹33,82,417.58       | ₹18,00,000.00 | ₹15,82,417.58 |
      | Dec 2026 | ₹33,82,417.58 | ₹40,37,802.20   | ₹36,00,000.00 | ₹35,80,219.78 | ₹2,40,000.00        | –             | ₹2,40,000.00  |
      | Jan 2027 | ₹2,40,000.00  | ₹6,20,000.00    | –             | –             | ₹8,60,000.00        | –             | ₹8,60,000.00  |
    And every income row adds up

  # A loan can't return while something is still overdue
  Scenario: E49 A loan with a payment overdue can't return to performing
    Given Orion is lent as in the sample, with no value recorded
    When I ask to mark "Orion Textiles" as Default from "11/12/2026", because "90 days without a payment"
    And Rahul approves the status asked for on "Orion Textiles"
    When I open the return to performing of "Orion Textiles"
    Then the status popup warns "₹18,00,000.00 is still overdue"

  # H60, the accrued part: 34,61,111.11 (Nila) + 12,13,483.15 (Kaveri) + nothing (Orion). Running yield: loan_ratios.feature
  Scenario: H60 The Overview leaves out interest that doesn't count
    Given today is "2027-03-31"
    And the Alpha Credit Fund loans
    When I ask to mark "Orion Textiles" as Default from "11/12/2026", because "No payment since June"
    And Rahul approves the status asked for on "Orion Textiles"
    And I open the loans Overview
    Then the loan cards show:
      | Accrued interest | ₹46,74,594.26 |
