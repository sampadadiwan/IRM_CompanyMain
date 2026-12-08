@funds
Feature: Fund ledger — every event recorded right: Other Fees, stock conversions, splits and event warnings
  The fixed recipes record each CapHive event; a split moves part of one recipe line to an account the fund picks (by a
  fee's name, a number custom field or a choice custom field's value) and never unbalances the transaction. Warnings on
  the statements say what the recipes can't get right on their own; locking with one of them asks for a reason.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#7-splits-and-event-checks--phase-6 (H30–H35,
  E79–E85, E91, X28); the event-by-event mapping: docs/modules/accounting/fund_ledger_event_mapping.md
  Amounts are in ₹ lakh.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records

  # E79 — Edge case: Other Fees are charged on top of the call — owed from the due date, held in Other fees collected;
  #       paying them leaves nothing owed (before: the receivable went below zero by the fees)
  Scenario: E79 Other Fees on a call
    Given the fund has an Other fees collected system account
    And Drawdown 3 also charged Other Fees "Default Interest" of "0.5", paid with the call
    When I preview Q1 FY27
    Then the ledger figure "Drawdown receivable" is "5"
    And the ledger figure "Other fees collected" is "0.5"
    And the ledger figure "HDFC Current A/c 0123" is "30.78"
    And the preview check "balance" is "passed"

  # E97 — Edge case: the call page breaks Other Fees down by fee name, as the remittance page does, so a fee an
  #       adjustment moves (Default Interest → Interest income) can be found on the call (before: only the total)
  @javascript
  Scenario: E97 The capital call shows its Other Fees by name
    Given Drawdown 3 also charged Other Fees "Default Interest" of "0.5", paid with the call
    And Drawdown 3's call totals its Other Fees as CapHive's counters do
    And I am logged in as Meera for the ledger
    When I open Drawdown 3's capital call
    Then the call's Other Fees show "Default Interest (1 investor)" of "₹50,000.00"

  # E81 — Edge case: Other fees collected is needed at switch-on only when a call since go-live charged Other Fees
  Scenario: E81 Other fees collected is needed only with Other Fees
    Then the gap list does not name "Other fees collected"
    When Drawdown 3 also charged Other Fees "Default Interest" of "0.5", paid with the call
    Then the gap list names "Other fees collected"

  # E80 — Edge case: a stock conversion's new row carries the converted cost — not a second purchase
  Scenario: E80 Stock conversion is not a purchase
    Given PortCo A's purchase is converted into 200 shares on "2026-06-01"
    When I preview Q1 FY27
    Then the ledger figure "HDFC Current A/c 0123" is "30.28"
    And the ledger transaction "Purchase — PortCo A" appears once

  # H30 — Happy path: carry kept back from a distribution (an Expense fee) is split by the fee's name to Carry payable,
  #       instead of the manager's Fee payable; the bank and the transaction's balance don't change
  Scenario: H30 Split an Expense fee to Carry payable
    Given "Carry payable" is a liability account of the fund
    And a completed distribution payment on "2026-06-05" of gross "10", net "9", keeping back "1" for the Expense fee "Carry Paid in distribution"
    When Meera adds the split "distribution_deductions" by fee "Carry Paid in distribution" to "Carry payable"
    And I preview Q1 FY27
    Then the ledger figure "Carry payable" is "1"
    And the ledger figure "Management fee payable" is "0"
    And the ledger figure "HDFC Current A/c 0123" is "21.28"
    And the preview check "balance" is "passed"
    And the ledger transaction "Distribution — Distribution 2026-06-05" has the lines:
      | account                      | lakh |
      | Distributions to unitholders | -10  |
      | HDFC Current A/c 0123        | -9   |
      | Carry payable                | 1    |
    And the preview has no "fl_unexplained_deductions" check

  # H31 — Happy path: an Other Fee that is the fund's own income (default interest) is split by name to an income account
  Scenario: H31 Split an Other Fee to income
    Given the fund has an Other fees collected system account
    And Drawdown 3 also charged Other Fees "Default Interest" of "0.5", paid with the call
    When Meera adds the split "call_other_fees" by fee "Default Interest" to "Interest income"
    And I preview Q1 FY27
    Then the ledger figure "Interest income" is "0.5"
    And the ledger figure "Other fees collected" is "0"
    And the ledger figure "Drawdown receivable" is "5"
    And the preview check "balance" is "passed"

  # H32 — Happy path: tax kept back but recorded in a number custom field ("tds"), not as a Tax fee, is split to the
  #       TDS payable by that field
  Scenario: H32 Split by a number custom field
    Given a completed distribution payment on "2026-06-05" of gross "10", net "9.8", with "tds" = "20,000"
    When I preview Q1 FY27
    Then the ledger figure "Management fee payable" is "0.2"
    And the preview check "fl_unexplained_deductions" says "₹20,000.00 deducted from distributions in this period isn't explained"
    When Meera adds the split "distribution_deductions" by amount "tds" to "TDS payable u/s 194LBB"
    And I preview Q1 FY27
    Then the ledger figure "TDS payable u/s 194LBB" is "2.2"
    And the ledger figure "Management fee payable" is "0"
    And the preview has no "fl_unexplained_deductions" check

  # H33 — Happy path: a choice custom field (Distribution Type) moves whole distributions to their own capital account
  Scenario: H33 Split by a choice custom field
    Given "Return of capital" is a capital account of the fund
    And a completed distribution payment on "2026-06-05" of gross "10", net "10", with "distribution_type" = "Return of capital"
    When Meera adds the split "distribution_gross" by "distribution_type" = "return of capital" to "Return of capital"
    And I preview Q1 FY27
    Then the ledger figure "Return of capital" is "-10"
    And the ledger figure "Distributions to unitholders" is "-50"
    And the preview check "balance" is "passed"

  # E82 — Edge case: a split never takes more than its line has — the rest stays, and the statements say so
  Scenario: E82 A split bigger than its line is capped
    Given a completed distribution payment on "2026-06-05" of gross "10", net "9.8", with "tds" = "5,00,000"
    When Meera adds the split "distribution_deductions" by amount "tds" to "TDS payable u/s 194LBB"
    And I preview Q1 FY27
    Then the ledger figure "TDS payable u/s 194LBB" is "2.2"
    And the ledger figure "Management fee payable" is "0"
    And the preview check "fl_split_misfit" says "₹4,80,000.00 from splits didn't fit"
    And the preview check "balance" is "passed"

  # E83 — Edge case: a payment that paid more than gross after tax has negative deductions — no split applies to it,
  #       and the statements warn
  Scenario: E83 Negative deductions
    Given a completed distribution payment on "2026-06-05" of gross "10", net "10.5", with "tds" = "10,000"
    When Meera adds the split "distribution_deductions" by amount "tds" to "TDS payable u/s 194LBB"
    And I preview Q1 FY27
    Then the ledger figure "TDS payable u/s 194LBB" is "2"
    And the preview check "fl_negative_deductions" says "1 distribution payment paid more than gross after tax"

  # E85 — Edge case: dividends or interest received from portfolio companies aren't read by any recipe — the
  #       statements say so
  Scenario: E85 Portfolio income received
    Given PortCo A paid a dividend of "1.5" on "2026-06-20"
    When I preview Q1 FY27
    Then the preview check "fl_portfolio_income" says "1 portfolio income receipt (₹1,50,000.00)"

  # E91 — Edge case: a holding bought this quarter has no valuation until the quarter end — the ledger carries it at
  #       cost instead of failing, and the statements say so (before: "No valuation found for PortCo A…")
  #       The shared Q1 records fix the holdings' fair value (FundLedgerLegDeriver#unrealised_at is stubbed), so the
  #       figure itself isn't asserted here: the preview runs, PortCo A has no valuation (the "carry at cost" test), and
  #       the statements say so
  Scenario: E91 Holding bought but not valued yet
    When I preview the ledger from "2026-04-01" to "2026-05-31"
    Then "PortCo A" has no valuation on "2026-05-31", so it is carried at cost
    And the preview check "fl_unvalued_holdings" says "and PortCo A (Equity) have no valuation on or before"

  # H34 — Happy path (Q3): locking statements with a ledger warning asks for a reason, kept with the frozen copy
  Scenario: H34 Lock with a ledger warning
    Given a completed distribution payment on "2026-06-05" of gross "10", net "9.8", with "tds" = "20,000"
    And there is no bank statement balance entry
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason ""
    Then locking is refused with "Give a reason (10–500 characters) for locking with these ledger warnings."
    When Meera locks the statement set with reason "TDS recorded in a custom field; split set up next quarter"
    Then the statement set is locked with reason "TDS recorded in a custom field; split set up next quarter"

  # H35 — Happy path: Accounts → How CapHive records events shows each event's lines in the fund's account names; an
  #       adjustment (split) is added from the line it changes (Adjust) and listed right under it
  @rack_test
  Scenario: H35 How each event is recorded, and adding a split
    Given "Carry payable" is a liability account of the fund
    And I am logged in as Meera for the ledger
    When I open How CapHive records events
    Then the event "distribution" records "Management fee payable"
    And the event "distribution" records "TDS payable u/s 194LBB"
    And How CapHive records events lists "Stock conversion" as not recorded
    When I add a split on "distribution_deductions" by fee "Carry Paid in distribution" to "Carry payable"
    Then the line "distribution_deductions" lists the split "Expense fee \"Carry Paid in distribution\" → Carry payable"

  # X28 — Error case: a read-only user can't add a split, even by a direct request
  @rack_test
  Scenario: X28 Read-only user can't add a split
    Given Priya has read-only access to Alpha AIF I
    And I am logged in as Priya for the ledger
    When I send a direct POST to "new split"
    Then the ledger request is refused
    And the fund has no splits
