@funds @debt
Feature: Restructuring a loan
  A borrower who can't pay as agreed gets a new deal: new terms, part of the loan forgiven, unpaid interest added to the
  loan, or part of it swapped for shares. The payments, the fund's holding and its value follow, and an approver can undo it.
  Kaveri owes ₹6.00 cr at 16%, worth ₹5.70 cr, and has not paid the ₹24.00 lakh of 14/02/2027.
  Worked examples: openspec/changes/debt-fund-management/phase4-restructure.md#3-worked-examples

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # ---------- Happy path ----------

  # H-A, H-B — the popup explains itself, and new terms leave what is owed alone
  Scenario: H-A H-B The four choices are explained, and New terms opens Change terms
    Given Kaveri has its sample loan
    When I open Restructure for Kaveri Logistics
    Then it explains the four choices, each with an example
    And it names the action to use instead:
      | Money came in                                                   | Record receipt                  |
      | A draw was typed wrongly                                        | Correct, beside the draw        |
      | You expect to lose money, but the borrower still owes it all    | Change value                    |
      | The money is lost, but you haven’t let the borrower off         | Mark as Default, then Write off |
      | A charge should not be paid                                     | Cancel charge, beside the charge |
    When I choose the restructure "New terms"
    Then Change terms opens, saying "The amount owed stays ₹6,00,00,000.00, and the ₹24,00,000.00 overdue stays overdue"
    When I start the new terms from there
    Then the loan owes 60000000, with 2400000 overdue

  # H-C
  Scenario: H-C Part of the loan is forgiven
    Given Kaveri has its sample loan
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    Then the restructure popup says "Kaveri Logistics never has to pay what you forgive. The fund takes the loss."
    When I fill the restructure with:
      | Principal | 10000000   |
      | Payments  | 14/02/2027 |
    Then the restructure popup says "isn’t offered: it is more than Kaveri Logistics would owe"
    When I value the rest at the "Same rate as today: ₹4,75,00,000.00"
    Then the restructure changes:
      | Outstanding                    | ₹6,00,00,000.00 | ₹5,00,00,000.00 |
      | Overdue                        | ₹24,00,000.00   | ₹0.00           |
      | Next payment, 14/05/2027       | ₹24,00,000.00   | ₹22,02,2        |
      | Payments after that, each      | ₹24,00,000.00   | ₹20,00,000.00   |
      | Fund’s holding                 | 6,00,000 units  | 5,00,000 units  |
      | What the holding cost          | ₹6,00,00,000.00 | ₹5,00,00,000.00 |
      | What the holding is worth      | ₹5,70,00,000.00 | ₹4,75,00,000.00 |
      | Final loss                     | ₹0.00           | ₹1,00,00,000.00 |
      | Paper loss                     | ₹30,00,000.00   | ₹25,00,000.00   |
    And the restructure popup says "It was never received, so no cash income is taken back"
    And the restructure popup says "every receipt, and every payment already paid"
    And the restructure popup says "Use Write off, once the loan is in default"
    And the restructure popup says "can approve"
    When I send the restructure, because "Fleet sold at a loss"
    And I open the loan
    Then the loan says "A restructure is waiting for approval: forgive"
    And the loan owes 60000000, with 2400000 overdue
    When Rahul opens the restructure
    Then the restructure popup says "Approve this restructure? Kaveri Logistics"
    And the restructure popup says "Asked for by Meera Iyer"
    And the restructure popup says "Fleet sold at a loss"
    And the restructure popup says "the fund records a final loss of ₹1,00,00,000.00"
    And the restructure popup says "Check before you approve"
    When Rahul approves the restructure
    Then the loan owes 50000000, with 0 overdue
    And the fund holds 500000 of "16% term loan", which cost 50000000 and are worth 47500000
    And the final loss on the loan is 10000000
    And the loan made no income
    And the credit status of "Kaveri Logistics" is "Restructured"
    When I open the loan
    Then the payment due "14/02/2027" is "Forgiven" for "₹24,00,000.00"
    And the payment due "14/05/2027" is "Not due yet" for "₹22,02,2"
    And the payment due "14/08/2027" is "Not due yet" for "₹20,00,000.00"

  # H-D — no money left the fund, so the cost stays and there is no income row
  Scenario: H-D Unpaid interest is added to the loan
    Given Kaveri has its sample loan
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Add unpaid interest to the loan"
    Then the restructure popup says "Interest since 14/02/2027 isn’t due yet, so it isn’t listed"
    When I value the rest at the "Keep today’s value: ₹5,70,00,000.00"
    Then the restructure changes:
      | Outstanding               | ₹6,00,00,000.00 | ₹6,24,00,000.00 |
      | Overdue                   | ₹24,00,000.00   | ₹0.00           |
      | Next payment, 14/05/2027  | ₹24,00,000.00   | ₹24,47,4        |
      | Payments after that, each | ₹24,00,000.00   | ₹24,96,000.00   |
      | Final loss                | ₹0.00           | ₹0.00           |
    And the restructure popup says "The fund paid out no new money"
    And the restructure popup says "Only want to give more time? Use New terms."
    When I send the restructure, because "Pays at the end instead"
    And Rahul approves the restructure
    Then the loan owes 62400000, with 0 overdue
    And the fund holds 600000 of "16% term loan", which cost 60000000 and are worth 57000000
    And the loan made no income
    When I open the loan
    Then the payment due "14/02/2027" is "Added to the loan" for "₹24,00,000.00"

  # H-E, H-J — the swapped shares get a line of their own, so those already held keep their cost and price
  Scenario: H-E H-J Part of the loan is swapped for shares, beside shares already held
    Given Kaveri has its sample loan
    And the fund already holds Kaveri Equity Shares, valued at 700 each
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Swap for shares"
    And I fill the restructure with:
      | Principal   | 20000000 |
      | Shares      | 20000    |
      | Share price | 900      |
      | Worth       | 38000000 |
    Then the restructure popup says "₹900.00 = ₹1,80,00,000.00"
    And the restructure changes:
      | Outstanding               | ₹6,00,00,000.00 | ₹4,00,00,000.00 |
      | Overdue                   | ₹24,00,000.00   | ₹24,00,000.00   |
      | Next payment, 14/05/2027  | ₹24,00,000.00   | ₹20,04,4        |
      | Payments after that, each | ₹24,00,000.00   | ₹16,00,000.00   |
      | Loan holding: units       | 6,00,000 units  | 4,00,000 units  |
      | Shares: number            | 0               | 20,000          |
      | Shares: cost              | –               | ₹2,00,00,000.00 |
      | Shares: worth             | –               | ₹1,80,00,000.00 |
      | Final loss                | ₹0.00           | ₹0.00           |
      | Paper loss, both together | ₹30,00,000.00   | ₹40,00,000.00   |
    And the restructure popup says "To swap it too, add it to the loan first"
    When I send the restructure, because "Fund takes a stake"
    And Rahul approves the restructure
    Then the loan owes 40000000, with 2400000 overdue
    And the fund holds 400000 of "16% term loan", which cost 40000000 and are worth 38000000
    And the fund holds 20000 of "Kaveri Logistics Equity Shares (from loan)", which cost 20000000 and are worth 18000000
    And the fund holds 1000 of "Kaveri Equity Shares", which cost 1000000 and are worth 700000
    And the final loss on the loan is 0

  # H-F
  Scenario: H-F An approver undoes a restructure
    Given Kaveri has its sample loan
    And I note every figure of the loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 45000000                 |
    When Rahul undoes the restructure, because "Wrong borrower"
    Then every figure of the loan is as I noted
    And Past decisions shows the restructure as "Undone", "Wrong borrower"
    And the loan's History shows "Restructure approved"
    And the loan's History shows "Restructure undone"

  # H-F for a swap: the shares leave the fund
  Scenario: H-F A swap is undone
    Given Kaveri has its sample loan
    And I note every figure of the loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    When Rahul undoes the restructure, because "Wrong borrower"
    Then every figure of the loan is as I noted
    And the fund still has 0 purchases of "Kaveri Logistics Equity Shares (from loan)"

  # H-G
  Scenario: H-G The person who asked takes it back
    Given Kaveri has its sample loan
    And I note every figure of the loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When I withdraw the restructure from the loan page
    Then every figure of the loan is as I noted
    And Past decisions shows the restructure as "Withdrawn", "Meera Iyer"

  # H-H
  Scenario: H-H Rejected, changed and sent again
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When Rahul opens the restructure
    And I reject it in the popup, because "Agreement says ₹0.80 cr"
    Then the loan owes 60000000, with 2400000 overdue
    When I am working on loans as Meera
    Then Past decisions shows the restructure as "Rejected", "Agreement says ₹0.80 cr"
    When I choose Change and send again
    Then the restructure popup is filled with principal 10000000
    When I fill the restructure with:
      | Principal | 8000000  |
      | Worth     | 49400000 |
    And I send the restructure, because "Corrected to the agreement"
    And Rahul approves the restructure
    Then the loan owes 52000000, with 0 overdue

  # H-I
  Scenario: H-I Someone with the Approver role approves their own request
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When Meera approves the restructure
    Then Past decisions shows the restructure as "Approved", "Approved by Meera Iyer"
    And Past decisions shows the restructure as "Approved", "Asked for by Meera Iyer"

  # ---------- Edge cases ----------

  # E-A — the approver never decides on figures nobody has seen
  Scenario: E-A A receipt arrives while a request waits
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And today is "2027-04-02"
    When I record a receipt of 2400000 for Kaveri Logistics
    Then the loan owes 60000000, with 0 overdue
    When Rahul opens the restructure
    Then the figures are out of date: "₹24,00,000.00 was received on 02/04/2027, after this was sent."
    And the figures are out of date: "Meera needs to check the figures and send it again"
    And Approve is greyed out
    And Meera is told in the app "is out of date: the loan has changed since it was sent"
    When Meera opens the restructure
    And I choose Update and send again
    And I fill the restructure with:
      | From | 02/04/2027 |
    And I send the restructure, because "The interest has been paid"
    And Rahul approves the restructure
    Then the loan owes 50000000, with 0 overdue

  # E-B — a payment that fell due while it waited is worked out again
  Scenario: E-B Approved after the next payment fell due
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And today is "2027-05-20"
    When Rahul approves the restructure
    And I open the loan
    Then the payment due "14/05/2027" is "Overdue, 6 days" for "₹22,02,2"

  # E-C — what came in stays received
  Scenario: E-C The rest of a part-paid payment is forgiven
    Given Kaveri has its sample loan
    And the borrower paid 1500000 on "2027-03-01"
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 0          |
      | Payments  | 14/02/2027 |
      | Worth     | 57000000   |
    Then the restructure popup says "₹9,00,000.00 interest and charges"
    When I send the restructure, because "Only the balance is given up"
    And Rahul approves the restructure
    Then the loan owes 60000000, with 0 overdue
    When I open the loan
    Then the payment due "14/02/2027" is "Paid" for "₹15,00,000.00"
    And the payment due "14/02/2027" is "forgiven" for "₹9,00,000.00"

  # E-D — the loss is at the rates of the day the money was lent; today's 86 changes nothing
  Scenario Outline: E-D Half a dollar loan is forgiven, selling <order> first
    Given the fund sells <order> first
    And Harbor Freight owes a dollar loan lent in two draws
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 500000                   |
      | Payments  | none                     |
      | Worth     | 500000                   |
    When I open the loan
    Then the loan shows Outstanding "$500,000.00" and Left to lend "$0.00"
    And the final loss on the loan is <loss>

    Examples:
      | order  | loss     |
      | oldest | 41000000 |
      | every  | 41400000 |

  # E-N
  Scenario: E-N Half a dollar loan becomes rupee shares
    Given the fund sells oldest first
    And Harbor Freight owes a dollar loan lent in two draws
    When I open Restructure for Harbor Freight
    And I choose the restructure "Swap for shares"
    And I fill the restructure with:
      | Principal      | 500000 |
      | Shares         | 50000  |
      | Share price    | 800    |
      | Share currency | INR    |
      | Worth          | 500000 |
    And I send the restructure, because "Fund takes a stake"
    And Rahul approves the restructure
    Then the fund holds 50000 of "Harbor Freight Equity Shares (from loan)", which cost 41000000 and are worth 40000000
    And the final loss on the loan is 0

  # E-E — ₹4 lakh of the ₹1.04 cr was interest, never the fund's cash
  Scenario: E-E Forgiven after interest was added
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice | Add unpaid interest to the loan |
      | Worth  | 57000000                        |
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 10400000 |
      | Worth     | 47500000 |
    And I send the restructure, because "Second agreement"
    And Rahul approves the restructure
    Then the loan owes 52000000, with 0 overdue
    And the fund holds 500000 of "16% term loan", which cost 50000000 and are worth 47500000
    And the final loss on the loan is 10000000

  # E-F
  Scenario: E-F Repaid after interest was added
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice | Add unpaid interest to the loan |
      | Worth  | 57000000                        |
    When I open Record receipt for Kaveri Logistics
    # Nothing is due, so the popup suggests the next payment. This money is principal
    And I untick every payment
    And I enter cash 31200000 and TDS 0
    And I choose "Early repayment" for the extra
    And I save the receipt
    Then the loan owes 31200000, with 0 overdue
    And the fund holds 300000 of "16% term loan", which cost 30000000 and are worth 28500000

  # E-G — the paper loss becomes final; the total loss is the same
  Scenario: E-G Part of a loan in default is forgiven
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Restructure for Orion Textiles
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 24000000 |
    And I value the rest at the "Keep today’s value: ₹1,60,00,000.00"
    Then the restructure changes:
      | Final loss | ₹0.00           | ₹2,40,00,000.00 |
      | Paper loss | ₹2,40,00,000.00 | ₹0.00           |
    And the restructure popup says "it counts again only after Return to performing"
    When I send the restructure, because "Only the stock can be recovered"
    And Rahul approves the restructure
    Then the loan owes 16000000, with 5400000 overdue
    And the fund holds 160000 of "18% term loan", which cost 16000000 and are worth 16000000
    And the final loss on the loan is 24000000
    And the credit status of "Orion Textiles" is "Restructured"
    When I open the loan's Income tab
    Then the Income tab explains that interest stopped on "11/12/2026"

  # E-H
  Scenario: E-H Interest is added to a loan in default
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Restructure for Orion Textiles
    And I choose the restructure "Add unpaid interest to the loan"
    Then the restructure popup says "it counts again only after Return to performing"
    When I fill the restructure with:
      | Worth | 16000000 |
    And I send the restructure, because "Pays at the end instead"
    And Rahul approves the restructure
    Then the loan owes 45400000, with 0 overdue
    And the loan made no income
    When I open the loan's Income tab
    Then the Income tab explains that interest stopped on "11/12/2026"

  # E-I
  Scenario: E-I All of it is forgiven
    Given Kaveri has its sample loan
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | From      | 14/02/2027 |
      | Payments  | all        |
      | Principal | 60000000   |
    Then the restructure popup says "It shows as Closed: forgiven"
    When I send the restructure, because "Borrower wound up"
    And Rahul approves the restructure
    Then the loan closed as "forgiven"
    And the loan owes 0, with 0 overdue
    And the final loss on the loan is 60000000

  # E-J — the interest up to that day is still owed
  Scenario: E-J All the principal is swapped
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 60000000        |
      | Shares      | 60000           |
      | Share price | 900             |
    Then the loan owes 0, with 2400000 overdue
    And the loan still owes 0
    And the fund holds 60000 of "Kaveri Logistics Equity Shares (from loan)", which cost 60000000 and are worth 54000000
    When I open the loan
    Then the payment due "14/05/2027" is "Not due yet" for "₹12,"

  # E-K — neither purchase is refused as a duplicate of the other
  Scenario: E-K Two equal draws of one day are swapped
    Given "Kaveri Logistics" has the approved loan "16% term loan" of 20000000 from "2026-11-14" to "2029-11-14" at 16
    And 10000000 was lent on "2026-11-14"
    And 10000000 was lent on "2026-11-14"
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Swap for shares"
    And I fill the restructure with:
      | Principal   | 20000000 |
      | Shares      | 20000    |
      | Share price | 900      |
    And I send the restructure, because "Fund takes a stake"
    And Rahul approves the restructure
    Then the fund still has 2 purchases of "Kaveri Logistics Equity Shares (from loan)"
    And the fund holds 20000 of "Kaveri Logistics Equity Shares (from loan)", which cost 20000000 and are worth 18000000

  # E-O
  Scenario: E-O A swap is undone, then done again under the same name
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    When Rahul undoes the restructure, because "Price was wrong"
    And I am working on loans as Meera
    And I open Restructure for Kaveri Logistics
    And I choose the restructure "Swap for shares"
    And I fill the restructure with:
      | Principal   | 20000000 |
      | Shares      | 20000    |
      | Share price | 950      |
      | Worth       | 38000000 |
    And I send the restructure, because "With the right price"
    And Rahul approves the restructure
    Then there is one line named "Kaveri Logistics Equity Shares (from loan)", priced only at 950
    And the fund holds 20000 of "Kaveri Logistics Equity Shares (from loan)", which cost 20000000 and are worth 19000000

  # E-L — late from 14/02 to 31/03 only
  Scenario: E-L Penal interest stops when the interest is added to the loan
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice | Add unpaid interest to the loan |
      | Worth  | 57000000                        |
    And today is "2027-04-20"
    When I open Add a charge
    Then the suggested charge is "₹5,917.81", worked out as "₹24,00,000.00 × 2% × 45 days ÷ 365"

  # E-M
  Scenario: E-M Interest is charged on the full loan amount
    Given Kaveri pays interest on the full loan amount
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 10000000 |
      | Worth     | 50000000 |
    Then the restructure changes:
      | Next payment, 14/05/2027 | ₹24,00,000.00 | ₹24,00,000.00 |
    And the restructure popup says "so the payments don’t change. To lower them, agree new terms next."
    When I send the restructure, because "Fleet sold at a loss"
    And Rahul approves the restructure
    And I open the loan
    Then the payment due "14/05/2027" is "Not due yet" for "₹24,00,000.00"

  # ---------- Error cases ----------

  # X-A
  Scenario: X-A Someone without the Approver role can't approve by direct request
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And I am working on loans as Anita
    When I send "approve" for the decision by direct request
    Then the decision is still "requested" and the loan is still "performing"

  # X-N
  Scenario Outline: X-N <who> can neither see nor decide a restructure
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And I am working on loans as <who>
    When I send every step for the decision by direct request
    Then the decision is still "requested" and the loan is still "performing"
    When I ask for the loan's address
    Then I am refused and see nothing of "Kaveri Logistics"

    Examples:
      | who    |
      | Vikram |
      | Leela  |

  # X-B, X-C, X-D
  Scenario: X-B X-C X-D Too much, no reason, no value and a bad date are refused
    Given Kaveri has its sample loan
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 70000000 |
    And I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "Only ₹6,00,00,000.00 of principal is owed"
    When I fill the restructure with:
      | Principal | 10000000 |
    And I send it for approval, because ""
    Then the decision is refused with "Say why"
    And the decision is refused with "Enter what the rest is worth"
    When I fill the restructure with:
      | From  | 01/11/2026 |
      | Worth | 47500000   |
    And I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "Choose a date from 14/11/2026 to today"
    When I fill the restructure with:
      | From | 01/04/2027 |
    And I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "Choose a date from 14/11/2026 to today"
    And the loan has no decisions

  # X-E
  Scenario: X-E New terms are waiting
    Given Kaveri has its sample loan
    And new terms for the loan are waiting for approval
    Then Restructure is greyed out, because "New terms are waiting for approval. Decide on those first"

  # X-E, for another restructure and the other way round
  Scenario: X-E A restructure is waiting
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    Then Restructure is greyed out, because "Already waiting for approval"
    When I send the new terms the loan has as a draft
    Then the new terms are not sent, because "A restructure is waiting for approval. Decide on that first"

  # X-F
  Scenario: X-F Money on account must be used first
    Given Kaveri has its sample loan
    And the borrower paid 2600000 on "2027-03-01"
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    Then I can only read why the restructure is not possible: "Use the ₹2,00,000.00 on account first"
    When I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "Use the ₹2,00,000.00 on account first"

  # X-G — and what can still be done with an uploaded payment list
  Scenario: X-G A loan with a payment list
    Given "Kaveri Logistics" has an approved payment list for 60000000 from "2026-11-14" with 6 payments
    And 60000000 was lent on "2026-11-14"
    And today is "2027-05-20"
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Add unpaid interest to the loan"
    Then I can only read why the restructure is not possible: "Not available for a loan with a payment list. You can still forgive unpaid payments"
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 10000000 |
      | Worth     | 50000000 |
    And I send it for approval, because "One payment given up"
    Then the decision is refused with "Not available for a loan with a payment list"
    When I fill the restructure with:
      | Principal | 0          |
      | Payments  | 14/05/2027 |
      | Worth     | 60000000   |
    And I send the restructure, because "One payment given up"
    And Rahul approves the restructure
    Then the loan owes 60000000, with 0 overdue
    When I open the loan
    Then the loan has 6 payments
    And the payment due "14/05/2027" is "Forgiven" for "₹30,00,000.00"

  # X-H
  Scenario: X-H Too late to undo after a receipt
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    And today is "2027-08-14"
    When I record a receipt of 2000000 for Kaveri Logistics
    And Rahul opens the restructure
    Then undoing is refused with "₹20,00,000.00 was received on 14/08/2027. Reverse it first, or agree a new change"

  # X-I
  Scenario: X-I Too late to undo after some of the shares were sold
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    And 5000 of the swapped shares were sold
    When Rahul opens the restructure
    Then undoing is refused with "Some of the shares have been sold. Remove that sale first"

  # X-R
  Scenario: X-R Too late to undo after more shares were bought on the same line
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    And 100 more were bought on the line of the swapped shares
    When Rahul opens the restructure
    Then undoing is refused with "Taking the swap back would remove their value, so remove that purchase first"

  # X-J
  Scenario: X-J The swap can't be taken apart in Investments
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    When I open the purchase of the swapped shares
    Then it says a restructure made it, links to the loan, and offers no Edit or Delete
    When I reverse the swap's conversion by direct request
    And I delete the holding of the swapped shares by direct request
    Then the fund holds 20000 of "Kaveri Logistics Equity Shares (from loan)", which cost 20000000 and are worth 18000000
    And the loan owes 40000000, with 2400000 overdue

  # X-K
  Scenario: X-K A draw can't be corrected under a restructure
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When I correct the draw to 50000000 on "14/11/2026", because "Typed wrongly"
    Then the correction is refused with "A restructure from 31/03/2027 followed this draw. Undo it first"

  # X-L
  Scenario: X-L An old receipt is found after the restructure
    Given Kaveri has its sample loan
    And the loan was restructured from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When I try to record a receipt of 2400000 on "20/03/2027"
    Then the receipt is refused with "The loan was restructured from 31/03/2027 without this money. Undo that first"

  # X-M
  Scenario: X-M Two people approve it at the same time
    Given Kaveri has its sample loan
    And this restructure waits for approval, from "2027-03-31":
      | Choice    | Forgive part of the loan |
      | Principal | 10000000                 |
      | Payments  | 14/02/2027               |
      | Worth     | 47500000                 |
    When Meera opens the restructure
    And Rahul approves the decision meanwhile
    And I choose Approve in the popup
    Then the popup answers "Restructure is already approved by Rahul Rao"
    And the final loss on the loan is 10000000

  # X-P
  Scenario: X-P The name of the shares is taken
    Given Kaveri has its sample loan
    And the fund already holds Kaveri Equity Shares, valued at 700 each
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Swap for shares"
    And I fill the restructure with:
      | Principal   | 20000000             |
      | Share name  | Kaveri Equity Shares |
      | Shares      | 20000                |
      | Share price | 900                  |
      | Worth       | 38000000             |
    And I send it for approval, because "Fund takes a stake"
    Then the decision is refused with "Kaveri Equity Shares already exists. Give these shares their own name, so its value doesn't change"

  # X-Q
  Scenario: X-Q Another fund holds the same loan
    Given Kaveri has its sample loan
    And Alpha Growth Fund holds 1000 units of the same loan
    When I open Restructure for Kaveri Logistics
    And I choose the restructure "Forgive part of the loan"
    Then I can only read why the restructure is not possible: "Alpha Growth Fund also holds 16% term loan"
    When I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "Alpha Growth Fund also holds 16% term loan"
    And the loan has no decisions

  # X-O
  Scenario: X-O No exchange rate for the day
    Given Harbor Freight owes a dollar loan lent in two draws
    And no dollar rate is recorded any more
    When I open Restructure for Harbor Freight
    And I choose the restructure "Forgive part of the loan"
    And I fill the restructure with:
      | Principal | 500000 |
      | Worth     | 500000 |
    And I send it for approval, because "Fleet sold at a loss"
    Then the decision is refused with "No USD→INR rate on or before 31/03/2027"

  # ---------- Everything else as before ----------

  Scenario: An ordinary conversion in the same fund is made and reversed as before
    Given Kaveri has its sample loan
    And the fund already holds "Preference shares" of "Zephyr Mills"
    And the loan was restructured from "2027-03-31":
      | Choice      | Swap for shares |
      | Principal   | 20000000        |
      | Shares      | 20000           |
      | Share price | 900             |
      | Worth       | 38000000        |
    When I convert 400 of the preference shares into 800 "Zephyr Equity"
    Then the fund still has 1 purchase of "Zephyr Equity"
    When I reverse that conversion
    Then the preference shares are as they were
    And the loan owes 40000000, with 2400000 overdue
