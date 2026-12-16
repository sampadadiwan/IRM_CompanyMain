@investor_kyc_xlsx_export @rack_test @kyc
Feature: Investor KYC xlsx export formats custom fields by type
  The investor_kycs xlsx export must render each custom field according to its
  field type instead of exporting every value as plain text: DateField values
  become real date cells, NumberField/Money values become real numeric cells,
  and MultiSelect values are joined into readable text. TextField values stay
  plain text.

  Scenario: Downloaded IndividualKyc xlsx renders each custom field type correctly
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has custom fields "name=Review Date;field_type=DateField#name=Investment Amount;field_type=NumberField#name=Advisory Fee;field_type=Money#name=Preferred Channels;field_type=MultiSelect;meta_data=Email,Phone,Post#name=Notes;field_type=TextField" for "IndividualKyc"
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with custom field values "Review Date:2026-03-15|Investment Amount:125000|Advisory Fee:2500.75|Preferred Channels:Email,Phone|Notes:Some plain text"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx custom field "Review Date" should be a date cell with value "2026-03-15"
    And the exported xlsx custom field "Investment Amount" should be a numeric cell with value "125000"
    And the exported xlsx custom field "Advisory Fee" should be a numeric cell with value "2500.75"
    And the exported xlsx custom field "Preferred Channels" should be the text "Email, Phone"
    And the exported xlsx custom field "Notes" should be the text "Some plain text"

  # Last AML Report Generated: the newest AML report PDF (a Document owned by one of the KYC's
  # AmlReports) — not aml_reports.updated_at, which every IDFy poll bumps. A deleted PDF doesn't count.
  Scenario: Downloaded KYC xlsx shows when the latest AML report was generated
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has aml enabled "true"
    Given the entity has custom fields "name=Notes;field_type=TextField" for "IndividualKyc"
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with custom field values "Notes:Screened"
    Given the KYC has AML report PDFs generated at "2026-08-04 15:49,2026-11-20 10:05" and a deleted one at "2026-12-01 09:00"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx column "Last AML Report Generated" should be the time "2026-11-20 10:05"

  Scenario: KYC xlsx has no AML column when AML is off for the entity
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has aml enabled "false"
    Given the entity has custom fields "name=Notes;field_type=TextField" for "IndividualKyc"
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with custom field values "Notes:Not screened"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx should not have a "Last AML Report Generated" column
