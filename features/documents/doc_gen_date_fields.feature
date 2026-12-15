@documents
Feature: Date fields in fund and investor documents
  Commitment, distribution, call notice, investor statement, KYC and fund templates can show the
  document's start date, end date and today's date in a named or custom style.
  Worked examples: openspec/changes/doc-gen-top-level-date-formatting/design.md#worked-examples

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc

# E6 — Edge case: a commitment agreement's end date is the commitment date; it has no start date
Scenario: A commitment agreement shows the commitment date
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_end_date, dates.date_format_start_date, dates.date_as_iso_today"
  When the commitment document is generated from the template "Date Page"
  Then the generated document shows "dates.date_as_legal_end_date: 30th September, 2026"
  And the generated document shows "dates.date_format_start_date:"
  And the generated document shows "dates.date_as_iso_today: 2026-09-30"

# H14 — Happy path: a record's own date in a chosen style, with no style, and a date-and-time field
Scenario: A commitment agreement shows the commitment's own dates
  Given the first commitment was created on "2026-08-15"
  And the fund has a template "Date Page" showing the fields "capital_commitment.date_as_legal_commitment_date, capital_commitment.date_as_commitment_date, capital_commitment.date_as_iso_created_at"
  When the commitment document is generated from the template "Date Page"
  Then the generated document shows "capital_commitment.date_as_legal_commitment_date: 30th September, 2026"
  And the generated document shows "capital_commitment.date_as_commitment_date: 30 September 2026"
  And the generated document shows "capital_commitment.date_as_iso_created_at: 2026-08-15"

# E14 — Edge case: a record's date field with no value renders blank and the document is still produced
Scenario: A commitment's date that is empty renders blank
  Given the fund has a template "Date Page" showing the fields "capital_commitment.date_as_legal_commitment_date"
  When the commitment document is generated from the template "Date Page" with no commitment date
  Then the generated document shows "capital_commitment.date_as_legal_commitment_date:"

# X4 — Error case: a field of the record that is not a date is not formattable as one
# X5 — Error case: a name the record does not have is not either
Scenario Outline: A field of a commitment that is not a date is refused
  Given the fund has a template "Date Page" showing the fields "<field>, capital_commitment.date_as_legal_commitment_date"
  When the record check reads "Date Page" for the first commitment
  Then the record check could not evaluate "<field>"
  And the record check does not flag "capital_commitment.date_as_legal_commitment_date"

  Examples:
    | id | field                                           |
    | X4 | capital_commitment.date_as_iso_committed_amount |
    | X5 | capital_commitment.date_as_iso_no_such_date     |

# E7 — Edge case: a distribution notice's end date is the payment date; it has no start date
Scenario: A distribution notice shows the payment date
  Given the fund has "1" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_end_date, dates.date_format_start_date"
  When the distribution notice is generated from the template "Date Page"
  Then the generated document shows "dates.date_as_legal_end_date: 30th September, 2026"
  And the generated document shows "dates.date_format_start_date:"

# E8 — Edge case: a call notice's end date is the remittance date; it has no start date
Scenario: A call notice shows the remittance date
  Given the fund has "1" capital call
  Given the capital calls are approved
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_end_date, dates.date_format_start_date"
  When the call notice is generated from the template "Date Page"
  Then the generated document shows "dates.date_as_legal_end_date: 30th September, 2026"
  And the generated document shows "dates.date_format_start_date:"

# E9 — Edge case: an investor statement shows its period
# E10 — Edge case: a KYC document shows its period
# E11 — Edge case: a fund document shows its period
Scenario Outline: A document generated for a period shows the period
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_start_date, dates.date_as_legal_end_date"
  When the <document> is generated from the template "Date Page" for "2026-07-01" to "2026-09-30"
  Then the generated document shows "dates.date_as_legal_start_date: 1st July, 2026"
  And the generated document shows "dates.date_as_legal_end_date: 30th September, 2026"

  Examples:
    | id  | document           |
    | E9  | investor statement |
    | E10 | KYC document       |
    | E11 | fund document      |

# E12 — Edge case: a fund document generated without a period leaves both dates blank and is still produced
Scenario: A fund document without a period leaves the dates blank
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_start_date, dates.date_as_legal_end_date"
  When the fund document is generated from the template "Date Page" without a period
  Then the generated document shows "dates.date_as_legal_start_date:"
  And the generated document shows "dates.date_as_legal_end_date:"

# E13 — Edge case: the Template Check's record check reads the same dates as generation
Scenario: The Template Check sees the dates
  Given the fund has a template "Date Page" showing the fields "dates.date_as_legal_end_date, dates.date_as_xyz_end_date"
  When the record check reads "Date Page" for the first commitment
  Then the record check does not flag "dates.date_as_legal_end_date"
  And the record check could not evaluate "dates.date_as_xyz_end_date"
