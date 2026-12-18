# Tasks

> **Phase gate:** each numbered group is a phase. Do not start the next phase until the phase's feature is green.
>
> **Every cucumber run:** one worker, a fresh number, schema loaded first for that number:
> `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema && TEST_ENV_NUMBER=$N bundle exec cucumber <feature[:LINE]>`
> While building, run single scenarios by `feature:LINE`; the whole file only at the phase's gate.

## 1. The form: company fields, button text, info icon

- [x] 1.1 Add `KycDataCorrection#save` with the date checks only (LLD *Method Contracts* rows 1, 2 and 5 without carry-over) and route `KycDatasController#create` and `#update` through it; verify a company submit with an empty date re-renders the form with the required message and calls nothing
- [x] 1.2 In `kyc_datas/_form`, show Date of incorporation instead of Mobile when `ckyc_business?`, and prefill it from the KYC in `KycDatasController#new`; verify Re-fetch and New CKYC Data on a company show the date filled in and no mobile (LLD *File Map* ①)
- [x] 1.3 In `kyc_datas/_form`, remove the blue box, add the focusable info icon beside the submit button with the four tooltip texts from the proposal, and set the button text per type; verify on person CKYC, company CKYC and KRA forms (design *① Data form*)
- [x] 1.4 Make the Re-fetch tooltip in `compare_ckyc_kra` follow source and KYC type, make the create/update toast read "Fetching CKYC Data" for a company, and drop "on the KYC" from the `:business_download` mismatch message; verify each on a company KYC (design *⑥ Registry fetch*)
- [x] 1.5 Rename the button in the existing tests that click "Save" on this form (`ckyc_kra.feature`, `ckyc_kra_errors.feature`, `kyc_signed_link_lookup.feature`, `shared/ckyc_1_0_steps.rb`, plus any a grep for the CKYC data form turns up), leaving "Save" on other forms alone; verify the touched scenarios pass by `feature:LINE`
- [x] 1.6 Write `features/kyc/kyc_data_form_screens.feature` with steps in `features/step_definitions/kyc/kyc_data_form_steps.rb`, one scenario per ID with its `# <ID> —` comment: H3, H4, H5, H6, E7, X8, X9
- [x] 1.7 UI review: screenshot the person CKYC, company CKYC and KRA forms, check them against design.md *Screen standards* (icon matches the label tooltips, opens on hover, focus and tap, no new CSS); fix differences
- [x] 1.8 N+1 check: read the phase's diff and confirm no query was added inside a loop (no new page or list); a `PROSOPITE=1` run is offered at the end of the change, not run by default
- [x] 1.9 Run `features/kyc/kyc_data_form_screens.feature` green before starting phase 2

## 2. The KYC: corrected date carried over, verified lock

- [x] 2.1 Complete `KycDataCorrection#save`: move `carry_pan_to_kyc` into it, add the date carry-over for own-PAN rows, save row and KYC in one transaction, delete the old private method; verify a corrected date shows on the KYC page and the existing "A PAN corrected on the CKYC data form becomes the KYC's PAN" scenario still passes (LLD *Method Contracts*)
- [x] 2.2 Add the verified checks (rows 3 and 4) to `#save`, ahead of the row save, with ID comments on each branch; verify a refused date change on a verified company KYC leaves the row's `response` and `status` as they were
- [x] 2.3 Add `KycDataCorrection.locked_message` and call it in `InvestorKycsController#compare_kyc_datas` directly after `authorize`, with the HTML redirect and the 422 JSON answer; verify a POST with another PAN for a verified KYC changes nothing and calls no registry (design *② Lookup form*)
- [x] 2.4 Render PAN and the date `readonly` with the verified message on the edit form of a verified KYC's data, mobile still editable; verify on a verified person KYC and a verified company KYC
- [x] 2.5 Write `features/kyc/kyc_data_form_corrections.feature`, one scenario per ID with its `# <ID> —` comment: H1, H2, E1, E2, E3, E4, E5, E6, X1, X2, X3, X4, X5, X6, X7, X10
- [x] 2.6 UI review: screenshot the verified person and verified company forms; check the message and read-only fields against design.md *Screen standards*; fix differences
- [x] 2.7 N+1 check: read the phase's diff and confirm no query was added inside a loop
- [x] 2.8 Run `features/kyc/kyc_data_form_corrections.feature` green before starting phase 3

## 3. Whole-change checks

- [x] 3.1 Coverage: list the H/E/X IDs in design.md and the `# <ID> —` comments in the two new feature files and confirm the sets are equal (23 IDs)
- [x] 3.2 `bundle exec rubocop` clean on the touched Ruby files
- [x] 3.3 Security checklist: each of the 24 rows in design.md's Security table is implemented as written or its `N/A` still holds; Brakeman and bundler-audit clean for the change
- [x] 3.4 Post-deploy steps: write `post_deploy_steps/ckyc-data-form-fixes.md` as `None — code and view changes only`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [x] 3.5 Offer the user the wider runs (all `features/kyc/ckyc_*` and `kra_*` files, and a `PROSOPITE=1` run) with a time estimate; run them only if asked
- [ ] 3.6 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off
