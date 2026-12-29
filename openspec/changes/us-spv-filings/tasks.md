# Tasks

> **Before phase 1:** the user approves design.md › *Changes to existing models and code* and open questions 1, 3 and 7; `us-spv-vehicle-and-conversion` (`funds.vehicle_type`, `funds.market`) is merged. Phase 2 needs investor country/state from `us-spv-investor-onboarding`.
> **Phase gate:** feature file, UI review, N+1 check, green run — then the next phase. No migrations on the shared dev DB from a side branch.

## 1. First sale date and filing details

- [x] 1.1 Create pack `app/packs/funds/spv_filings` with `package.yml` (LLD File Map); verify the app boots
- [x] 1.2 Migration: `funds.first_sale_date`, `spv_offerings`; update both schema files only (LLD Schema Detail); verify test DB loads
- [x] 1.3 `SpvOffering`, `SpvFirstSale` and `Fund` associations; verify through 1.6 (propose, confirm, change, reject)
- [x] 1.4 `SpvOfferingPolicy`, `SpvOfferingsController`, Filings tab (first sale alert with Confirm / other date / Not a sale, filing details, Refresh filings); verify on a US SPV and absent elsewhere
- [x] 1.5 i18n keys (`en`, `en-US`); verify no missing translations
- [x] 1.6 Write `features/funds/spv_filings/filings.feature`: H1, H2, H12, E1–E3, E27, X1, X2, E12
- [x] 1.7 UI review against *Screen standards*
- [x] 1.8 `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_filings/filings.feature`; fix this change's N+1s
- [x] 1.9 Run the feature green (run in background, wait on PID)

## 2. Filing generation and state rules

- [x] 2.1 Migration: `spv_sales`, `spv_filings`, `us_state_filing_rules`; verify both schemas
- [x] 2.2 `UsBusinessDay`; verify through E5, E6
- [x] 2.3 `UsStateFilingRule`, policy, controller, screens; `spv_filings:seed_rules` from `state-rules-seed.csv` (dry run default), "Pending legal review" badge and review action; verify dry run writes nothing and 54 rows load
- [x] 2.4 `SpvSales`, `SpvFiling`, `SpvFilingSync`, `SpvFilingNightlyJob`, Refresh button; verify a second run creates nothing
- [x] 2.5 Warnings, offering close, rows on the SPV tab; verify on screen
- [x] 2.6 Extend `filings.feature` (H3, H4, E4–E9, E11, E24) and write `state_rules.feature` (H5, E13–E15, E28, E29, X3)
- [x] 2.7 UI review
- [x] 2.8 N+1 check on both features
- [x] 2.9 Both features green

## 3. Proof, list, deadlines, reminders

- [x] 3.1 `SpvFilingEvidence`, upload modal, filing page, mark not required; verify Evidenced on screen
- [x] 3.2 Filings index with cards, filters, menu entry; verify cards equal rows
- [x] 3.3 `FundDeadlines` `filings` source; verify calendar shows it and `features/` deadline scenarios still pass
- [x] 3.4 Notifier, mailer, `SpvFilingReminderJob`, `config/schedule.rb`; verify one message per event and the daily confirm-first-sale chase, fund-tab badge and list banner
- [x] 3.5 User guide page under `docs/user_guides/` with FAQs, mapped in `USER_GUIDE_MAPPING`
- [x] 3.6 Extend `filings.feature` (H6–H9, E10, E17, E25, E26, X5, X6, X13), `state_rules.feature` (E16); write `features/security/spv_filings.feature` (X4, X7); query-count steps for the list and tab
- [x] 3.7 UI review
- [x] 3.8 N+1 check
- [x] 3.9 All phase features green

## 4. Form D verification

- [x] 4.1 Migration `spv_filing_checks`; verify both schemas
- [x] 4.2 `SecEdgarClient`, `FormDDocument`, fixtures in `test/fixtures/edgar/` trimmed from public filings with names replaced; verify parse through 4.5
- [x] 4.3 `SpvFormDVerification`, verify and sweep jobs, cron; verify failures change nothing
- [x] 4.4 Comparison table, history, Check again; verify on screen
- [x] 4.5 Write `verification.feature` (H10, H11, E18–E23, X8–X11); add X12 to the security feature
- [x] 4.6 UI review
- [x] 4.7 N+1 check
- [x] 4.8 Features green
- [ ] 4.9 One manual read-only check against a real public CIK from a developer machine; record the result in the change — half done: submissions read, `primary_doc.xml` waits for the SEC contact mailbox (lld.md › Manual SEC check)

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X in business-rules.md has one `# <ID> —` scenario and vice versa
- [x] 5.2 Security checklist: 24 rows true; Brakeman and bundler-audit clean
- [x] 5.3 Write `post_deploy_steps/us-spv-filings.md`; `bin/rails post_deploy:lint`; `features/core/post_deploy_steps.feature` green
- [ ] 5.4 (QA) Run qa-checklist.md on staging and record sign-off
