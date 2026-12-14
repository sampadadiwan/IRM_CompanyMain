# Report Builder - backlog

Known issues and ideas agreed for later, not yet built.

## Guided setup: one-per-row related columns show a "Sum" dropdown

*Found 2026-11-25 while building `report-builder-custom-fields`; pre-existing, not fixed there.*

**What the user sees.** Guided setup › **Summarize** › a related data with one record per row
(e.g. a commitment's **Investor KYC**, or its **Fund**) › **Chosen — how should we combine it?**:
every chosen column shows a combine dropdown reading **Sum**, even for text such as a KYC's
Risk rating or a fund's name.

**What actually happens.**

- One-per-row related data has no total: the report shows the related record's single value.
- Nothing is stored for these columns, and the dropdown has no blank option, so the browser shows
  its first option, Sum.
- Picking another option saves it to the report, but the report ignores it: the column still shows
  the single value, and the totals row skips it.
- The builder's own column menu already hides Total for these columns (report-builder-trust E5);
  only the Summarize step shows it.

**Suggested fix.** In `report_builder/wizard/aggregates.html.erb`, show the combine dropdown only
for related data with several records per row (`@config.column_type.strategy_for(relation) !=
:anchored_one`); for one-per-row data show "Shown as it is" instead, as the builder's Related data
tab already words it. Optionally have `update_aggregate` refuse a total for a one-per-row key.

## Custom fields of many-per-row related data

*Deferred from `report-builder-custom-fields` (design D8).*

Custom fields of related data with several records per row (e.g. an Investor KYC report totalling
its commitments' *Source*), with totals, Latest, List and pivots. Sized as medium in
`openspec/changes/report-builder-custom-fields/design.md` › *Deferred: many-per-row custom fields*.

## Filters on custom fields

*Deferred from `report-builder-custom-fields` (design D11).*

The builder's Filters step does not offer custom fields. Needs the firm's custom-field ransackers
(`WithCustomField.register_cf_ransackers`) on the root and on related tables.
