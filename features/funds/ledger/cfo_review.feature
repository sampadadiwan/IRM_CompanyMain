@funds
Feature: Fund ledger — the books across periods: continuity, support as locked, trial balance
  From the CFO review (docs/modules/accounting/fund_ledger_cfo_review.md A1, A3, C1, C2, D1): a period must start where
  the last locked one ended; what was locked keeps its support for good; the trial balance reconciles every account to
  the statements; journals are typed as debits and credits; the lock reason travels with the downloads.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#8-cfo-review--phase-7 (H36, H37, E86–E90, X29)
  Amounts are in ₹ lakh.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records
    And a successful accounting run from "2026-04-01" to "2026-06-30"

  # E86 — Edge case: a correction to a locked quarter breaks the next quarter's continuity — the next quarter can't be
  #       locked until the accountant decides where the difference belongs
  Scenario: E86 A correction after the lock breaks continuity
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges booked next quarter"
    And the April collection is corrected to "90"
    And a successful accounting run from "2026-07-01" to "2026-09-30"
    And statements are generated for "2026-07-01" to "2026-09-30"
    Then the statement set check "continuity" is "failed"
    And the statement set check "continuity" says "HDFC Current A/c 0123: opening ₹25,28,000.00, but 01/04/2026 – 30/06/2026 was locked with closing ₹30,28,000.00"
    And the statement set check "continuity" says "Drawdown receivable: opening ₹10,00,000.00"
    When Meera locks the statement set with reason "Correction booked in the wrong quarter"
    Then locking is refused with "Checks must pass before locking: Continuity failed."

  # E87 — Edge case: with nothing changed the next quarter starts where the last ended; the first quarter has no
  #       locked set before it, so the check is skipped
  Scenario: E87 Continuity passes, and is skipped for the first period
    When statements are generated for "2026-04-01" to "2026-06-30"
    Then the statement set check "continuity" is "skipped"
    When Meera locks the statement set with reason "Bank charges booked next quarter"
    And a successful accounting run from "2026-07-01" to "2026-09-30"
    And statements are generated for "2026-07-01" to "2026-09-30"
    Then the statement set check "continuity" is "passed"

  # H36 — Happy path: the trial balance — opening, the period's debits and credits, closing — reconciles every account to
  #       the statements, and balances
  Scenario: H36 Trial balance
    When statements are generated for "2026-04-01" to "2026-06-30"
    Then the trial balance row "HDFC Current A/c 0123" is opening Dr "50", debits "155", credits "174.72", closing Dr "30.28"
    And the trial balance row "Unit capital contributed" is opening Cr "450", debits "0", credits "100", closing Cr "550"
    And every trial balance row reconciles with nothing not itemised
    And the trial balance totals balance
    And the statements Excel has the sheets "Trial balance, Ledger, Income by tax type"

  # E89 — Edge case: locking files the ledger support as locked — statements, trial balance and every transaction —
  #       in a private folder; the lock reason is printed with the checks (review D1)
  Scenario: E89 Support filed at lock
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges booked next quarter"
    Then the statement set has its ledger support as locked
    And the ledger support has the sheets "Checks, Trial balance, Ledger, Income by tax type, Transactions"
    And the ledger support's Checks sheet says "reason: Bank charges booked next quarter"
    And the ledger support's Transactions sheet lists "Distribution — Distribution 2026-05-25"
    And the ledger support is in a folder with no access rights

  # E90 — Edge case: the locked statement page offers the support; on a locked set changed since, the drill-down says its
  #       lines are today's and links the support
  @rack_test
  Scenario: E90 Support on the locked statement page
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges booked next quarter"
    And the April collection is corrected to "90"
    # "Changed since locked" is stored by the change check (nightly / Check now), never worked out on page view
    And the nightly change check runs
    And I am logged in as Meera for the ledger
    When I open the statement set as Meera
    Then I see the Ledger support as locked button
    When I click the "HDFC Current A/c 0123" figure for the balance column
    Then the drill-down says its lines are today's

  # X29 — Error case: another firm's user can't fetch the support, even by a direct request
  @rack_test
  Scenario: X29 Another firm's user can't fetch the support
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges booked next quarter"
    And Omar is an admin of Silver Partners with fund Silver Fund I
    And I am logged in as Omar for the ledger
    When I send a direct GET to "the ledger support"
    Then the ledger request is refused

  # H37 — Happy path: a journal typed as Debit / Credit on the form (non-JS post) is stored in each account's natural
  #       sign; a line with both is netted
  @rack_test
  Scenario: H37 Debit and credit on the journal form
    Given I am logged in as Meera for the ledger
    When I post a new journal with lines:
      | account                | debit  | credit |
      | Management fee payable | 472000 |        |
      | HDFC Current A/c 0123  | 100    | 472100 |
    Then the journal's lines are:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
