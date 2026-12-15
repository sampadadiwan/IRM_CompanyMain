# documents/template-date-formatting Specification

## Purpose

Lets Word document templates render the document's start date, end date, and generation date
("today"), and any date field of a record the document reads, in a choice of named or custom date
styles, in addition to the template's existing fields, without requiring an engineering change per
new style.

Covered document types: portfolio reports (per-company documents and the consolidated cover,
summary and disclaimer pages), commitment agreements, distribution notices, drawdown/call notices,
investor statements (statements of account), KYC documents, and fund documents. Expression of
interest documents, evergreen contract notes and redemption advices, secondary sale documents
(interests, offer and allocation SPAs, sale documents) and the AI portfolio report draft export
are out of scope.

## Requirements

### Requirement: Formattable top-level document dates
The system SHALL expose the document's start date, end date, and generation date ("today") as
individually formattable fields in every covered document type.

#### Scenario: Referencing a date with no style specified
- **WHEN** a template references the start date, end date, or today's date with no style
  specified
- **THEN** the system renders that date in the standard long date style already used by the
  templates' existing date-formatted fields, which follows the deployment's locale (e.g. "30
  September 2026" on an `en` deployment, "September 30, 2026" on an `en-US` deployment)

#### Scenario: The style form with no style
- **WHEN** a template uses the style form for a date but gives no style before the date's name
  (e.g. `date_as_end_date`)
- **THEN** the system renders that date exactly as the plain reference with no style does

### Requirement: Existing template fields are unaffected
The system SHALL continue to render every field a template already uses, including each document
type's existing date fields, exactly as it does today.

#### Scenario: Regenerating an already-published template
- **WHEN** a document is generated from a template that was published before this capability
  existed
- **THEN** its existing date fields (such as the current-date field) and every other existing
  field render identically to their behavior before this capability was added

### Requirement: Named date styles
The system SHALL support the following fixed set of named date styles, each applicable to the
start date, end date, and today's date: `us`, `global`, `iso`, `short`, `banking`, `period`,
`ordinal`, and `legal`.

#### Scenario: US style
- **WHEN** a template applies the `us` named style to a date
- **THEN** the system renders it as `<full month> <day>, <year>`, with no leading zero on the
  day (e.g. "September 30, 2026", "July 1, 2026")

#### Scenario: Global style
- **WHEN** a template applies the `global` named style to a date
- **THEN** the system renders it as `<day> <full month> <year>`, with no leading zero on the
  day (e.g. "30 September 2026", "1 July 2026")

#### Scenario: ISO style
- **WHEN** a template applies the `iso` named style to a date
- **THEN** the system renders it as `<year>-<month number>-<day>` (e.g. "2026-09-30")

#### Scenario: Short style
- **WHEN** a template applies the `short` named style to a date
- **THEN** the system renders it as `<day>/<month number>/<year>` (e.g. "30/09/2026")

#### Scenario: Banking style
- **WHEN** a template applies the `banking` named style to a date
- **THEN** the system renders it as `<day>-<abbreviated month>-<2-digit year>` (e.g.
  "30-Sep-26")

#### Scenario: Period style
- **WHEN** a template applies the `period` named style to a date
- **THEN** the system renders it as `<full month> <year>` (e.g. "September 2026")

#### Scenario: Ordinal style
- **WHEN** a template applies the `ordinal` named style to a date
- **THEN** the system renders it as `<ordinal day> <full month> <year>`, with no comma before
  the year (e.g. "30th September 2026")

#### Scenario: Legal style
- **WHEN** a template applies the `legal` named style to a date
- **THEN** the system renders it as `<ordinal day> <full month>, <year>`, with a comma before
  the year (e.g. "30th September, 2026")

### Requirement: Custom date style construction
The system SHALL allow a template author to construct a custom date style, for the start date,
end date, or today's date, by combining a fixed set of date-part codes (day of month, month
number, abbreviated month name, full month name, 2-digit year, 4-digit year) directly in the
template field, with each code separated by a space in the rendered date. The day-of-month and
month-number codes are always two digits (e.g. "01", "07").

#### Scenario: Valid custom combination
- **WHEN** a template combines the day-of-month, full-month-name, and 4-digit-year date-part
  codes, in that order, for one of the three supported dates
- **THEN** the system renders the date as `<day> <full month> <year>` (e.g. "30 September
  2026")

#### Scenario: A single date-part code
- **WHEN** a template uses one date-part code on its own, e.g. the 4-digit year or the full month
  name
- **THEN** the system renders only that part of the date (e.g. "2026", or "September")

### Requirement: Formattable date fields of a record
The system SHALL let a template show any date or date-and-time field of a record the document
already reads (for example a commitment's commitment date or a call's due date) in the same named
and custom styles, using the style form with the field's own name as the date
(e.g. `capital_commitment.date_as_legal_commitment_date`).

#### Scenario: A record's own date in a chosen style
- **WHEN** a template references a date field of a record in the style form, with a style before
  the field's name
- **THEN** the system renders that record's value of the field in that style, exactly as it does
  for the document's start date, end date and today's date

#### Scenario: A record's own date with no style
- **WHEN** a template uses the style form for a record's date field but gives no style (e.g.
  `date_as_commitment_date`)
- **THEN** the system renders the date exactly as the plain reference with no style does

#### Scenario: A record's date field that is empty
- **WHEN** a template references a date field of a record that has no value for it
- **THEN** the field renders blank and the document is still produced

#### Scenario: A field of a record that is not a date
- **WHEN** a template uses the style form with a name that is a field of the record but not a date
  or date-and-time field (e.g. `date_as_iso_committed_amount`)
- **THEN** that document is not produced and the generation error names the unrecognized field

### Requirement: Clear failure for an unsupported date reference
The system SHALL fail generation of the affected document with a descriptive error, rather than
producing a blank or incorrect date, when a template references a date name that the thing it is
read from does not have as a date: for the document's dates, anything other than the start date,
end date or today's date; for a record, anything that is not one of its date or date-and-time
fields.

#### Scenario: Referencing an unsupported date name
- **WHEN** a template references a date name other than the start date, end date, or today's
  date for formatting on the document's dates
- **THEN** that document is not produced, the generation error the user is shown names the
  unrecognized field, and no document is produced with a blank or incorrect date in its place

#### Scenario: Referencing a date name the record does not have
- **WHEN** a template uses the style form on a record with a name that is not a field of that
  record at all
- **THEN** that document is not produced and the generation error names the unrecognized field

### Requirement: Clear failure for an invalid custom style
The system SHALL fail generation of the affected document with a descriptive error when a
template's custom style text is neither a valid combination of date-part codes nor one of the
recognized named styles.

#### Scenario: Invalid or unrecognized style text
- **WHEN** a template's date style text does not match any date-part code combination and does
  not match any named style
- **THEN** that document is not produced, the generation error names the style text, and no
  document is produced with a guessed or incorrect date in its place

#### Scenario: Blank style or stray underscore
- **WHEN** a template's style text is blank but separated from the date's name by an underscore
  (e.g. `date_as__end_date`), or a date-part code is followed by a stray or doubled underscore
  (e.g. `date_as_Y__end_date`)
- **THEN** that document is not produced and the generation error names the style text ("(blank)"
  for a blank one); the system does not fall back to the plain style or drop the stray underscore

### Requirement: Availability in portfolio reports
The system SHALL make the start date, end date, and today's date — and all of their supported
styles — available in every per-company portfolio report document and on the consolidated
portfolio report pages, where start date and end date are the report period chosen when the
report is generated, and today's date is the date of generation.

#### Scenario: All three dates available in a portfolio report
- **WHEN** a portfolio report is generated for a company for the period 1 July 2026 to 30
  September 2026
- **THEN** start date renders as 1 July 2026, end date as 30 September 2026, and today's date as
  the generation date, each in whichever supported named or custom style the template applies

#### Scenario: Same dates for every company in a multi-company run
- **WHEN** one portfolio report run covers several companies for the same period
- **THEN** every company's report, including its section of the combined document, shows the
  same start date, end date, and today's date

#### Scenario: Dates on the consolidated pages
- **WHEN** a portfolio report run includes a consolidated part (cover, summary or disclaimer)
  for the period 1 July 2026 to 30 September 2026
- **THEN** that part's template can show the same start date, end date, and today's date in any
  supported style

### Requirement: Availability in fund and investor documents
The system SHALL make the start date, end date, and today's date — and all of their supported
styles — available in commitment agreements, distribution notices, drawdown/call notices,
investor statements, KYC documents, and fund documents. End date is the document's own business
date or the end of its period; start date is the start of its period where the document has one,
and blank where it has a single business date.

#### Scenario: Documents with a single business date
- **WHEN** a commitment agreement, distribution notice, or drawdown/call notice is generated
- **THEN** end date is the commitment date, the distribution payment date, or the remittance date
  respectively, and start date renders blank rather than an invented value

#### Scenario: Documents with a period
- **WHEN** an investor statement, KYC document, or fund document is generated for the period 1
  July 2026 to 30 September 2026
- **THEN** start date renders as 1 July 2026 and end date as 30 September 2026

#### Scenario: Fund document generated without a period
- **WHEN** a fund document is generated without a start or end date
- **THEN** the missing date renders blank and the document is still produced

#### Scenario: Template Check sees the same dates
- **WHEN** the Template Check's record check reads a commitment, KYC or fund template that uses
  the date fields
- **THEN** it reads the same dates generation would, and reports a field with an unknown date or
  style as one that could not be evaluated
