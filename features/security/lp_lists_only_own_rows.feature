@funds @security
Feature: An LP's remittance and distribution payment lists hold only their own rows (coverage review 2026-12-08, access.md gap 3)
  Two LPs in one fund. The LP fund page's Calls and Distributions sections (lazy frames on
  CapitalRemittancesController#index / CapitalDistributionPaymentsController#index, policy_scope →
  for_investor) and the xlsx download of the same lists must show only the signed-in LP's folio.
  Show pages are covered elsewhere (funds/fund_access.feature); this checks the list join.

  Background:
    Given the fund "Sahyadri Fund I" of "Sahyadri Capital" has LPs Kiran and Meera, each with a remittance and a distribution payment

  # FUNDS-COV-5 — Edge case: Kiran's Calls section lists Kiran's remittance, never Meera's
  Scenario: The LP's Calls section lists only their own remittances
    Given I log in as the LP user of "Kiran"
    When I open the Calls section of the fund page as the investor
    Then the Calls section lists only folio "KIRAN-F1"

  # FUNDS-COV-6 — Edge case: Kiran's Distributions section lists Kiran's payment, never Meera's
  Scenario: The LP's Distributions section lists only their own distribution payments
    Given I log in as the LP user of "Kiran"
    When I open the Distributions section of the fund page as the investor
    Then the Distributions section lists only folio "KIRAN-F1"

  # FUNDS-COV-7 — Edge case: the xlsx download of both lists, fetched as Kiran, holds Kiran's folio only
  Scenario: The LP's xlsx downloads of remittances and distribution payments hold only their own rows
    Then the remittances xlsx download of "Kiran" for the fund has only folio "KIRAN-F1"
    And the distribution payments xlsx download of "Kiran" for the fund has only folio "KIRAN-F1"
