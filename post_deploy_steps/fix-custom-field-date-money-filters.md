# Post-deploy steps — fix-custom-field-date-money-filters

Custom-field list filters now ignore empty values and compare dates by date, and new saves store
Date custom fields as `YYYY-MM-DD`. Old dates stored in other forms (mostly imports, such as
`20/02/2025`) need a one-time clean-up per region before filters find them.
Design: `openspec/changes/fix-custom-field-date-money-filters/design.md#post-deploy-steps`.

## production

### cf-date-cleanup-dry-run — Custom-field dates: dry run and review
Follow `docs/operations/custom_field_date_cleanup.md`: paste the script into `bin/rails console`
with `apply = false`. Save the output and review its `CHECK` and `SKIP` lines and any ambiguous dates
for US clients, as the doc's "Before applying" section describes.
Done when the output is saved and reviewed.

### cf-date-cleanup-apply — Custom-field dates: apply
After the dry run is reviewed, run the same script with `apply = true` and save the output. Run it once
more with `apply = true`.
Done when the second run prints `0 fixed`.

## staging_in

### cf-filter-mysql-check — Empty-value filter checks on MySQL
Run `openspec/changes/fix-custom-field-date-money-filters/qa-checklist.md`, including the rows that
only MySQL can prove (H3, H4, E6, E8, E9, E10), and record the sign-off.
Done when every checklist row passes.
