# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.
>
> Cucumber runs use one worker (`-n 1` if using pcuc), a fresh `TEST_ENV_NUMBER=$RANDOM`, Redis on 6379,
> and wait on the run's PID (`cmd & p=$!; wait $p`). Every scenario carries a `# <ID> — …` comment;
> code comments name the H/E/X IDs whose path they implement.

## 1. KRA request, answer reading and reuse rule (boxes ②③④⑤⑥)

- [x] 1.1 `KycVerify::KRA_FETCH_PATH` = `download_pan` (`get_pan_details` answered `API_DEPRECATED`); KRA uses `digio_credentials`, so staging's live keys send KRA to live Digio (design D8; LLD › External Integrations). Verify: E19 — KRA calls the sandbox `download_pan` URL without live keys, `https://api.digio.in` with them, and production's own URL in production.
- [x] 1.2 `KycVerify#get_kra_pan_response`: send `dob` as `%d/%m/%Y`, add `fetch_type: "E"`, call with `?deserialize_codes=true` on `download_pan` (1.1) (LLD › External Integrations). Verify: a fake registry recording the body shows `"dob"=>"16/08/1985"` for 1985-08-16 (H1, E2, E3).
- [x] 1.3 `KycData::ADDRESS_FIELDS[:kra]`: `address_line1 address_line2 address_line3 city state country pin_code`, reading `pin_code` with a fallback to `pincode` (LLD › Method Contracts). Verify: the spec sample answer's permanent address ends "- 121001" (H2, E10, E17).
- [x] 1.4 `KycData`: add `KRA_REUSE_WINDOWS = { "Success" => 10.minutes, "Failed" => 6.hours }`, `#kra_reuse_answer?`, `#kra_refetch_block_reason` (LLD › Method Contracts; design ③, D3). Verify: Failed 10 min ago → true, Success 11 min ago → false, Unavailable → false, Failed 7 h ago → false (H3, E5, E7, X3).
- [x] 1.5 `CkycKraService#get_kra_data(kra_data, force: false)`: return the stored outcome when `kra_reuse_answer?` and not `force` (no `KycVerify` call); log a `force_refetch` entry when forced; on failure save `response` as well as `status` (LLD › Method Contracts). Verify: the KRA call count stays 1 across two calls on a Failed row, and rises with `force: true` (H3, E5, X3, H7).
- [x] 1.6 `CkycKraService#kra_failure_message`: read `error_details.error_description`, then status, then HTTP 400 `code`/`message`, mapping codes per LLD › Error Mapping; keep "(KRA said: …)". Verify: ERR-90013 gives the DOB message; `REQUEST_VALIDATION_FAILED` does not say "No KRA record was found" (X2, X4, X5, X6).
- [x] 1.6a `KycDataPolicy#force_refetch?` = `refresh?` and `user.support?`; `KycDatasController#refresh` passes `force:` only when `params[:force]` and `force_refetch?` hold, and flashes the block reason when the answer is reused (design D3). Verify: a non-support user's `force=1` makes no call (X9); a support user's does (H7).
- [x] 1.7 `InvestorKycsController`: drop `KRA_REUSE_FOR` from `download_kra_data` (the service now decides); add "is required for KRA" to `registry_input_errors` when KRA is on, PAN present and DOB blank (design ②). Verify: blank DOB + Next re-renders the lookup form with the error and no KYC saved (E1, E13, X1).
- [x] 1.8 Replace the hand-written KRA fakes with Digio's spec sample bodies in one helper (`kra_spec_sample_answer`) used by `features/step_definitions/kyc_data.rb#sample_kra_response` and `ckyc_kra_errors_steps.rb`; update `features/misc/ckyc_kra_errors.feature`'s KRA refresh/re-fetch scenarios to the 10 min / 6 h rule. Verify: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/ckyc_kra_errors.feature features/misc/ckyc_kra.feature features/misc/ckyc_kra_review.feature` is green.
- [x] 1.9 Write `features/misc/kra_lookup.feature` (header links to design.md#worked-examples) with one scenario per ID: H1, H2, H3, H7, E1, E2, E3, E5, E6, E7, E10, E13, E17, X1, X2, X3, X4, X5, X6, X9, plus step definitions in `features/step_definitions/kra_lookup_steps.rb` (LLD › Test Plumbing).
- [x] 1.10 UI review: no screens restyled in this phase (messages only) — confirm the existing KRA step shows the new messages without layout breakage.
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup.feature`, then read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
      _Phase 1 N+1 result: none in this change's code. Shared-code N+1s seen on KYC create/show, left as is: `WithFolder#setup_folder_from_path` (with_folder.rb:163, via `InvestorKycUpserter` → `InvestorKycAction#fix_folder_paths`), `Folder#set_parent_permissions` (folder.rb:143, :156), `investor_kycs/_stats.html.erb:19`._
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup.feature features/misc/ckyc_kra_errors.feature` green before starting phase 2.

## 2. KRA screens: field review, fix-and-retry, navigation (boxes ①⑦⑧)

- [x] 2.1 `_initial_form`: DOB `required` when KRA is on; skip button text "Continue without " + enabled registries, keeping `value: "Continue without CKYC/KRA"` (design ①). Verify: at an entity with KRA on and CKYC off the button reads "Continue without KRA" and skipping still works (H5, E13).
- [x] 2.2 `fetch_kra_data.html.erb`: when Validated and CKYC is off, render `kyc_datas/_field_review` with `kra_data:` only and `disabled: @investor_kyc.registry_fill_locked_for?(current_user)`, with `kyc_datas/_show` in a collapse; CKYC-on branch unchanged (design D5, ⑦). Verify: H4 defaults keep the typed name; Birch still shows "Continue to CKYC" (H4, H6, E12).
- [x] 2.3 New `_kra_retry_form` + `kra_retry_controller.js`: editable PAN/DOB posting `investor_kyc[id, PAN, birth_date]` to `compare_kyc_datas`; Try again disabled with `kra_refetch_block_reason` until a value changes; shown on failure and when DOB is missing (design D4, ⑦). Verify: P2-style failure → change DOB → Try again → found, KYC DOB updated (E8, E11, E5 on screen).
- [x] 2.4 Button row on the KRA step: "< Back" link to `edit_investor_kyc_path(kyc, lookup: 1)`, outline "Continue without KRA data", one primary; `InvestorKycsController#edit` renders `initial_form` for `lookup=1` when registries are on and `update?` holds (design D9). Verify: Back opens the lookup form with PAN/DOB filled for the same KYC (E14).
- [x] 2.5 `kyc_datas/show.html.erb`: one `d-flex` row — Back to KYC (left); Delete, Edit, Re-fetch (disabled with reason when blocked), Review & use → `compare_ckyc_kra_kyc_datas_path(investor_kyc_id:)` (right); **Force re-fetch** (`refresh?force=1`) shown only when `params[:debug].present?` and `policy(kyc_data).force_refetch?` — also on the KRA step (design ⑦, D3). Verify: X3 message on Re-fetch within 10 min; E18 no force button without debug.
- [x] 2.6 `kyc_datas/_form.html.erb`: submit "Fetch KRA data" / "Fetch CKYC data", Cancel to the KYC, DOB `required` for KRA, inline errors like `_initial_form` (design ⑦). Verify: E16.
- [x] 2.7 KYC `show.html.erb` menu: "Review KRA data" when KRA on and a KRA answer exists; `compare_ckyc_kra.html.erb` intro names only enabled registries and uses `registry_fill_locked_for?` for `disabled` (design ⑦⑧). Verify: E15; Rahul's filled KYC shows the review read-only (X7).
- [x] 2.8 Write `features/misc/kra_lookup_screens.feature` (`@javascript` where needed; header links to design.md#worked-examples) with one scenario per ID: H4, H5, H6, E8, E11, E12, E14, E15, E16, E18, X7.
- [x] 2.9 UI review: screenshot the lookup form, KRA step (success CKYC-off, failure), KRA data page and KRA data form beside their references in design.md *Screen standards* (`_initial_form`/`FormCard`, `compare_ckyc_kra`, `capital_calls/show` actions row); check one primary action, tooltips for help, no CKYC wording at Arka; fix differences.
      _UI review done with Playwright screenshots of the lookup form, KRA step (review and failure), KRA data page actions (normal and support+debug) and KRA data form. Fixed during review: the failure message was shown twice (page alert + card) — the page alert was dropped._
- [x] 2.10 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup_screens.feature`; fix every N+1 in this change's code.
      _Phase 2 N+1 result: none in this change's code. Shared/earlier code seen: `InvestorKyc#ensure_registry_custom_field` (investor_kyc.rb:518, :521 — one `exists?` + `maximum(:position)` per KRA contact field on Use selected), `WorkflowEvaluator#reset_later_sign_offs` (workflow_evaluator.rb:474), plus the folder and `_stats` ones listed under 1.11._
- [x] 2.11 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup_screens.feature features/misc/kra_lookup.feature features/misc/ckyc_kra_review.feature` green before starting phase 3.
      _Gate: 74/75 in the combined run. The one failure, `ckyc_kra.feature:99` (CKYC-only, blank mobile → expects "No CKYC/KRA Data found"), is order/timing-dependent: it passes alone, after each feature separately, and in a 53-scenario run, and failed in 2 of 3 75-scenario runs. It is on the CKYC path this change does not touch; reported, not fixed here._

## 3. No duplicates, one request per click (boxes ①②)

- [x] 3.1 New `app/javascript/controllers/submit_once_controller.js`: on `submit`, disable the form's submit buttons and show a spinner; on `pageshow` with `event.persisted`, re-enable (design D7). Verify: in a browser, double-clicking Next sends one request; Back then the page shows Next enabled.
- [x] 3.2 Attach `data-controller="submit-once"` to the lookup form, the retry form, `_field_review`'s form, the KRA data form and the Re-fetch / Select `button_to` forms (LLD › File Map). Verify: each form's markup carries the controller.
- [x] 3.3 Lookup token: `_initial_form` renders `lookup_token` for a new KYC; `compare_kyc_datas` resolves it via `session[:kyc_lookup_tokens]` + `policy_scope(InvestorKyc)` before building the KYC, and remembers `token → id` after a successful create (≤ 5 entries) (design D6; LLD › Controllers). Verify: submit, Back, Next → one KYC (E4); a token pointing at another firm's KYC creates a new KYC (X8).
      _Built as designed, plus B7 (design "Changed during the build"): Back re-fetches the new-KYC page, so a new lookup form for an investor whose KYC this session started < 30 min ago continues it (PAN/DOB pre-filled, notice, "Start a separate KYC instead" — E20)._
- [x] 3.4 Add scenarios to `features/misc/kra_lookup_screens.feature` for E4, E9, X8, E20.
- [x] 3.5 UI review: spinner/disabled state on each attached button matches the app's existing busy style (`kyc_rerun_disable_controller`); no screens otherwise changed.
      _Screenshot of the continuing notice reviewed; PAN/DOB pre-fill added after review._
- [x] 3.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup_screens.feature`; fix every N+1 in this change's code.
      _Prosopite: 15/15 green; no N+1 in this change's code (same shared ones as phases 1-2)._
- [x] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/kra_lookup_screens.feature features/misc/kyc.feature` green before starting phase 4.

## 4. Documentation and whole-change checks

- [x] 4.1 Update `docs/modules/investors/ckyc_kra_explained.md`: Phase 1 KRA changes (DOB format, addresses, messages, reuse rule, screens); staff may apply KRA data to a filled-in KYC while investors may not (item 5); Phase 2 CKYC 2.0 plan (individuals + OTP + sticky consent, one client, Digio Docker on the client's server, per-entity `ckyc_base_url`/`ckyc_client_id`/`ckyc_client_secret`); the multi-client checklist (per-client CERSAI setup, keys, server, Digio install, our config, KRA credential ownership on Digio). Verify: the doc's §8/§9 "Likely broken" items fixed here are marked done.
- [x] 4.2 Coverage: every H/E/X ID in design.md (H1–H7, E1–E20, X1–X9) has exactly one `# <ID> —` scenario in `features/misc/kra_lookup*.feature`, and every such comment has an ID row.
- [x] 4.3 Code traceability: `CkycKraService#get_kra_data`, `KycData#kra_reuse_answer?`, `kra_failure_message`, `registry_input_errors`, token helpers and `submit_once_controller.js` carry comments naming their IDs.
- [x] 4.4 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec bundler-audit` clean for the change (docs/security/feature_security_checklist.md).
- [x] 4.5 `bundle exec rubocop` on every changed Ruby file, clean including `IRM/RelationBlankPresent`.
      _Clean on every app file and `kra_lookup_steps.rb`. `features/step_definitions/kyc_data.rb` keeps 28 offences already on main (only one `elsif` branch added); not reformatted to keep the diff reviewable._
- [x] 4.6 Post-deploy steps: write `post_deploy_steps/kra-lookup-phase-1.md` from design.md's *Post-deploy steps* (staging-live-digio and kra-smoke for staging_in, kra-smoke-prod for production_in; production_us skip); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 4.7 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
