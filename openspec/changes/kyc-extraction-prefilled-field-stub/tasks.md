# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**; (b) **N+1 check** under Prosopite; (c) run the phase's Cucumber features green.
> Do not start the next phase until all three pass.

## 1. Placeholder entries only for documents the KYC has

- [x] 1.1 In `KycDocExtractorAgent#store_extraction_results` placeholder loop, skip the placeholder unless the rule's document is uploaded (`documents.find { |d| d.name.to_s.strip == doc_label }&.file.present?`) and its field is not hidden (`conditional_field_hidden?`); drop the `|| "Unknown"` fallback; comment names E1/E2/X1; keep `next if tf.blank? || existing_by_field[tf]` first so saved entries are untouched (E4) — LLD › Method Contracts
- [x] 1.2 In `investor_kycs/_details.html.erb`, allow the KYC's own investor (`current_user.entity_id == investor.investor_entity_id`) to see the Extraction Report tab — design D3
- [ ] 1.3 Write `features/kyc/kyc_extraction_report_sources.feature` covering H1, H2, E1, E2, E3, E4, X1 (one scenario each, `# <ID> — …` comment above each; header links to design.md#worked-examples); add the steps in LLD › Test Plumbing
- [ ] 1.4 UI review: investor clicks "View Extraction Report" and sees the tab
- [ ] 1.5 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kyc_extraction_report_sources.feature`, read `log/prosopite.log` (truncate first, never commit)
- [ ] 1.6 (user runs) `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kyc_extraction_report_sources.feature features/kyc/kyc_doc_extractor_agent.feature features/kyc/kyc_doc_extractor_indicators.feature` green

## 2. Whole-change checks

- [ ] 2.1 Coverage: every H/E/X ID in design.md (H1–H2, E1–E4, X1) has exactly one `# <ID> —` scenario, and every such comment has an ID row
- [ ] 2.2 Security checklist: each of the 24 rows in design.md › Security holds; Brakeman and bundler-audit clean for the change
- [ ] 2.3 Post-deploy steps: write `post_deploy_steps/kyc-extraction-prefilled-field-stub.md` with `None — code-only change; saved entries are not touched`; run `bin/rails post_deploy:lint`
- [ ] 2.4 `bundle exec rubocop app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` clean
- [ ] 2.5 (QA, not the apply agent) Run qa-checklist.md on staging and record the sign-off
