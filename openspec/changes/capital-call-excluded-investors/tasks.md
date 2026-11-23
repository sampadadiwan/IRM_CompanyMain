# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**, (b) **N+1 check** under Prosopite, (c) the phase's Cucumber features green.
> Do not start the next phase until all three pass.
>
> IDs are from [business-rules.md](business-rules.md); LLD sections from [lld.md](lld.md).

## 1. Calculation, storage and generation

- [x] 1.1 Migration `AddAllocationToCapitalCalls`: `capital_calls.excluded_commitment_ids` json, `cover_shortfall` boolean null, `cap_at_undrawn` boolean not null default false, `allocation_summary` json; `capital_remittances.allocation_breakdown` json. Hand-insert the columns into `db/schema.rb` and `db/schema_test.rb`, run `db:clean_schema` (LLD *Schema Detail*). Verify: `rvm 4.0.6 do bin/rails runner 'p CapitalCall.column_names.grep(/excluded|cover|cap_at|allocation/), CapitalRemittance.column_names.grep(/allocation/)'`
- [x] 1.2 `CapitalCall`: normalise `excluded_commitment_ids` to unique integers (`[]` for nil); `before_validation on: :create` defaults `cover_shortfall` from the basis; `before_create` sets `cap_at_undrawn = true`; the four validations with the proposal's messages; `participating_commitments`, `uses_allocation?`, `account_entry_basis?`, `allocation_plan` (memoised); `APPROVAL_FIGURES` += `excluded_commitment_ids cover_shortfall` (LLD *Method Contracts* › CapitalCall). Verify X1–X4 in `rails runner` by building calls and printing `errors.full_messages`.
- [x] 1.3 `CapitalCallAllocation`, `::Inputs`, `::Calculator`, `::Plan` per LLD *Method Contracts* and *Queries and Indexes*, with `# H5 …`-style ID comments on each branch. Verify: a `rails runner` script on dev data prints the H5 / H7 / E2 / E10 plans and their totals.
- [x] 1.4 `CapitalRemittance#allocation_plan` accessor and `CapitalRemittanceCallBasis#apply_allocation_row`, called at the end of `calc_call_amount_cents` only when the basis computed this run and `uses_allocation?` (LLD › `apply_allocation_row`). Verify: an old call (cap flag false) recomputed in `rails runner` gives identical amounts and nil breakdown (E11).
- [x] 1.5 Jobs: `CapitalCallJob#generate` uses `participating_commitments`, builds the plan once, passes it to each new remittance and writes `allocation_summary`; `CapitalRemittancesRecomputeFeesJob` builds once, passes, writes the summary; `CapitalCommitmentRemittanceJob` checks `participating_commitments.exists?` and passes the call's plan; `MissingRate` handling per LLD *Error Mapping*. Verify: generate the H5 call on dev with `perform_now` (no Chewy strategy) and read back the remittances.
- [x] 1.6 `rvm 4.0.6 do bundle exec rubocop` on the changed files clean (incl. `IRM/RelationBlankPresent`).
- [x] 1.7 Write `features/fund/capital_call_exclusions.feature` + `features/step_definitions/capital_call_exclusions_steps.rb` covering H1–H9, E1–E14, X1–X4 (each scenario with its `# ID —` comment; header links business-rules.md).
- [x] 1.8 UI review: no screens changed in this phase.
- [x] 1.9 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_exclusions.feature`, read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_exclusions.feature` (wait on its PID) green before phase 2.

## 2. Screens

- [x] 2.1 Routes `allocation_preview` (collection GET) and `allocation` (member GET); policy methods; controller actions per LLD *Controllers, Params and Responses*; `create` permits `excluded_commitment_ids: []` and `:cover_shortfall`; `update` strips both. Verify: `bin/rails routes -g allocation` and a `rails runner` policy check.
- [x] 2.2 Form step 3: picker (select2, "Investor – Folio", hidden for Upload), checkbox with ⓘ, `turbo_frame_tag "allocation_preview"`; edit summary line "Excluded investors: …"; `call_allocation_preview_controller.js` (debounce 500 ms, `data-touched`, basis default). Verify by opening New Call on dev.
- [x] 2.3 `_allocation_preview` + shared `_allocation_table` (top 50, excluded rows, totals, shortfall line, empty state, truncation line).
- [x] 2.4 Call page "Allocation" lazy pill in `_details.html.erb` (visibility rule in design ⑦) and `allocation.html.erb` (paged 50, pluck).
- [x] 2.5 Remittance `_allocation_card` + `CapitalRemittanceAllocationHelper` (line labels, "(other investors)" for investor users); render in `_show.html.erb`.
- [x] 2.6 Rubocop clean on changed files.
- [x] 2.7 Write `features/fund/capital_call_exclusions_ui.feature` covering H10–H12, E15–E23, X5 (H10 and H11 include the "runs at most N database queries" budget assertions: preview ≤ 9 with 60 commitments, tab ≤ 5 with 60 remittances).
- [x] 2.8 UI review: screenshots of step 3, the Allocation tab and the remittance card beside `capital_calls/_form` step 3, `capital_calls/_details` pills and `capital_remittances/_show` Remittance Details; apply the UI self-review checklist; fix differences.
- [x] 2.9 N+1 check under `PROSOPITE=1` for the phase's feature; fix every N+1 in this change's code.
- [x] 2.10 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_exclusions_ui.feature` green before phase 3.

## 3. Journey, notices, later changes and security

- [x] 3.1 `WorkflowChecks::CapitalCall::CreateRemittances#generated`: expected = `participating_commitments` (comment `# H13`). Verify with `rails runner` on the H2 call.
- [x] 3.2 Update the capital calls user guide (section on excluded investors + FAQs) with the user-guide-faqs skill; lint via `UserGuideLint`.
- [x] 3.3 Write `features/fund/capital_call_exclusions_journey.feature` covering H13, H14, E24, E25, E26.
- [x] 3.4 Write `features/security/capital_call_exclusions_security.feature` covering X6–X10 (attacker refused, owner allowed, direct request refused).
- [x] 3.5 UI review: no new screens in this phase (journey panel unchanged).
- [x] 3.6 N+1 check under `PROSOPITE=1` for both features.
- [x] 3.7 Run both features green: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_exclusions_journey.feature features/security/capital_call_exclusions_security.feature`; also re-run `features/fund/capital_calls.feature` to confirm ordinary calls are unchanged.

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row.
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); Brakeman and bundler-audit clean for the change.
- [x] 4.3 Post-deploy steps: write `post_deploy_steps/capital-call-excluded-investors.md` (`None — …` per design.md); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [x] 4.4 Update design.md's "Changed during the build" table and any decision the build changed.
- [ ] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
