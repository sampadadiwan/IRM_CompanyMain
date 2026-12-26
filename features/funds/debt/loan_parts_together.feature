@funds @debt
Feature: Loans — restructures, closes, distributions and ratios agree with each other
  A restructure is recorded without any money coming in. Everything that adds up receipts must see that: interest forgiven
  can't be paid out to investors, isn't collected, and isn't income of the period.
  Kaveri owes ₹6.00 cr at 16% and has not paid the ₹24.00 lakh of 14/02/2027.
  Worked examples: H-C, H-D — openspec/changes/debt-fund-management/phase4-restructure.md; H63–H70 — business-rules.md#6-period-close-and-the-books--phase-5

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I

  # H-C with H63 and H66: 23.88 was earned, less the 24.00 counted earlier and now forgiven, less 0.04 for 31/03, the first day
  # on ₹5.00 cr instead of ₹6.00 cr. Still to come: 36.40 − 24.00 − 0.04
  Scenario: Forgiven interest comes off the period's income, and is never offered to investors
    Given the fund keeps a ledger from "2026-04-01"
    And Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And I am working on loans as Anita
    When I open Period close
    Then the close shows, in lakh:
      | Loan             | = Income | Receivable |
      | Kaveri Logistics | -0.16    | 12.36      |
      | Total            | -0.16    | 12.36      |
    And the checklist says 0.00 of 24.00 lakh was received
    And Distribute interest is not offered
    Given Anita has sent the close for approval
    And I am working on loans as Rahul
    When I approve the close
    Then the close's journal is approved by Rahul:
      | Interest receivable | -0.16 |
      | Interest income     | -0.16 |

  # H-D with H70: added interest is principal now, and no cash. It earns from 31/03, 0.01 on that day
  Scenario: Interest added to the loan is never offered to investors
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice | Add unpaid interest to the loan |
      | Worth  | 57000000                        |
    And I am working on loans as Anita
    When I open Period close
    Then Distribute interest is not offered
    And the close shows, in lakh:
      | Loan             | = Income | Receivable |
      | Kaveri Logistics | 23.89    | 12.42      |
      | Total            | 23.89    | 12.42      |

  # H-D with E58: it was income when it was added, so repaying it is no gain
  Scenario: Interest added to the loan isn't a gain when the loan is repaid
    Given the fund keeps a ledger from "2026-04-01"
    And "Vela Solar" has a loan of 100000000 bought at 100% from "2026-10-01" to "2027-04-01" at 8
    And the loan was restructured from "2027-03-31":
      | Choice | Add unpaid interest to the loan |
      | Worth  | 102000000                       |
    And Jan–Mar 2027 is closed
    And today is "2027-04-01"
    And I am working on loans as Meera
    When I record everything "Vela Solar" owes
    Then the receipt's journal moves 20.00 lakh from realised to unrealised gain

  # H-C with E53 and E54: nothing was collected, and ₹1.00 cr of the ₹6.00 cr lent is lost
  Scenario: Ratios count what was forgiven as lost, not as collected
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And I am working on loans as Meera
    When I compute the fund's ratios for "31/03/2027"
    Then the Ratios list shows "Collection efficiency" as "0%"
    And the Ratios list shows "Loss rate" as "16.7%"
    And the Ratios list shows "At risk 30+ days" as "0%"

  # E26 with H65 and X42: principal repaid in the middle of a payment's days lowers what is earned from that day, never before.
  # ₹2.00 cr back on 20/04 takes 24 of the 89 days' interest off the payment of 14/05: 24.00 − 8.00 × 24/89 = 21.84
  Scenario: An early repayment leaves a closed quarter as it was
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And Jan–Mar 2027 is closed
    And today is "2027-04-20"
    And I am working on loans as Meera
    When I open Record receipt for Kaveri Logistics
    And I untick every payment
    And I enter cash 20000000 and TDS 0
    And I choose "Early repayment" for the extra
    And I save the receipt
    Then the loan owes 40000000, with 0 overdue
    And the payment due "2027-05-14" has interest of 21.84 lakh
    And interest receivable on "2027-03-31" is still what Jan–Mar 2027 closed with
    And nothing asks to reopen Jan–Mar 2027 when Apr–Jun 2027 is prepared

  # H9 with H65: the same for a new rate, and for more money lent
  Scenario: A second draw leaves a closed quarter as it was
    Given "Vela Solar" has the approved loan of 100000000 from "2026-11-14" to "2028-11-14" at 12 plus 0 PIK
    And 50000000 was lent on "2026-11-14"
    And Jan–Mar 2027 is closed, with the loan valued at 100%
    And today is "2027-04-20"
    And 50000000 was lent on "2027-04-20"
    Then interest receivable on "2027-03-31" is still what Jan–Mar 2027 closed with
    And nothing asks to reopen Jan–Mar 2027 when Apr–Jun 2027 is prepared

  # H-F with X41: what was closed can't change underneath
  Scenario: A restructure in a closed period can't be made or undone
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And Jan–Mar 2027 is closed
    Then undoing the restructure is refused, because "31/03/2027 falls in a closed period (closed to 31/03/2027). Ask an approver to reopen Jan–Mar 2027 first"
    And another restructure dated "2027-03-31" is refused, because "31/03/2027 falls in a closed period"
