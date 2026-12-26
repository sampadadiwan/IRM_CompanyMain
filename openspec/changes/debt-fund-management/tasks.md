# Tasks

> **Before phase 1:** design approved, D1 decided, mocks approved, and each change to an existing model approved.

> **Phase gate:** each phase ends with (a) **UI review** against design.md *Screen standards* and the mocks, (b) **N+1 check** under Prosopite, (c) the phase's features green. Don't start the next phase until all three pass.

> **Traceability:** every scenario has a comment such as `# E12 — Edge case: …`, and each service and branch names the IDs it implements. Test runs: `TEST_ENV_NUMBER=$RANDOM`, wait on the PID.

## 1. Terms, schedule and draws

- [x] 1.1 Decide where the two fund settings live: their own `loan_settings` table, as `FundLedgerSetting` does
- [ ] 1.2 Create the `funds/debt` pack and phase 1 tables (`loans`, `loan_terms_versions`, `loan_draws`, `loan_dues`, `benchmark_rates`); verify `db:migrate` and rollback, and that both schema files hold only this change
- [ ] 1.3 Append the firm and fund switches and the guard for open-ended funds; verify existing flags keep their values
- [ ] 1.4 Build `LoanTermsValidator`, `LoanScheduleBuilder` and `LoanTermsDescriber`; verify in a console against the figures in business-rules.md §1
- [ ] 1.5 Build terms versions with submit, approve, reject and dues rebuild (LLD › Method Contracts); verify a preparer is refused with the firm's maker–checker setting off
- [ ] 1.6 Build draws with the price guard, benchmark rates, and a first `LoanPositionRefresher` (outstanding, undrawn, next due); verify a draw creates one holding purchase and an odd amount stays exact
- [ ] 1.7 Build the Portfolio dropdown (Investments, Loans) and the Loans screen shell, Loan book, Add loan wizard, payment-list upload (template, checks by row, preview) and loan page (Payments, Terms, and Activity with Notes, Tasks, Calendar, Documents and History); verify each opens from the fund page
- [ ] 1.8 Write `features/funds/debt/loan_terms.feature` and the loan rows of `features/security/debt_fund_isolation.feature`, covering H1–H15, E1–E14, X1–X17
- [ ] 1.9 UI review: screenshots beside each reference screen and mock; fix differences
- [ ] 1.10 N+1 check: `PROSOPITE=1` run of the feature; fix every N+1
- [ ] 1.11 Run the feature green before phase 2

## 2. Collections and the daily workspace

- [ ] 2.1 Build receipts, matches, posting and reversal (LLD › Transactions); verify income and sale rows match the receipt
- [ ] 2.2 Build receipt upload with duplicate checks, the Income pane (`LoanIncomeStatement`), and `LoanAccrual`, overdue and accrued in `LoanPositionRefresher`, and `LoanDailyJob` with cron; verify a second run changes nothing
- [ ] 2.3 Build Add a charge with the penal interest suggestion and cancelling (LLD › Method Contracts), then Dues, the receipt popup with preview, and in-place updates; verify no page reload
- [ ] 2.4 Build Overview: cards, attention list, monthly chart and lateness buckets; verify each card equals its rows
- [ ] 2.5 Build the morning summary and approval notices with new mailer classes; verify recipients and "Mar 31, 2027" dates
- [ ] 2.6 Write `loan_collections.feature` and `loan_workspace.feature`, covering H16–H28, E15–E26, X18–X22, H29–H34, E27–E32, with a query-budget scenario per screen
- [ ] 2.7 UI review: Overview, Dues, receipt popup, loan page
- [ ] 2.8 N+1 check on the 60-loan fund
- [ ] 2.9 Run the two features green before phase 3

## 3. Describe a loan in words

- [ ] 3.1 Add drafts, rounds and the AI switch with its security event; verify a direct request is refused while off
- [ ] 3.2 Build `LoanTermsDrafter`, from typed text or an uploaded term sheet, with its schema and source checks; verify an unknown term is dropped
- [ ] 3.3 Build `LoanTermsReviser` and `LoanKnownFigureMatcher`: nudges, locks, undo, known figures; verify code checks each figure
- [ ] 3.4 Build the page: sentences, terms, questions, before and after, readiness; verify Submit stays blocked until complete
- [ ] 3.5 Add rate limits, log filtering and scrubbing; verify the description is absent from logs
- [ ] 3.6 Write `loan_terms_ai.feature` and its security rows covering H35–H40, E33–E38, X23–X29
- [ ] 3.7 UI review of the Describe page
- [ ] 3.8 N+1 check
- [ ] 3.9 Run the features green before phase 4

## 4. Credit and ratios

- [ ] 4.1 Add `loan_settings`. Build the three kinds of covenant, dated limits, early warnings, corrections, waivers with an end date, KPI suggestions and missed-test detection; verify the exact limit is a pass
- [ ] 4.2 Build suggestions and decisions; verify nothing changes without approval
- [ ] 4.3 Build non-accrual, value changes, write-off and recovery; verify the popup lists every fund holding the instrument
- [ ] 4.4 Build `DebtRatioCalcs`, explanations and the headline set; verify against business-rules.md §5
- [ ] 4.5 Build the Credit view and loan Credit pane; add credit items to the attention list
- [ ] 4.6 Write `loan_credit.feature` and its security row covering H41–H54, E39–E48, X30–X32
- [ ] 4.7 UI review
- [ ] 4.8 N+1 check
- [ ] 4.9 Run the features green before phase 5

## 5. Period close and the books

- [ ] 5.1 Prove the no-double-count rule on a test fund: discount and PIK, both before and after repayment, ledger compared with cash; stop and re-present the design if it fails
- [ ] 5.2 Confirm the non-accrual reversal policy with the user
- [ ] 5.3 Build close, figures, blockers, approval and reopening; verify the §6 arithmetic
- [ ] 5.4 Build receipt and close journals; verify each balances
- [ ] 5.5 Add accrued loan interest to fund value; verify an equity fund's ratios are identical before and after
- [ ] 5.6 Build the loan report export, and the interest distribution draft; verify it opens the existing wizard, pre-filled
- [ ] 5.7 Write `loan_period_close.feature` and its security row covering H55–H63, E49–E55, X33–X37
- [ ] 5.8 UI review of Period close
- [ ] 5.9 N+1 check
- [ ] 5.10 Run the features green before phase 6

## 6. Borrowing and compliance

- [ ] 6.1 Build facilities and borrowings, and add them to the attention list; verify the view is hidden without a facility
- [ ] 6.2 Add the two compliance sources; verify existing packs give the same results
- [ ] 6.3 Write `loan_borrowing.feature` and its security row covering H64–H67, E56–E58, X38–X39
- [ ] 6.4 UI review
- [ ] 6.5 N+1 check
- [ ] 6.6 Run the features green

## 7. Whole-change checks

- [ ] 7.1 Coverage: every H/E/X ID in business-rules.md has exactly one scenario, and every ID comment has a row
- [ ] 7.2 Security checklist: all 24 rows of design.md › Security built as written, tests green; Brakeman and bundler-audit clean
- [ ] 7.3 User guide "Managing loans" with FAQs checked against the code; verify `UserGuideLint` passes
- [ ] 7.4 Write `post_deploy_steps/debt-fund-management.md`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 7.5 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off
