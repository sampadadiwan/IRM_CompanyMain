# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens; (b) **N+1 check** — run the phase's
> features under Prosopite and fix every N+1 in this change's code; (c) run the phase's Cucumber
> features green. Do not start the next phase until all three pass.
>
> Run every cucumber command with a fresh `TEST_ENV_NUMBER=$RANDOM` and Redis up on 6379. Wait on the
> run's PID, never a `pgrep` loop. Preload the sqlite test schema first (see memory: one worker only,
> never let cucumber build a fresh DB). Run only the scenarios you touched while building; offer a
> full run at the end.
>
> Traceability: every scenario has a comment `# <ID> — <Happy path|Edge case|Error case>: <what>` directly
> above it; code that implements a path carries the same IDs in a comment.
> Feature header links to [design.md#worked-examples](design.md#worked-examples).

## 1. Readers, sync and fields (boxes ①②③④) — LLD: File Map, Method Contracts

- [x] 1.1 `KycData#registry_status` and `#registry_number` as in LLD *Method Contracts*, with a comment above each naming the response shape: the KRA `other_details.APP_NO` / `kyc_information.status` sample (fake values) and the CKYC `ckyc_no` record. Verify: the H1–H4, E1, E2, E10, E11 scenarios (task 1.9) read the expected text.
- [x] 1.2 Add the same response-shape comment above the KRA API call (the CVL fetch in `KycVerify` / `Kra::Cvl::Translator`) so the shape is recorded where it is produced. Verify: comment shows an example `KYC_DATA` fragment with `APP_NO` and the translated `other_details`.
- [x] 1.3 Extend `InvestorKyc#ensure_registry_custom_field` with `filter:`, `read_only:` and `help_text:`; existing contact-field callers unchanged. Verify: a "Select KRA data" run (existing scenario) still creates `kra_email` exactly as before.
- [x] 1.4 `InvestorKyc#sync_registry_fields`: ensure the four fields (one grouped existence read), create the default form type when none (LLD *Method Contracts*), recompute from `ckyc_data`/`kra_data`, merge into `json_fields`, write with `update_columns` only when changed. The form permits any custom-field key (`properties: {}`), so a `before_save` on `InvestorKyc` puts the four keys back to their stored values (X3); the sync's `update_columns` skips it. Verify: H1, H8, E5, E6, E7, X3.
- [x] 1.5 `KycData` `after_save` / `after_destroy` call the sync, rescued and logged (ids and class only), skipped without a persisted KYC. Verify: X2 forces an error and the lookup still saves.
- [x] 1.6 `InvestorKyc` `after_save` on `saved_change_to_PAN?` calls the sync. Verify: E5.
- [x] 1.7 In `Ckyc::Lookup` call the sync after the two `update_columns(status: ...)` lines (`Unavailable`, `Failed`); grep the investor_kycs pack for any other `update_columns`/`update_column` that sets `KycData#status` and cover them too. Check `filter_parameters` and `DevPiiScrubber` for the CKYC number and KRA application number (LLD *Security Detail*, item 21) and add them if the scrubber lists PII by name. Verify: X1 and E3.
- [x] 1.8 Remove the CKYC 2.0 list filter: scope `ckyc_status_eq`, `ckyc_status_label`, the `ransackable_scopes` entry, the "CKYC: Not registered" link and the CKYC column in `_index.html.erb`, the helper icon, the `includes(:ckyc_identity)` in `investor_kyc_list.rb`, (the step "I open the KYC list filtered to" is removed with the filter; the "KYC list" scenario of `features/security/ckyc_2_0_dark.feature` now only checks the link is gone). Verify: grep finds no `ckyc_status_eq` or `ckyc_status_label` in `app/`; existing CKYC 2.0 features still pass (run the ones that referenced them).
- [x] 1.9 Write `features/kyc/registry_status_filters.feature` (plus `features/step_definitions/kyc/registry_status_filters_steps.rb`) covering H1, H2, H3, H4, H8, E1, E2, E3, E4, E5, E6, E7, E10, E11, E12, E13, E14, X1, X2, plus the query-budget scenario (sync ≤ 8 queries with 20 lookups on the KYC).
- [x] 1.10 UI review: no screens added; check the KYC page and form show four read-only rows beside the reference KYC page; the KYC list loses the CKYC 2.0 column and link ("no new screens" otherwise).
- [x] 1.11 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/registry_status_filters.feature`; read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.12 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/registry_status_filters.feature` and confirm green before starting phase 2.

## 2. Filter, shortcuts, saved report and isolation (box ⑤) — LLD: Method Contracts, Queries and Indexes, Security Detail

- [x] 2.1 Confirm the four fields register in the KYC filter with no code change (`WithCustomFieldFilter`), including "contains", "equals", "is blank" and the favorites heart. Verify: H5, H6, H7, E8 scenarios pass; add steps only if the datatable filter steps cannot do "contains".
- [x] 2.2 Scenario E9: with `Ckyc.v2?` true, `q[ckyc_status_eq]` filters by the field.
- [x] 2.3 Add the bucket constants (`CKYC_DONE`, `CKYC_FAILED`, `KRA_DONE_PREFIX`, `KRA_FAILED`) and the scopes `ckyc_state` and `kra_state` to `InvestorKyc` (LLD *Method Contracts*, D10, D11): done, failed, not_done including NULL / blank, anything else `none`. Put both in `ransackable_scopes` for every fund (no `Ckyc.v2?` branch). Add a comment above them naming H10–H13, E16, E17, E20. Verify: scenarios H10–H13, E16, E17, E20 (task 2.6).
- [x] 2.4 In `_index.html.erb` add the CKYC and KRA submenus between the Send Status links and the Onboarding Agent links, in the team-only block, using the `dropdown-submenu dropend` markup of `funds/show.html.erb`; CKYC gated by `enable_ckyc?`, KRA by `enable_kra?`; six links, `investor_kycs_path(filter: true, q: { ckyc_state: "done" })` etc. Comment names E18, E19. Verify: the menu in the browser on staging data, and E18, E19.
- [x] 2.5 Write `features/security/registry_status_filters_isolation.feature` for X3, X4 and X5 in the style of `tenant_isolation_batch1.feature` (other fund refused/not shown, hand-edit ignored, direct request bypassing the UI).
- [x] 2.6 Add H5, H6, H7, E8, E9, H10, H11, H12, H13, H14, E16, E17, E18, E19, E20 to `features/kyc/registry_status_filters.feature` (steps in the new steps file; see LLD *Test Plumbing*).
- [ ] 2.7 UI review: screenshot the New KYC menu with its submenus and the KYC list filter panel with the four attributes beside `funds/show.html.erb`'s submenu and the reference KYC list; check the narrow-width menu (J4.5); fix differences.
- [x] 2.8 N+1 check on both features under Prosopite; fix every N+1 in this change's code.
- [x] 2.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/registry_status_filters.feature features/security/registry_status_filters_isolation.feature` green before starting phase 3.

## 3. Backfill script (box ⑥) — LLD: Configuration and Rollout

- [x] 3.1 Write `docs/operations/kyc_registry_status_backfill.md`: what it does, a read-only dry run (counts per fund of KYCs with lookups that would change), then the run (flag `EXECUTE=1`), loops with `find_each` over KYCs that have lookups and calls `sync_registry_fields`; safe to run twice; prints counts per fund. Handed to Dev to run on production; nothing in this change writes to production. Verify: dry run prints counts on the local dev copy without writing.
- [x] 3.2 Add H9 and E15 to `features/kyc/registry_status_filters.feature`, running the same loop the document shows.
- [x] 3.3 UI review: no screens changed in this phase.
- [x] 3.4 N+1 check: the feature under Prosopite; the loop's per-KYC cost stays within the LLD query budget.
- [x] 3.5 Run the feature green.

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in `features/`, and every such comment has an ID row.
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 4.3 Post-deploy steps: write `post_deploy_steps/kyc-registry-status-filters.md` from design.md's *Post-deploy steps* (backfill dry run, backfill run, spot check including one New KYC shortcut, for `production_in` and `production_us`); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 4.4 Check the spec's shortcut requirement end to end on staging data: every bucket row in design.md D11 against a real KYC if one exists per status. `bundle exec rubocop` on the modified files (including `IRM/RelationBlankPresent`); run the MCP ontology drift feature if the KYC ontology exposes `json_fields` keys.
- [x] 4.5 Offer a full run of the touched CKYC / KRA / KYC list features with a time estimate (one worker only), not run unprompted.
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
