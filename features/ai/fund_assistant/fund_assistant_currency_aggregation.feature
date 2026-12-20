@ai
Feature: FundAssistant currency-aware aggregation
  As a fund manager asking the Fund Assistant for totals across funds
  I want sums of money fields to never silently mix currencies
  So that "what's the total called amount" gives a trustworthy number, not USD cents plus
  EUR cents added together as if they were the same unit

  Background:
    Given there is a user "first_name=FM-Analyst" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And the user has the company_admin role

  Scenario: Summing a money field across funds sharing one currency returns a single total with its currency
    Given there is a capital call of 100000 cents in a fund with currency "USD"
    And there is a capital call of 50000 cents in another fund with currency "USD"
    When I sum capital calls by "call_amount"
    # Totals are in MAJOR units with the figure formatted (Dec 19, 2026: they were returned in cents, 100 times the real amount)
    Then the sum result should be a single total of 1500 with currency "USD"
    And the sum result shows "$1,500.00"

  Scenario: Summing a money field across funds with different currencies returns a per-currency breakdown instead of one misleading total
    Given there is a capital call of 100000 cents in a fund with currency "USD"
    And there is a capital call of 50000 cents in another fund with currency "INR"
    When I sum capital calls by "call_amount"
    Then the sum result should report separate totals for "USD" and "INR" instead of one blended number

  Scenario: Commitments in INR and USD funds are never added together
    Given there is a commitment of 100000 rupees in an "INR" fund with folio currency "INR"
    And there is a commitment of 500 rupees in an "USD" fund with folio currency "INR"
    When I sum capital commitments by "committed_amount"
    Then the sum result should report separate totals for "USD" and "INR" instead of one blended number

  # folio_* columns are stored in the folio's currency, not the fund's
  Scenario: A folio amount is split by the folio's currency
    Given there is a commitment of 100000 rupees in an "INR" fund with folio currency "INR"
    And there is a commitment of 500 rupees in an "INR" fund with folio currency "USD"
    When I sum capital commitments by "folio_committed_amount"
    Then the sum result should report separate totals for "USD" and "INR" instead of one blended number
    When I group capital commitments by "fund_id" summing "folio_committed_amount"
    Then each commitment group carries its own currency

  # Call 1000 each: A paid and unverified, B paid nothing, C paid 400 verified
  Scenario: Outstanding and money received but not verified are figured by the server
    Given a call where one investor paid unverified, one paid nothing and one paid part
    When I sum capital remittances by "outstanding"
    Then the sum result should be a single total of 1600 with currency "INR"
    When I sum capital remittances by "unverified_collected"
    Then the sum result should be a single total of 1000 with currency "INR"
    When I list capital remittances with outstanding over 10
    Then the remittances listed are "LP B, LP C"
    # The overdue question as the ontology tells the model to ask it
    When I list capital remittances owing on calls already due
    Then the remittances listed are "LP B, LP C"
    When I group capital remittances by "fund_id" summing "outstanding"
    Then the grouped total is 1600 in "INR"
    And the remittance payments and fund units sums are not marked currency_unresolved
