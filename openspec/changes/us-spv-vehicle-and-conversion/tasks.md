# Tasks

> **Phase gate:** each phase ends with UI review, N+1 check and a green run. Do not start the next phase before.
> **Before 1.1:** get approval for the [existing-model changes](design.md#changes-to-existing-models-needs-your-approval), the [open decisions](design.md#risks-and-open-questions) and the screen mocks.
> Code and scenarios carry H/E/X IDs from [business-rules.md](business-rules.md); comment steps inside methods.

## 1. Vehicle type and templates

- [x] 1.1 Migrations for `funds` columns, `spv_templates`, `spv_settings` (lld Schema Detail); verify both schema files contain only this change's lines
- [x] 1.2 Pack `funds/spv`, `enable_spv` flag, `Fund` additions, EIN filtering (File Map); verify `bin/packwerk check` and a console `Fund#spv?`
- [x] 1.3 `SpvTemplate`, policy, controller, list and form (lld Controllers); verify save and errors in the browser
- [x] 1.4 `SpvFactory` and "New SPV" (design ②); verify unit class, fee terms and copied documents on the new fund
- [x] 1.5 SPVs list, details card, sidebar (design ⑦); verify an ordinary fund shows nothing new
- [x] 1.6 Write `features/funds/spv/spv_vehicle.feature` (H1–H4, E1–E4, X1–X3) and `features/security/spv_tenant_isolation.feature` (X4–X9; preview and undo rows added in phases 2 and 3)
- [ ] 1.7 UI review of templates, forms, list, card against design Screen standards
- [x] 1.8 N+1 check with `PROSOPITE=1`; fix this change's stacks
- [x] 1.9 Run both features green (`TEST_ENV_NUMBER=$RANDOM`, run in background)

## 2. Preview

- [x] 2.1 `SpvConversionPlan` (design ④); verify rows for the shared setup in a console
- [x] 2.2 `SpvConversionPolicy`, preview action and page, IO menu item; verify no records written
- [x] 2.3 Write `features/funds/spv/spv_preview.feature` (H5, E5–E11, X10–X13) with a query-count step for the preview (≤ 20)
- [x] 2.4 UI review of the preview
- [x] 2.5 N+1 check
- [x] 2.6 Run the feature green

## 3. Create, freeze, undo

- [x] 3.1 Migrations for `spv_conversions`, `spv_conversion_lines`; verify unique indexes
- [x] 3.2 `SpvConversionRun`, job, confirm popup, status page (design ⑤); verify rollback on a rejected row
- [x] 3.3 Freeze in the two policies and `InvestmentOpportunityJob` (design ③); verify each refused action
- [x] 3.4 `SpvConversionUndo` and popup (design ⑥); verify each refusal
- [x] 3.5 Write `features/funds/spv/spv_conversion.feature` (H6–H10, E12–E17, X14–X19); extend the security feature
- [ ] 3.6 UI review of popups, status page, IO page
- [x] 3.7 N+1 check; time a 100-row run and record it
- [x] 3.8 Run all SPV features plus the existing IO, EOI and fund features they touch (grep first) green

## 4. Whole-change checks

- [x] 4.1 Coverage: the H/E/X IDs in business-rules.md and in features/ are the same set
- [x] 4.2 Security checklist: all 24 rows of design Security implemented; Brakeman and bundler-audit clean
- [x] 4.3 User guide with FAQ for SPVs; `features/core/user_guide_lint.feature` green (guide held in this change folder until US launch: the guide list is not per firm)
- [x] 4.4 Write `post_deploy_steps/us-spv-vehicle-and-conversion.md`; `bin/rails post_deploy:lint`; `features/core/post_deploy_steps.feature` green
- [ ] 4.5 Give the user numbered manual test steps on localhost:3001
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on staging and record sign-off

## 5. Follow-ups approved after phase 3

- [x] 5.1 Keep allocations set by hand (G4) and honour `lock_allocations` (H11, H12, E18–E20, X21, X22, X24); move `migrations/20270104110000_*` to `db/migrate` at release
- [x] 5.2 Undo blocked by any signature or collected money (E21, X25–X27)
- [x] 5.3 "New Interest" hidden from investors after the last date (`features/funds/portfolio/eoi_closing.feature`)
