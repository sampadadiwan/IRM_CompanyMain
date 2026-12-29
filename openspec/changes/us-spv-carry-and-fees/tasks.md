# Tasks

> **Before 1.1:** answers to [Q1–Q7](design.md#risks-and-open-questions), approval of the [existing-code changes](design.md#changes-to-existing-code-needs-approval), and approved [HTML mocks](mocks.html).
> Each phase ends with UI review, N+1 check and a green run. Code and scenarios carry the H/E/X IDs; steps inside methods are commented.

## 1. Work it out and show it

- [ ] 1.1 Migration for `spv_waterfalls`, `spv_waterfall_lines` and models (lld Schema Detail); verify only these tables change in the schema files
- [ ] 1.2 `SpvWaterfallCalc` (design ③); verify the H1 and H2 figures in a console
- [ ] 1.3 `SpvPayoutHistory` and `SpvWaterfallPlan` (design ② ④); verify each blocker message
- [ ] 1.4 Policy, controller `new`, page and button (lld Controllers); verify nothing is saved by a preview
- [ ] 1.5 Write phase 1 of `features/funds/spv/spv_waterfall.feature` (H1, H2, E1–E3, E6, E7, X1, X2, X4, X10; preview ≤ 20 queries) and `features/security/spv_waterfall_access.feature` (X11)
- [ ] 1.6 UI review of the page against design Screen standards
- [ ] 1.7 N+1 check with `PROSOPITE=1`; fix this change's code
- [ ] 1.8 Run both features green (`TEST_ENV_NUMBER=$RANDOM`, in background, wait on the PID)

## 2. Create, approve, delete

- [ ] 2.1 `SpvWaterfallCreate`, controller `create`, confirm popup (design ⑤); verify payments equal the preview
- [ ] 2.2 Guards on the distribution, fee lines and entries; approve message (design ⑥); verify each refusal
- [ ] 2.3 Fees & Carry tab and `ties_out?` (design ⑦); verify cards equal totals
- [ ] 2.4 Extend the features (H3–H7, E4, E5, E8–E10, X3, X5–X9; `create` in X11; create ≤ 40 and tab ≤ 10 queries)
- [ ] 2.5 UI review of popup and tab
- [ ] 2.6 N+1 check; time creation and payments with 100 investors and record it
- [ ] 2.7 Run both features, plus the existing distribution, maker–checker and SPV features this touches (grep first), green

## 3. Whole-change checks

- [ ] 3.1 Coverage: IDs in design.md and in features/ are the same set
- [ ] 3.2 Security checklist: all 24 rows as written; Brakeman and bundler-audit clean
- [ ] 3.3 User guide with FAQ, kept with the other SPV guides until US launch
- [ ] 3.4 Write `post_deploy_steps/us-spv-carry-and-fees.md`; `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 3.5 Give the user numbered manual test steps on localhost:3001
- [ ] 3.6 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off
