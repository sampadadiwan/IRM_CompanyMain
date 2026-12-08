@funds
Feature: Allocation runs — folio amounts and re-runs after a data change
  An uploaded fund-level account entry is split to the folios by an AllocateAccountEntry formula, run from the
  Allocate screen. Each folio's entry carries its own share, in the fund's currency and in the folio's currency,
  and a re-run after the data under the formula changed replaces the shares instead of adding to them.
  Coverage review 2026-12-08 (allocation runs / fund formulas), gaps C6 and C23.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Coverage Fund;currency=INR;unit_types=A" for the entity
    And the allocation coverage ledger is empty

  # ALLOC-COV-1 — a fund-level entry uploaded WITH "Amount (Folio Currency)" gives each folio its own share
  #   in folio currency (converted), not the fund-level folio amount copied to every folio
 @allocation_coverage
  Scenario: ALLOC-COV-1 An uploaded fund-level entry with a folio-currency amount is allocated per folio in each folio's currency
    Given the allocation coverage exchange rate is 1 "USD" = 80 "INR"
    And the allocation coverage fund has folio "A" in "INR" committing "1000000"
    And the allocation coverage fund has folio "B" in "USD" committing "12500"
    And an uploaded fund-level "Audit Fees" of "100000" with "Amount (Folio Currency)" "100000" in the period
    And the allocation coverage fund has an "AllocateAccountEntry-Name" formula "Audit Fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And folio "A" shows "Audit Fees" with amount "50000" and folio amount "50000"
    And folio "B" shows "Audit Fees" with amount "50000" and folio amount "625"
    And the allocated "Audit Fees" amounts tie to the fund entry in both currencies

  # ALLOC-COV-2 — re-running a period after a commitment changed moves the shares to the new ratio, and the
  #   first run's rows are replaced (one row per folio, all from the latest run)
  @allocation_coverage
  Scenario: ALLOC-COV-2 Re-running a quarter after a commitment top-up re-splits the entry and leaves no stale rows
    Given the allocation coverage fund has folio "A" in "INR" committing "1000000"
    And the allocation coverage fund has folio "B" in "INR" committing "1000000"
    And an uploaded fund-level "Legal" of "90000" in the period
    And the allocation coverage fund has an "AllocateAccountEntry-Name" formula "Legal" with formula:
      """
      fund_account_entry.amount_cents * capital_commitment.committed_amount_cents / @fund.capital_commitments.sum(:committed_amount_cents)
      """
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And folio "A" shows "Legal" with amount "45000" and folio amount "45000"
    And folio "B" shows "Legal" with amount "45000" and folio amount "45000"
    Given folio "B" is topped up by "1000000" through a commitment adjustment
    When I re-run this quarter from the Allocate screen, confirming the replace popup
    Then the allocation coverage run succeeded
    And folio "A" shows "Legal" with amount "30000" and folio amount "30000"
    And folio "B" shows "Legal" with amount "60000" and folio amount "60000"
    And folio "A" has exactly 1 "Legal" row in the period
    And folio "B" has exactly 1 "Legal" row in the period
    And every "Legal" row in the period belongs to the latest run
