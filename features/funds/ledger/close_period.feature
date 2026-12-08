@funds
Feature: Fund ledger — Close the period
  With the ledger on, Close the period is the ledger's home (fund-ledger-simplify K1 / K2): the six steps of closing
  the newest statement set — nothing left unrecorded, journals approved, the bank reconciliation, generated, checks,
  lock. The bank reconciliation is laid out as a bank reconciliation statement: the balance as per books, the bank's
  lines the bank statement doesn't show yet (dated after it), and the balance as per bank; a difference no line
  explains gets its own row. Lock asks for a reason only when a check needs one.
  Mock: openspec/changes/fund-ledger-derived/mocks/simplify/01_close.html.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#9-simplified-screens--fund-ledger-simplify
  Amounts are in ₹ lakh; the screen shows rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    And I am logged in as Meera for the ledger

  # H40 — Happy path: the bank statement uploaded is for 31 May; the bank reconciliation adds back the two payments
  #       the bank hasn't shown yet (the 10 Jun fee paid, the 30 Jun audit fee) and nothing is left unexplained
  @rack_test
  Scenario: H40 The bank reconciliation lists what the bank statement doesn't show yet
    Given the bank statement balance upload is "37" on "2026-05-31"
    And statements are generated for "2026-04-01" to "2026-06-30"
    When I open the Close the period tab
    Then the bank reconciliation shows the books at "₹30,28,000.00" and the bank at "₹37,00,000.00"
    And the bank reconciliation adds the payment of "10/06/2026" for "₹4,72,000.00"
    And the bank reconciliation adds the payment of "30/06/2026" for "₹2,00,000.00"
    And the bank reconciliation has no unexplained difference
    And Lock asks why the bank differs

  # H41 — Happy path: the bank statement is for the period end and is ₹5,000 short; no line explains it, so it is its
  #       own row, and Lock asks why
  @rack_test
  Scenario: H41 A difference no line explains is its own row
    Given statements are generated for "2026-04-01" to "2026-06-30"
    When I open the Close the period tab
    Then the bank reconciliation shows an unexplained difference of "₹5,000.00"
    And Lock asks why the bank differs

  # E94 — Edge case: when the bank agrees and no other check asks for one, Lock asks for no reason (the action-summary
  #       popup confirms it instead)
  @rack_test
  Scenario: E94 Lock asks for a reason only when a check needs one
    Given the bank statement balance upload is "30.28" on "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    When I open the Close the period tab
    Then the bank reconciliation step agrees
    And Lock asks for no reason

  # E98 — Edge case: a distribution approved on 20 Jun whose payments are completed only on 5 Jul. The ledger counts a
  #       distribution on each payment's completed date, so the Q1 figures and the bank don't include it; step 1 says so
  #       in one line (the amount, the distribution linked) and stays done — a reminder only, Lock isn't held back
  @rack_test
  Scenario: E98 Close the period reminds about a distribution declared but not yet paid
    Given the bank statement balance upload is "30.28" on "2026-06-30"
    And a distribution of gross "6" approved on "2026-06-20" whose payment is completed on "2026-07-05"
    And statements are generated for "2026-04-01" to "2026-06-30"
    When I open the Close the period tab
    Then step 1 reminds that "₹6,00,000.00" was declared but not yet paid, linking "Distribution 2026-06-20"
    And Lock asks for no reason
