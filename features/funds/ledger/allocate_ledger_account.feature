@allocation_run_checker @allocate_ledger_account @funds
Feature: Allocate GL journal lines to investors
  The AllocateLedgerAccount rule type takes the approved GL journal lines posted to the Financial
  Statement account named like the formula (an income or expense account), dated inside the run period,
  and allocates the net amount to each commitment, the way AllocateAccountEntry-Name does for an uploaded
  entry. AllocateLedgerAccountIndividual allocates each journal separately. Draft and submitted journals,
  the opening balance journal and balance-sheet accounts are never picked up.
  See docs/modules/allocation/gl_journal_allocation_plan.md.

  Background:
    Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
    Given the user has role "company_admin"
    Given there is a fund "name=Ledger Fund;currency=INR;unit_types=A1" for the entity
    And the fund has folios "101,102"
    And FinancialStatementSetup has run for the fund
    And the fund has statement accounts:
      | name              | type    | behaviour |
      | Professional fees | expense | movement  |
      | Audit fees        | expense | movement  |

  # ── The formula's name is the GL account ─────────────────────────────────────

  @rack_test
  Scenario: A formula named after a movement account is valid
    Given a "AllocateLedgerAccount" formula "Professional fees" on the fund not yet saved
    Then that formula should be valid

  @rack_test
  Scenario Outline: The per-journal variant is valid too and a name that is no account is refused
    Given a "<rule_type>" formula "<name>" on the fund not yet saved
    Then that formula should be invalid with "Financial Statement accounts"

    Examples:
      | rule_type                       | name              |
      | AllocateLedgerAccount           | Courier           |
      | AllocateLedgerAccountIndividual | Professional fee  |

  @rack_test
  Scenario: A balance-sheet account cannot be allocated
    Given the fund has statement accounts:
      | name | type  | behaviour |
      | Cash | asset | balance   |
    And a "AllocateLedgerAccount" formula "Cash" on the fund not yet saved
    Then that formula should be invalid with "movement account"

  @rack_test
  Scenario: A formula of another fund's account is refused
    Given there is a fund "name=Other Fund;currency=INR;unit_types=A1" for the entity
    And a "AllocateLedgerAccount" formula "Professional fees" on the fund not yet saved
    Then that formula should be invalid with "Financial Statement accounts"

  # ── The run ──────────────────────────────────────────────────────────────────

  @rack_test
  Scenario: Approved journals in the period are allocated as one total
    Given the fund has GL journals:
      | date       | status    | kind    | account           | amount | description   |
      | 2024-02-10 | approved  | payment | Professional fees | 10000  | Legal Feb     |
      | 2024-03-10 | approved  | payment | Professional fees | 5000   | Legal Mar     |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And each commitment should have a generated account entry "Professional fees" with amount cents "7500"

  @rack_test
  Scenario: Draft, submitted and out-of-period journals and the opening balance are left out
    Given the fund has GL journals:
      | date       | status    | kind    | account           | amount | description    |
      | 2024-02-10 | approved  | payment | Professional fees | 10000  | Counted        |
      | 2024-02-11 | draft     | payment | Professional fees | 1111   | Draft          |
      | 2024-02-12 | submitted | payment | Professional fees | 2222   | Submitted      |
      | 2023-12-31 | approved  | payment | Professional fees | 3333   | Before period  |
      | 2024-04-01 | approved  | payment | Professional fees | 4444   | After period   |
      | 2024-01-01 | approved  | opening | Professional fees | 5555   | Opening        |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And each commitment should have a generated account entry "Professional fees" with amount cents "5000"

  @rack_test
  Scenario: A reversal journal nets out the journal it reverses
    Given the fund has GL journals:
      | date       | status   | kind     | account           | amount | description |
      | 2024-02-10 | approved | payment  | Professional fees | 10000  | Legal       |
      | 2024-02-20 | approved | reversal | Professional fees | -10000 | Reverse     |
      | 2024-03-01 | approved | payment  | Professional fees | 4000   | Legal again |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And each commitment should have a generated account entry "Professional fees" with amount cents "2000"

  @rack_test
  Scenario: Only the formula's own account is allocated
    Given the fund has GL journals:
      | date       | status   | kind    | account           | amount | description |
      | 2024-02-10 | approved | payment | Professional fees | 10000  | Legal       |
      | 2024-02-11 | approved | payment | Audit fees        | 6000   | Audit       |
    And the fund has an "AllocateLedgerAccount" formula "Audit fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And each commitment should have a generated account entry "Audit fees" with amount cents "3000"
    And folio "101" should have no generated account entry "Professional fees"

  @rack_test
  Scenario: No approved journals means nothing is allocated and the run still succeeds
    Given the fund has GL journals:
      | date       | status | kind    | account           | amount | description |
      | 2024-02-10 | draft  | payment | Professional fees | 10000  | Legal       |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And folio "101" should have no generated account entry "Professional fees"

  @rack_test
  Scenario: The per-journal variant allocates each journal separately
    Given the fund has GL journals:
      | date       | status   | kind    | account           | amount | description |
      | 2024-02-10 | approved | payment | Professional fees | 10000  | Legal Feb   |
      | 2024-03-10 | approved | payment | Professional fees | 5000   | Legal Mar   |
      | 2024-03-11 | draft    | payment | Professional fees | 999    | Draft       |
    And the fund has an "AllocateLedgerAccountIndividual" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And folio "101" should have generated account entries "Professional fees" of amount cents "5000,2500"
    And the generated entries "Professional fees" should be named after the journals "Legal Feb,Legal Mar"

  @rack_test
  Scenario: Running the period again replaces the allocation instead of duplicating it
    Given the fund has GL journals:
      | date       | status   | kind    | account           | amount | description |
      | 2024-02-10 | approved | payment | Professional fees | 10000  | Legal       |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees" with formula:
      """
      fund_account_entry.amount_cents / 2
      """
    When the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    And the Allocation Run "start_date=01/01/2024;end_date=31/03/2024" is created for the "Ledger Fund"
    Then the AllocationRun status is set to "Success"
    And folio "101" should have generated account entries "Professional fees" of amount cents "5000"

  # ── Warnings (run check helpers) ─────────────────────────────────────────────

  @rack_test
  Scenario: Pre-run check warns when an uploaded entry feeds the same account as the GL allocation
    Given the fund has an "AllocateLedgerAccount" formula "Professional fees"
    And the fund has an "AllocateAccountEntry-Name" formula "Legal Fees"
    And the fund has a mapping rule sending "Non Deal Expense" "" to "Professional fees"
    And these account entries were uploaded:
      | name       | entry_type       | amount | reporting_date | generated |
      | Legal Fees | Non Deal Expense | 20000  | 2024-02-01     | false     |
    And there is a finished allocation run "start_date=2024-01-01;end_date=2024-03-31"
    And the fund has a "PreRunCheck" check "No double count" with formula:
      """
      ledger_accounts_not_double_counted
      """
    When the "pre" checks are run for that allocation run
    Then check "No double count" should have result "warn" mentioning "Legal Fees"

  @rack_test
  Scenario: Pre-run check passes when the uploaded entry is not allocated by an entry formula
    Given the fund has an "AllocateLedgerAccount" formula "Professional fees"
    And the fund has a mapping rule sending "Non Deal Expense" "" to "Professional fees"
    And these account entries were uploaded:
      | name       | entry_type       | amount | reporting_date | generated |
      | Legal Fees | Non Deal Expense | 20000  | 2024-02-01     | false     |
    And there is a finished allocation run "start_date=2024-01-01;end_date=2024-03-31"
    And the fund has a "PreRunCheck" check "No double count" with formula:
      """
      ledger_accounts_not_double_counted
      """
    When the "pre" checks are run for that allocation run
    Then check "No double count" should have result "pass" mentioning "No uploaded entry"

  @rack_test
  Scenario: Post-run check warns about a journal approved after the run started
    Given the fund has GL journals:
      | date       | status   | kind    | account           | amount | description |
      | 2024-02-10 | approved | payment | Professional fees | 10000  | Late audit  |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees"
    And there is a finished allocation run "start_date=2024-01-01;end_date=2024-03-31"
    And the GL journal "Late audit" was approved after the run started
    And the fund has a "PostRunCheck" check "Journals in run" with formula:
      """
      ledger_journals_in_run
      """
    When the "post" checks are run for that allocation run
    Then check "Journals in run" should have result "warn" mentioning "Late audit"

  @rack_test
  Scenario: Post-run check passes when every journal was approved before the run
    Given the fund has GL journals:
      | date       | status   | kind    | account           | amount | description |
      | 2024-02-10 | approved | payment | Professional fees | 10000  | Early audit |
    And the fund has an "AllocateLedgerAccount" formula "Professional fees"
    And there is a finished allocation run "start_date=2024-01-01;end_date=2024-03-31"
    And the fund has a "PostRunCheck" check "Journals in run" with formula:
      """
      ledger_journals_in_run
      """
    When the "post" checks are run for that allocation run
    Then check "Journals in run" should have result "pass" mentioning "before this run started"
