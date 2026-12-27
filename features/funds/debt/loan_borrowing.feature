@funds @debt
Feature: Loans — the fund's own borrowing and compliance limits
  The Borrowing view records what the fund owes its lenders. Loan and borrowing figures can be limited by the firm's own
  compliance packs; CapHive supplies the figures and no limit of its own.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6

  Background:
    Given today is "2027-03-28"
    And Alpha Capital lends from Alpha Credit Fund I

  # E64: a fund that doesn't borrow never sees the view
  Scenario: E64 The Borrowing view appears with the first facility and goes with the last
    Given I am working on loans as Meera
    When I open the loans Overview
    Then there is no Borrowing view
    When I add the facility "HDFC Bank" of 50000000 from the Overview
    Then the facility "HDFC Bank" shows "₹5,00,00,000.00" limit, "₹0.00" drawn and "₹5,00,00,000.00" available
    When I remove the facility "HDFC Bank"
    Then there is no Borrowing view

  # H72
  Scenario: H72 A draw uses the facility
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I record a draw of 20000000 from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    Then the facility "HDFC Bank" shows "₹5,00,00,000.00" limit, "₹2,00,00,000.00" drawn and "₹3,00,00,000.00" available
    And the draws from "HDFC Bank" are:
      | Drawn on   | Amount          | Repay by   | Still owed      | Days used | Status |
      | 01/03/2027 | ₹2,00,00,000.00 | 30/03/2027 | ₹2,00,00,000.00 | 27        | Owed   |
    And the fund's ledger and holdings are unchanged

  # H73, with a part payment first
  Scenario: H73 A repaid draw stops counting days
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I repay 5000000 with interest 0 on "2027-03-10"
    Then the draws from "HDFC Bank" are:
      | Drawn on   | Amount          | Repay by   | Still owed      | Days used | Status      |
      | 01/03/2027 | ₹2,00,00,000.00 | 30/03/2027 | ₹1,50,00,000.00 | 27        | Part repaid |
    When I repay 15000000 with interest 150000 on "2027-03-28"
    Then the facility "HDFC Bank" shows "₹5,00,00,000.00" limit, "₹0.00" drawn and "₹5,00,00,000.00" available
    Given today is "2027-04-20"
    When I open the fund's Borrowing view
    Then the draws from "HDFC Bank" are:
      | Drawn on   | Amount          | Repay by   | Still owed | Days used | Status |
      | 01/03/2027 | ₹2,00,00,000.00 | 30/03/2027 | –          | 27        | Repaid |

  # X43
  Scenario: X43 A draw over the limit is refused
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I record a draw of 40000000 from "HDFC Bank" on "2027-03-28", to repay by "2027-04-20"
    Then the borrowing popup refuses with "Only ₹3,00,00,000.00 is available"
    And the fund has 1 draw

  # The room can go while the popup is open
  Scenario: Two people drawing at once can't go past the limit together
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I fill in a draw of 30000000 from "HDFC Bank" while Rahul records the same amount
    Then the borrowing popup refuses with "Only ₹2,00,00,000.00 is available"
    And the fund has 1 draw

  # A double click
  Scenario: The same draw sent twice is saved once
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And I am working on loans as Meera
    When I send the same draw of 10000000 from "HDFC Bank" twice
    Then the fund has 1 draw

  Scenario: A repayment can't be more than is owed
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I repay 25000000 with interest 0 on "2027-03-28"
    Then the borrowing popup refuses with "Only ₹2,00,00,000.00 is still owed on this draw"

  Scenario: Wrong entries are reversed, and stay listed with the reason
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    And I repay 20000000 with interest 0 on "2027-03-20"
    And I reverse the repayment because "Paid from another fund"
    Then the facility "HDFC Bank" shows "₹5,00,00,000.00" limit, "₹2,00,00,000.00" drawn and "₹3,00,00,000.00" available
    And I see "Paid from another fund"
    When I reverse the draw because "Typed on the wrong fund"
    Then the facility "HDFC Bank" shows "₹5,00,00,000.00" limit, "₹0.00" drawn and "₹5,00,00,000.00" available
    And the draws from "HDFC Bank" are:
      | Drawn on   | Amount          | Repay by   | Still owed | Days used | Status   |
      | 01/03/2027 | ₹2,00,00,000.00 | 30/03/2027 | –          | –         | Reversed |

  Scenario: A dollar facility keeps its currency and counts in rupees in the totals
    Given one dollar is 80.0 rupees on "2027-03-28"
    And the fund has the "INR" facility "HDFC Bank" of 50000000
    And the fund has the "USD" facility "Citi" of 1000000
    And 250000 was drawn from "Citi" on "2027-03-28", to repay by "2027-04-20"
    And I am working on loans as Meera
    When I open the fund's Borrowing view
    Then the facility "Citi" shows "$1,000,000.00" limit, "$250,000.00" drawn and "$750,000.00" available
    And the borrowing totals are "₹13,00,00,000.00" limit, "₹2,00,00,000.00" drawn and "₹11,00,00,000.00" available
    When the dollar rate is no longer known
    And I open the fund's Borrowing view
    Then the borrowing totals are "₹5,00,00,000.00" limit, "₹0.00" drawn and "₹5,00,00,000.00" available
    And I see "facilities in USD are left out of the three totals"

  # E63: 30/03 is exactly 7 days after 23/03
  Scenario: E63 A repayment due in 7 days needs attention
    Given today is "2027-03-22"
    And the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-03-30"
    And I am working on loans as Meera
    When I open the loans Overview
    Then the fund's borrowing doesn't need attention
    Given today is "2027-03-23"
    When I open the loans Overview
    Then what needs attention is:
      | Borrower  | Says                                    | Button           |
      | HDFC Bank | Borrowing due in 7 days · ₹2,00,00,000.00 | Record repayment |

  # H74: Nila 10 cr of 20 cr
  Scenario: H74 The firm's own limit on the largest borrower is breached
    Given today is "2027-03-31"
    And the Alpha Credit Fund loans
    And the firm limits one borrower to 25% of what is outstanding
    And I am working on loans as Meera
    When I run the fund's compliance checks
    Then the borrower limit is a "breach" and its page shows "Nila Foods" and "50.00%"
    When I follow the working to its loans
    Then I see "Nila Foods"

  # E62: 01/03 to 31/03 is 30 days
  Scenario: E62 Borrowing for 30 days is within a limit of 30
    Given today is "2027-03-31"
    And the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-04-20"
    And the firm limits each borrowing to 30 days
    And I am working on loans as Meera
    When I run the fund's compliance checks
    Then the borrowing days limit is a "pass"

  # H75: one day more
  Scenario: H75 Borrowing for 31 days breaches a limit of 30, naming the draw
    Given today is "2027-04-01"
    And the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-04-20"
    And the firm limits each borrowing to 30 days
    And I am working on loans as Meera
    When I run the fund's compliance checks
    Then the borrowing days limit is a "breach" and its page shows "Draw of ₹2,00,00,000.00 on 01/03/2027 from HDFC Bank" and "31"

  # In another currency: never a pass on a guess
  Scenario: Without an exchange rate the borrower limit can't be checked
    Given today is "2027-03-31"
    And one dollar is 80.0 rupees on "2027-03-01"
    And "Kaveri Logistics" has the approved dollar loan "12% loan" of 1000000 from "2027-03-01" to "2029-03-01" at 12
    And 1000000 was lent on "2027-03-01"
    And the firm limits one borrower to 25% of what is outstanding
    And the dollar rate is no longer known
    And I am working on loans as Meera
    When I run the fund's compliance checks
    Then the borrower limit is a "could_not_check" and its page shows "INR/USD rate" and "31/03/2027"
