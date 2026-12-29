# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

> **Test runs on this machine:** one worker only, chunks of at most ~40 scenarios, logs in `tmp/`.
> Every run: `TEST_ENV_NUMBER=$RANDOM` (preload that number's DB with
> `RAILS_ENV=test TEST_ENV_NUMBER=<n> bin/rails db:test:load_schema` first), Redis up on 6379, and wait on the
> run's PID (`cmd & p=$!; wait $p`). Never commit `db/schema.rb` or `db/schema_test.rb`.

> **Traceability:** every scenario has a `# <ID> — <path>` comment above it; code branches name the IDs they
> implement ([business-rules.md](business-rules.md)). Restored scenarios keep their names and gain the comment.

## 1. Restore CKYC 1.0 and keep CKYC 2.0 dark

- [x] 1.1 Add `Ckyc.v2?` in `app/packs/core/investor_kycs/services/ckyc.rb` (LLD Method Contracts; D1; IDs H1,
      E1–E3). Verify: `CKYC_VERSION=2 bin/rails runner 'p Ckyc.v2?'` prints true; unset, `v2` and `1` print false.
- [x] 1.2 Park the 2.0 tests (D9; LLD Test Plumbing): put `@ckyc-v2` on the first line of `ckyc_connection`,
      `ckyc_consent_fallbacks`, `ckyc_duplicates_updates`, `ckyc_key_vault`, `ckyc_lookup`, `ckyc_registration`,
      `ckyc_registration_details` (`features/kyc/`) and `features/security/ckyc_access.feature`, then comment every
      line; add `features/support/ckyc_version.rb` (`Around('@ckyc-v2')` sets `CKYC_VERSION=2`; a step sets it for
      one scenario and restores it). Verify: `bundle exec cucumber --dry-run` on those files lists 0 scenarios.
- [x] 1.3 Restore the 1.0 tests (LLD Restore Map › Features): the `@ckyc` scenarios of `ckyc_kra.feature`,
      `ckyc_kra_errors.feature`, `ckyc_kra_followups.feature`, `ckyc_kra_review.feature` from `e430d8ae01^`, keeping
      KRA phase 1's scenarios and steps; their #1980 versions tagged `@ckyc-v2` and commented beside them; restore
      `fake_registry` and the `sample_*` fixtures; move #1980 bodies of same-text steps into
      `features/step_definitions/kyc/ckyc_2_shared_steps.rb`, commented. Add the ID comments. Verify:
      `bundle exec cucumber --dry-run features/kyc/ckyc_kra*.feature` shows no undefined or ambiguous step.
- [x] 1.4 Restore `KycVerify` 1.0 calls verbatim (LLD Restore Map › `kyc_verify.rb`; D2). Verify:
      `git diff e430d8ae01^ -- app/packs/core/investor_kycs/services/kyc_verify.rb` shows no 1.0 difference.
- [x] 1.5 Restore `CkycKraService` 1.0 bodies as private `*_v1`, `ckyc_failure_message`, `log_ckyc_failure`; each
      public method returns the 2.0 body only `if Ckyc.v2?`; add `switch_to_ckyc_v1` and make `find_or_prepare`
      switch by version (LLD Restore Map; D2, D6; IDs H2, H6, E12, X4–X7). Verify: the diff against `e430d8ae01^`
      shows only the `Ckyc.v2?` wrapping, KRA phase 1 hunks and ID comments.
- [x] 1.6 Restore the controller hunks (LLD Restore Map › controllers): `compare_kyc_datas` phone check and
      `phone:` on its redirects, 1.0 `fetch_ckyc_data` body (2.0 body under `Ckyc.v2?`), `KycDatasController#new/
      #create` set `api_version 2` only if v2, 1.0 flash texts (IDs E5, E6, X3, E13). Verify: restored scenario
      "A mobile number that isn't 10 digits is caught before the KYC is saved" passes.
- [x] 1.7 Restore the view hunks (LLD Restore Map › Views; D4): mobile field in `_initial_form` and
      `kyc_datas/_form`, `phone` on Continue to CKYC in `fetch_kra_data`, 1.0 wording in `enter_ckyc_otp` and
      `choose_ckyc_record` (IDs J1.1–J1.4, H2). Verify: restored scenario "Create KYC with CKYC and KRA enabled -
      All inputs provided" passes.
- [x] 1.8 Gate 2.0 in the policies (design ⑦; LLD Security Detail): every predicate of `CkycConnectionPolicy`,
      `CkycSubmissionPolicy`, the 2.0 ones in `InvestorKycPolicy` and `KycDataPolicy` start with `Ckyc.v2? &&`;
      new `InvestorKycPolicy#ckyc_districts?` used by `InvestorKycsController#ckyc_districts` (ID X10). Verify:
      `bin/rails runner` with a fund user shows each predicate false.
- [x] 1.9 Gate 2.0 on screens and lists (design ⑦): `_show` panel, `_index` column + filter, `kyc_datas/_show`
      badge, `InvestorKycList` preload, `InvestorKyc.ransackable_scopes`, `AdminNavigationHelper`, users `_form`,
      `User::TAG_SUGGESTIONS`, `UsersController#user_params` (IDs E14–E17). Verify: KYC page, KYC list, admin menu
      and user form render without 2.0 parts in the dev app.
- [x] 1.10 Gate 2.0 hooks and jobs (design ⑦; LLD Background Jobs): `InvestorKyc#assign_ckyc_identity` /
      `#ckyc_identity!`, `EntityEnabled#validate_ckyc_connection` / `#record_ckyc_enabled`,
      `WithESignatures` consent hook, `perform` guard in the five `Ckyc*Job`s, Sidekiq initializer create-or-destroy
      (IDs E14, E18, E19, E24). Verify: `bin/rails runner 'CkycStatusPollJob.new.perform'` makes no HTTP call; the
      initializer boots with the names missing in Redis.
- [x] 1.11 Write `features/security/ckyc_2_0_dark.feature` (H1, E1, E2, E3, E14–E19, E24, X10, X11) and the
      phase-1 rows of `features/kyc/ckyc_1_0_lookup.feature` (H4, E4, E6, E7, E8, E12, E13, X7, X8), with steps in
      `features/step_definitions/shared/ckyc_1_0_steps.rb` (check both step file names are new first); headers link to
      business-rules.md.
- [x] 1.12 UI review: new KYC form, KRA step, OTP screen, choose page and CKYC data form beside the same screens at
      tag V9.3.16 (design *Screen standards*: "itself before #1980"); KYC page and list without 2.0 parts. Fix
      differences.
- [x] 1.13 N+1 check: `PROSOPITE=1` run of this phase's features (truncate `log/prosopite.log` first, never commit
      it); fix every N+1 whose stack is in this change's code; the KYC list issues no `ckyc_identities` query.
- [x] 1.14 Run green, in chunks: `features/kyc/ckyc_kra.feature`, `ckyc_kra_errors.feature`,
      `ckyc_kra_followups.feature`, `ckyc_kra_review.feature` (restored H2, H3, H5–H8, E5, E9–E11, X1–X6, X9 and
      the KRA scenarios), `features/kyc/ckyc_1_0_lookup.feature`, `features/security/ckyc_2_0_dark.feature`. Do not
      start phase 2 until all pass.

## 2. Align CKYC 1.0 to Digio's v1.3 document

- [x] 2.1 `KycVerify`: document paths under `digio_credentials`' base, sample request bodies, `customer_id`
      `"KYC-<investor_kyc_id>"`, new `resend_ckyc_otp` (LLD Method Contracts and External Integrations; D12, D14,
      D16). First write the `@ckyc-http` rows H10, E32, X13 in `ckyc_1_0_lookup.feature`; verify they pass.
- [x] 2.2 `CkycKraService` reads the document's replies: one match from `search_response.ckyc_reference_id`,
      several from `search_results`, download success = `personal_details`; message table of design ③; company
      KYC check; resend path; `otp_cancelled` marker (D12, D14–D16; IDs H11, H12, E26–E31, X12). Verify with the
      matching rows of 2.4.
- [x] 2.3 `KycData`: `ckyc_search_candidates` keyed by `ckyc_reference_id`; `pending_otp_request_id` honours
      `otp_cancelled` (D15; LLD Method Contracts; IDs E25, E28). `Ckyc::Record` reads one shape (D13; IDs H11,
      X14). Verify: `grep -n download_response app/` finds nothing.
- [x] 2.4 Controllers and views: `select_ckyc_record` takes `ckyc_reference_id`; choose page radio value and
      "Mobile ••••NNNN" hint; resend flash "The OTP was sent again to …"; wrong-OTP re-render shows attempts left
      (IDs E25, E27, H12). Verify: E25 and H12 pass.
- [x] 2.5 Replace the `sample_*` fixtures and fake answers with the document's examples; update the restored
      scenarios' registry texts and CKYC numbers to the document's (names unchanged); "the CKYC registry was asked
      for N OTPs" counts resends too (LLD Test Plumbing). Verify: the four `ckyc_kra*.feature` files pass.
- [x] 2.6 Write the remaining phase-2 rows in `features/kyc/ckyc_1_0_lookup.feature`: H11, H12, E25–E31, X12, X14.
- [ ] 2.7 UI review: OTP screen (attempts left, resend message) and choose page (mobile hint) beside V9.3.16.
- [x] 2.8 N+1 check under Prosopite for this phase's features; fix every N+1 in this change's code.
- [x] 2.9 Run green, in chunks: `features/kyc/ckyc_1_0_lookup.feature` (H4, H10–H12, E4, E6–E8, E12, E13,
      E25–E32, X7, X8, X12–X14) and the four `ckyc_kra*.feature` files again. Do not start phase 3 until all pass.
- [x] 2.10 Calls go to the fund's DigiCKYC service through its `CkycConnection` (D17): `KycVerify#ckyc_service`,
      `CkycNotSetUp` → `CKYC_NOT_SET_UP`; Admin › CKYC connections open under both versions. Rows E32 (fund's
      service) and E33 (no usable connection, outline) in `ckyc_1_0_lookup.feature`; Enable CKYC needs a usable
      connection under both versions (E24); setup steps in
      `docs/operations/ckyc_1_3_setup.md`.
- [x] 2.11 Certificate-expiry email under both versions (D18, E34) and the key backup for 1.0's keystore (D19,
      E35): `ckyc_1_0_certificate_expiry.feature`, `ckyc_1_0_key_backup.feature`.

## 3. Robustness

- [x] 3.1 Mobile on the row, not in addresses (D7; LLD Controllers): `compare_kyc_datas` prepares the CKYC row
      with the phone; `download_kra_data` and `fetch_ckyc_data` read `ckyc_data.phone`; no phone → the row's edit
      form with "A 10-digit mobile number is needed to send the CKYC OTP."; remove `phone` from every CKYC
      `_path(` call and from `fetch_kra_data` (IDs H9, E21). Verify: `grep -rn "phone:" app/packs/core/investor_kycs`
      shows no `phone` argument to a route helper.
- [x] 3.2 Guards with CKYC on (D8): drop the `ckyc_enabled` exclusion for `submit-once` and the lookup token in
      `_initial_form` and `compare_ckyc_kra`; `submit-once` on the OTP Submit, choose-record, Continue to CKYC and
      CKYC data forms (IDs E20, E22). Verify: double-clicking Next in the dev app makes one KYC.
- [x] 3.3 `DevPiiScrubber`: add `"phone" => :digits` to `kyc_data` (design Security 21; ID E23). Verify: the
      scrubber's existing feature still passes.
- [x] 3.4 Write `features/kyc/ckyc_1_0_robustness.feature` (H9, E20, E21, E22, E23), request paths recorded per
      scenario (LLD Test Plumbing).
- [ ] 3.5 UI review: busy states on Next, Submit, Send OTP to this record, Continue to CKYC.
- [ ] 3.6 N+1 check under Prosopite for this phase's features.
- [x] 3.7 Run green, in chunks: `features/kyc/ckyc_1_0_robustness.feature`, then every phase 1–2 feature again,
      plus `features/kyc/kra*.feature` if present (KRA screens share these forms).

## 4. Whole-change checks

- [ ] 4.1 Coverage: every H/E/X ID in business-rules.md (H1–H12, E1–E35, X1–X14) has exactly one `# <ID> —`
      scenario in features/, and every such comment has an ID row.
- [ ] 4.2 Security checklist: each row of design.md's Security table (1–25) is implemented as written and its test
      is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec bundler-audit` clean
      for the change (docs/security/feature_security_checklist.md).
- [ ] 4.3 Post-deploy steps: write `post_deploy_steps/restore-ckyc-1-0.md` from design.md's *Post-deploy steps*
      (`staging_in`, `production_in`; `production_us`: `None — CKYC is India-only`); run
      `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber
      features/core/post_deploy_steps.feature` green.
- [ ] 4.4 Docs: a comment line (no value) for `CKYC_VERSION` next to `CKYC_ALLOWED_HOSTS` in `.env.production.in`
      and `.env.staging.in` ("unset = CKYC 1.0; 2 = CKYC 2.0, test servers only"); a "Parked: CKYC 1.0 is live,
      2.0 runs only with `CKYC_VERSION=2`" note at the top of `docs/modules/investors/ckyc_2_0_architecture.md`;
      in `openspec/changes/archive/2026-12-24-ckyc-2-0-digio/proposal.md` decision 3, note it was superseded by restore-ckyc-1-0.
      Verify: `git diff --stat` lists only these doc files for this task.
- [ ] 4.5 `bundle exec rubocop` on every modified Ruby file clean, including `IRM/RelationBlankPresent`.
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on the deployed staging build, after the
      `ckyc-1-0-live-check` post-deploy step, and record the sign-off.
