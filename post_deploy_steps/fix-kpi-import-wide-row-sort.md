# Post-deploy steps — fix-kpi-import-wide-row-sort

KPI workbook imports failed with "Out of sort memory" for any portfolio company that has one KPI report with a
large stored check result (over 256 KB). The fix needs no migration. These steps find who was affected and get
their values imported. Bug report: `openspec/changes/fix-kpi-import-wide-row-sort/report.md` (*Post-deploy steps*).

## production

### large-verdict-companies — List portfolio companies whose imports were failing
```
bin/rails runner 'puts ActiveRecord::Base.connection.select_all("SELECT entity_id, portfolio_company_id, MAX(LENGTH(validation_result)) mx FROM kpi_reports WHERE LENGTH(validation_result) > 262144 GROUP BY entity_id, portfolio_company_id").to_a'
```
Read-only. Each row is a portfolio company whose workbook imports failed before this release, even though the
report page said "N values staged". Send the list to Customer Success, so each fund knows to re-upload the latest
workbook for those companies. Done when the list is recorded and each fund has been told.

## production_in

### reimport-inflexor — Get Inflexor's report re-imported
Ask Inflexor's fund team to re-upload the workbook on KPI report 1544 (Bombay Autism Services). Done when that
portfolio company has unapproved KPIs and the report page says "N values staged".

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/fix-kpi-import-wide-row-sort/qa-checklist.md` (or its copy under `openspec/changes/archive/`
once archived) and record the sign-off.
