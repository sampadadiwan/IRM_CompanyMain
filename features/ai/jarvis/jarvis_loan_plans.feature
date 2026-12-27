# Loans by plan: how money received is split is on the card before it is approved, and saved exactly so.
# The tool calls are posted as the panel posts them; Gemini is never called. Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @funds @debt @javascript
Feature: Jarvis plans for loans

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I

  # H18 — the split, then the passkey
  Scenario: Money received, split as the card says
    Given Kaveri has its sample loan
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    And Meera has a passkey "MacBook Touch ID"
    Then Jarvis is offered "record_loan_receipt"
    And every lookup the actions name is one Jarvis has
    When Meera asks Jarvis to prepare:
      | action              | loan             | amount  | received_on |
      | record_loan_receipt | Kaveri Logistics | 2400000 | 2027-03-31  |
    And Meera opens her plan
    Then the plan card shows "Nothing is overdue after this."
    When Meera opens the split on the plan
    Then the plan card shows "Interest"
    And the plan card shows "Passkey needed: step 1 records money received."
    When Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the loan of "Kaveri Logistics" has received 2400000, 2400000 of it interest
    When Meera opens what step 1 of the plan saved
    Then the page of the loan of "Kaveri Logistics" is shown

  # E21 — more than is owed is asked about, never guessed. E22 — a receipt saved meanwhile changes the split
  Scenario: Extra money, and a split that changes while the card is open
    Given Kaveri has its sample loan
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action              | loan             | amount  | received_on |
      | record_loan_receipt | Kaveri Logistics | 2500000 | 2027-03-31  |
    Then Jarvis hears "Choose what to do with the extra"
    And no plan exists
    When Meera asks Jarvis to prepare:
      | action              | loan             | amount  | received_on | extra           |
      | record_loan_receipt | Kaveri Logistics | 2400000 | 2027-03-31  | keep on account |
    And Meera opens her plan
    And a colleague records 400000 received from "Kaveri Logistics" on "2027-03-31"
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "Something changed after this card was made."
    And Meera closes the plan popup
    When Meera opens the split on the plan
    Then the plan card shows "Kept on account"
    And the loan of "Kaveri Logistics" has received 400000, 400000 of it interest

  # H19 — sending terms is a click, approving them the passkey. H20 — then the money is lent
  Scenario: Terms sent, approved and lent
    Given the loan of "Vela Solar" has terms still being written, for 50000000
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action             | loan       |
      | approve_loan_terms | Vela Solar |
    Then Jarvis hears "No terms of 15% NCD are waiting for approval."
    When Meera asks Jarvis to prepare:
      | action            | loan       |
      | submit_loan_terms | Vela Solar |
    And Meera opens her plan
    Then the plan card shows "emailed that it waits for approval."
    When Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And the terms of the loan of "Vela Solar" are "submitted"
    When Meera asks Jarvis to prepare:
      | action             | loan       | amount   | drawn_on   |
      | approve_loan_terms | Vela Solar |          |            |
      | record_loan_draw   | Vela Solar | 30000000 | 2027-03-31 |
    Then Jarvis hears "This plan already changes 15% NCD, or a loan on the same terms."
    When Meera asks Jarvis to prepare:
      | action             | loan       |
      | approve_loan_terms | Vela Solar |
    And Meera opens her plan
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the terms of the loan of "Vela Solar" are "active"
    When Meera asks Jarvis to prepare:
      | action           | loan       | amount   | drawn_on   |
      | record_loan_draw | Vela Solar | 30000000 | 2027-03-31 |
    And Meera opens her plan
    Then the plan card shows "Left to draw"
    When Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the loan of "Vela Solar" has lent 30000000

  # H21 — covenants stand apart from the money, so they share a plan; a breach needs a date
  Scenario: Covenants, a result and a charge
    Given Nila has its sample loan
    And the loan of "Nila Foods" has the covenant "Debt to EBITDA" of at most 4 from "2027-03-31"
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    When Meera asks Jarvis to prepare:
      | action               | loan       | covenant       | figure |
      | record_covenant_test | Nila Foods | Debt to EBITDA | 4.6    |
    Then Jarvis hears "Enter the date the borrower must fix it by"
    When Meera asks Jarvis to prepare:
      | action               | loan       | covenant       | figure | fix_by     | name | covenant_kind | compare  | limit | unit | frequency      | first_test_on | charge_type | amount | due_on     | reason       |
      | add_loan_charge      | Nila Foods |                |        |            |      |               |          |       |      |                |               | Other fee   | 50000  | 2027-04-15 | Site visit   |
      | record_covenant_test | Nila Foods | Debt to EBITDA | 4.6    | 2027-04-30 |      |               |          |       |      |                |               |             |        |            |              |
      | add_loan_covenant    | Nila Foods |                |        |            | DSCR | figure        | at least | 1.25  | x    | every 3 months | 2027-06-30    |             |        |            |              |
    And Meera opens her plan
    Then the plan card shows "Record Debt to EBITDA: breach"
    And the plan card shows "Your firm's loan team is emailed about the breach."
    And the plan card shows "Must be at least 1.25x."
    When Meera presses "Approve 3 steps" on the plan
    Then the plan card shows "3 of 3 done"
    And the covenant "Debt to EBITDA" of the loan of "Nila Foods" has the result "breach"
    And the loan of "Nila Foods" has the charge "other_fee" of 50000

  # H22 — asked for by a click, approved with the passkey; Watch needs nobody's approval
  Scenario: Credit decisions
    Given Nila has its sample loan
    And Orion has its sample loan
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action                  | loan       | decision | reason         | amount |
      | request_credit_decision | Nila Foods | watch    | A slow quarter | 500000 |
    Then Jarvis hears "An amount goes only with a new value or a write-off."
    When Meera asks Jarvis to prepare:
      | action                  | loan           | decision | reason                 |
      | request_credit_decision | Nila Foods     | watch    | A slow quarter         |
      | request_credit_decision | Orion Textiles | default  | Unpaid since September |
    And Meera opens her plan
    Then the plan card shows "It applies at once. Nobody is emailed."
    And the plan card shows "Nothing changes on the loan until it is approved."
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And the loan of "Nila Foods" is on "watch"
    And the loan of "Orion Textiles" is on "performing"
    When Meera asks Jarvis to prepare:
      | action                  | loan           |
      | approve_credit_decision | Orion Textiles |
    And Meera opens her plan
    Then the plan card shows "Unpaid since September"
    And the plan card shows "is taken back out of income. The borrower still owes it."
    When Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the loan of "Orion Textiles" is on "default"

  # H23 — the fund's own borrowing
  Scenario: Money the fund borrowed
    Given the fund has the "INR" facility "Northern Bank" of 100000000
    And Meera uses Jarvis at Alpha Capital
    And Meera has started Jarvis
    And Meera has a passkey "MacBook Touch ID"
    When Meera asks Jarvis to prepare:
      | action                | fund                | amount    | drawn_on   |
      | record_fund_borrowing | Alpha Credit Fund I | 200000000 | 2027-03-31 |
    Then Jarvis hears "is available"
    When Meera asks Jarvis to prepare:
      | action                | fund                | amount   | drawn_on   |
      | record_fund_borrowing | Alpha Credit Fund I | 40000000 | 2027-03-31 |
    And Meera opens her plan
    And Meera presses "Approve 1 step with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "1 of 1 done"
    And the fund has borrowed 40000000 from "Northern Bank"
