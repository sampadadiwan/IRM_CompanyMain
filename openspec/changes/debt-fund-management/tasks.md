# Tasks

> **Before phase 1:** design approved, D1 decided, mocks approved, and each change to an existing model approved.

> **Phase gate:** each phase ends with (a) **UI review** against design.md *Screen standards* and the mocks, (b) **N+1 check** under Prosopite, (c) the phase's features green. Don't start the next phase until all three pass.

> **Traceability:** every scenario has a comment such as `# E12 — Edge case: …`, and each service and branch names the IDs it implements. Test runs: `TEST_ENV_NUMBER=$RANDOM`, wait on the PID.

## 1. Terms, schedule and draws

- [x] 1.1 Decide where the two fund settings live: their own `loan_settings` table, as `FundLedgerSetting` does
- [x] 1.2 Create the `funds/debt` pack and phase 1 tables (`loans`, `loan_terms_versions`, `loan_draws`, `loan_dues`, `benchmark_rates`); verify `db:migrate` and rollback, and that both schema files hold only this change
- [x] 1.3 Append the firm and fund switches and the guard for open-ended funds; verify existing flags keep their values
- [x] 1.4 Build `LoanTermsValidator`, `LoanScheduleBuilder` and `LoanTermsDescriber`; verify in a console against the figures in business-rules.md §1
- [x] 1.5 Build terms versions with submit, approve, reject and dues rebuild (LLD › Method Contracts); verify an approver can approve their own terms and a user without the role is refused
- [x] 1.6 Build draws with the price guard, benchmark rates, and a first `LoanPositionRefresher` (outstanding, undrawn, next due); verify a draw creates one holding purchase and an odd amount stays exact
- [x] 1.7 Build the Portfolio dropdown (Investments, Loans) and the Loans screen shell, Loan book, Add loan wizard, payment-list upload (template, checks by row, preview) and loan page (Payments, Terms, and Activity with Notes, Tasks, Calendar, Documents and History); verify each opens from the fund page
- [x] 1.8 Write `loan_terms`, `loan_schedules` and `loan_draws.feature` in `features/funds/debt/`, and the loan rows of `features/security/debt_fund_isolation.feature`, covering H1–H17, E1–E18, X1–X20
- [x] 1.9 UI review: screenshots beside each reference screen and mock; fix differences
- [x] 1.10 N+1 check: `PROSOPITE=1` run of the feature; fix every N+1
- [x] 1.11 Run the feature green before phase 2

## 2. Collections and the daily workspace

- [x] 2.1 Build receipts, matches, posting and reversal (LLD › Transactions); verify income and sale rows match the receipt
- [x] 2.2 Build receipt upload with duplicate checks, the Income pane (`LoanIncomeStatement`), and `LoanAccrual`, overdue and accrued in `LoanPositionRefresher`, and `LoanDailyJob` with cron; verify a second run changes nothing
- [x] 2.1a Build Correct draw (`LoanDrawCorrector`), the Draws table and the Change terms popup; verify the loan and the holding agree after each correction
- [x] 2.3 Build Add a charge with the penal interest suggestion and cancelling (LLD › Method Contracts), then Dues, the receipt popup with preview, and in-place updates; verify no page reload
- [x] 2.4 Build Overview: cards, attention list, monthly chart and lateness buckets; verify each card equals its rows
- [x] 2.5 Build the morning summary and approval notices with new mailer classes; verify recipients and "Mar 31, 2027" dates
- [x] 2.6 Write `loan_collections.feature` and `loan_workspace.feature`, covering H18–H34, E19–E30, X21–X26, H35–H40, E31–E36, with a query-budget scenario per screen
- [x] 2.7 UI review: Overview, Dues, receipt popup, loan page
- [x] 2.8 N+1 check on the 60-loan fund
- [x] 2.8a Lock what a receipt makes (X20): income and sale rows are view-only, a sale against a loan's holding is refused on the form and in the import, and its purchase can't be converted. Each screen and tooltip says why and what to do on the loan
- [x] 2.8b Count the last day of a month in that month, so equal instalments show equal income (decision Q1 in docs/modules/funds/debt_fund_decisions_for_review.md); rework the worked examples it moves and verify income over a loan's life is unchanged
- [x] 2.9 Run the two features green before phase 3

## 3. Describe a loan in words

> **Order:** built last, with section 9. It is the PRD's Investment Setup agent, so it runs on the support agents framework. Phase 4 follows phase 2.

- [ ] 3.1 Add drafts, rounds and the AI switch with its security event; verify a direct request is refused while off
- [ ] 3.2 Build `LoanTermsDrafter`, from typed text or an uploaded term sheet, with its schema and source checks; verify an unknown term is dropped
- [ ] 3.3 Build `LoanTermsReviser` and `LoanKnownFigureMatcher`: nudges, locks, undo, known figures; verify code checks each figure
- [ ] 3.4 Build the page: sentences, terms, questions, before and after, readiness; verify Submit stays blocked until complete
- [ ] 3.5 Add rate limits, log filtering and scrubbing; verify the description is absent from logs
- [ ] 3.6 Write `loan_terms_ai.feature` and its security rows covering H41–H46, E37–E42, X27–X33
- [ ] 3.7 UI review of the Describe page
- [ ] 3.8 N+1 check
- [ ] 3.9 Run the features green before phase 4

## 4. Credit and ratios

- [x] 4.1 Add `loan_settings`. Build the three kinds of covenant, dated limits, early warnings, corrections, waivers with an end date, KPI suggestions and missed-test detection; verify the exact limit is a pass
- [x] 4.2 Build suggestions and decisions; verify nothing changes without approval
- [x] 4.2a Build Restructure as approved in [phase4-restructure.md](phase4-restructure.md): new terms, forgive, add unpaid interest, swap for shares. First prove a ₹0 sale and a swap on a loan's holding in a test. Its worked examples stay in that file. Verify existing investments keep their units, cost, value and screens
- [x] 4.2b When 4.2a is built, replace the "Not available yet" row in the Change terms popup
- [x] 4.2c Decisions Q3–Q5 and Q7: settlement counts as principal first, only in default; money after a write-off is income labelled Recovery; an approver can undo a write-off; a note on Valuations points to the loan, with nothing else changed there
- [x] 4.2d A ratio import can't change a loan ratio or use its label (X37), a fund with only loan ratios still falls back to its master's for LPs, and the Ratios list says why a loan ratio has no number. The check for ratios already labelled "Loan ratio" is a step in `post_deploy_steps/debt-fund-management.md`
- [x] 4.3 Build non-accrual, value changes, write-off and recovery; verify the popup lists every fund holding the instrument
- [x] 4.4 Build the ratio definitions, named figures and calculator (`config/debt_ratios.yml`, `DebtRatioDefinitions`, `DebtRatioFigures`, `DebtRatioCalcs`), their explanations and the headline set; show How it's worked out on the ratio page; switch the Overview's Running yield and At risk 90+ to the definitions; hide loan ratios from investors in `FundRatioPolicy`; verify against business-rules.md §5
- [x] 4.4a **Approved 26/12/2026 (decision Q6), including statements, letters and KYC documents:** the LP assistant keeps its own copy of the LP ratio rules (`LpQueryScope#fund_ratio_rows`), so changing `FundRatioPolicy` alone leaves loan ratios readable there. Hide them in both; verify an LP asking the assistant gets no loan ratio
- [x] 4.5 Build the Credit view and loan Credit pane; add credit items to the attention list
- [x] 4.6 Write `loan_credit.feature` and its security rows covering H47–H62, E43–E54, X34–X37
- [x] 4.7 UI review
- [x] 4.8 N+1 check
- [x] 4.9 Run the features green before phase 5

## 5. Period close and the books

- [x] 5.1 Prove the no-double-count rule on a test fund: discount and PIK, both before and after repayment, ledger compared with cash; stop and re-present the design if it fails
- [x] 5.2 Confirm the non-accrual reversal policy with the user (taken as recommended on 26/12/2026 while the user was away; logged for review with the auditor)
- [x] 5.3 Build close, figures, blockers, approval and reopening; verify the §6 arithmetic
- [x] 5.4 Build receipt and close journals; verify each balances
- [x] 5.5 Add accrued loan interest to fund value; verify an equity fund's ratios are identical before and after
- [x] 5.6 Build the loan report export, and the interest distribution draft; verify it opens the existing wizard, pre-filled
- [x] 5.7 Write `loan_period_close.feature` and its security row covering H63–H71, E55–E61, X38–X42
- [x] 5.8 UI review of Period close
- [x] 5.9 N+1 check
- [x] 5.10 Run the features green before phase 6

## 6. Borrowing and compliance

- [x] 6.1 Build facilities and borrowings, and add them to the attention list; verify the view is hidden without a facility
- [x] 6.2 Add the two compliance sources; verify existing packs give the same results
- [x] 6.3 Write `loan_borrowing.feature` and its security row covering H72–H75, E62–E64, X43–X44
- [x] 6.4 UI review
- [x] 6.5 N+1 check
- [x] 6.6 Run the features green

## 7. MCP tools and the support assistant

> Asked for by the user on 26/12/2026: both must work across debt funds and every feature built in sections 1, 2, 4, 5 and 6. Starts once those are green. Section 9's agents then use the same tools.

- [x] 7.1 Write this phase's worked examples and design in phase7-assistant.md: which questions each must answer, read-only or not, who may ask
- [x] 7.2 Add one ontology file per loan entity in `app/packs/ai/mcp_server/ontology/` (loans, terms versions, draws, payments due, receipts and charges, covenants and results, credit decisions, period closes, borrowings), each with its tool and data manager; amounts filter and sort in major units, and each loan's currency is stated
- [x] 7.3 Update the existing entities loans touch (`portfolio_holding`, `portfolio_investment`, `portfolio_cashflow`, `fund_ratio`), so an answer says when a holding or purchase belongs to a loan and why it is view-only
- [x] 7.4 Support assistant: add loan topics to `lookup_topics.yml` and read-only lookups; verify it explains a payment, an overdue figure, a refused action and a locked purchase from the record and the user guide
- [x] 7.5 Access: every tool reads through the user's policy scope; investors, advisors and other firms get nothing about loans. Security rows for MCP, the support assistant and the LP assistant
- [x] 7.6 Run `features/ai/mcp_server/mcp_ontology.feature` and this phase's feature green, with an N+1 check on each list tool

## 8. Whole-change checks

- [ ] 8.1 Coverage: every H/E/X ID in business-rules.md has exactly one scenario, and every ID comment has a row
- [ ] 8.2 Security checklist: all 24 rows of design.md › Security built as written, tests green; Brakeman and bundler-audit clean
- [x] 8.3 User guide "Managing loans" with FAQs checked against the code; verify `UserGuideLint` passes
- [ ] 8.4 Write `post_deploy_steps/debt-fund-management.md`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 8.5 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off

## 9. AI agents (last)

> Starts once sections 1, 2, 4, 5 and 6 are green. Agents propose with sources; CapHive's code calculates; a person approves.

- [ ] 9.1 Write the agents' design for approval: each PRD agent as a `SupportAgentService` class with steps, a `SupportAgentReport`, a schedule and a firm switch. Cover setup, receipt matching, collections, forecast and income, treasury, and the six covenant agents; say which can be one agent
- [ ] 9.2 Rework section 3's drafter and reviser as the setup agent, then build section 3
- [ ] 9.3 Build the approved agents, each with its own rows in business-rules.md, features, security row, UI review and N+1 check
