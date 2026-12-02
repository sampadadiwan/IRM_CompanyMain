# Post-deploy steps — fix-docx-preserver-list-style

Document generation no longer fails on Word templates whose numbered lists take their levels from a list style
(see `openspec/changes/fix-docx-preserver-list-style/report.md`). Nothing to switch on and no data to fix: users
re-run generation for the templates that failed.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/fix-docx-preserver-list-style/qa-checklist.md` (or its archived copy) and record the sign-off.
Done when the sign-off row is filled with result Pass.

## production_in

### regenerate-consent — Ask the fund user to regenerate the Consent document
Tell the user who reported the failure on 2026-12-02 (fund 400) to run Actions › Generate › Consent again on
commitment 16524. Done when the document is generated and no "Document generation completed with 1 errors" email
arrives.
