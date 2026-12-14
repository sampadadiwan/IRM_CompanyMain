# reports/report-builder-custom-fields Specification

## Purpose
Lets a firm report on the custom fields it defines on its own forms in the Report Builder: as columns of the
report's row table and of related data with one record per row, in Guided setup, the builder and AI drafts.

## Requirements

### Requirement: Own custom fields offered as columns
The column lists for a report's row table (Guided setup's Columns step and the builder's Columns tab) SHALL
offer, beside the standard fields, every custom field the signed-in firm has defined for that table, across all
of the firm's forms for that table — for KYCs the Individual, Non-individual and Investor KYC forms in every tag —
each listed once by name. Each SHALL be labelled with its first non-blank label and marked as custom; when the forms
give a field different types it SHALL read as text, shown as entered. When a field is on some but not all of the
table's forms, the list SHALL name those forms (with their tag when it isn't Default), and the forms SHALL be
searchable. A firm with no custom fields for a table SHALL see that table's columns in the same order as before. Fields that never hold a value of their own — layout (GridColumns), headings (Header) and file
uploads (File, kept as documents) — SHALL NOT be offered; calculated fields SHALL be.
A field another firm defined SHALL never be offered.

#### Scenario: KYC custom field offered
- **WHEN** a firm has a "Risk rating" custom field on its Investor KYC form and a user opens Guided setup › Columns for an Investor KYC report
- **THEN** "Risk rating" is listed with the standard KYC fields, marked custom

#### Scenario: Another firm's field never offered
- **WHEN** firm B has an Investor KYC custom field "Sebi case ref" and a firm A user opens the Columns step of a firm A Investor KYC report
- **THEN** "Sebi case ref" is not listed

#### Scenario: Two forms for one table
- **WHEN** the firm has a default and a "Feeder" Capital Commitment form, with "Source" on the first and "Feeder ref" on the second
- **THEN** a Capital Commitment report offers both "Source" and "Feeder ref", each once

#### Scenario: Layout, heading and file fields not offered
- **WHEN** the Investor KYC form has a GridColumns field, a Header and a File field "Birth certificate"
- **THEN** none of them is offered as a column

#### Scenario: Field from one KYC form type
- **WHEN** a firm has a "LEI code" field only on its Non-individual KYC form and a user opens an Investor KYC report's Columns step
- **THEN** "LEI code" is listed, marked custom, with the hint "Non individual"

#### Scenario: Shared field with a different type on each form
- **WHEN** "risk_rating" is a Select labelled "Risk rating" on the Individual form and a Text field labelled "Risk" on the Non-individual form
- **THEN** "Risk rating" is listed once, its tag mentions the label "Risk", and each KYC's value shows as entered

#### Scenario: Field on a tagged form
- **WHEN** a "FATCA status" field is on the Individual KYC form tagged "SEBI" and the user searches "sebi"
- **THEN** only "FATCA status" is listed, with the hint "Individual (SEBI)"

#### Scenario: Column order unchanged without custom fields
- **WHEN** a firm has no custom fields for Investor KYC
- **THEN** the Investor KYC columns are listed in the same order as before this change

#### Scenario: Field added after the report exists
- **WHEN** an admin adds a custom field to the form and the user reopens the report's Columns step
- **THEN** the new field is offered without any restart

### Requirement: Own custom field columns show each row's value
A custom field column on the row table SHALL show each record's stored value for that field, and SHALL be blank
when the record has no value. The column SHALL appear in the preview, the report view and the Excel export.

#### Scenario: Value shown
- **WHEN** a KYC has Risk rating "Low" and the report has a Risk rating column
- **THEN** that KYC's row shows "Low" in the preview, the report view and the export

#### Scenario: No value
- **WHEN** a KYC has no Risk rating
- **THEN** its Risk rating cell is blank and the report still loads

### Requirement: Custom fields of one-per-row related data
When a report has related data with at most one record per row (for example a commitment's KYC, investor or fund),
that related data's column list SHALL also offer the firm's custom fields for that related table, under the same
rules as the row table's own. Such a column SHALL show the related record's value, and SHALL be blank when the
row has no related record or the related record has no value. Related data with many records per row SHALL NOT
offer custom fields.

#### Scenario: KYC custom field on a commitment report
- **WHEN** a Capital Commitment report adds Investor KYC as related data and adds its "Risk rating" column
- **THEN** each commitment row shows its KYC's Risk rating

#### Scenario: Related custom number as entered
- **WHEN** a KYC's Number field holds "1,000" and a commitment report shows it through Investor KYC
- **THEN** the cell shows "1,000", as on the KYC's own report

#### Scenario: No related record
- **WHEN** a commitment has no KYC linked
- **THEN** its Investor KYC › Risk rating cell is blank

#### Scenario: Many-per-row related data
- **WHEN** an Investor KYC report adds Capital commitments as related data
- **THEN** the capital commitments' custom fields are not offered

### Requirement: Custom field columns follow the field's type
A custom field column SHALL be treated by the field's type: Number and Money fields as numbers (right-aligned,
eligible for the report's total row, exported as numbers), Date fields as dates, Checkbox fields as Yes/No — or the
field's own two option labels when it defines exactly two, as the record page shows them — and all other types as text. Sorting by a custom field column SHALL order rows by its value — numerically for number
fields and by date for date fields — with blank values placed as for other columns (first when ascending, last
when descending). A number field value that cannot be read as a number SHALL be shown as entered and sort as blank.

#### Scenario: Numeric sort
- **WHEN** a report is sorted ascending by a Number custom field with values 9, 10 and 100
- **THEN** the rows are in the order 9, 10, 100

#### Scenario: Multi-select values
- **WHEN** a KYC's multi-select field holds Equity and Debt
- **THEN** the column shows "Equity, Debt" on a KYC report and on a commitment report through Investor KYC

#### Scenario: Sort by a check box
- **WHEN** a report is sorted ascending by a Checkbox custom field
- **THEN** blanks come first, then unticked, then ticked records

#### Scenario: Sort by a calculated field
- **WHEN** a report is sorted ascending by a Calculation field holding 10.5, 9 and "pending"
- **THEN** the rows are in the order 9, 10.5, "pending"

#### Scenario: Excel header of a root custom column
- **WHEN** a root custom column has a stored total and the report is exported
- **THEN** its Excel header is the column's label with no total

#### Scenario: Unreadable number value
- **WHEN** a Number custom field holds "n/a" on one record and the report is sorted ascending by it
- **THEN** that cell shows "n/a" and the row sorts with the blanks

#### Scenario: Checkbox with its own labels
- **WHEN** a Checkbox custom field defines the two options "PEP" and "Not PEP" and a KYC has it ticked
- **THEN** the column shows "PEP" for that KYC, as the KYC page does

#### Scenario: Number column totalled
- **WHEN** a Money custom field column holds 50,00,000, 75,00,000 and 25,00,000
- **THEN** the total row shows 1,50,00,000

#### Scenario: Date column exported as a date
- **WHEN** a report with a Date custom field column is exported
- **THEN** the Excel column holds dates

### Requirement: Only the firm's custom fields can be added
Adding a custom field column (from the pickers, by bulk add or from an AI draft) SHALL be refused when the field
is not a custom field the signed-in firm has defined for that table, or belongs to related data with many records
per row, in the same way an unknown standard column is refused today.

#### Scenario: Tampered request
- **WHEN** a request adds the column "custom_fields.sebi_case_ref" to a firm A report and only firm B has that field
- **THEN** the column is not added and the user is told it isn't available in this report

#### Scenario: Many-per-row related custom field refused
- **WHEN** a request adds "capital_commitments.custom_fields.source" to an Investor KYC report
- **THEN** the column is not added

### Requirement: Health check recognises custom field columns
The builder's health check SHALL NOT warn about a custom field column the firm still has. It SHALL warn that a
custom field column will be blank when the firm no longer has that field on that table, or when the field belongs
to related data with several records per row.

#### Scenario: Existing field, no warning
- **WHEN** a report has a Risk rating column and the field exists
- **THEN** the health check shows no warning for it

#### Scenario: Custom column of many-per-row related data
- **WHEN** a report has a custom field column of related data with several records per row (e.g. from an old template)
- **THEN** the health check warns that it will be blank, pointing to the Columns tab

#### Scenario: Deleted field
- **WHEN** an admin deletes the Risk rating field from the KYC form
- **THEN** the health check warns that the Risk rating column will be blank, pointing to the Columns tab

### Requirement: AI drafts use custom fields
When drafting a report from a question, the assistant SHALL be given the names, labels and types of the firm's
custom fields for the chosen table and for its one-per-row related data, alongside the standard fields, and never
any field values. A drafted custom field column that passes the rules above SHALL be kept; one that does not SHALL be
removed from the draft and reported as something the draft could not do.

#### Scenario: Question names a custom field
- **WHEN** a user asks "each folio with its committed amount and the investor's KYC risk rating"
- **THEN** the draft is a Capital Commitment report with Investor KYC as related data and an Investor KYC › Risk rating column

#### Scenario: Invented custom field removed
- **WHEN** the draft names a custom field the firm does not have
- **THEN** that column is removed and listed under what the draft could not do

#### Scenario: No values sent
- **WHEN** a draft is requested
- **THEN** the request to the AI contains custom field names, labels and types but no record values

### Requirement: Guided setup column lists can be searched
Guided setup's Columns step and Summarize step SHALL each offer a search box that narrows the columns that can be
added to those whose label contains the typed text, ignoring case. Typing "custom" SHALL list the firm's custom
fields. The typed search SHALL stay, and keep narrowing the list, after a column is added.

#### Scenario: Search the Columns step
- **WHEN** a user types "annual" in the Columns step's search box of an Investor KYC report
- **THEN** only "Annual income" is listed to add

#### Scenario: Search the Summarize step
- **WHEN** a user types "relationship" in the Summarize step's search box of a commitment report with Investor KYC added
- **THEN** only "Relationship manager" is listed to add

#### Scenario: Search for custom fields survives an Add
- **WHEN** a user types "custom" in the Columns step's search box and adds "Risk rating"
- **THEN** the search box still says "custom" and the list still shows only the firm's custom fields
