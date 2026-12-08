@funds @api @security
Feature: A distribution payment cannot be moved to another distribution over the JSON API
  capital_distribution_id and investor_id are permitted on payment update and are not read-only, so a
  PATCH can re-home a payment onto another distribution (or another firm's), and counter_culture moves
  its amounts with it. The update must be refused or the fields ignored, and every distribution's
  totals must stay as they were. Coverage report: distributions.md gap 2 / row 36.

  Background:
    Given there is a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Acme Growth Fund I;currency=INR" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And another firm "Beta Partners" has a fund with a commitment, a call and a remittance
    And my fund has the approved distributions "Q1 Payout" and "Q2 Payout" for the payment move check
    And "Beta Partners" has an approved distribution for the payment move check
    And I have an API token
    And I note the totals of every distribution for the payment move check

  # DIST-COV-7 — moving a Q1 payment onto Q2 is refused or ignored; Q1 and Q2 totals unchanged
  #   (today it is refused only incidentally: Q2 already has a payment for the same folio, so folio uniqueness gives a 422)
  Scenario: A payment cannot be moved to another distribution of the same fund
    When "me" sends PATCH "/capital_distribution_payments/{q1_payment}.json" with:
      """
      {"capital_distribution_payment": {"capital_distribution_id": {q2_payout}}}
      """
    Then the payment move was refused or ignored, leaving the payment on "Q1 Payout"
    And the totals of every distribution are unchanged after the payment move attempt

  # DIST-COV-8 — moving a payment onto another firm's distribution is refused or ignored; both firms' totals unchanged
  Scenario: A payment cannot be moved to another firm's distribution
    When "me" sends PATCH "/capital_distribution_payments/{q1_payment}.json" with:
      """
      {"capital_distribution_payment": {"capital_distribution_id": {beta_payout}}}
      """
    Then the payment move was refused or ignored, leaving the payment on "Q1 Payout"
    And the totals of every distribution are unchanged after the payment move attempt

  # DIST-COV-9 — re-pointing a payment at another investor is refused or ignored; the payment keeps its investor and totals
  Scenario: A payment cannot be moved to another investor
    When "me" sends PATCH "/capital_distribution_payments/{q1_payment}.json" with:
      """
      {"capital_distribution_payment": {"investor_id": {other_investor}}}
      """
    Then the payment move was refused or ignored, leaving the payment with its investor
    And the totals of every distribution are unchanged after the payment move attempt
