# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's
> code; (c) run the phase's Cucumber features green. Do not start the next phase until all three
> pass — fix the phase you're on rather than coming back later.
>
> **Every cucumber run:** one worker only; `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema`
> first, then `RAILS_ENV=test TEST_ENV_NUMBER=$N bundle exec cucumber …` with the same N; Redis up on 6379;
> afterwards `git status --short db/` must be empty (`git checkout -- db/schema.rb db/schema_test.rb` if not).

## 1. New KYC needs an investor (⑦, D8)

- [ ] 1.1 In `InvestorKycsController#compare_kyc_datas`, after `authorize` and before `skipping`, refuse a new
      KYC whose `investor_id` is blank: HTML re-renders `new` with `locals: { form: "initial_form" }`, 422, error
      `investor_id` "must be chosen"; JSON 422 `{ "investor_id": ["must be chosen"] }`. Comment `# X9, X10`.
      (LLD › Controllers, Params and Responses.) Verify: `bin/rails runner` not needed — covered by 1.2.
- [ ] 1.2 Add X9 and X10 to `features/kyc/kra_lookup_screens.feature` (`# X9 — Error case: …`, `# X10 — …`),
      with steps `When I open the blank new individual KYC page` and `When an API caller posts the lookup without
      an investor` in `features/step_definitions/kyc/kra_lookup_steps.rb`. (LLD › Test Plumbing.)
- [ ] 1.3 UI review: no screen layout changed; screenshot the refused form and check the error shows in the
      existing "Please fix these" box.
- [ ] 1.4 N+1 check: `PROSOPITE=1` run of `features/kyc/kra_lookup_screens.feature`; read `log/prosopite.log`
      (truncate first, never commit); fix any N+1 in this change's code.
- [ ] 1.5 Run `features/kyc/kra_lookup_screens.feature` green (wait on the run's PID) before phase 2.

## 2. Lookup steps accept the link (②③④, D1–D5, D9)

- [ ] 2.1 Create `app/packs/core/investor_kycs/controllers/concerns/signed_kyc_link.rb`: `LINK_ACTIONS`,
      `prepend_before_action :resolve_signed_kyc_link` (lookup actions, only with `signed_id`),
      `step_investor_kyc_id`, `render_invalid_signed_link` (the 410 page moved from `set_investor_kyc`),
      locked check via `InvestorKycPolicy#signed_id_investor?`, `pundit_user`, `kyc_link_params` +
      `helper_method`, `authenticate_api_caller`. Comments name X1–X8, E4. (LLD › Method Contracts.)
      Verify: `bundle exec rubocop` on the file is clean.
- [ ] 2.2 `InvestorKycsController`: `include SignedKycLink`; replace the skip line with ONE
      `skip_before_action :authenticate_user!` over existing link actions + `compare_kyc_datas download_kra_data
      fetch_ckyc_data assign_kyc_data`, and the matching `authenticate_api_caller` line; `set_investor_kyc` skips
      re-resolving when `@signed_id_user` is set and uses `render_invalid_signed_link`; remove its own
      `pundit_user`/`authenticate_api_caller`. Verify: existing `features/security/shared_link_revocation.feature`
      green.
- [ ] 2.3 `KycDatasController`: `include SignedKycLink`; one `skip_before_action :authenticate_user!` for
      `compare_ckyc_kra send_ckyc_otp download_ckyc_with_otp choose_ckyc_record select_ckyc_record refresh` with
      `if: signed_id present`, plus `authenticate_api_caller`; confirm `resolve_signed_kyc_link` runs before
      `set_kyc_data`. CKYC 2.0 actions stay out (D9). Verify: X6 below gets the login page.
- [ ] 2.4 Add the six `KycDatasController` actions to `features/security/allowlists/unauthenticated_actions.yml`
      as `(conditional)` with a reason naming the signed KYC link and the KYC comparison; reconcile with the
      regenerate command in that file's header. Verify: `features/security/security_surface_drift_guard.feature` green.
- [ ] 2.5 Write `features/kyc/kyc_signed_link_lookup.feature` (header links design.md#worked-examples) and
      `features/step_definitions/kyc/kyc_signed_link_steps.rb` with the direct-request rows: X1, X2, X3, X4, X5,
      X6, X7, X8, E4, E5 — each with its `# <ID> — …` comment. Requests carry `signed_id` built in the step
      (screens are phase 3). (LLD › Test Plumbing.)
- [ ] 2.6 UI review: no screens changed in this phase.
- [ ] 2.7 N+1 check: `PROSOPITE=1` run of `features/kyc/kyc_signed_link_lookup.feature`; fix any N+1 in this
      change's code.
- [ ] 2.8 Run `features/kyc/kyc_signed_link_lookup.feature`, `features/security/shared_link_revocation.feature`,
      `features/security/security_surface_drift_guard.feature` and `features/security/kyc_data_access.feature`
      green before phase 3.

## 3. Screens keep the link (⑥, D6, D7)

- [ ] 3.1 Create `app/packs/core/investor_kycs/helpers/kyc_link_helper.rb` with `kyc_link_field`; make it
      available to both controllers' views. Verify: rubocop clean.
- [ ] 3.2 Controllers: `compare_path` in `fetch_ckyc_data` / `fetch_ckyc_data_v1`, the redirects in
      `compare_kyc_datas` and `assign_kyc_data` merge `kyc_link_params`; D7 — a link visitor without a mobile
      goes to `edit_investor_kyc_path(@investor_kyc, lookup: 1, **kyc_link_params)` with the existing message.
      Comments name H1–H6, E7. (LLD › Controllers, Params and Responses.)
- [ ] 3.3 Views: `_initial_form`, `_kra_retry_form`, `_field_review`, `choose_ckyc_record` get `kyc_link_field`;
      `fetch_kra_data`, `compare_ckyc_kra` (incl. `back_here`), `enter_ckyc_otp` (submit, resend, Back, D7 "update
      mobile" link) merge `kyc_link_params` into every in-flow URL. Verify: the LLD File Map grep check.
- [ ] 3.4 Extend `features/kyc/kyc_signed_link_lookup.feature` with the browser journeys H1, H2, H3, H4, H5, H6,
      E1, E2, E3, E6, E7, E8, E10 (CKYC 1.0 fake `features/support/digio_ckyc_v1.rb`, KRA fake), each with its
      `# <ID> — …` comment; a step asserts every in-flow link on each page keeps `signed_id`.
- [ ] 3.5 UI review: screenshot lookup form, KRA step, OTP, choose record and review opened from the link beside
      the same screens logged in; they must look identical.
- [ ] 3.6 N+1 check: `PROSOPITE=1` run of `features/kyc/kyc_signed_link_lookup.feature`; fix any N+1 in this
      change's code; E10's budget (≤ 4 extra queries) holds.
- [ ] 3.7 Run `features/kyc/kyc_signed_link_lookup.feature`, `features/kyc/ckyc_1_0_lookup.feature` (E9),
      `features/kyc/ckyc_1_0_robustness.feature`, `features/kyc/kra_lookup_*.feature` and
      `features/kyc/ckyc_kra_*.feature` green (chunked, one worker).

## 4. Whole-change checks

- [ ] 4.1 Coverage: every H/E/X ID in design.md (H1–H6, E1–E10, X1–X10) has exactly one `# <ID> —` scenario in
      features/ (E9 is the existing `ckyc_1_0_lookup` run, noted in the feature header), and every such comment
      has an ID row.
- [ ] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and
      its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec
      bundler-audit` clean for the change (docs/security/feature_security_checklist.md).
- [ ] 4.3 Post-deploy steps: write `post_deploy_steps/kyc-signed-link-registry-lookup.md` from design.md's
      *Post-deploy steps* (step `link-lookup-qa`, staging_in); run `bin/rails post_deploy:lint` and
      `features/core/post_deploy_steps.feature` green.
- [ ] 4.4 `bundle exec rubocop` on every changed Ruby file; update design.md's *Changed during the build* table
      for anything that differed from the plan.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on staging IN with the Digio testbed and record the sign-off.
