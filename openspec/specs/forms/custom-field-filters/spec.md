# forms/custom-field-filters Specification

## Purpose
Governs how custom fields marked "Show in Filter" are entered and compared in list-page filters, and how Date
custom-field values are stored so that those comparisons are correct.

## Requirements

### Requirement: Filter value input matches the custom field's type
In a list page's Filter panel, choosing a custom field of type Date as a condition's field SHALL show the same date
value input that standard date attributes use: text in the user's locale date format with a calendar picker,
submitting the date as year-month-day. Choosing a custom field of type Money or Number SHALL show a number input.
Every other custom field type SHALL show the plain text input. This SHALL apply to the listed model's own custom
fields and to custom fields of its associated records offered in the same panel. When the page reloads with a
submitted condition, the row SHALL show the input for its field's type holding the submitted value.

#### Scenario: Date custom field shows the date input
- **WHEN** a user picks the Date custom field "KYC Date" in a Commitments filter row
- **THEN** the value position shows the locale date input with a calendar icon instead of the text input

#### Scenario: Date entered in the locale format filters on that date
- **WHEN** a user with a day-first locale enters `01/01/2025` for "KYC Date" with "greater than" and searches
- **THEN** the results are the commitments whose KYC Date is after 1 January 2025

#### Scenario: Reload keeps the date input
- **WHEN** the results page reloads after a "KYC Date" condition was submitted
- **THEN** that condition row shows the date input holding `01/01/2025`

#### Scenario: Money custom field shows a number input
- **WHEN** a user picks the Money custom field "Placement Fee" in a filter row
- **THEN** the value position shows a number input

#### Scenario: Associated record's Date custom field
- **WHEN** a user picks an Investor Date custom field in the Commitments filter
- **THEN** the value position shows the locale date input

### Requirement: Empty custom-field values never satisfy a comparison
A custom field in a filter condition SHALL be treated as having no value when it is missing from the record, holds
an explicit null, or holds an empty string. Such a record SHALL NOT match "equals", "not equals", "contains",
"does not contain", "greater than", "greater than or equal", "less than" or "less than or equal" for any custom
field type. "Is blank" and "is null" SHALL match it, and "is not null" SHALL NOT. Production (MySQL) and test
(SQLite) databases SHALL give the same results.

#### Scenario: Empty date excluded from greater than
- **WHEN** commitments have KYC Date `2025-03-01`, `2024-06-15` and null, and a user filters "KYC Date greater than 01/01/2025"
- **THEN** only the `2025-03-01` commitment is listed

#### Scenario: Empty money excluded from less than
- **WHEN** commitments have Placement Fee `50000`, `200000`, null and empty string, and a user filters "Placement Fee less than 100000"
- **THEN** only the `50000` commitment is listed

#### Scenario: Empty money excluded from greater than a negative number
- **WHEN** a commitment has a null Placement Fee and a user filters "Placement Fee greater than -1"
- **THEN** that commitment is not listed

#### Scenario: Empty text excluded from not equals
- **WHEN** commitments have Region `West`, `East` and null, and a user filters "Region not equals West"
- **THEN** only the `East` commitment is listed

#### Scenario: Is null finds empty values
- **WHEN** a user filters "KYC Date is null"
- **THEN** commitments whose KYC Date is null, empty or missing are listed and those with a date are not

#### Scenario: Is not null excludes empty values
- **WHEN** a user filters "Placement Fee is not null"
- **THEN** commitments whose Placement Fee is null or empty are not listed

### Requirement: Date custom fields compare by calendar date
A Date custom field in a filter condition SHALL be compared on its calendar date (year-month-day), ignoring any time
part stored with it, so a stored `2025-01-01T00:00:00+05:30` compares as 1 January 2025.

#### Scenario: Stored time part ignored for greater than
- **WHEN** a commitment's KYC Date is stored as `2025-01-01T00:00:00+05:30` and a user filters "KYC Date greater than 01/01/2025"
- **THEN** that commitment is not listed

#### Scenario: Stored time part ignored for greater than or equal
- **WHEN** the same commitment is filtered with "KYC Date greater than or equal 01/01/2025"
- **THEN** that commitment is listed

### Requirement: Conditions that take no value are kept
In a list page's Filter panel, choosing "is blank", "is null" or "is not null" for any field SHALL replace the value
input with a true / false choice, set to true, and SHALL apply the condition when the user searches; false SHALL
invert it, so "is blank" false lists records that have a value. When the results page reloads, that row SHALL still
show its field, comparison and choice. Choosing a comparison that takes a value again SHALL show an empty value
input for the row's field.

#### Scenario: Is null applied and kept
- **WHEN** a user picks "Region" with "is null" and searches
- **THEN** only commitments with no Region are listed and the row still shows "Region" and "is null"

#### Scenario: Is blank false lists records with a value
- **WHEN** a user picks "Region" with "is blank", chooses false and searches
- **THEN** only commitments with a Region are listed and the row still shows "is blank" with false

#### Scenario: Is blank on a Date custom field
- **WHEN** a user picks "KYC Date" with "is blank" and searches
- **THEN** only commitments with no KYC Date are listed and the row is kept

#### Scenario: Standard column
- **WHEN** a user picks "Commitment date" with "is not null" and searches
- **THEN** the row still shows "Commitment date" and "is not null"

#### Scenario: Back to a comparison with a value
- **WHEN** a user switches a row from "is null" to "equals"
- **THEN** the row shows an empty value input

### Requirement: Number and Money custom-field rule conditions ignore empty values
An auto-assignment rule condition comparing a Number or Money custom field SHALL NOT match a record whose field has
no value (missing, null or empty string).

#### Scenario: Less-than rule skips an empty number
- **WHEN** an auto-assignment rule requires "Ticket Size less than 100" and a record's Ticket Size is null
- **THEN** the rule does not match that record

### Requirement: Date custom-field values are stored as year-month-day
Whenever a record with a Date custom field is saved through a form, import, API or assistant tool, a readable date
value SHALL be stored as `YYYY-MM-DD`. A date value given as a date, a date-time (date part kept, no time zone
shift) or text SHALL be accepted; text SHALL be read exactly as the existing "must be a valid date" check reads
it, so `dd/mm/yyyy` is read day-first. A value that cannot be read as a date SHALL be left unchanged and rejected
by that check. Empty values SHALL stay empty. For a user with a day-first locale, the date shown on the record page
SHALL be unchanged by this.

#### Scenario: Import of a day-first text date
- **WHEN** a commitment import row has KYC Date text `20/02/2025`
- **THEN** the commitment stores KYC Date `2025-02-20`

#### Scenario: Import of a date-time cell
- **WHEN** an import row's KYC Date cell holds the date-time 1 March 2025 00:00
- **THEN** the commitment stores KYC Date `2025-03-01`

#### Scenario: Ambiguous text read day-first
- **WHEN** a record is saved with KYC Date text `03/01/2025`
- **THEN** it stores `2025-01-03`

#### Scenario: Unreadable date refused
- **WHEN** an import row has KYC Date `TBD`
- **THEN** the row fails with "KYC Date must be a valid date" and nothing is stored for it

#### Scenario: Form save unchanged
- **WHEN** a user saves the commitment form with KYC Date 1 March 2025
- **THEN** the commitment stores `2025-03-01` and its page shows `01/03/2025`

### Requirement: One-time clean-up of existing Date custom-field values
The operations documentation SHALL provide a one-time console script that rewrites existing Date custom-field values
not already stored as `YYYY-MM-DD` into that form, reading them the same way as the save rule above. It SHALL default
to a dry run that changes nothing and prints one `WOULD FIX` line per value it would rewrite and one `SKIP` line per
value it cannot read, each naming the record type, record id, company and field, then totals. A `WOULD FIX` line
SHALL be marked `CHECK` when the value had no four-digit year or the date read falls outside 1900–2100, so a
person can review it before applying. Run with apply
enabled, it SHALL rewrite those values, print `FIX` lines and totals, and leave unreadable, empty and already
standard values untouched. It SHALL be optionally limited to one company, and a second run SHALL change nothing.
It SHALL NOT be a scheduled job, rake task or in-app action.

#### Scenario: Dry run changes nothing
- **WHEN** support runs the script with the default dry run and a commitment holds KYC Date `20/02/2025`
- **THEN** it prints `WOULD FIX` for that commitment's `kyc_date` with `"20/02/2025" -> "2025-02-20"` and the stored value is unchanged

#### Scenario: Apply rewrites readable values
- **WHEN** support runs the script with apply enabled
- **THEN** the commitment stores `2025-02-20` and the script prints a `FIX` line for it

#### Scenario: Unreadable value skipped
- **WHEN** a record holds KYC Date `TBD`
- **THEN** the script prints a `SKIP` line for it in both modes and never changes it

#### Scenario: Doubtful reading flagged for review
- **WHEN** a record holds KYC Date `01-03-25`
- **THEN** the dry run prints `WOULD FIX ... "01-03-25" -> "2001-03-25" CHECK`

#### Scenario: Second run is a no-op
- **WHEN** the script is run with apply enabled a second time
- **THEN** it reports zero values fixed
