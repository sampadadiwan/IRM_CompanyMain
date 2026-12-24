# Tasks

> **Phase gate:** each numbered group is a phase. It ends with the UI review, the N+1 check and a green run. Don't start the next phase until they pass.
>
> Same branch and PR as `kra-registered-prefill`; implement that change first. One cucumber worker. Every run: fresh `TEST_ENV_NUMBER`, schema preloaded with `RAILS_ENV=test bin/rails db:test:load_schema` on the same number, output to a log under `tmp/`.

## 1. Move the existing KRA tests onto CVL (no app code)

- [x] 1.1 Run the KRA feature files as they are and save the scenario list with results to `tmp/remove-kra-digio-before.txt`; verify the file lists every scenario as passing or names the ones already failing.
- [x] 1.2 Point `fake_kra` in `kra_lookup_steps.rb` at `Kra::Cvl::Gateway#lookup` behind a usable `:kra_connection` (lld › Test Plumbing); verify the `kra_lookup_*.feature` scenarios that are not about Digio itself pass.
- [x] 1.3 Do the same for the KRA half of `fake_registry` in `ckyc_kra_errors_steps.rb` and its call counters; verify `ckyc_kra_errors.feature` passes.
- [x] 1.4 Change "Digio was not called" in `kra_direct_lookup_steps.rb` to assert no WebMock request to Digio; verify `kra_direct_lookup.feature` passes.
- [x] 1.5 UI review: no screens changed in this phase.
- [x] 1.6 N+1 check: N/A, no app code changed; verify `git diff --name-only` for the phase shows only paths under `features/`.
- [x] 1.7 Re-run the files from 1.1 and confirm the same scenarios pass as before, before starting phase 2.

## 2. Remove the Digio route

- [x] 2.1 Write `features/kyc/kra_direct_only.feature` scenarios H1, E1–E8, X1–X3 (design › Worked examples), each under its `# <ID> —` line; verify E1, E2, E3 and X1 fail on the current code.
- [x] 2.2 Add `KycVerify::KraNotSetUp`, raise it from `get_kra_pan_response`, and delete the Digio KRA request code (lld › File Map ①); verify the lld grep for `api_get_kra_pan_response` and `KRA_FETCH_PATH` is empty.
- [x] 2.3 Add `KRA_NOT_SET_UP` and its rescue to `CkycKraService#get_kra_data`; delete `kra_setup_missing_reason`, `KRA_ACCOUNT_ERRORS` and `kra_account_failure` (lld › Error Mapping); verify X1, X3 and E5 pass.
- [x] 2.4 Hide the retry form in `fetch_kra_data.html.erb` when the fund has no usable connection; verify X1's "no Try again" assertion.
- [x] 2.5 Delete or flip the scenarios in lld › Test Plumbing, Phase 2 table, and no others; verify by diffing the scenario list against `tmp/remove-kra-digio-before.txt`.
- [x] 2.6 UI review: screenshot the KRA step for a fund with no connection beside its existing failure state.
- [x] 2.7 N+1 check: run `kra_direct_only.feature` with `PROSOPITE=1` (truncate `log/prosopite.log` first, never commit it) and fix any N+1 in this change's code.
- [x] 2.8 Run `kra_direct_only.feature` (H1, E1–E8, X1–X3) and the files touched in 2.5 until green, before starting phase 3.

## 3. Remove the service provider setting, update the docs

- [x] 3.1 Add scenario H2 to `kra_direct_only.feature`; verify it fails on the current code.
- [x] 3.2 Remove the constant, normaliser and validations from `EntitySetting` and `EntityEnabled`, and the field from `EntitySettingDashboard`; verify H2 passes and no migration was added.
- [x] 3.3 Remove provider writes and provider-only scenarios (lld › Test Plumbing, Phase 3 table); verify `grep -rn kra_service_provider app features spec/factories config` finds only what H2 needs.
- [x] 3.4 Update `docs/user_guides/ckyc_kra_user_guide.md` and `docs/operations/kra_direct_setup.md` (lld › File Map, Docs); verify `grep -n -i digio docs/operations/kra_direct_setup.md` shows no claim that KRA falls back to Digio.
- [x] 3.5 UI review: screenshot Admin › Entity settings edit form without the field.
- [x] 3.6 N+1 check: run `kra_direct_only.feature` with `PROSOPITE=1`; fix any N+1 in this change's code.
- [x] 3.7 Run `kra_direct_only.feature` (all IDs, incl. H2) and the files touched in 3.3 until green, before starting phase 4.

## 4. Whole-change checks

- [x] 4.1 Coverage: H1, H2, E1–E8, X1–X3 each have exactly one `# <ID> —` scenario in `kra_direct_only.feature`, and the file has no scenario without an ID; verify by listing both.
- [x] 4.2 Security checklist: confirm each of the 24 rows in design.md's Security table; verify Brakeman and bundler-audit are clean for the change and RuboCop is clean on changed Ruby files.
- [x] 4.3 Post-deploy steps: write `post_deploy_steps/remove-kra-digio.md` from design.md; verify `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` are green.
- [ ] 4.4 Run all KYC feature files once, one worker, and report pass/fail with the log path.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
