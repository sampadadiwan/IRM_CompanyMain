@funds
Feature: Fund ledger — Transactions page (day book; All transactions under Accounts)
  Every transaction a ledger fund's statements count, with both its sides: what it debits and what it credits, always
  for the same total. One account's view is its ledger with a running balance that ends on the statement figure; the
  drill-down popup names each line's other side and opens the whole transaction.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5 (H23–H25, E60–E66)
  Mocks: openspec/changes/fund-ledger-derived/mocks/day_book.html. Amounts are in ₹ lakh; the screen shows rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And Alpha AIF I has its Q1 FY27 records
    And I am logged in as Meera for the ledger

  # H23 — Happy path: from Accounts → All transactions, Q1 FY27 lists 11 transactions, each with its debit and credit
  #       lines, and the page's debits equal its credits
  @rack_test
  Scenario: H23 Every transaction with both sides
    When I open All transactions from the Accounts tab
    And I open the Transactions page from "2026-03-31" to "2026-06-30"
    Then the Transactions page lists 11 transactions
    And the Transactions stats cards count 11 all, 6 from records, 3 entries and 2 journals
    And the transaction "Audited Balance Sheet at 31 Mar 2026" has the lines:
      | account                  | debit | credit |
      | HDFC Current A/c 0123    | 50    |        |
      | Investments – cost       | 400   |        |
      | Fair value adjustment    | 30    |        |
      | Payables                 |       | 5      |
      | Unit capital contributed |       | 450    |
      | Accumulated P&L          |       | 25     |
    And the transaction "Capital call — Drawdown 2026-04-01" has the lines:
      | account                  | debit | credit |
      | Drawdown receivable      | 100   |        |
      | Unit capital contributed |       | 100    |
    And the transaction "Collections — Drawdown 2026-04-01" has the lines:
      | account               | debit | credit |
      | HDFC Current A/c 0123 | 95    |        |
      | Drawdown receivable   |       | 95     |
    And the transaction "Distribution — Distribution 2026-05-25" has the lines:
      | account                      | debit | credit |
      | Distributions to unitholders | 50    |        |
      | HDFC Current A/c 0123        |       | 48     |
      | TDS payable u/s 194LBB       |       | 2      |
    And the transaction "Entry: Non Deal Expense · Audit Fees" has the lines:
      | account               | debit | credit |
      | Professional fees     | 2     |        |
      | HDFC Current A/c 0123 |       | 2      |
    And the transaction "Management fee Q1 paid to manager" has the lines:
      | account                | debit | credit |
      | Management fee payable | 4.72  |        |
      | HDFC Current A/c 0123  |       | 4.72   |
    And the Transactions totals are "921.44" on both sides and "Balanced"

  # H24 — Happy path: the Bank's own ledger — one row per transaction that touches it, its running balance, closing on
  #       the Balance Sheet figure (30.28, as E53)
  @rack_test
  Scenario: H24 One account's ledger
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I filter the Transactions page by account_id "HDFC Current A/c 0123"
    Then the account ledger lists 7 transactions
    And the account ledger balances run "50, 145, 25, 85, 37, 32.28, 30.28"
    And the account ledger of "HDFC Current A/c 0123" closes on its statement figure for "2026-04-01" to "2026-06-30"
    And the "Collections — Drawdown 2026-04-01" row of the account ledger has the other side "Drawdown receivable"

  # H25 — Happy path: the drill-down popup names each line's other side; Both sides opens that whole transaction
  @rack_test
  Scenario: H25 Drill-down shows the other side
    Given a successful accounting run from "2026-04-01" to "2026-06-30"
    And statements are generated for "2026-04-01" to "2026-06-30"
    When I send a direct GET to the drill-down of "HDFC Current A/c 0123"
    Then the drill-down line "Collections — Drawdown 2026-04-01" has the other side "Drawdown receivable"
    And the drill-down line "Sale — PortCo B" has the other side "Investments – cost, Realised gain on investments"
    And the drill-down line "Audit Fees" has the other side "Professional fees"
    When I click Both sides on the drill-down line "Sale — PortCo B"
    Then the Transactions page shows only that one transaction

  # E60 — Edge case: a sale has three lines — cash in, the cost it leaves at, and the gain worked out between them
  @rack_test
  Scenario: E60 A sale's three lines
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    Then the transaction "Sale — PortCo B" has the lines:
      | account                      | debit | credit |
      | HDFC Current A/c 0123        | 60    |        |
      | Investments – cost           |       | 40     |
      | Realised gain on investments |       | 20     |
    And the transaction "Purchase — PortCo A" has the lines:
      | account               | debit | credit |
      | Investments – cost    | 120   |        |
      | HDFC Current A/c 0123 |       | 120    |

  # E61 — Edge case: Source and Search narrow the list; the stats cards keep counting every source
  @rack_test
  Scenario: E61 Source and search filters
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I filter the Transactions page by source "distribution"
    Then the Transactions page lists 1 transaction
    And the Transactions stats cards count 11 all, 6 from records, 3 entries and 2 journals
    When I filter the Transactions page by source "records"
    Then the Transactions page lists 6 transactions
    When I filter the Transactions page by source ""
    And I filter the Transactions page by search "portco"
    Then the Transactions page lists 2 transactions

  # E62 — Edge case: From is never before the go-live eve (the opening balance's date); unknown filters fall back
  @rack_test
  Scenario: E62 Dates before go-live and bad filters
    When I open the Transactions page from "2025-01-01" to "2026-06-30"
    Then the first transaction is dated "2026-03-31"
    And the Transactions page lists 11 transactions
    When I filter the Transactions page by source "bogus"
    Then the Transactions page lists 11 transactions
    When I filter the Transactions page by from "not-a-date"
    Then the first transaction is dated "2026-03-31"

  # E63 — Edge case: an uploaded entry on an account with no settles-against account has one side only; the page says
  #       so and the totals show the difference
  @rack_test
  Scenario: E63 Entry with no other side
    Given the mapping rule "Cash" "Bank Interest" sends entries to "HDFC Current A/c 0123"
    And an account entry "Cash" "Bank Interest" of "1" on "2026-06-30"
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    Then the transaction "Entry: Cash · Bank Interest" shows "Single-sided entry"
    And the Transactions debits are "922.44" and the credits "921.44"

  # E64 — Edge case: Both sides from an account's ledger opens just that transaction
  @rack_test
  Scenario: E64 One transaction
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I filter the Transactions page by account_id "HDFC Current A/c 0123"
    And I click Both sides on the "Distribution 2026-05-25" row of the account ledger
    Then the Transactions page shows only that one transaction
    And the transaction "Distribution — Distribution 2026-05-25" has the lines:
      | account                      | debit | credit |
      | Distributions to unitholders | 50    |        |
      | HDFC Current A/c 0123        |       | 48     |
      | TDS payable u/s 194LBB       |       | 2      |

  # E65 — Edge case: the holdings' valuation change is one transaction on the last date; a range that ends on the
  #       go-live eve has none (the opening balance holds the values then)
  @rack_test
  Scenario: E65 Valuation change
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    Then the transaction "Valuation change since" has the lines:
      | account                   | debit | credit |
      | Fair value adjustment     | 5     |        |
      | Change in unrealised gain |       | 5      |
    When I open the Transactions page from "2026-03-31" to "2026-03-31"
    Then the Transactions page lists 1 transaction
    And the transaction "Valuation change since" is not listed

  # E99 — Edge case: "How was this worked out?" on the valuation change lists each holding at both dates — real
  #       valuations this time (not the stubbed 30 → 35), chosen to give the same figures: Others 360 shares at cost 360,
  #       valued 1.05 a share → paper gain 18 both dates; PortCo B 50 at cost 40, valued 1.04 → 12 at 31 Mar, all sold
  #       20 May → not held at 30 Jun; PortCo A bought 2 May (100 for 120), valued 1.37 on 30 Jun → 17. 30 → 35: change 5,
  #       the transaction's line
  @rack_test
  Scenario: E99 The valuation change, holding by holding
    Given the holdings are valued for real at:
      | company  | date       | per share |
      | Others   | 2026-03-31 | 1.05      |
      | PortCo B | 2026-03-31 | 1.04      |
      | PortCo A | 2026-06-30 | 1.37      |
    When I open how the valuation change was worked out
    Then the explanation lists "Others" with a paper gain of "18" at the opening and "18" at the end
    And the explanation lists "PortCo B" with a paper gain of "12" at the opening and "not held" at the end
    And the explanation lists "PortCo A" with a paper gain of "not held" at the opening and "17" at the end
    And the explanation's holdings add up to "30" at the opening, "35" at the end and a change of "5"

  # E100 — Edge case: an uploaded entry's line is a SUM of entries (same type, name and date), so its record has no
  #        single entry to open: it links to the Account Entries search for exactly the rows summed — the fixture's
  #        Audit Fees 2 and a second upload of 1 with cumulative left blank (both counted: the line is 3), not the
  #        cumulative Audit Fees 5 the same day (the ledger skips it) nor the Audit Fees 7 dated 31 May (its own line)
  @rack_test
  Scenario: E100 An uploaded entry links to the entries it sums
    Given the fund also has the account entries:
      | type             | name       | date       | amount | cumulative |
      | Non Deal Expense | Audit Fees | 2026-06-30 | 1      |            |
      | Non Deal Expense | Audit Fees | 2026-06-30 | 5      | yes        |
      | Non Deal Expense | Audit Fees | 2026-05-31 | 7      | no         |
    When I open how the transaction "Entry: Non Deal Expense · Audit Fees" dated "2026-06-30" was worked out
    Then the explanation's entry name opens the same search
    When I follow the explanation's record link to the account entries
    Then the account entries listed are 2 entries adding up to "3", all dated "2026-06-30"

  # E101 — Edge case: the line is ONE entry (the fixture's Management Fee 4 on 30 Jun), so its name in the record opens
  #        that entry itself, not a search; the button still says "View 1 entry". On the Transactions page the card's
  #        label opens the Account Entries search in a new window (built from the line's key: no query per card)
  @rack_test
  Scenario: E101 A one-entry line links to the entry itself
    When I open how the transaction "Entry: Fees · Management Fee" was worked out
    Then the explanation's entry name opens the "Fees" "Management Fee" entry dated "2026-06-30"
    And the explanation's entries button says "View 1 entry"
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    Then the card "Entry: Fees · Management Fee" opens the account entries search for "Fees" "Management Fee" on "2026-06-30"

  # E66 — Edge case: with the ledger off there is nothing to list; the Accounts tab has no All transactions pill
  @rack_test
  Scenario: E66 Ledger off
    Given the ledger is not on
    When I open the Transactions page with no filters
    Then the Transactions page says the ledger is off
    And the Accounts tab has no All transactions pill

  # E67 — Happy path: Download Excel builds the file in the background, for the page's filters — every transaction
  #       the page lists, one row per line, the same totals
  @rack_test
  Scenario: E67 Download Excel
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I click Download Excel on the Transactions page
    Then the Transactions download lists 11 transactions with "921.44" on both sides
    And the Transactions download has the lines of "Distribution — Distribution 2026-05-25":
      | account                      | debit | credit |
      | Distributions to unitholders | 50    |        |
      | HDFC Current A/c 0123        |       | 48     |
      | TDS payable u/s 194LBB       |       | 2      |

  # E68 — Edge case: with an account chosen the file is that account's ledger, closing on its statement figure
  @rack_test
  Scenario: E68 Download one account's ledger
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I filter the Transactions page by account_id "HDFC Current A/c 0123"
    And I click Download Excel on the Transactions page
    Then the account download of "HDFC Current A/c 0123" has 7 transactions closing at "30.28"

  # E69 — Edge case: with the ledger off there is nothing to download, even by a direct request
  @rack_test
  Scenario: E69 No download while the ledger is off
    Given the ledger is not on
    When I send a direct POST to "download the Transactions"
    Then I see "The ledger is off for this fund, so there are no transactions to download."
    And no Transactions download was made

  # E70 — Edge case: a Source filter on one account's ledger hides rows but keeps each row's true balance and the
  #       account's closing balance
  @rack_test
  Scenario: E70 Filtered account ledger keeps true balances
    When I open the Transactions page from "2026-03-31" to "2026-06-30"
    And I filter the Transactions page by account_id "HDFC Current A/c 0123"
    And I filter the Transactions page by source "trade"
    Then the account ledger lists 2 transactions
    And the account ledger balances run "25, 85"
    And the account ledger of "HDFC Current A/c 0123" closes on its statement figure for "2026-04-01" to "2026-06-30"

  # H42 — Happy path: "How was this worked out?" on a call: the record (the amount called and its Other Fees by name),
  #       the date, the fixed recipe, the fund's accounts and the adjustment that moved the default interest, and under
  #       every line why it is there (the recipe's words)
  @rack_test
  Scenario: H42 How a call was worked out
    Given the fund has an Other fees collected system account
    And Drawdown 3 also charged Other Fees "Default Interest" of "0.5", paid with the call
    And Meera adds the split "call_other_fees" by fee "Default Interest" to "Interest income"
    When I open how the transaction "Capital call — Drawdown 2026-04-01" was worked out
    Then the explanation's record shows "Default Interest" of "0.5"
    And the explanation's adjustments name "Interest income"
    And the line "Interest income" of the explanation says "your adjustment moves it here"
    And the line "Drawdown receivable" of the explanation says "up by the amount called, and Other Fees"
