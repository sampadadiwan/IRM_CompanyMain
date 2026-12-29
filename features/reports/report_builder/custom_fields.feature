@report_builder @reports
Feature: Report Builder custom fields as columns
  A firm's own custom fields are offered as report columns, read for each row, typed,
  sorted, totalled and exported — only ever that firm's fields.
  Worked examples: openspec/changes/report-builder-custom-fields/design.md#worked-examples

  Background:
    Given the Acme report builder data
    # KYCs are stored as IndividualKyc / NonIndividualKyc, and most firms name their KYC forms so (E17)
    And Acme's "IndividualKyc" form has the custom fields:
      | name              | label                | field_type  | meta_data       |
      | risk_rating       | Risk rating          | Select      | Low,Medium,High |
      | rm_name           | Relationship manager | TextField   |                 |
      | annual_income     | Annual income        | NumberField |                 |
      | kyc_review_date   | KYC review date      | DateField   |                 |
      | pep               | PEP                  | CheckBox    | PEP,Not PEP     |
      | layout            | Layout               | GridColumns |                 |
      | section_one       | Section one          | Header      |                 |
      | birth_certificate | Birth certificate    | File        |                 |
      | risk_score        | Risk score           | Calculation | 1               |
    And Acme's "CapitalCommitment" form has the custom fields:
      | name       | label      | field_type | meta_data |
      | source     | Source     | TextField  |           |
      | fee_waiver | Fee waiver | Money      |           |
    And Acme has a KYC "Nikhil Shah" for "Nova LP"
    And the KYCs have the custom values:
      | kyc                    | field           | value      |
      | Aditi Rao Family Trust | risk_rating     | Low        |
      | Aditi Rao Family Trust | rm_name         | Asha Iyer  |
      | Aditi Rao Family Trust | annual_income   | 900000     |
      | Aditi Rao Family Trust | kyc_review_date | 2026-03-31 |
      | Aditi Rao Family Trust | pep             | true       |
      | Mehta HUF              | risk_rating     | High       |
      | Mehta HUF              | rm_name         | Vikram Rao |
      | Mehta HUF              | annual_income   | 10         |
      | Mehta HUF              | kyc_review_date | 2026-06-30 |
      | Mehta HUF              | pep             | false      |
    And the commitments have the custom values:
      | folio | field      | value   |
      | F-1   | source     | Direct  |
      | F-1   | fee_waiver | 5000000 |
      | F-2   | fee_waiver | 7500000 |
      | F-3   | source     | Agent   |
      | F-3   | fee_waiver | 2500000 |
    And I am signed in as Meera

  # H1 — Happy path: Guided setup lists the KYC table's own custom fields, each tagged Custom
  Scenario: Own custom fields in Guided setup
    Given an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup Columns step
    Then the Guided setup list shows "Risk rating" as custom
    And the Guided setup list shows "Relationship manager" as custom
    And the Guided setup list shows "Annual income" as custom
    And the Guided setup list shows "KYC review date" as custom
    And the Guided setup list shows "PEP" as custom
    And the Guided setup list shows "Call amount" without a custom tag

  # H2 — Happy path: the builder picker puts each custom field in its type's group, tagged Custom
  Scenario: Own custom fields in the builder picker
    Given an "InvestorKyc" report with columns "full_name"
    When I open the builder
    Then the builder picker lists "Annual income" under "Amounts" as custom
    And the builder picker lists "KYC review date" under "Dates" as custom
    And the builder picker lists "Risk rating" under "Names & text" as custom

  # H3 — Happy path: a custom column shows the row's value in the preview, the report page and the export
  Scenario: Custom value shown everywhere
    Given an "InvestorKyc" report with columns "full_name"
    When I add the columns "custom_fields.risk_rating" from the builder
    And I run the report
    Then the row where "full_name" is "Aditi Rao Family Trust" shows "Low" in "custom_fields.risk_rating"
    And the report page shows "Low" in the row of "Aditi Rao Family Trust"
    And the export shows "Low" under "Risk rating" in the row of "Aditi Rao Family Trust"

  # H5 — Happy path: sorting by a Number custom field sorts numerically, blanks first ascending
  Scenario: Numeric sort ascending
    Given an "InvestorKyc" report with columns "full_name,custom_fields.annual_income"
    And the report is sorted by "custom_fields.annual_income" "asc"
    When I run the report
    Then the rows in order by "full_name" are "Nikhil Shah, Mehta HUF, Aditi Rao Family Trust"

  # E12 — Edge case: sorting descending puts the largest first and blanks last
  Scenario: Numeric sort descending
    Given an "InvestorKyc" report with columns "full_name,custom_fields.annual_income"
    And the report is sorted by "custom_fields.annual_income" "desc"
    When I run the report
    Then the rows in order by "full_name" are "Aditi Rao Family Trust, Mehta HUF, Nikhil Shah"

  # H6 — Happy path: a Money custom field on the row table is totalled — 50L + 75L + 25L = 1.5 Cr
  Scenario: Money custom field totalled
    Given a "CapitalCommitment" report with columns "folio_id,custom_fields.fee_waiver"
    When I run the report
    Then the totals row has "15000000" for "custom_fields.fee_waiver"

  # H7 — Happy path: a Date custom field exports as a real date
  Scenario: Date custom field exported as a date
    Given an "InvestorKyc" report with columns "full_name,custom_fields.kyc_review_date"
    When I run the report
    Then the export cell under "Kyc review date" in the row of "Aditi Rao Family Trust" is a date

  # H11 — Happy path: the report check has nothing to say about a custom field the firm still has
  Scenario: Health check quiet for an existing custom field
    Given an "InvestorKyc" report with columns "full_name"
    And the report also shows "custom_fields.risk_rating" labelled "Risk rating"
    Then the report check has no warning about "Risk rating"

  # E1 — Edge case: fields of two forms for one table are each offered once
  Scenario: Two forms for one table
    Given Acme's "CapitalCommitment" form tagged "Feeder" has the custom fields:
      | name       | label      | field_type | meta_data |
      | feeder_ref | Feeder ref | TextField  |           |
      | source     | Source     | TextField  |           |
    And a "CapitalCommitment" report with columns "folio_id"
    When I open the Guided setup Columns step
    Then the Guided setup list shows "Source" once
    And the Guided setup list shows "Feeder ref" as custom

  # E2 — Edge case: layout, heading and file fields are never offered; calculated fields are
  Scenario: Layout, heading and file fields not offered
    Given an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup Columns step
    Then the Guided setup list does not show "Layout"
    And the Guided setup list does not show "Section one"
    And the Guided setup list does not show "Birth certificate"
    And the Guided setup list shows "Risk score" as custom

  # E3 — Edge case: a field added after the report exists is offered at once
  Scenario: Field added after the report exists
    Given an "InvestorKyc" report with columns "full_name"
    And Acme's "InvestorKyc" form has the custom fields:
      | name            | label           | field_type | meta_data |
      | source_of_funds | Source of funds | TextField  |           |
    When I open the Guided setup Columns step
    Then the Guided setup list shows "Source of funds" as custom

  # E4 — Edge case: a record with no value shows a blank cell
  Scenario: No value
    Given an "InvestorKyc" report with columns "full_name,custom_fields.risk_rating"
    When I run the report
    Then the row where "full_name" is "Nikhil Shah" is blank in "custom_fields.risk_rating"

  # E7 — Edge case: a custom field whose name ends like an id is still offered
  Scenario: Custom field named like an id
    Given Acme's "InvestorKyc" form has the custom fields:
      | name      | label     | field_type | meta_data |
      | client_id | Client id | TextField  |           |
    And an "InvestorKyc" report with columns "full_name"
    When I open the builder
    Then the builder picker lists "Client id" under "Names & text" as custom

  # E8 — Edge case: a Number value that can't be read shows as entered and sorts with the blanks
  Scenario: Unreadable number value
    Given the KYCs have the custom values:
      | kyc         | field         | value |
      | Nikhil Shah | annual_income | n/a   |
    And an "InvestorKyc" report with columns "full_name,custom_fields.annual_income"
    And the report is sorted by "custom_fields.annual_income" "asc"
    When I run the report
    Then the row where "full_name" is "Nikhil Shah" shows "n/a" in "custom_fields.annual_income"
    And the rows in order by "full_name" are "Nikhil Shah, Mehta HUF, Aditi Rao Family Trust"

  # E9 — Edge case: a check box with its own two labels shows them, as the KYC page does
  Scenario: Check box with its own labels
    Given an "InvestorKyc" report with columns "full_name,custom_fields.pep"
    When I run the report
    Then the row where "full_name" is "Aditi Rao Family Trust" shows "PEP" in "custom_fields.pep"
    And the row where "full_name" is "Mehta HUF" shows "Not PEP" in "custom_fields.pep"

  # E10 — Edge case: a deleted custom field reads blank and the report check warns
  Scenario: Deleted custom field
    Given an "InvestorKyc" report with columns "full_name"
    And the report also shows "custom_fields.rm_name" labelled "Relationship manager"
    And Acme deletes the custom field "rm_name" from its "IndividualKyc" form
    When I open the builder
    Then the report check warns "Relationship manager will be blank — rm_name isn't a custom field of investor kyc" with a Fix for "columns"

  # X1 — Error case: another firm's custom field is refused like any unknown column
  Scenario: Another firm's field refused
    Given another firm "Beta Capital" with an admin "Bob" has a "InvestorKyc" form with the custom field "Sebi case ref"
    And an "InvestorKyc" report with columns "full_name"
    When I add the columns "custom_fields.sebi_case_ref" from the builder
    Then the builder message says "No columns added. 'custom_fields.sebi_case_ref' isn't available in this report."
    And the report has the columns "full_name"

  # X3 — Error case: one firm's field list never shows in another firm's report, even in the same process
  Scenario: Custom fields never cross firms
    Given another firm "Beta Capital" with an admin "Bob" has a "InvestorKyc" form with the custom field "Sebi case ref"
    And an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup Columns step
    Then the Guided setup list shows "Risk rating" as custom
    When "Bob" opens the Guided setup Columns step of a "InvestorKyc" report of their firm
    Then the Guided setup list shows "Sebi case ref" as custom
    And the Guided setup list does not show "Risk rating"

  # H4 — Happy path: a commitment report shows each commitment's KYC custom value (one per row)
  Scenario: KYC custom field on a commitment report
    Given a "CapitalCommitment" report with columns "folio_id"
    And the report has related data "investor_kyc"
    When I open the Guided setup Summarize step
    Then the Summarize step lists "Risk rating" as custom for "investor_kyc"
    When I add the columns "investor_kyc.custom_fields.risk_rating" from the builder
    And I run the report
    Then the row where "folio_id" is "F-1" shows "Low" in "investor_kyc.custom_fields.risk_rating"
    And the row where "folio_id" is "F-2" shows "High" in "investor_kyc.custom_fields.risk_rating"

  # E5 — Edge case: a commitment with no KYC shows blank KYC custom cells
  Scenario: No related record
    Given a "CapitalCommitment" report with columns "folio_id,investor_kyc.custom_fields.risk_rating"
    And the report has related data "investor_kyc"
    When I run the report
    Then the row where "folio_id" is "F-3" is blank in "investor_kyc.custom_fields.risk_rating"

  # E6 — Edge case: related data with many rows per row offers no custom fields
  Scenario: Many-per-row related data offers no custom fields
    Given an "InvestorKyc" report with columns "full_name"
    And the report has related data "capital_commitments"
    When I open the Guided setup Summarize step
    Then the Summarize step does not list "Source" for "capital_commitments"
    And the Summarize step does not list "Fee waiver" for "capital_commitments"

  # X2 — Error case: a custom field of many-per-row related data is refused
  Scenario: Many-per-row custom key refused
    Given an "InvestorKyc" report with columns "full_name"
    And the report has related data "capital_commitments"
    When I add the columns "capital_commitments.custom_fields.source" from the builder
    Then the builder message says "No columns added. 'capital_commitments.custom_fields.source' isn't available in this report."
    And the report has the columns "full_name"

  # E13 — Edge case: custom columns add no query per row — 3 KYCs and 30 KYCs run the same queries.
  # The ceiling counts the whole page: 18 includes the favorites heart's state query and the Favorites menu's two
  # queries (pinned, mine), which test's :null_store never caches (entity-level-favorites), and the menu's one check
  # for past Jarvis sessions when the firm has Jarvis off (JarvisTurnPolicy#index?).
  Scenario: Query count independent of rows
    Given Acme's "Investor" form has the custom fields:
      | name | label | field_type | meta_data |
      | tier | Tier  | TextField  |           |
    And an "InvestorKyc" report with columns "full_name,custom_fields.risk_rating,custom_fields.annual_income,investor.custom_fields.tier"
    And the report has related data "investor"
    When I note the queries the report page runs
    And Acme has 27 more KYCs for "Nova LP"
    Then opening the report page again runs the same number of queries, at most 18

  # H8 — Happy path: a question naming a KYC custom field drafts a commitment report with that column
  Scenario: The AI drafts with a custom field
    Given Acme has a default AI model
    And the AI picks "CapitalCommitment" and answers with columns "Folio=folio_id, investor_kyc.custom_fields.risk_rating"
    And the AI's answer joins "investor_kyc"
    When I describe "Each folio with the investor's KYC risk rating"
    Then the prompt lists "custom_fields.risk_rating" under the related data "investor_kyc (one)"
    And the draft's columns are "Folio, Risk rating"

  # X4 — Error case: a custom field the firm doesn't have is dropped and listed under Couldn't do
  Scenario: The AI invents a custom field
    Given Acme has a default AI model
    And the AI picks "InvestorKyc" and answers with columns "full_name, custom_fields.net_worth"
    When I describe "Each KYC with its net worth"
    Then Couldn't do lists "custom_fields.net_worth isn't a column of investor kycs"
    And the draft has no column "custom_fields.net_worth"

  # X5 — Error case: the AI is told custom field names, labels and types — never a record's values
  Scenario: No values sent to the AI
    Given Acme has a default AI model
    And the AI picks "CapitalCommitment" and answers with columns "Folio=folio_id, investor_kyc.custom_fields.risk_rating"
    And the AI's answer joins "investor_kyc"
    When I describe "Each folio with the investor's KYC risk rating"
    Then the prompts sent to the AI include "custom_fields.source | Source | text (custom)"
    And the prompt lists "custom_fields.rm_name" under the related data "investor_kyc (one)"
    And the prompts sent to the AI contain none of the values "Asha Iyer, Vikram Rao, 900000, Direct, Agent"

  # E14 — Edge case: a root custom column is the row's own column, so its header menu has no Total
  Scenario: No total on a root custom column
    Given an "InvestorKyc" report with columns "full_name,custom_fields.annual_income"
    When I open the builder preview
    Then the "Annual income" header menu has no Total

  # E15 — Edge case: the AI draft describes a root custom column as the row's own column, not related data
  Scenario: Draft card for a root custom column
    Given Acme has a default AI model
    And the AI picks "InvestorKyc" and answers with columns "full_name, custom_fields.risk_rating"
    When I describe "Each KYC with its risk rating"
    Then the draft shows "Risk rating" as a column of the report's own rows

  # H12 — Happy path: the Columns step's list can be searched by name
  Scenario: Search the Columns step
    Given an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup "columns" step in the browser
    And I search the columns for "annual"
    Then the columns I can add are "Annual income"

  # H13 — Happy path: the Summarize step's related columns can be searched by name
  Scenario: Search the Summarize step
    Given a "CapitalCommitment" report with columns "folio_id"
    And the report has related data "investor_kyc"
    When I open the Guided setup "aggregates" step in the browser
    And I search the columns for "relationship"
    Then the columns I can add are "Relationship manager"

  # E16 — Edge case: "custom" lists the firm's own fields, and the search survives an Add
  Scenario: Search for custom fields survives an Add
    Given an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup "columns" step in the browser
    And I search the columns for "custom"
    Then the columns I can add are "Annual income, KYC review date, PEP, Relationship manager, Risk rating, Risk score"
    When I add "Risk rating" from the list
    Then "Risk rating" is among my columns
    And the search box still says "custom"
    And the columns I can add are "Annual income, KYC review date, PEP, Relationship manager, Risk rating, Risk score"

  # E17 — Edge case: a field only on the Non-individual KYC form is offered on a KYC report, with its form as a hint
  Scenario: Field from one KYC form type
    Given Acme's "NonIndividualKyc" form has the custom fields:
      | name     | label    | field_type | meta_data |
      | lei_code | LEI code | TextField  |           |
    And an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup Columns step
    Then the Guided setup list shows "LEI code" as custom
    And the Guided setup list shows "LEI code" with the hint "Non individual"

  # E18 — Edge case: a field on two KYC forms is one column; when the forms disagree on its type it reads as text
  Scenario: Shared field with a different type on each form
    Given Acme's "NonIndividualKyc" form has the custom fields:
      | name        | label | field_type | meta_data |
      | risk_rating | Risk  | TextField  |           |
    And an "InvestorKyc" report with columns "full_name,custom_fields.risk_rating"
    When I open the Guided setup Columns step
    Then the Guided setup list shows "Risk rating" once
    And the Custom tag of "Risk rating" says "Also labelled \"Risk\""
    When I run the report
    Then the row where "full_name" is "Mehta HUF" shows "High" in "custom_fields.risk_rating"

  # E19 — Edge case: a field on a tagged form shows the tag, and the form's name or tag finds it in search
  Scenario: Field on a tagged form
    Given Acme's "IndividualKyc" form tagged "SEBI" has the custom fields:
      | name  | label        | field_type | meta_data |
      | fatca | FATCA status | TextField  |           |
    And an "InvestorKyc" report with columns "full_name"
    When I open the Guided setup "columns" step in the browser
    And I search the columns for "sebi"
    Then the columns I can add are "FATCA status"
    And "FATCA status" shows the form hint "Individual (SEBI)"

  # E20 — Edge case: a multi-select reads "Equity, Debt" on the row and through related data
  Scenario: Multi-select values
    Given Acme's "IndividualKyc" form has the custom fields:
      | name    | label   | field_type  | meta_data         |
      | sectors | Sectors | MultiSelect | Equity,Debt,Infra |
    And the KYC "Aditi Rao Family Trust" has the list "Equity, Debt" in "sectors"
    And an "InvestorKyc" report with columns "full_name,custom_fields.sectors"
    When I run the report
    Then the row where "full_name" is "Aditi Rao Family Trust" shows "Equity, Debt" in "custom_fields.sectors"
    Given a "CapitalCommitment" report with columns "folio_id,investor_kyc.custom_fields.sectors"
    And the report has related data "investor_kyc"
    When I run the report
    Then the row where "folio_id" is "F-1" shows "Equity, Debt" in "investor_kyc.custom_fields.sectors"

  # E21 — Edge case: a related custom number that isn't a clean number shows as entered, as on the KYC's own row
  Scenario: Related custom number as entered
    Given the KYCs have the custom values:
      | kyc       | field         | value |
      | Mehta HUF | annual_income | 1,000 |
    And a "CapitalCommitment" report with columns "folio_id,investor_kyc.custom_fields.annual_income"
    And the report has related data "investor_kyc"
    When I run the report
    Then the row where "folio_id" is "F-2" shows "1,000" in "investor_kyc.custom_fields.annual_income"

  # E22 — Edge case: sorting by a check box puts blanks, then No, then Yes
  Scenario: Sort by a check box
    Given Acme's "IndividualKyc" form has the custom fields:
      | name       | label      | field_type | meta_data |
      | accredited | Accredited | CheckBox   |           |
    And the KYCs have the custom values:
      | kyc                    | field      | value |
      | Aditi Rao Family Trust | accredited | true  |
      | Mehta HUF              | accredited | false |
    And an "InvestorKyc" report with columns "full_name,custom_fields.accredited"
    And the report is sorted by "custom_fields.accredited" "asc"
    When I run the report
    Then the rows in order by "full_name" are "Nikhil Shah, Mehta HUF, Aditi Rao Family Trust"

  # E23 — Edge case: a Calculation field sorts its numbers numerically, before any text
  Scenario: Sort by a calculated field
    Given the KYCs have the custom values:
      | kyc                    | field      | value   |
      | Aditi Rao Family Trust | risk_score | 10.5    |
      | Mehta HUF              | risk_score | 9       |
      | Nikhil Shah            | risk_score | pending |
    And an "InvestorKyc" report with columns "full_name,custom_fields.risk_score"
    And the report is sorted by "custom_fields.risk_score" "asc"
    When I run the report
    Then the rows in order by "full_name" are "Mehta HUF, Aditi Rao Family Trust, Nikhil Shah"

  # E24 — Edge case: a custom field of many-per-row related data (e.g. from an old template) is flagged as always blank
  Scenario: Report check flags a many-per-row custom column
    Given an "InvestorKyc" report with columns "full_name"
    And the report has related data "capital_commitments"
    And the report also shows "capital_commitments.custom_fields.source" labelled "Source"
    When I open the builder
    Then the report check warns "Source will be blank — custom fields are shown only for related data with one record per row" with a Fix for "columns"

  # E25 — Edge case: a root custom column never gets a total in its Excel header, even with a stored one
  Scenario: Excel header of a root custom column
    Given an "InvestorKyc" report with columns "full_name,custom_fields.annual_income"
    And the report stores the total "sum" for "custom_fields.annual_income"
    When I run the report
    Then the export headers include "Annual income" and not "Annual income (Sum)"

  # E26 — Edge case: a firm without custom fields sees the columns in the same order as before
  Scenario: Column order unchanged without custom fields
    Then the "InvestorKyc" columns are listed in the same order for a firm without custom fields
