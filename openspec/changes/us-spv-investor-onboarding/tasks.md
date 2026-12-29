# Tasks

> **Changed (user, 29 Dec 2026): US tax IDs are not encrypted in this release.** `tax_id` is only another name for the `PAN` column on the US site, stored as plain text, as typed. There is no new column and no move task. Where this file says otherwise, this note wins. To be revisited later.

> Each phase ends with UI review, N+1 check, green run. Scenarios carry `# <ID> —` comments; code names its IDs.

## 0. Before any code

- [x] 0.1 User approves design.md changes M1–M10 and the screen differences from S7/S8; verify: recorded in design.md.
- [ ] 0.2 Record answers to Q1–Q4, Q6, Q7; send IDfy the Q1 question; verify: no open question changes a task below.
- [x] 0.3 Confirm `us-spv-vehicle-and-conversion` is built (`funds.vehicle_type`, `funds.market`, `spv_settings.ic_exemption`, `max_investors`); verify: `db/schema.rb`.

- [x] 0.4 Superseded (user, 29 Dec 2026): US tax IDs go in the new encrypted `investor_kycs.tax_id`; go-live no longer waits for `encrypt-investor-pii-at-rest`.

## 1. Residency and declaration

- [x] 1.1 Migration (in `migrations/`, not `db/migrate`): `country_code`, `us_state_code`, `tax_id`, declarations table; hand-edit both schema files; verify with `git diff db/`.
- [x] 1.2 `ResidencyCodes`, KYC validations and associations, KYC form/show fields on US site, import columns; verify: E1, E2.
- [x] 1.3 Declaration model, policy, controller, card and form, accept/reject, security events; verify: H1–H4, E6, X1–X3.
- [x] 1.4 `SpvEligibility` for declaration rules; verify: H5, E3, E4.
- [x] 1.5 Write `features/kyc/us_eligibility.feature` (H1–H5, E1–E4, E6, X1–X3; E5 lands in phase 4) and `features/security/us_spv_eligibility.feature`.
- [x] 1.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_eligibility.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [x] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_eligibility.feature` and confirm green before the next phase.

## 2. Tax forms

- [x] 2.1 Migration and `InvestorTaxForm` (no TIN column), expiry, W-9 check on KYC `tax_id`, policy, form, card; verify: H6, H7, X4, X5.
- [x] 2.2 `UsTaxIdentity`: encrypted `tax_id` replaces PAN on the US site (form, page, exports, imports, wizard, duplicates, completeness, document fields, AI readers), log filter, scrubber; ignored elsewhere; verify: H8, H15, E7, E23–E25.
- [x] 2.2a `us_tax_ids:move` rake task (dry run by default, never run by the agent); verify: H16.
- [x] 2.3 VerifyPanJob does not run on the US site (`validate_pan_card` returns first); verify: by reading, no scenario.
- [x] 2.4 Check the assistant, Jarvis document search and KYC doc extractor cannot read evidence or tax files; record the result in design.md Security row 8.
- [x] 2.5 Write `features/kyc/us_tax_forms.feature` (H6–H8, H15, H16, E7, E23–E25, X4, X5).
- [x] 2.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [x] 2.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_tax_forms.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_tax_forms.feature` and confirm green before the next phase.

## 3. Screening and countersignature gate

- [x] 3.1 `AmlEntityType` and `AmlApiResponseService` change; verify: H10, E8, E9 with WebMock.
- [x] 3.2 Company-screening and AML reasons in `SpvEligibility`; verify: H11, E15.
- [x] 3.3 `DocumentPolicy` send/resend/force and `EsignJob` gate, banner on the document page; verify: H9, E10–E14, E16, X6–X8.
- [x] 3.4 Write `features/funds/spv_countersignature_gate.feature` (H9–H11, E8–E16, X6–X8) and run the existing eSign features (`grep -rl eSign features`) to prove no change.
- [x] 3.5 UI review: no new screens beyond those listed; screenshot the changed document page.
- [x] 3.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_countersignature_gate.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [x] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_countersignature_gate.feature` and confirm green before the next phase.

## 4. Members, limits and alerts

- [x] 4.1 `SpvLimits`, `SpvMembersController`, lazy tab, stats cards, filter, Send reminder action; verify: H12–H14, E17–E22.
- [x] 4.2 `spv_limit_alerts`, nightly job, notifier, `config/initializers/sidekiq.rb`; verify: E5, H13 by running the job twice.
- [x] 4.3 Query-count steps for members tab (≤ 12) on 30+ members.
- [x] 4.4 User guide with FAQs, kept in this folder as `user-guide.md`: docs/user_guides would show it to every firm. Publish it with `USER_GUIDE_MAPPING` when the US site can have its own guides.
- [x] 4.5 Write `features/funds/spv_member_limits.feature` (H12–H14, E5, E17–E22).
- [x] 4.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [x] 4.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_member_limits.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [x] 4.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_member_limits.feature` and confirm green before the next phase.

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario and the reverse.
- [x] 5.2 Security: each design.md Security row implemented and its test green; `bundle exec brakeman -q`, `bundle exec bundler-audit`, `bundle exec rubocop` on changed files. (bundler-audit not run: no gem was added)
- [x] 5.3 Write `post_deploy_steps/us-spv-investor-onboarding.md` from design.md; `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 5.4 (QA, not the apply agent) Run qa-checklist.md and record the sign-off.

## 6. Declaration settings (approved 29 Dec 2026)

- [x] 6.1 Migration in `migrations/` (not `db/migrate`), both schema files by hand.
- [x] 6.2 `DeclarationWording`, `SpvDeclarationRules`, settings screen for templates and SPVs, copy in `SpvFactory`; verify: H18, H20, E38, E39, X11, X12, X16.
- [x] 6.3 Words kept on each declaration, wording page, stale-form check; verify: E29, E36, X14.
- [x] 6.4 `SpvDeclarationRule` in eligibility, limits and nightly job; verify: H21, E30, E31, E33, E34, E37.
- [x] 6.5 `SpvAcknowledgement`, statements page; verify: H19, H22, E32, X13, X17.
- [x] 6.6 "What each SPV needs" on the KYC card; verify: E35, X15.
- [x] 6.7 UI review by screenshot; N+1 check with `PROSOPITE=1`.
- [ ] 6.8 (Counsel) Review the standard wording and whether it needs a statement (Q8).
