# Tasks

> Requires `us-spv-filings` and `us-spv-investor-onboarding` merged. A phase starts only when the one before is green.

## 0. Before any code

- [ ] 0.1 User approves the design, the existing-code table and open questions 1–3 and 5; verify answers are recorded in design.md
- [ ] 0.2 HTML mocks ([mocks.html](mocks.html), written): every screen, popup and notification; verify the user approves them
- [ ] 0.3 Send the legal facts table and a consent wording draft to the accountant and lawyer; verify it is sent (replies are not needed to start phase 1)

## 1. Upload and match

- [ ] 1.1 Pack `funds/spv_tax`, migration `spv_tax_documents`, both schemas (LLD Schema Detail); verify the test DB loads
- [ ] 1.2 `SpvTaxDocument`, policy and scope, folder outside the fund's folder; verify through X1
- [ ] 1.3 `ImportSpvTaxDocs` and the import type; verify through H1
- [ ] 1.4 Firm tab, upload modal, choose investor, remove; verify on screen
- [ ] 1.5 Write `tax_documents.feature` (H1, H2, E1–E5, X2) and `features/security/spv_tax.feature` (X1, X3, X7)
- [ ] 1.6 UI review against *Screen standards*
- [ ] 1.7 N+1 check with `PROSOPITE=1`
- [ ] 1.8 Both features green

## 2. Release, consent and opens

- [ ] 2.1 Migration `spv_tax_consents`; `SpvTaxConsent`, policy; verify through H4
- [ ] 2.2 `SpvTaxRelease`, `SpvTaxDelivery`, summary cards, paper copy; verify through H3, H6
- [ ] 2.3 Notifier and mailer (fixed subject, no attachment); verify the email preview
- [ ] 2.4 Investor tab with consent; hidden until the wording is approved; verify on screen
- [ ] 2.5 `SpvTaxOpens`; verify through H5, E11
- [ ] 2.6 Extend the features (H3–H6, E6–E11, X4–X6) and add query-count steps
- [ ] 2.7 UI review
- [ ] 2.8 N+1 check
- [ ] 2.9 Features green

## 3. Correction and withdrawal

- [ ] 3.1 Correction upload and release; verify through H7
- [ ] 3.2 Withdraw with reason, security events; verify through H8
- [ ] 3.3 User guide page with FAQs, mapped in `USER_GUIDE_MAPPING`; verify the lint passes
- [ ] 3.4 Extend `tax_documents.feature` (H7, H8, X8)
- [ ] 3.5 UI review
- [ ] 3.6 N+1 check
- [ ] 3.7 Features green

## 4. Yearly tax tasks

- [ ] 4.1 Scope `SpvFilingSync` to securities kinds; verify `features/funds/spv_filings/filings.feature` stays green
- [ ] 4.2 Migration: `us_tax_rules`, `spv_filings` and `spv_settings` columns; verify both schemas
- [ ] 4.3 `UsTaxRule`, screens, `spv_filings:seed_tax_rules` (dry run by default); verify the dry run writes nothing and 5 rows load
- [ ] 4.4 `SpvTaxTaskSync`, nightly job, K-1 task closing and reopening; verify a second run creates nothing
- [ ] 4.5 Extension, add task, last tax year, Tax filter, 30-day reminder; verify on screen
- [ ] 4.6 Write `tax_tasks.feature` (H9–H12, E12–E22, X9); add X10 to the security feature
- [ ] 4.7 UI review
- [ ] 4.8 N+1 check
- [ ] 4.9 Features green

## 5. Whole-change checks

- [ ] 5.1 Coverage: IDs in business-rules.md equal the ID comments in the features
- [ ] 5.2 Security: all 24 rows true; every document-serving route refuses a held file; Brakeman and bundler-audit clean
- [ ] 5.3 Write `post_deploy_steps/us-spv-k1-and-tax-tasks.md`; run `bin/rails post_deploy:lint`
- [ ] 5.4 (QA) Run qa-checklist.md on staging and record sign-off
