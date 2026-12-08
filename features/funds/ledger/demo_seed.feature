@funds
Feature: Fund ledger — demo data rake task
  fund_ledger:seed_demo fills one fund with realistic ledger data so every accounting screen has something to show.
  It is a dry run unless EXECUTE=1 and never runs in production (task 4.4a, added during apply at the user's request).

  Background:
    Given Alpha AIF I is set up for the ledger
    And Golden Capital has a fund "Gamma AIF II" with no statement accounts

  # Dry run: the plan lists what would be added and nothing is written
  Scenario: Demo dry run writes nothing
    When the ledger demo seeder plans "Gamma AIF II"
    Then the demo plan mentions "Apply the indian_aif starter chart"
    And "Gamma AIF II" has nothing from the ledger demo

  # EXECUTE=1: chart, go-live, opening balance, records, journals in every state, ledger on, a cash check warning
  Scenario: Demo data on a fresh INR fund
    Given the entity does not offer the fund ledger
    When the ledger demo seeder runs on "Gamma AIF II"
    Then "Gamma AIF II" has the ledger on with demo journals "2 approved, 1 submitted, 2 draft"
    And the demo quarter of "Gamma AIF II" shows a cash check warning and a balanced Balance Sheet
