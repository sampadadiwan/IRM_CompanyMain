Feature: Fund ledger — legs and figures
  With the ledger on, CapHive works out the other side of every transaction it records and adds approved manual
  journals, so the Balance Sheet balances; the cash check compares the derived bank balance with the bank statement.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2
  Amounts are in ₹ lakh; on-screen messages show rupees. Q1 FY27 = 1 Apr – 30 Jun 2026; go-live 1 Apr 2026.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records

  # H7 — Happy path: the statements run stores the derived Balance Sheet; every check passes
  Scenario: H7 Q1 FY27 statements balance and the cash agrees
    Given an account entry "Non Deal Expense" "Bank Charges" of "0.05" on "2026-06-30"
    And a successful accounting run from "2026-04-01" to "2026-06-30"
    When statements are generated for "2026-04-01" to "2026-06-30"
    Then the statement line for "HDFC Current A/c 0123" is "30.23"
    And the statement line for "Drawdown receivable" is "5"
    And the statement line for "Investments – cost" is "480"
    And the statement line for "Fair value adjustment" is "35"
    And the statement line for "TDS payable u/s 194LBB" is "2"
    And the statement line for "Unit capital contributed" is "550"
    And the statement set check "balance" is "passed"
    And the statement set check "cash" is "passed"

  # H8 — Happy path: an expense paid from the bank takes its other side from Bank
  Scenario: H8 Audit fees reduce the bank
    When I preview Q1 FY27
    Then the ledger figure "Professional fees" is "2"
    And the ledger figure "HDFC Current A/c 0123" is "30.28"

  # H9 — Happy path: a fee owed goes to Fee payable, and the approved payment journal clears it
  Scenario: H9 Management fee owed then paid
    When I preview Q1 FY27
    Then the ledger figure "Management fee" is "4.72"
    And the ledger figure "Management fee payable" is "0"

  # H16 — Happy path: the call is owed from its due date; the collection lands in the bank
  Scenario: H16 Call and collection
    When I preview Q1 FY27
    Then the ledger figure "Drawdown receivable" is "5"
    And the ledger figure "Unit capital contributed" is "550"
    And the ledger figure "Unit capital contributed" for the period is "100"

  # H17 — Happy path: locking with a cash difference keeps the reason with the frozen copy
  Scenario: H17 Lock with a reason
    Given a successful accounting run from "2026-04-01" to "2026-06-30"
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges awaited from bank"
    Then the statement set is locked with reason "Bank charges awaited from bank"

  # E2 — Edge case: the permission turned off while a fund is on gives statements-only figures; back on restores them
  Scenario: E2 Permission off, then on again
    Given the fund ledger permission is off for Golden Capital
    When I preview Q1 FY27
    Then the ledger figure "HDFC Current A/c 0123" is "0"
    When the entity offers the fund ledger again
    And I preview Q1 FY27
    Then the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E14 — Edge case: switching off keeps a locked quarter's frozen figures; a draft regenerates statements-only
  Scenario: E14 Switch off with a locked quarter
    Given a successful accounting run from "2026-04-01" to "2026-06-30"
    When statements are generated for "2026-04-01" to "2026-06-30"
    And Meera locks the statement set with reason "Bank charges awaited from bank"
    And Meera switches the ledger off
    Then the locked statement set still shows "HDFC Current A/c 0123" of "30.28"
    When I preview the ledger from "2026-07-01" to "2026-09-30"
    Then the ledger figure "HDFC Current A/c 0123" is "0"

  # E15 — Edge case: a ledger-off fund never touches the ledger and has no cash check
  Scenario: E15 Ledger off computes exactly as before
    Given the leg deriver is watched
    And Meera switches the ledger off
    When I preview Q1 FY27
    Then the leg deriver was not used
    And the preview has no "cash" check
    And the ledger figure "HDFC Current A/c 0123" is "0"

  # E16 — Edge case: a period ending before go-live is statements-only
  Scenario: E16 Q4 FY26 is statements-only
    When I preview the ledger from "2026-01-01" to "2026-03-31"
    Then the ledger figure "HDFC Current A/c 0123" is "0"
    And the preview has no "cash" check

  # E17 — Edge case: flip sign is applied before the mirror
  Scenario: E17 Expenses stored as negatives
    Given "Professional fees" flips its sign
    And an account entry "Non Deal Expense" "Audit Fees" of "-4" on "2026-06-30"
    When I preview Q1 FY27
    Then the ledger figure "Professional fees" is "2"
    And the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E18 — Edge case: income settles against the bank and adds to it
  Scenario: E18 Interest income adds to the bank
    Given an account entry "Interest" "Bank Interest" of "1.20" on "2026-06-30"
    When I preview Q1 FY27
    Then the ledger figure "Interest income" is "1.2"
    And the ledger figure "HDFC Current A/c 0123" is "31.48"

  # E19 — Edge case: an entry dated before go-live never counts
  Scenario: E19 Pre-go-live audit fee is ignored
    Given an account entry "Non Deal Expense" "Audit Fees" of "3" on "2026-03-15"
    When I preview Q1 FY27
    Then the ledger figure "Professional fees" is "2"
    And the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E20 — Edge case: a draft journal doesn't count
  Scenario: E20 Draft journal excluded
    Given a draft journal dated "2026-06-20" moving "1" out of the bank
    When I preview Q1 FY27
    Then the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E21 — Edge case: a journal waiting for approval doesn't count either
  Scenario: E21 Submitted journal excluded
    Given a submitted journal dated "2026-06-20" moving "1" out of the bank
    When I preview Q1 FY27
    Then the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E35 — Edge case: a call due in the quarter but paid after it stays owed
  Scenario: E35 Payment after quarter end
    Given a call of "20" due "2026-06-25" paid "20" on "2026-07-03"
    When I preview Q1 FY27
    Then the ledger figure "Drawdown receivable" is "25"
    And the ledger figure "HDFC Current A/c 0123" is "30.28"

  # E36 — Edge case: fees called with capital are investors' capital by default
  Scenario: E36 Fee part of capital
    Given Drawdown 3 included a fee of "4"
    When I preview Q1 FY27
    Then the ledger figure "Unit capital contributed" is "550"

  # E37 — Edge case: fees collected for the manager go to Fee payable
  Scenario: E37 Fee collected for the manager
    Given Drawdown 3 included a fee of "4"
    And Meera sets the drawdown fee treatment to "manager"
    When I preview Q1 FY27
    Then the ledger figure "Unit capital contributed" is "546"
    And the ledger figure "Management fee payable" is "4"

  # E38 — Edge case: distribution gross to capital, net from the bank, tax withheld owed
  Scenario: E38 Distribution with TDS
    When I preview Q1 FY27
    Then the ledger figure "Distributions to unitholders" is "-50"
    And the ledger figure "TDS payable u/s 194LBB" is "2"

  # E39 — Edge case: a reinvested part is a new contribution, not cash out
  Scenario: E39 Reinvested distribution
    Given a completed distribution payment on "2026-06-15" of gross "10" with "3" reinvested
    When I preview Q1 FY27
    Then the ledger figure "Distributions to unitholders" is "-60"
    And the ledger figure "Unit capital contributed" is "553"
    And the ledger figure "HDFC Current A/c 0123" is "23.28"

  # E45 — Edge case: purchases and the cost of sales move Investments at cost
  Scenario: E45 Investments at cost
    When I preview Q1 FY27
    Then the ledger figure "Investments – cost" is "480"

  # E46 — Edge case: an exit realises its gain and the earlier paper gain reverses once
  Scenario: E46 Exit of PortCo B
    When I preview Q1 FY27
    Then the ledger figure "Realised gain on investments" is "20"
    And the ledger figure "Fair value adjustment" is "35"
    And the ledger figure "Change in unrealised gain" for the period is "5"

  # E47 — Edge case: a valuation change moves FV adjustment and unrealised gain together
  Scenario: E47 Valuation up 15
    Given the holdings' unrealised gain is "30" on "2026-03-31" and "45" on "2026-06-30"
    When I preview Q1 FY27
    Then the ledger figure "Fair value adjustment" is "45"
    And the ledger figure "Change in unrealised gain" for the period is "15"

  # E48 — Edge case: without a bank statement balance the cash check is skipped, with why
  Scenario: E48 Cash check skipped
    Given there is no bank statement balance entry
    When I preview Q1 FY27
    Then the preview check "cash" is "skipped"
    And the preview check "cash" says "Skipped — no bank statement balance on or before 30/06/2026"

  # X8 — Error case: a period straddling go-live can't be generated
  Scenario: X8 Generate across go-live is refused
    Given a successful accounting run from "2026-01-01" to "2026-06-30"
    When statements are generated for "2026-01-01" to "2026-06-30"
    Then generation is refused with "This period starts before the ledger's go-live (01/04/2026). Generate up to 31/03/2026, or from 01/04/2026."

  # X17 — Error case: an expense account with no rule leaves the Balance check failing, naming it
  Scenario: X17 Directors' fees without a rule
    Given Directors' fees is added after go-live with no rule and "0.80" mapped to it
    When I preview Q1 FY27
    Then the preview check "balance" is "failed"
    And the preview check "balance" says "Directors' fees: ₹80,000.00 has no 'settles against' rule"

  # X18 — Error case: a cash difference warns; locking without a reason is refused
  Scenario: X18 Cash difference warns and needs a reason
    Given a successful accounting run from "2026-04-01" to "2026-06-30"
    When statements are generated for "2026-04-01" to "2026-06-30"
    Then the statement set check "cash" is "warning"
    When Meera locks the statement set with reason ""
    Then locking is refused with "Give a reason (10–500 characters) for locking with a cash difference."

  # E53 — Edge case: payments of a deleted call don't count (the call itself doesn't either)
  Scenario: E53 Deleted call ignored
    Given a call of "20" due "2026-06-25" paid "20" on "2026-06-26"
    And that call is deleted
    When I preview Q1 FY27
    Then the ledger figure "Drawdown receivable" is "5"
    And the ledger figure "HDFC Current A/c 0123" is "30.28"
