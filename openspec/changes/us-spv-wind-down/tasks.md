# Tasks

> Needs `us-spv-k1-and-tax-tasks` before phase 1 ends and `us-spv-carry-and-fees` before phase 3. A phase starts only when the one before is green.
> Code and scenarios carry the H/E/X IDs; steps inside methods are commented.

## 0. Before any code

- [ ] 0.1 User answers [Q1–Q5](design.md#risks-and-open-questions) and approves the existing-code table; verify the answers are in design.md
- [ ] 0.2 User approves [mocks.html](mocks.html); verify it is noted here
- [ ] 0.3 Send the legal facts table to the lawyer and accountant (Q6, Q7); verify it is sent

## 1. Checklist

- [ ] 1.1 Migration for the two wind-down tables, models (LLD Schema Detail); verify only these tables change in both schema files
- [ ] 1.2 `SpvWindDownStage` start and cancel, policy, tab, start modal; verify H1 on screen
- [ ] 1.3 Kind `state_dissolution`, sync leaves it alone; verify `features/funds/spv_filings/filings.feature` stays green
- [ ] 1.4 `SpvWindDownChecklist`, confirmations, final distribution; verify each item flips
- [ ] 1.5 Final tax year in `SpvTaxTaskSync`; verify Jul 15 for Apr 30
- [ ] 1.6 Write phase 1 of `spv_wind_down.feature` (H1–H4, E1–E9, X2; tab ≤ 20 queries) and `features/security/spv_wind_down_access.feature` (X3)
- [ ] 1.7 UI review against *Screen standards*
- [ ] 1.8 N+1 check with `PROSOPITE=1`
- [ ] 1.9 Both features green (`TEST_ENV_NUMBER=$RANDOM`, in background, wait on the PID)

## 2. Close, lock, reopen

- [ ] 2.1 `SpvLock`, base policy, create check on seven models; verify an ordinary fund page runs no extra query
- [ ] 2.2 Close, reopen, closing notice, investor line; verify the email preview
- [ ] 2.3 List every route, import type and job that writes fund records; verify each group is refused on a closed SPV and note gaps here
- [ ] 2.4 Nightly jobs skip closed SPVs; SPVs list stage and filter; verify cards equal rows
- [ ] 2.5 Extend the features (H5–H7, E13–E17, X1, X4–X7)
- [ ] 2.6 UI review
- [ ] 2.7 N+1 check
- [ ] 2.8 Features green, plus the existing call, distribution, commitment and import features that touch `FundBasePolicy` (grep first)

## 3. Payout in shares

- [ ] 3.1 Migration for the two share tables, models; verify both schemas
- [ ] 3.2 `SpvInKindPlan` and the page; verify the H8 and E10 figures and that a preview saves nothing
- [ ] 3.3 `SpvInKindCreate`, linked sale, delete, guards; verify the holding before and after
- [ ] 3.4 Shares tab, bank file reason, investor payment line, Tell investors; verify on screen
- [ ] 3.5 Write `spv_in_kind.feature` (H8–H11, E10–E12, X8, X9; preview ≤ 25, create ≤ 50 queries); add X10 to the security feature
- [ ] 3.6 UI review
- [ ] 3.7 N+1 check
- [ ] 3.8 Features green

## 4. Whole-change checks

- [ ] 4.1 Coverage: IDs in design.md equal the ID comments in the features
- [ ] 4.2 Security checklist: all 24 rows as written; Brakeman and bundler-audit clean
- [ ] 4.3 User guide with FAQ, kept with the other SPV guides; verify the lint passes
- [ ] 4.4 Write `post_deploy_steps/us-spv-wind-down.md`; `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 4.5 Give the user numbered manual test steps on localhost:3001
- [ ] 4.6 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off
