@funds
Feature: Portfolio report date fields
  A portfolio report template can show the report's start date, end date and today's date in a
  named or custom style.
  Worked examples: openspec/changes/doc-gen-top-level-date-formatting/design.md#worked-examples

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Ventures;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given portfolio companies "Ace Limited, Beta Corp" are created in that order

# H1-H13 — Happy path: the existing current date is unchanged, and the end date renders in the default, every named and a custom style,
#   with no style after date_as_ (H12) and as a single code (H13)
# E2 — Edge case: the start date is the report period's start
# E4 — Edge case: a single-digit day has no leading zero in the US and global styles, and keeps it in the short style
# One report run checks every row; each row names its ID.
Scenario: Every style renders in the company's report
  Given a portfolio report with the template "Date Page" showing:
    | id  | field                            | shows                |
    | H1  | current_date                     | 30/09/2026           |
    | H2  | dates.date_format_end_date       | 30 September 2026    |
    | H3  | dates.date_as_us_end_date        | September 30, 2026   |
    | H4  | dates.date_as_global_end_date    | 30 September 2026    |
    | H5  | dates.date_as_iso_end_date       | 2026-09-30           |
    | H6  | dates.date_as_short_end_date     | 30/09/2026           |
    | H7  | dates.date_as_banking_end_date   | 30-Sep-26            |
    | H8  | dates.date_as_period_end_date    | September 2026       |
    | H9  | dates.date_as_ordinal_end_date   | 30th September 2026  |
    | H10 | dates.date_as_legal_end_date     | 30th September, 2026 |
    | H11 | dates.date_as_d_B_Y_end_date     | 30 September 2026    |
    | H12 | dates.date_as_end_date           | 30 September 2026    |
    | H13 | dates.date_as_Y_end_date         | 2026                 |
    | E2  | dates.date_format_start_date     | 01 July 2026         |
    | E4  | dates.date_as_us_start_date      | July 1, 2026         |
    | E4  | dates.date_as_global_start_date  | 1 July 2026          |
    | E4  | dates.date_as_short_start_date   | 01/07/2026           |
  When the report is run for "Ace Limited" from "2026-07-01" to "2026-09-30" on "2026-09-30"
  Then the "Date Page" report for "Ace Limited" shows each field as in the table

# E1 — Edge case: today is the day the report is run, not the end of the period
Scenario: Today is the generation date
  Given a portfolio report with the template "Date Page" showing the field "dates.date_as_legal_today"
  When the report is run for "Ace Limited" from "2026-07-01" to "2026-09-30" on "2026-12-14"
  Then the "Date Page" report for "Ace Limited" shows "dates.date_as_legal_today: 14th December, 2026"

# E3 — Edge case: every company in one run, and each company's section of the combined document, shows the same dates
Scenario: Every company in one run shows the same dates
  Given a portfolio report with the template "Date Page" showing the field "dates.date_as_legal_end_date"
  When the report is run for "Ace Limited, Beta Corp" from "2026-07-01" to "2026-09-30" on "2026-09-30"
  Then the "Date Page" report for "Ace Limited" shows "dates.date_as_legal_end_date: 30th September, 2026"
  And the "Date Page" report for "Beta Corp" shows "dates.date_as_legal_end_date: 30th September, 2026"
  And the combined "Date Page" document shows "dates.date_as_legal_end_date: 30th September, 2026" 2 times

# E5 — Edge case: the consolidated cover/summary pages show the report period in a chosen style
Scenario: The consolidated pages show the report period
  Given a consolidated portfolio report with the template "Cover Page" showing the fields "dates.date_as_legal_start_date, dates.date_as_legal_end_date"
  When the consolidated pages are built for "Ace Limited, Beta Corp" from "2026-07-01" to "2026-09-30"
  Then the consolidated pages show "dates.date_as_legal_start_date: 1st July, 2026"
  And the consolidated pages show "dates.date_as_legal_end_date: 30th September, 2026"

# X1 — Error case: a date the system does not know (reporting_date) fails that company's report; the message names the field
# X2 — Error case: a style the system does not know (xyz) fails that company's report; the message names the style
# X3 — Error case: a blank style (doubled underscore) or a stray underscore after a code fails the same way
Scenario Outline: A field the system does not know fails that company's report
  Given a portfolio report with the template "Date Page" showing the field "<field>"
  When the report is run for "Ace Limited" from "2026-07-01" to "2026-09-30" on "2026-09-30"
  Then "Ace Limited" has no "Date Page" report document
  And the completion message says "<message>"
  And the completion message is an error

  Examples:
    | field                            | message                                                         |
    | dates.date_as_iso_reporting_date | Unrecognized date field in date_as_iso_reporting_date           |
    | dates.date_as_xyz_today          | Unrecognized date style: xyz                                    |
    | dates.date_as__end_date          | Unrecognized date style: (blank)                                |
    | dates.date_as_Y__end_date        | Unrecognized date style: Y_                                     |
