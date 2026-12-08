# Post-deploy steps — add-sablon-template-check

Template Check reads every Word template's merge fields on upload and before generation, and the Support Assistant
can look up and fix templates. Templates stored before this release have no check yet ("Not checked yet" on their
card) until the backfill runs. Design: `openspec/changes/add-sablon-template-check/design.md#post-deploy-steps`.

## all

### tc-backfill-dry — Template Check backfill: dry run
```
RAILS_ENV=<env> bundle exec rake template_checks:backfill
```
Prints the counts per rule and the templates with problems that stop generation; nothing is stored. Save the
report to the release ticket. Done when the report is saved.

### tc-backfill — Template Check backfill: store the results
```
RAILS_ENV=<env> EXECUTE=1 bundle exec rake template_checks:backfill
```
Fills the check card of every stored template. Done when "N checked, M with problems" is printed.

## production

### tc-cs-list — Send Customer Success the templates that stop generation
From this region's tc-backfill-dry report, send CS the list of templates with problems that stop generation (firm,
template, problem). Those templates are skipped at generation until fixed, with the reason shown. Never combine the
two regions' lists. Done when CS acknowledge the list.

## staging_in

### tc-qa — Run the QA checklist
Run `openspec/changes/add-sablon-template-check/qa-checklist.md` sections 1–5 on the staging build and record the
sign-off.
