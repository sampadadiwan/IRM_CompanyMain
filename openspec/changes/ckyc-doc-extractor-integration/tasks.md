# Tasks

## 1. Reorder edit action flow

- [x] 1.1 Move the CKYC/KRA `initial_form` checks (lines 256-259) to before `doc_first_wizard_for_edit?` (line 241) in the `edit` action of `investor_kycs_controller.rb`. Convert the CKYC check to an early return so it acts as a guard clause like the doc-first check. The `params[:lookup]` re-entry check also moves up. Also fix `new.html.erb` — added `form != "initial_form"` guard to the doc_first condition so CKYC initial_form renders before doc-first on the new KYC page. Verify: on an entity with both CKYC and doc extractor enabled, new KYC → CKYC flow shows first, not the doc-first upload page.

- [ ] 1.2 Manual test all entry points on staging:
  - Both enabled: New KYC → CKYC → "Use Selected" → doc-first upload → KYC form
  - Both enabled: New KYC → CKYC → "Continue without Selecting" → doc-first upload → KYC form
  - Both enabled: doc-first → "Fill form manually" → KYC form
  - Only CKYC: New KYC → CKYC → KYC form (no doc-first page)
  - Only agent: New KYC → doc-first upload → KYC form (no CKYC)
  - Neither: New KYC → KYC form directly
  - Edit existing KYC with ckyc_data present → doc-first (if no docs) or form
  - Investor via magic link with both enabled → CKYC first

- [x] 1.3 Run existing cucumber tests to verify no regression:
  ```
  features/kyc/kyc_doc_extractor_agent.feature
  features/kyc/kyc_doc_first_wizard.feature
  features/kyc/kyc.feature
  features/core/custom_fields.feature
  features/kyc/investor_kyc_journey_end_to_end.feature
  ```
