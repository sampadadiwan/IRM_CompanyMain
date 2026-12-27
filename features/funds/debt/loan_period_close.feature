@funds @debt
Feature: Loans — closing a period
  A close fixes a period's loan income and interest receivable, adds the interest to the fund's value, posts one journal
  and locks its dates. Nothing is counted twice, and a fund without loans is exactly as it was.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I

  # H63 — Happy path: income is what fell due and what was earned, whether or not it was received
  # H71 — Happy path: the report's totals are the screen's
  Scenario: H63 H71 A period is prepared, sent for approval and exported
    Given the three loans of the quarter
    And I am working on loans as Anita
    When I open Period close
    Then the close shows, in lakh:
      | Loan            | = Income | Receivable |
      | Kaveri Logistics | 23.88   | 36.40      |
      | Nila Foods      | 35.00    | 35.00      |
      | Orion Textiles  | 0.00     | 0.00       |
      | Total           | 58.88    | 71.40      |
    And the checklist says "3 of 3 valued for Jan–Mar 2027"
    And the checklist says 35.00 of 77.00 lakh was received
    When I download the loan report from "01/01/2027" to "31/03/2027"
    Then its total line is due 77.00, received 35.00, income 58.88 and receivable 71.40 lakh, as on the screen
    When I submit the close for approval
    Then the close is "Waiting for approval"
    And Rahul is asked to approve it by email and in the app

  # H64 — Happy path: only for a fund that already closes its periods
  Scenario: H64 The Overview says the period ends today
    Given the three loans of the quarter
    And Oct–Dec 2026 was closed
    And I am working on loans as Anita
    When I open the loans Overview
    Then the period close needs attention: "Period ends today"
    When I choose Prepare close
    Then I see the close of "Jan–Mar 2027"

  # A fund that never closed a period isn't told to
  Scenario: The Overview says nothing about closing to a fund that never did
    Given the three loans of the quarter
    And I am working on loans as Anita
    When I open the loans Overview
    Then no period close needs attention

  # H65 — Happy path: 47.52 + 58.88 − 35.00 = 71.40
  # E57 — Edge case: without a ledger there is no journal
  # X40 — Error: a receipt dated in the closed period. X41 — Error: reversing one from it
  # The quarter's own receipt was written by the setup, on 01/01/2027
  Scenario: H65 E57 X40 X41 An approved close locks its dates
    Given the three loans of the quarter
    And Anita has sent the close for approval
    And I am working on loans as Rahul
    When I approve the close
    Then the close is "Closed"
    And interest receivable of 71.40 lakh is saved, and no journal
    When I open the loan of "Kaveri Logistics" and try to record a receipt of 2400000 on "20/03/2027"
    Then the receipt is refused with "20/03/2027 falls in a closed period (closed to 31/03/2027). Use 01/04/2027 or later, or ask an approver to reopen Jan–Mar 2027"
    When I ask to reverse Nila's receipt of "2027-01-01"
    Then reversing it is refused with "01/01/2027 falls in a closed period (closed to 31/03/2027). Ask an approver to reopen Jan–Mar 2027 first"

  # A charge, a draw and a credit decision ask the same question
  Scenario: Nothing else can be dated in a closed period
    Given the three loans of the quarter
    And Jan–Mar 2027 is closed
    Then a charge, a draw, a default and a new value dated "2027-03-20" are refused

  # H66 — Happy path. H67 — Happy path: a receipt is never income in its journal
  Scenario: H66 H67 The close and a receipt make balanced journals
    Given the fund keeps a ledger from "2026-04-01"
    And the three loans of the quarter
    And Anita has sent the close for approval
    And I am working on loans as Rahul
    When I approve the close
    Then the close's journal is approved by Rahul:
      | Interest receivable | 58.88 |
      | Interest income     | 58.88 |
    And its journal can't be reversed from the ledger
    Given today is "2027-04-01"
    When I record 3150000 cash and 350000 TDS from "Nila Foods"
    Then a draft journal is prepared for the receipt:
      | Bank                | 31.50  |
      | TDS receivable      | 3.50   |
      | Interest receivable | -35.00 |

  # H68 — Happy path: the discount was income already, so repayment brings no gain
  Scenario: H68 A discount already recognised isn't a gain when the loan is repaid
    Given the fund keeps a ledger from "2026-04-01"
    And "Vela Solar" has a loan of 100000000 bought at 98% from "2027-01-01" to "2027-04-01" at 8
    And the loan is valued at 100% on "2027-03-31"
    And Jan–Mar 2027 is closed
    And today is "2027-04-01"
    And I am working on loans as Meera
    When I record 102000000 cash and 0 TDS from "Vela Solar"
    And every draft journal is approved
    Then on "2027-04-01" the ledger has, in lakh:
      | Realised gain             | 0.00   |
      | Change in unrealised gain | 0.00   |
      | Interest income           | 40.00  |
      | Interest receivable       | 0.00   |
      | Bank                      | 40.00  |

  # E58 — Edge case: interest added to the loan was income when it was added
  Scenario: E58 Interest added to the loan isn't a gain when it is repaid
    Given the fund keeps a ledger from "2026-04-01"
    And "Vela Solar" has the approved loan of 100000000 from "2026-10-01" to "2027-04-01" at 8 plus 4 PIK
    And 100000000 was lent on "2026-10-01"
    And the first 1 payments are paid
    And the loan is valued at 101% on "2027-03-31"
    And Jan–Mar 2027 is closed
    And today is "2027-04-01"
    And I am working on loans as Meera
    When I record 104030000 cash and 0 TDS from "Vela Solar"
    Then the receipt's journal moves 20.10 lakh from realised to unrealised gain

  # E60 — Edge case: 0.05 crore of the discount, once. The value has risen by the same amount
  Scenario: E60 Discount earned is income once, not also an unrealised gain
    Given the fund keeps a ledger from "2026-04-01"
    And "Vela Solar" has a loan of 100000000 bought at 98% from "2027-01-01" to "2028-01-01" at 8
    And the loan is valued at 98.5% on "2027-03-31"
    And Jan–Mar 2027 is closed
    Then on "2027-03-31" the ledger has, in lakh:
      | Change in unrealised gain | 0.00  |
      | Interest income           | 25.00 |
      | Interest receivable       | 20.00 |

  # H69 — Happy path. E59 — Edge case: an entry someone typed would count the interest again
  Scenario: H69 E59 The fund's value has the interest once
    Given the three loans of the quarter
    And Leela Family Office has a folio in the fund, called and paid out
    And the fund's remittances are paid and verified on its first investment date
    And the fund has a typed Net Current Assets entry of 500000 on "2027-03-31"
    And I am working on loans as Meera
    When I open Period close
    Then a warning asks to take loan interest out of the entry of "₹5,00,000.00"
    When I compute the fund's ratios for "31/03/2027"
    And I note the fund's value
    And Jan–Mar 2027 is closed
    And I compute the fund's ratios for "31/03/2027"
    Then the fund's value has risen by 71.40 lakh, and so has its TVPI

  # H70 — Happy path: cash only, with the tax beside it
  Scenario: H70 Cash interest received is distributed once
    Given Nila has its sample loan with three payments received less tax
    And I am working on loans as Anita
    When I open Period close
    And I choose Distribute interest
    Then the distribution form has income 9450000 and says "₹10,50,000.00 of tax (TDS)"
    When I save the interest distribution
    Then a draft distribution of 94.50 lakh is made, and Distribute interest is no longer offered

  # E55 — Edge case. E56 — Edge case: only the latest close
  Scenario: E55 E56 The latest close is reopened with a reason
    Given the fund keeps a ledger from "2026-04-01"
    And the three loans of the quarter
    And Oct–Dec 2026 was closed
    And Jan–Mar 2027 is closed
    And I am working on loans as Anita
    Then Oct–Dec 2026 can't be reopened: "Reopen Jan–Mar 2027 first"
    When I ask to reopen Jan–Mar 2027: "Late receipt"
    Then the close is "Waiting to be reopened"
    And I am working on loans as Rahul
    When I approve reopening it
    Then the journal is reversed, the period is open and its figures stay in Past closes
    When I ask to use "2027-03-20" for a receipt
    Then the date is free

  # E61 — Edge case: owed by the borrower, but not income until it is received
  Scenario: E61 A charge on a loan in default is owed and isn't income
    Given the three loans of the quarter
    And Orion owes a charge of 100000 on "2027-03-31"
    And I am working on loans as Anita
    When I open Period close
    Then the close shows, in lakh:
      | Loan             | = Income | Receivable |
      | Kaveri Logistics | 23.88    | 36.40      |
      | Nila Foods       | 35.00    | 35.00      |
      | Orion Textiles   | 0.00     | 0.00       |
      | Total            | 58.88    | 71.40      |
    And Orion still owes the charge

  # X38 — Error: a loan without a value; it can be typed with the close
  Scenario: X38 A close waits for every loan's value
    Given the three loans of the quarter, with no value for Orion
    And I am working on loans as Rahul
    When I open Period close
    Then Approve is greyed out: "Orion Textiles needs a value"
    When I enter 16000000 as the value of Orion
    Then the checklist says "3 of 3 valued for Jan–Mar 2027"
    When I submit the close for approval
    And I approve the close
    Then Orion's price on "2027-03-31" is 40% of its face value

  # X42 — Error: figures of a locked statement can't change
  Scenario: X42 A locked statement stops the close
    Given the fund keeps a ledger from "2026-04-01"
    And the three loans of the quarter
    And Anita has sent the close for approval
    And the statement set "2027-01-01" to "2027-03-31" is locked
    And I am working on loans as Rahul
    When I try to approve the close
    Then the close is refused: "Unlock the Jan–Mar 2027 statement first"

  # Safety: a second click, a receipt that arrives first, and a journal that was changed
  Scenario: Approving twice closes once, and changed figures are refused
    Given the fund keeps a ledger from "2026-04-01"
    And the three loans of the quarter
    And Anita has sent the close for approval
    When the close's journal is changed by 1 rupee
    Then approving is refused with "The journal no longer matches the figures"
    When the close's journal is put back
    And a receipt arrives before the approval
    Then approving is refused with "The figures have changed since Jan–Mar 2027 was sent for approval"
    When that receipt is reversed
    And the close is approved twice
    Then there is one approved journal

  # The user's rule: nothing changes for a fund without loans, nor for a debt fund that never closed a period
  Scenario: Funds without loans, and debt funds that never close, are unchanged
    Given the three loans of the quarter
    And Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Beta Foods"
    And both funds have a ledger and a typed Net Current Assets entry of 700000
    When I note both funds' value, ratios, ledger and journals
    Then each fund's net current assets are the typed entry alone
    And no loan table is read for Alpha Growth Fund's value
    When Jan–Mar 2027 is closed
    Then Alpha Growth Fund's value, ratios, ledger and journals are the same as before

  # Budget: queries don't grow with the number of loans
  Scenario: A page of many loans takes no more queries
    Given the three loans of the quarter
    And I am working on loans as Anita
    When I open Period close
    Then the page took at most 40 queries
    When the fund has 12 more loans
    And I open Period close
    Then the page took no more queries than before
