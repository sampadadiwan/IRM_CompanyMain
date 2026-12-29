# Tasks

> Each phase ends with UI review, N+1 check, green run. Scenarios carry `# <ID> —` comments; code names its IDs.

## 0. Before any code

- [ ] 0.1 User approves design.md changes M1–M10 and the screen differences from S7/S8; verify: recorded in design.md.
- [ ] 0.2 Record answers to Q1–Q4, Q6, Q7; send IDfy the Q1 question; verify: no open question changes a task below.
- [ ] 0.3 Confirm `us-spv-vehicle-and-conversion` is built (`funds.vehicle_type`, `funds.market`, `spv_settings.ic_exemption`, `max_investors`); verify: `db/schema.rb`.

- [ ] 0.4 Go-live dependency: `encrypt-investor-pii-at-rest` is approved and includes `agent_reports_query.rb` PAN search and `ckyc_identities.pan`; verify: its design and tasks name both. US go-live waits for its conversion on production_us (existing SSNs are plaintext until then).

## 1. Residency and declaration

- [ ] 1.1 Migration: `country_code`, `us_state_code`, declarations table; hand-edit both schema files; verify with `git diff db/`.
- [ ] 1.2 `ResidencyCodes`, KYC validations and associations, KYC form/show fields on US site, import columns; verify: E1, E2.
- [ ] 1.3 Declaration model, policy, controller, card and form, accept/reject, security events; verify: H1–H4, E6, X1–X3.
- [ ] 1.4 `SpvEligibility` for declaration rules; verify: H5, E3, E4.
- [ ] 1.5 Write `features/kyc/us_eligibility.feature` (H1–H5, E1–E4, E6, X1–X3; E5 lands in phase 4) and `features/security/us_spv_eligibility.feature`.
- [ ] 1.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [ ] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_eligibility.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [ ] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_eligibility.feature` and confirm green before the next phase.

## 2. Tax forms

- [ ] 2.1 Migration and `InvestorTaxForm` (no TIN column), expiry, W-9 check on KYC `PAN`, policy, form, card; verify: H6, H7, X4, X5.
- [ ] 2.2 `en-US.yml` `investor_kyc.tax_id` = "SSN / EIN / Tax ID"; verify: H8, E7 and the India label unchanged.
- [ ] 2.3 Confirm VerifyPanJob does not run for US firms (`pan_verification` off); verify: scenario asserts no IDfy PAN call.
- [ ] 2.4 Check the assistant, Jarvis document search and KYC doc extractor cannot read evidence or tax files; record the result in design.md Security row 8.
- [ ] 2.5 Write `features/kyc/us_tax_forms.feature` (H6–H8, E7, X4, X5).
- [ ] 2.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [ ] 2.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_tax_forms.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [ ] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/us_tax_forms.feature` and confirm green before the next phase.

## 3. Screening and countersignature gate

- [ ] 3.1 `AmlEntityType` and `AmlApiResponseService` change; verify: H10, E8, E9 with WebMock.
- [ ] 3.2 Company-screening and AML reasons in `SpvEligibility`; verify: H11, E15.
- [ ] 3.3 `DocumentPolicy` send/resend/force and `EsignJob` gate, banner on the document page; verify: H9, E10–E14, E16, X6–X8.
- [ ] 3.4 Write `features/funds/spv_countersignature_gate.feature` (H9–H11, E8–E16, X6–X8) and run the existing eSign features (`grep -rl eSign features`) to prove no change.
- [ ] 3.5 UI review: no new screens beyond those listed; screenshot the changed document page.
- [ ] 3.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_countersignature_gate.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [ ] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_countersignature_gate.feature` and confirm green before the next phase.

## 4. Members, limits and alerts

- [ ] 4.1 `SpvLimits`, `SpvMembersController`, lazy tab, stats cards, filter, Send reminder action; verify: H12–H14, E17–E22.
- [ ] 4.2 `spv_limit_alerts`, nightly job, notifier, `config/schedule.rb`; verify: E5, H13 by running the job twice.
- [ ] 4.3 Query-count steps for members tab (≤ 12) on 30+ members.
- [ ] 4.4 User guide with FAQs for US investor eligibility, mapped in `USER_GUIDE_MAPPING`; verify: UserGuideLint.
- [ ] 4.5 Write `features/funds/spv_member_limits.feature` (H12–H14, E5, E17–E22).
- [ ] 4.6 UI review: screenshot each new or changed screen beside its reference in design.md *Screen standards* and fix differences.
- [ ] 4.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_member_limits.feature`; fix every N+1 in this change's code from `log/prosopite.log`.
- [ ] 4.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/spv_member_limits.feature` and confirm green before the next phase.

## 5. Whole-change checks

- [ ] 5.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario and the reverse.
- [ ] 5.2 Security: each design.md Security row implemented and its test green; `bundle exec brakeman -q`, `bundle exec bundler-audit`, `bundle exec rubocop` on changed files.
- [ ] 5.3 Write `post_deploy_steps/us-spv-investor-onboarding.md` from design.md; `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 5.4 (QA, not the apply agent) Run qa-checklist.md and record the sign-off.
