@funds
Feature: Distribution payment to a foreign-currency folio
  A distribution is in the fund's currency. For a folio in another currency the payment's Folio Amount
  is the net payable converted at the exchange rate of the payment date - not an earlier or the latest
  rate. Coverage report: distributions.md gap 4 / row 15.

  Background:
    Given there is a user "first_name=Gita" for an entity "entity_type=Investment Fund;enable_funds=true;currency=USD"
    And the user has role "company_admin"
    And there is a fund "name=Dollar Fund;currency=USD" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there is an exchange rate "from=INR;to=USD;as_of=2020-01-01;rate=0.012" for the entity
    And there is an exchange rate "from=USD;to=INR;as_of=2020-01-01;rate=75" for the entity
    And there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
    And there is an exchange rate "from=USD;to=INR;as_of=2026-01-01;rate=80" for the entity
    And there is an exchange rate "from=USD;to=INR;as_of=2026-06-30;rate=83" for the entity
    And there is an exchange rate "from=USD;to=INR;as_of=2026-09-15;rate=85" for the entity

  # DIST-COV-6 — USD 10,000 to the only (INR) folio, dated 30 Jun 2026: folio amount = 10,000 x 83 = INR 8,30,000 (not x80 or x85)
  Scenario: The folio amount uses the exchange rate of the payment date
    Given I am signed in as the current user
    When I create a distribution on the Classic Form with income 10000 dated "2026-06-30"
    And I open the folio's payment of that distribution
    Then the payment page should show a net payable of 10000 "USD"
    And the payment page should show a folio amount of 830000 "INR"
