@funds
Feature: Fund ledger — manual journals from Excel, and Setup's help on system accounts
  Many journals at once from a spreadsheet through the standard upload: one row per line, rows with the same Journal
  Ref make one journal, Debit and Credit columns. A journal is imported whole or not at all; imported journals wait for
  approval by someone other than the uploader. ⚙ Setup explains what CapHive fills itself and what is yours.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5 (H26–H28, E71–E77, X26, X27)
  Amounts in the spreadsheets are rupees; journal lines are checked in ₹ lakh, in each account's natural sign.

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set

  # H26 — Happy path: two journals from one file arrive waiting for approval; debits / credits become each account's
  #       natural sign; the FundAccounting approver hears once for the whole file
  Scenario: H26 Import two journals
    When Meera imports journals:
      | ref | date       | kind    | description    | account                | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables               | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123  |        | 200000 |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | TDS payable u/s 194LBB | 200000 |        |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | HDFC Current A/c 0123  |        | 200000 |
    Then the import has 0 failed rows of 4
    And journal "J-1" was imported waiting for approval with lines:
      | account               | lakh |
      | Payables              | -2   |
      | HDFC Current A/c 0123 | -2   |
    And every row of "J-1" in the Results file says Success
    And Ravi has 1 fund ledger notification
    And Ravi's fund ledger notification says "2 journal vouchers imported by Meera Golden for Alpha AIF I are waiting for your approval"
    And Kiran has 0 fund ledger notifications

  # H27 — Happy path: the uploader is the preparer, so someone else approves (maker–checker, as typed journals)
  Scenario: H27 The uploader can't approve
    When Meera imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    Then Meera is the preparer of journal "J-1"
    When Meera approves journal "J-1"
    Then approving was refused with "You prepared this journal, so someone else must approve it"
    When Ravi approves journal "J-1"
    Then journal "J-1" is "Approved"

  # E71 — Edge case: a journal that doesn't balance is left out whole — each of its rows says why — and the others import
  Scenario: E71 Whole journal or nothing
    When Meera imports journals:
      | ref | date       | kind    | description    | account                | debit  | credit    |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables               | 200000 |           |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123  |        | 200000    |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | TDS payable u/s 194LBB | 200000 |           |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | HDFC Current A/c 0123  |        | 199999.70 |
    Then the import has 2 failed rows of 4
    And journal "J-2" was not imported
    And every row of "J-2" in the Results file says "Journal J-2 not imported: Lines don't balance"
    And every row of "J-1" in the Results file says Success

  # E72 — Edge case: rows of one journal must share its date (and kind and description)
  Scenario: E72 Rows of one journal with different dates
    When Meera imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-3 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 |        |
      | J-3 | 2026-07-16 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    Then the import has 2 failed rows of 2
    And every row of "J-3" in the Results file says "its rows have different dates"

  # E73 — Edge case: accounts match by name, ignoring capitals and extra spaces; a name the fund doesn't have is refused
  Scenario: E73 Account names
    When Meera imports journals:
      | ref | date       | kind    | description    | account                | debit  | credit |
      | J-4 | 2026-07-15 | Payment | Audit fee paid | payables               | 200000 |        |
      | J-4 | 2026-07-15 | Payment | Audit fee paid | hdfc current  a/c 0123 |        | 200000 |
      | J-5 | 2026-07-15 | Payment | Legal fee paid | Payables               | 50000  |        |
      | J-5 | 2026-07-15 | Payment | Legal fee paid | HDFC bank              |        | 50000  |
    Then the import has 2 failed rows of 4
    And journal "J-4" was imported waiting for approval with lines:
      | account               | lakh |
      | Payables              | -2   |
      | HDFC Current A/c 0123 | -2   |
    And every row of "J-5" in the Results file says "account 'HDFC bank' isn't one of this fund's accounts"

  # E74 — Edge case: a line has its amount in Debit or in Credit, not both
  Scenario: E74 Debit and Credit on one line
    When Meera imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-6 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 | 200000 |
      | J-6 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    Then the import has 2 failed rows of 2
    And every row of "J-6" in the Results file says "each line needs an amount in Debit or in Credit, not both"

  # E75 — Edge case: uploading the same file again can't create the journals twice
  Scenario: E75 Same file twice
    When Meera imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    And Meera imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    Then the import has 2 failed rows of 2
    And every row of "J-1" in the Results file says "This Journal Ref was already imported (journal #"

  # E76 — Edge case: the opening balance — the long audited Balance Sheet — can be imported, under the form's rules
  Scenario: E76 Opening balance from Excel
    When Meera imports journals:
      | ref | date       | kind            | description                  | account                  | debit   | credit  |
      | OB  | 2026-03-31 | Opening balance | Audited Balance Sheet FY26   | HDFC Current A/c 0123    | 5000000 |         |
      | OB  | 2026-03-31 | Opening balance | Audited Balance Sheet FY26   | Investments – cost       | 4500000 |         |
      | OB  | 2026-03-31 | Opening balance | Audited Balance Sheet FY26   | Payables                 |         | 500000  |
      | OB  | 2026-03-31 | Opening balance | Audited Balance Sheet FY26   | Unit capital contributed |         | 9000000 |
    Then the import has 0 failed rows of 4
    And journal "OB" was imported waiting for approval with lines:
      | account                  | lakh |
      | HDFC Current A/c 0123    | 50   |
      | Investments – cost       | 45   |
      | Payables                 | 5    |
      | Unit capital contributed | 90   |

  # X26 — Error case: a read-only user's upload creates nothing; every row says why
  Scenario: X26 Read-only user's upload
    Given Priya has read-only access to Alpha AIF I
    When Priya imports journals:
      | ref | date       | kind    | description    | account               | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables              | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123 |        | 200000 |
    Then the import has 2 failed rows of 2
    And journal "J-1" was not imported
    And every row of "J-1" in the Results file says "You can't create journal vouchers for this fund"

  # X27 — Error case: "Delete Imported Data" takes back only what isn't approved — an approved journal is final
  Scenario: X27 Deleting an upload's data keeps approved journals
    When Meera imports journals:
      | ref | date       | kind    | description    | account                | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables               | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123  |        | 200000 |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | TDS payable u/s 194LBB | 200000 |        |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | HDFC Current A/c 0123  |        | 200000 |
    And Ravi approves journal "J-1"
    And the imported data of the upload is deleted
    Then journal "J-1" is "Approved"
    And journal "J-2" was not imported

  # E77 — Edge case: Import from Excel opens the standard upload page with this import's help and sample file; the
  #       journals list can show one upload's journals, each marked Imported
  @rack_test
  Scenario: E77 Import from Excel screens
    Given Meera may upload files
    And I am logged in as Meera for the ledger
    When I click Import from Excel on the journals list
    Then I see the journal upload page with its help
    When Meera imports journals:
      | ref | date       | kind    | description    | account                | debit  | credit |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | Payables               | 200000 |        |
      | J-1 | 2026-07-15 | Payment | Audit fee paid | HDFC Current A/c 0123  |        | 200000 |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | TDS payable u/s 194LBB | 200000 |        |
      | J-2 | 2026-07-08 | Payment | TDS deposited  | HDFC Current A/c 0123  |        | 200000 |
    And I open the journals of the upload
    Then the journals list shows only the upload's 2 journals, marked Imported

  # E93 — Edge case: the Kind column takes the voucher types (fund-ledger-simplify D5): Receipt, and Contra — written
  #       Transfer on the US site — and each journal keeps its type
  Scenario: E93 Receipt and Contra journals from Excel
    When Meera imports journals:
      | ref | date       | kind     | description            | account               | debit  | credit |
      | J-1 | 2026-07-15 | Receipt  | Interest from PortCo A | HDFC Current A/c 0123 | 150000 |        |
      | J-1 | 2026-07-15 | Receipt  | Interest from PortCo A | Interest income       |        | 150000 |
      | J-2 | 2026-07-16 | Transfer | Moved between accounts | Drawdown receivable   | 100000 |        |
      | J-2 | 2026-07-16 | Transfer | Moved between accounts | HDFC Current A/c 0123 |        | 100000 |
    Then the import has 0 failed rows of 4
    And journal "J-1" has the voucher type "receipt"
    And journal "J-2" has the voucher type "contra"

  # H28 — Happy path: ⚙ Setup explains what CapHive fills itself (in the fund's own account names) and what is yours,
  #       and says how to rename an account without swapping it
  @rack_test
  Scenario: H28 Setup explains the system accounts
    Given I am logged in as Meera for the ledger
    When I open the ledger Setup
    Then Setup explains how CapHive fills "HDFC Current A/c 0123"
    And the "bank" system account can be renamed from Setup
    And the "bank" system account form says it currently uses "HDFC Current A/c 0123"

  # E78 — Edge case: the journals list filtered to an upload that isn't the firm's (or doesn't exist) shows nothing —
  #       never the typed journals, whose upload is empty
  @rack_test
  Scenario: E78 Unknown upload shows no journals
    When Meera saves a payment journal dated "2026-07-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And I am logged in as Meera for the ledger
    And I open the journals of an upload that isn't the firm's
    Then the journals list shows no journals
