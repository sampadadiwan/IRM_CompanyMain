# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**.

## 1. Reproduce

- [x] 1.1 Write `features/core/investor_kyc_type_switch.feature` (steps in
      `features/step_definitions/investor_kyc_type_switch_steps.rb`) covering H1, H2, E1, E2, E3,
      X1, X2 from the report's Verification table. Run
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/investor_kyc_type_switch.feature`
      and confirm H1, H2, E2, E3, X1, X2 fail. Record the failure output.
      Recorded (8b83bd7642): 7 scenarios, 6 failed, E1 passed.
      H1 form_type_id expected 4 got 3 · H2/E2 KYC Type select shows "Individual" · E3 expected nil
      got 3 · X1 `ArgumentError: 'Foo' is not a valid kyc_type` · X2 form_type_id expected 4 got 5
      (the other firm's).

## 2. Fix

- [x] 2.1 Add private `InvestorKycsController#kyc_form_type_for(kyc, requested_id = nil)`: the KYC
      entity's form type of `kyc.type` with `requested_id`, else the entity's last of that type
      (report: Fix row 5). Verified by 2.4.
- [x] 2.2 `#edit`: ignore an unknown `kyc_type`; on a real type change, re-pick the form type unless
      it is a legacy `InvestorKyc` one (report: Fix rows 1, 4). Verified by H1, E1, E3, X1.
- [x] 2.3 `#new`: top-level `kyc_type` wins, unknown → Individual; `form_type_id` not mass-assigned,
      resolved through 2.1 (report: Fix rows 2, 3, 4). Verified by H2, E2, X2.
- [x] 2.4 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/investor_kyc_type_switch.feature`
      and confirm H1, H2, E1, E2, E3, X1, X2 pass before starting phase 3.

## 3. Regression and cleanup

- [x] 3.1 Run the KYC features in `features/core` (`investor_kyc*.feature`, `custom_fields*.feature`)
      and confirm they are green.
      Done: `investor_kyc*`, `custom_field*`, `dynamic_kyc_steps`, `form_custom_field_validations`, `kyc_*` —
      260 scenarios, 260 passed.
- [x] 3.2 Blast Radius callers: run the KYC import features (R2) and the KYC create/update features
      (R1) and confirm they are green.
      Done: `features/misc/kyc.feature` (KYC import + create/update) 10/10; R1 also covered by 3.1.
- [x] 3.3 Run `bundle exec rubocop` on the changed files and confirm it is clean, including the
      `IRM/RelationBlankPresent` cop.
      Done: steps file clean; controller has 2 `Layout/ExtraSpacing` offenses at lines untouched by
      this fix, present on 8b83bd7642 too.
- [x] 3.4 N+1 check: not applicable — the fix adds at most two single-row form type lookups to a
      single-record page.
- [x] 3.5 UI check: no layout changes; the KYC New/Edit screens render the same partials.
- [x] 3.6 Security: items 2 and 4 from the report's Security table met, X1 and X2 green; Brakeman
      clean for `investor_kycs_controller.rb`.
      Done: X1, X2 green; Brakeman 0 warnings for the controller.
- [x] 3.7 Post-deploy steps: write `post_deploy_steps/fix-kyc-type-switch-form-type.md` with
      `None — code-only fix`; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
      Done: lint "all files well-formed"; feature 29/30. PD2 fails on main as well, for 10 other archived
      changes without a file (integration-*, teams-alerts, webhook-out-v2, xero-*), not this one.
