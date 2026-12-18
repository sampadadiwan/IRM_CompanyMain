# Tasks

> **Phase gate:** a phase ends with its UI review, its N+1 check and a green run of its Cucumber feature. Don't start the next phase until all three pass.
>
> Run only the affected scenarios while building (`feature:LINE`), one worker, fresh `TEST_ENV_NUMBER` with the test schema preloaded.

## 1. Show and use Registered records

- [x] 1.1 `KycData`: add `kra_registered?` and `kra_registered_result?`, widen `usable_response?`, return the name from `kra_status` for Registered (LLD › Method Contracts). Verify: scenario H3 shows values for a stored 102 answer.
- [x] 1.2 `Ckyc::RegistrationDetails#kra_values`: gate on `kra_success` (LLD › Method Contracts). Verify: scenario E5.
- [x] 1.3 `CkycKraService`: Registered message, and the info log line with id, status and code in place of "Unknown error" (LLD › Error Mapping and Logging). Verify: scenario X1.
- [x] 1.4 `InvestorKycsController#download_kra_data` and `KycDatasController#create/update/refresh`: HTML handling of a Registered result, API unchanged (LLD › Controllers). Verify: scenario H4 still answers 422 `kra_failed`.
- [x] 1.5 Views: `_registered_badge`, status badge, field review header, KRA step banner without the retry form (LLD › File Map ③). Verify: scenario H1 end to end.
- [x] 1.6 User guide `docs/user_guides/ckyc_kra_user_guide.md`: Registered records, the badge, and the "On Hold" FAQ that says only Validated can be used. Verify: the guide no longer says a Registered record can't be used.
- [x] 1.7 Write `features/kyc/kra_registered_prefill.feature` (check the path is new first) covering H1, H2, H3, H4, E1, E2, E3, E4, E5, X1, X2, each under a `# <ID> —` line; new steps in `features/step_definitions/kyc/kra_registered_prefill_steps.rb`.
- [x] 1.8 UI review: screenshot the KRA step, the KRA data page and the review screen for a Registered record beside the same screens for a Validated one; fix anything that differs beyond the badge and message.
- [x] 1.9 N+1 check: run the feature with `PROSOPITE=1`, read `log/prosopite.log` (truncate first, never commit) and fix every N+1 whose stack is in this change's code.
- [x] 1.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kra_registered_prefill.feature` until green, and re-run X5 in `features/kyc/kra_direct_lookup.feature` and "KRA record On Hold" in `features/kyc/kra_lookup_setup_and_errors.feature`, both unchanged.

## 2. Whole-change checks

- [x] 2.1 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in the feature, and every such comment has an ID row.
- [x] 2.2 Security checklist: each of the 24 rows in design.md's Security table holds as written; `bundle exec rubocop` on the changed files, Brakeman and bundler-audit clean for the change.
- [x] 2.3 Post-deploy steps: write `post_deploy_steps/kra-registered-prefill.md` with `None — no flag, setting, task or backfill`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green.
- [ ] 2.4 (QA, not the apply agent) Run qa-checklist.md on a deployed build and record the sign-off.
