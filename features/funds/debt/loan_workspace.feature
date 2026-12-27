@funds @debt
Feature: Loans screens: Overview, Loan book and Dues
  Fund staff see what needs doing, who has paid and what is late, and act from the row itself.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#3-monitoring-screens--phase-2

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H35
  Scenario: H35 The Loans tab opens on what needs attention, most urgent first
    Given the Alpha Credit Fund loans
    When I open the loans Overview
    Then what needs attention is:
      | Borrower         | Says                                  | Button         |
      | Orion Textiles   | 200 days overdue · ₹54,00,000.00      | Record receipt |
      | Kaveri Logistics | 45 days overdue · ₹24,00,000.00       | Record receipt |
      | Vela Solar       | New loan terms · ₹8,00,00,000.00      | Review terms   |
      | Nila Foods       | Due tomorrow · ₹35,00,000.00          | Record receipt |
    And the expected and received chart is drawn
    When I show only the "Approvals" that need attention
    Then what needs attention is:
      | Borrower   | Says                             | Button       |
      | Vela Solar | New loan terms · ₹8,00,00,000.00 | Review terms |
    When I go to the "Loan book" screen and back to Overview
    Then the expected and received chart is drawn

  # H36. No default is approved here, so Orion's interest counts (H60 is the same fund with one): yield (1.40 + 0.96 + 0.72) / 17.30, accrued
  # 34.61 + 12.13 + 3.72 lakh
  Scenario: H36 Six cards say where the fund stands
    Given the Alpha Credit Fund loans
    When I open the loans Overview
    Then the loan cards show:
      | Outstanding           | ₹20,00,00,000.00 |
      | Overdue               | ₹78,00,000.00    |
      | Received this quarter | 45%              |
      | Running yield         | 17.8%            |
      | At risk 90+           | 20%              |
      | Accrued interest      | ₹50,46,333.39    |
    And principal by days late is:
      | Not late        | ₹10,00,00,000.00 · 1 loan |
      | 1–29 days       | None                      |
      | 30–59 days      | ₹6,00,00,000.00 · 1 loan  |
      | 60–89 days      | None                      |
      | 90 days or more | ₹4,00,00,000.00 · 1 loan  |

  # H37
  Scenario: H37 The Overdue card opens the payments that add up to it
    Given the Alpha Credit Fund loans
    When I open the loans Overview
    And I open the "Overdue" card
    Then the dues listed are:
      | Due on     | Borrower         | Unpaid        | Days late |
      | 12/09/2026 | Orion Textiles   | ₹18,00,000.00 | 200       |
      | 12/12/2026 | Orion Textiles   | ₹18,00,000.00 | 109       |
      | 14/02/2027 | Kaveri Logistics | ₹24,00,000.00 | 45        |
      | 12/03/2027 | Orion Textiles   | ₹18,00,000.00 | 19        |
    And the dues cards and total are "₹78,00,000.00" due, "₹0.00" received and "₹78,00,000.00" unpaid

  # H38
  Scenario: H38 A receipt recorded from a row updates the screen in place
    Given the Alpha Credit Fund loans
    When I open the loans Overview
    And I record the whole receipt from the row of "Kaveri Logistics"
    Then "Kaveri Logistics" no longer needs attention
    And the loan cards show:
      | Overdue               | ₹54,00,000.00 |
      | Received this quarter | 77%           |
    And the page was not reloaded

  Scenario: H38 A receipt recorded from Dues keeps the filters
    Given the Alpha Credit Fund loans
    When I open the loans Dues of "Kaveri Logistics"
    And I record the whole receipt from the first due
    Then there are no dues for these filters
    And the page was not reloaded

  # H40
  Scenario: H40 The Loan book lists each running loan once, and closed ones behind a filter
    Given Nila has its sample loan
    And Kaveri has its sample loan
    And Orion has its sample loan
    And Tara Pharma has repaid its loan in full
    When I open the Loans tab
    Then the Loan book rows are "Kaveri Logistics, Nila Foods, Orion Textiles"
    And the Loan book shows "Kaveri Logistics" as 45 days late
    When I show the closed loans
    Then the Loan book rows are "Tara Pharma"

  # The Dues filters and the file
  Scenario: H37 Dues can be narrowed by borrower and dates, and downloaded as listed
    Given the Alpha Credit Fund loans
    When I open the loans Dues
    And I show the dues of "Orion Textiles" from "01/12/2026" to "31/03/2027"
    Then the dues listed are:
      | Due on     | Borrower       | Unpaid        | Days late |
      | 12/12/2026 | Orion Textiles | ₹18,00,000.00 | 109       |
      | 12/03/2027 | Orion Textiles | ₹18,00,000.00 | 19        |
    And the dues cards and total are "₹36,00,000.00" due, "₹0.00" received and "₹36,00,000.00" unpaid
    And the downloaded dues are the 2 listed
    When I show the "This quarter" dues without filters
    Then the dues cards and total are "₹77,00,000.00" due, "₹35,00,000.00" received and "₹42,00,000.00" unpaid

  # E19 on this screen, and the cap
  Scenario: E19 A late loan inside its grace days counts as overdue but isn't listed yet
    Given "Nila Foods" has a loan with 5 grace days and a payment due on "2027-03-10"
    And today is "2027-03-15"
    When I open the loans Overview
    Then nothing needs attention, though "Nila Foods" is within its grace days
    Given today is "2027-03-16"
    When I open the loans Overview
    Then "Nila Foods" needs attention as "6 days overdue"

  # E31
  Scenario: E31 All clear says what is expected next
    Given Kaveri has its sample loan
    And every late payment has been received
    When I open the loans Overview
    Then I see "Nothing needs attention"
    And I see "Next payment: ₹24,00,000.00 from Kaveri Logistics, due on 14/05/2027."

  # E32
  Scenario: E32 Without loans the ratios say n/a
    When I open the loans Overview
    Then I see "No loans yet."
    And Add loan is offered on the Loans screen
    And the loan cards show:
      | Outstanding           | ₹0.00 |
      | Received this quarter | n/a   |
      | Running yield         | n/a   |
      | At risk 90+           | n/a   |

  # E33
  Scenario: E33 Nothing overdue leads to the next 30 days
    Given Nila has its sample loan
    When I open the loans Dues
    Then I see "Nothing is overdue"
    When I follow the link to the next 30 days
    Then the dues listed are:
      | Due on     | Borrower   | Unpaid        | Days late |
      | 01/04/2027 | Nila Foods | ₹35,00,000.00 | 0         |

  # E34: budgets from design.md › Performance
  Scenario: E34 With 60 loans and 720 dues each Loans screen stays within its query budget
    Given Kaveri has its sample loan
    And the fund has 60 loans like it
    When I open each Loans screen from the fund page
    Then "loan_overviews" ran at most 22 queries
    And "loan_dues" ran at most 14 queries
    And the attention list shows 10 rows "and 50 more"
    And "loans" ran at most 15 queries

  # E35
  Scenario: E35 A feeder shows its master's loans, named and read-only
    Given Nila has its sample loan
    And Kaveri has its sample loan
    When I open the Loans tab of a feeder of the fund
    Then the loans are named as those of "Alpha Credit Fund I" and nothing can be changed
    When I go to the "Dues" screen
    Then the loans are named as those of "Alpha Credit Fund I" and nothing can be changed
    When I go to the "Loan book" screen
    Then the loans are named as those of "Alpha Credit Fund I" and nothing can be changed
    And the Loan book rows are "Kaveri Logistics, Nila Foods"

  # E36
  Scenario: E36 Two loans to one borrower are two rows and one largest borrower
    Given Nila has its sample loan
    And Kaveri has its sample loan
    And Kaveri also borrowed 50000000
    When I open the loans Overview
    Then the largest borrower is "Kaveri Logistics: ₹11,00,00,000.00, 52%"
    When I go to the "Loan book" screen
    Then the Loan book rows are "Kaveri Logistics, Kaveri Logistics, Nila Foods"
    # The same screens as pages of their own, from a link or an email
    When I open the Overview by its own address
    And I open the "Overdue" card
    Then the dues listed are:
      | Due on     | Borrower         | Unpaid        | Days late |
      | 14/02/2027 | Kaveri Logistics | ₹24,00,000.00 | 45        |
    When I record the whole receipt from the first due
    Then I see "Nothing is overdue"

  # H17 on these screens
  Scenario: H17 A dollar loan is converted, and left out by name when there is no rate
    Given one dollar is 83.0 rupees on "2026-04-01"
    And Nila has its sample loan
    And "Harbor Freight" has the approved dollar loan "Dollar note" of 1000000 from "2026-12-01" to "2029-12-01" at 10
    And 1000000 was lent on "2026-12-01"
    When I open the loans Overview
    Then the loan cards show:
      | Outstanding | ₹18,30,00,000.00 |
      | Overdue     | ₹20,75,000.00    |
    When the dollar rate is no longer known
    And I open the loans Overview
    Then I see "No USD to INR exchange rate, so loans in USD are left out"
    And the loan cards show:
      | Outstanding | ₹10,00,00,000.00 |

  # X17 on these screens
  Scenario: X17 Read-only staff see the lists but no way to record
    Given Kaveri has its sample loan
    And I am working on loans as Dev
    When I open the loans Overview
    Then "Kaveri Logistics" needs attention as "45 days overdue"
    And nothing can be recorded here
    When I go to the "Dues" screen
    Then nothing can be recorded here

  # X14, X16
  Scenario Outline: <id> <who> can't open these screens by address
    Given Kaveri has its sample loan
    And I am working on loans as <who>
    When I ask for the loans Overview and Dues by address
    Then I saw nothing of "Kaveri Logistics"

    Examples:
      | id  | who    |
      | X14 | Vikram |
      | X16 | Leela  |
