# Post-deploy steps — doc-gen-top-level-date-formatting

Portfolio report templates can now show the report's start date, end date and today's date in a chosen style. There
is no flag, rake task or data fix: the new fields do nothing until a template uses them. Design:
`openspec/changes/doc-gen-top-level-date-formatting/design.md` (*Post-deploy Steps*).

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/doc-gen-top-level-date-formatting/qa-checklist.md` (or its copy under `openspec/changes/archive/`
once archived) and record the sign-off. Staging shows the US date style for rows H2 and E2.
