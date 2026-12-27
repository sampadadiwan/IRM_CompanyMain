# Investors, commitments, the portfolio and reminders by plan: what the card says, what is saved, and what is refused.
# The tool calls are posted as the panel posts them; Gemini is never called. Worked examples: docs/modules/ai/jarvis/jarvis_actions_design.md
@jarvis @ai @jarvis_plans @javascript
Feature: Jarvis plans for investors, the portfolio and reminders

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And "Demo Fund II" has these commitments:
      | investor       | crore |
      | Arora Holdings | 6     |
      | Bluepeak       | 4     |
    And "Demo Fund II" holds 1000 units of "Kirana Foods", bought for 5000000
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H10, D3 — a new investor and their commitment, one click
  Scenario: A new investor and their commitment
    When Meera asks Jarvis to prepare:
      | action             | name         | category | email             | fund         | investor | amount   | folio_id |
      | create_stakeholder | Arora Family | LP       | family@arora.test |              |          |          |          |
      | create_commitment  |              |          |                   | Demo Fund II | step 1   | 20000000 | DC-90    |
    Then there is no stakeholder "Arora Family", nor an account for "family@arora.test"
    When Meera opens her plan
    Then the plan card shows "You already have Arora Holdings. Check that this is someone else."
    And the plan card shows "Create Arora Family's commitment to Demo Fund II"
    And the plan card shows "The investor gets access to Demo Fund II. Nobody is emailed."
    When Meera presses "Approve 2 steps" on the plan
    Then the plan card shows "2 of 2 done"
    And there is a stakeholder "Arora Family" of "LP"
    And "Arora Family" has committed 20000000 to "Demo Fund II"

  # E15 — a call's shares can't be worked out before the commitment exists; E4 — what is missing is asked for
  Scenario: What can't be in one plan, and what is missing
    When Meera asks Jarvis to prepare:
      | action              | fund         | investor | amount   | folio_id | percentage | due        |
      | create_commitment   | Demo Fund II | Bluepeak | 20000000 | DC-90    |            |            |
      | create_capital_call | Demo Fund II |          |          |          | 10         | 2027-03-15 |
    Then Jarvis hears "Its amounts depend on the commitment step 1 makes."
    And no plan exists
    When Meera asks Jarvis to prepare:
      | action            | fund         | investor     | amount   |
      | create_commitment | Demo Fund II | Bluepeak     | 20000000 |
    Then Jarvis hears "What is the folio ID?"
    When Meera asks Jarvis to prepare:
      | action            | fund         | investor     | amount   | folio_id |
      | create_commitment | Demo Fund II | Kirana Foods | 20000000 | DC-90    |
    Then Jarvis hears "Kirana Foods is a portfolio company, not an investor in funds."
    When Meera asks Jarvis to prepare:
      | action             | name     | category | email             |
      | create_stakeholder | Bluepeak | Friend   | other@peak.test   |
    Then Jarvis hears "There is no category Friend."
    And no plan exists

  # E17 — a step whose card an earlier step would make untrue
  Scenario: Steps that would change each other's figures
    When Meera asks Jarvis to prepare:
      | action              | fund         | investor | amount   | folio_id | percentage | due        |
      | create_capital_call | Demo Fund II |          |          |          | 10         | 2027-03-15 |
      | create_commitment   | Demo Fund II | Bluepeak | 20000000 | DC-90    |            |            |
    Then Jarvis hears "Create the commitment first, and raise the call in a second plan."
    When Meera asks Jarvis to prepare:
      | action                      | fund         | company      | deal | quantity | amount  | investment_date |
      | record_portfolio_investment | Demo Fund II | Kirana Foods | buy  | 500      | 3000000 | 2026-06-01      |
      | record_portfolio_investment | Demo Fund II | Kirana Foods | sell | 200      | 1500000 | 2026-07-01      |
    Then Jarvis hears "Record this one in a second plan, once that is saved."
    And no plan exists

  # H11 — a stakeholder's details, before and after
  Scenario: Renaming a stakeholder
    When Meera asks Jarvis to prepare:
      | action             | investor | name             | city   |
      | update_stakeholder | Bluepeak | Bluepeak Capital | Mumbai |
    And Meera opens her plan
    Then the plan card shows "The new name is also shown on their commitments, calls and distributions."
    When Meera presses "Approve 1 step" on the plan
    Then the plan card shows "1 of 1 done"
    And the stakeholder "Bluepeak Capital" is in "Mumbai"

  # H12 — a valuation, a purchase, income and a scenario
  Scenario: Recording what happened in the portfolio
    When Meera asks Jarvis to prepare:
      | action                      | fund         | company      | deal | quantity | amount  | investment_date | price_per_unit | valuation_date | payment_date | name       |
      | record_portfolio_investment | Demo Fund II | Kirana Foods | buy  | 500      | 3000000 | 2026-06-01      |                |                |              |            |
      | record_valuation            |              | Kirana Foods |      |          |         |                 | 7000           | 2026-09-30     |              |            |
      | record_portfolio_cashflow   | Demo Fund II | Kirana Foods |      |          | 250000  |                 |                |                | 2026-10-05   |            |
      | create_fund_scenario        | Demo Fund II |              |      |          |         |                 |                |                |              | Slow exits |
    Then "Demo Fund II" holds 1000 units of "Kirana Foods"
    When Meera opens her plan
    Then the plan card shows "Buy 500 units of Kirana Foods for Demo Fund II"
    And the plan card shows "Demo Fund II holds 1,000 units now, and 1,500 afterwards."
    And the plan card shows "Value Kirana Foods at INR 7,000 a unit"
    When Meera presses "Approve 4 steps" on the plan
    Then the plan card shows "4 of 4 done"
    And "Demo Fund II" holds 1500 units of "Kirana Foods"
    And "Kirana Foods" is valued at 7000 a unit on "2026-09-30"
    And "Demo Fund II" received 250000 of income from "Kirana Foods"
    And "Demo Fund II" has the scenario "Slow exits"

  # E16 — more units than the fund holds
  Scenario: Selling more than is held
    When Meera asks Jarvis to prepare:
      | action                      | fund         | company      | deal | quantity | amount   | investment_date |
      | record_portfolio_investment | Demo Fund II | Kirana Foods | sell | 5000     | 90000000 | 2026-06-01      |
    Then Jarvis hears "Sell quantity is greater than net position 1000"
    And no plan exists

  # H13, D10 — reminders already drafted in the Outbox, sent as a step
  Scenario: Sending drafted reminders with a follow-up task
    Given Demo Capital's Call 4 with 2 unpaid remittances
    And Meera has a passkey "MacBook Touch ID"
    When Jarvis drafts the reminders for Call 4
    And Meera asks Jarvis to send those reminders and give Meera the task "Check who paid"
    And Meera opens her plan
    Then the plan card shows "Send 2 reminders from the Outbox"
    And the plan card shows "Passkey needed: step 1 emails investors."
    When Meera presses "Approve 2 steps with passkey" on the plan
    And Meera signs the plan popup with her passkey
    Then the plan card shows "2 of 2 done"
    And 2 reminders of the batch are approved or sent
    And there is a task "Check who paid"
