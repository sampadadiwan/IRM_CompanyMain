@form_custom_fields @core
Feature: Date custom fields are stored as year-month-day
  Every save that validates (forms, imports, API, assistant tools) stores a readable Date custom-field
  value as YYYY-MM-DD, read exactly as the "must be a valid date" check reads it, so list filters
  compare it as a date and the date shown on the record does not change.
  Worked examples in openspec/changes/fix-custom-field-date-money-filters/design.md#worked-examples

  Background:
    Given Im logged in as a user "" for an entity "name=TestFund;entity_type=Investment Fund;enable_funds=true"
    Given the user has role "company_admin"
    Given there is a FormType "name=CapitalCommitment;tag=Default"
    Given the form type has a filterable date field "kyc_date" labelled "KYC Date"
    Given there is an existing fund "name=FilterFund"
    Given there is an existing investor "investor_name=Investor A"
    Given there is an existing capital commitment "committed_amount=100000;json_fields=kyc_date:2025-03-01" for "FilterFund" and "Investor A"
    Given the capital commitment has the commitment form type

  # H6 — an imported day-first text date is stored as year-month-day
  Scenario: Import of a day-first text date
    When the capital commitment is saved with "kyc_date" set to "20/02/2025" as an import stores it
    Then the commitment stores "kyc_date" as "2025-02-20"

  # E11 — an imported date-time cell keeps its own date, with no time-zone shift
  Scenario: Import of a date-time cell
    When the capital commitment is saved with "kyc_date" set to the date-time "2025-03-01T00:00:00+05:30" as an import stores it
    Then the commitment stores "kyc_date" as "2025-03-01"

  # E12 — ambiguous text is read day-first, as the date check reads it
  Scenario: Ambiguous text read day-first
    When the capital commitment is saved with "kyc_date" set to "03/01/2025"
    Then the commitment stores "kyc_date" as "2025-01-03"

  # E13 — a record whose date is already standard is not marked changed
  Scenario: Already standard date untouched
    When the capital commitment is validated without changes
    Then the commitment custom fields are not marked changed

  # X1 — an imported value that is not a date is refused and nothing is stored
  Scenario: Unreadable imported date refused
    When the capital commitment is saved with "kyc_date" set to "TBD" as an import stores it
    Then the commitment save fails with "KYC Date must be a valid date"
    And the commitment still stores "kyc_date" as "2025-03-01"

  # X2 — a form or API value that is not a date is refused
  Scenario: Unreadable date on form or API refused
    When the capital commitment is saved with "kyc_date" set to "TBD"
    Then the commitment save fails with "KYC Date must be a valid date"
    And the commitment still stores "kyc_date" as "2025-03-01"

  # H7 — saving the form stores the date as before and the page shows it in the day-first format
  @javascript
  Scenario: Form save unchanged
    When I edit the capital commitment and type "05/04/2025" in the date "KYC Date"
    Then the commitment stores "kyc_date" as "2025-04-05"
    And the capital commitment page shows "05/04/2025"
