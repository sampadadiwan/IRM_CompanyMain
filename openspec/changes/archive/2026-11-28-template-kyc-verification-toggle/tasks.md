# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: when the phase adds or changes screens, screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check**: run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.

## 1. Template setting and the KYC rule

- [x] 1.1 Add migration `add_require_kyc_verified_to_documents` (boolean, null false, default true) per
      [lld Schema Detail](lld.md#schema-detail); run it, then `bin/sync_schema_test.rb` and
      `RAILS_ENV=test bin/rails db:test:load_schema`; verify `grep require_kyc_verified db/schema.rb db/schema_test.rb` shows both
- [x] 1.2 Add `Document#allows_generation_for?(investor_kyc)` per [lld Method Contracts](lld.md#method-contracts), with
      ID comments (H2, X1); verify in `bin/rails runner` for verified / unverified / nil KYC on a ticked and an
      unticked template
- [x] 1.3 Permit `:require_kyc_verified` in `DocumentsController#document_params`; add the toggle to the Template card of
      `documents/_form` via `documents/form_toggle` (tooltip from the proposal) and the "KYC verification required"
      row to `documents/show`; verify by toggling it on a template in the browser
- [x] 1.4 Write `features/documents/template_kyc_verification.feature` (header links design.md#worked-examples) with
      H1, E1, E2, each with its `# <ID> —` comment, plus steps in
      `features/step_definitions/template_kyc_verification_steps.rb` (check the names are new first)
- [x] 1.5 UI review: screenshot the document form's Template card and the document page beside the current ones; the
      toggle must match the other Template card toggles
- [x] 1.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/documents/template_kyc_verification.feature`
      (truncate `log/prosopite.log` first; never commit it); fix every N+1 in this change's code
- [x] 1.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/documents/template_kyc_verification.feature`
      (wait on the run's PID) and confirm it passes before starting phase 2

## 2. Generation jobs follow the setting

- [x] 2.1 `DocGenJob#generate` calls `validate(model, template)`; base `validate(model, template = nil)`
      ([lld Method Contracts](lld.md#method-contracts)); verify `grep -n "validate(model" app/packs/core/documents/jobs/doc_gen_job.rb`
- [x] 2.2 Update `validate` in `CapitalCommitmentDocJob`, `CapitalCommitmentSoaJob`, `KycDocGenJob`,
      `CapitalRemittanceDocJob`, `CapitalDistributionPaymentDocJob`, `EoiDocJob`, keeping each message and using the
      lld shape, with ID comments; verify `grep -rn "< DocGenJob" app/packs` lists no subclass left with a one-argument `validate`
- [x] 2.3 `KycLevelSoaGenJob`: load the template once via `Document.templates.find_by(id: template_id, entity_id: commitment.entity_id)`
      (memo per entity) and replace the `verified?` pre-check with `allows_generation_for?` (E8, X3); verify the
      existing `features/fund/kyc_level_doc_gen.feature` stays green
- [x] 2.4 Update the `how` text in both `GenerateNotices` workflow checks (card ⑤); verify the journey step popup text
      in the browser
- [x] 2.5 Extend `features/documents/template_kyc_verification.feature` with H2, H3, H6, E3, E4, E8, X1, X3, and write
      `features/fund/capital_call_journey_kyc_template.feature` with H5, E7
- [x] 2.6 UI review: no screens changed in this phase (alerts only)
- [x] 2.7 N+1 check: run both features with `PROSOPITE=1`; fix every N+1 in this change's code
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/documents/template_kyc_verification.feature features/fund/capital_call_journey_kyc_template.feature features/fund/kyc_level_doc_gen.feature`
      green before starting phase 3

## 3. Commitment actions show what can run

- [x] 3.1 Add `CommitmentDocuments#generatable_templates(owner_tags)` ([lld](lld.md#method-contracts)); verify in
      `bin/rails runner` on an unverified commitment that it returns only unticked templates
- [x] 3.2 Change `CapitalCommitmentPolicy#generate_documentation?` and `#generate_soa?` (D5), with `update?` first; verify
      the evergreen folio features still pass: `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/evergreen`
- [x] 3.3 `capital_commitments/show` iterates `generatable_templates("Commitment Template")`; `generate_soa_form` lists
      `generatable_templates([...])`; verify on Farah's commitment in the browser
- [x] 3.4 Extend `features/documents/template_kyc_verification.feature` with H4, E5, E6, E9, X2
- [x] 3.5 UI review: screenshot the commitment Actions dropdown (verified and unverified) and the statement form beside today's
- [x] 3.6 N+1 check under `PROSOPITE=1`; the commitment page stays within the design's query budget
- [x] 3.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/documents/template_kyc_verification.feature`
      plus the existing commitment features that open the Actions menu (`grep -rl "capital_commitment_generate" features`) green

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in design.md (H1–H6, E1–E9, X1–X3) has exactly one `# <ID> —` scenario in
      features/, and every such comment has an ID row
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test
      is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and bundler-audit clean for the change
- [x] 4.3 `bundle exec rubocop` on every modified Ruby file, clean
- [x] 4.4 Post-deploy steps: write `post_deploy_steps/template-kyc-verification-toggle.md` saying
      `None — the column default keeps every existing template ticked`; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green
- [x] 4.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off
