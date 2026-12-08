@funds
Feature: Fund ledger — demo fund rake task
  fund_ledger:demo_fund builds a brand-new fund from scratch — LPs, calls, portfolio, distributions, entries, journals,
  the ledger switched on and statements generated for every finished quarter since go-live — for demos on development
  and staging. Clean by default (every check passes); WITH_ISSUES=1 adds problems to the last quarter. Dry run unless
  EXECUTE=1, never in production. Logic: lib/tasks/support/fund_ledger_demo_fund.rb

  Background:
    Given Alpha AIF I is set up for the ledger

  # D1 — Edge case: the dry run only plans; no fund is created
  Scenario: D1 Dry run writes nothing
    When the demo fund task plans an INR fund
    Then the demo fund plan mentions "Clean: every check passes"
    And no demo fund was created

  # D2 — Happy path: a clean INR fund — ledger on, every quarter but the last locked, the last a ready draft with no
  # failed check, no warning and nothing unmapped
  Scenario: D2 Clean INR demo fund
    When the demo fund task builds an INR fund
    Then the demo fund has the ledger on and every quarter but the last locked
    And the last demo quarter is ready with every check passed
    And the demo fund's journals are "approved" only

  # D3 — Happy path: the USD fund uses the VC/PE chart and a January year
  Scenario: D3 Clean USD demo fund
    When the demo fund task builds a USD fund
    Then the demo fund has the ledger on and every quarter but the last locked
    And the last demo quarter is ready with every check passed

  # D4 — Edge case: WITH_ISSUES=1 — the last quarter shows a cash difference and an unmapped entry, and journals wait
  # for approval, sit in draft and are rejected; earlier quarters are still locked
  Scenario: D4 Demo fund with issues
    When the demo fund task builds an INR fund with issues
    Then the demo fund has the ledger on and every quarter but the last locked
    And the last demo quarter shows a cash warning and 1 unmapped entry
    And the demo fund has 1 journal waiting for approval and 2 drafts
