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

  # H3 — Happy path: both registries on; the last two columns are when the record was last updated at CKYC, then KRA
  Scenario: H3 The KYC xlsx ends with when the record was last updated at CKYC and KRA
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "CKYC and KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with PAN "ABCDE1234F"
    Given the KYC with PAN "ABCDE1234F" has a ckyc lookup last updated on "2022-06-07"
    Given the KYC with PAN "ABCDE1234F" has a kra lookup last updated on "2025-11-01"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx ends with the columns "CKYC Last Updated, KRA Last Updated"
    And the exported xlsx column "CKYC Last Updated" for PAN "ABCDE1234F" should be the date "07-Jun-2022"
    And the exported xlsx column "KRA Last Updated" for PAN "ABCDE1234F" should be the date "01-Nov-2025"

  # E9 — Edge case: only KRA on; only the KRA column is added
  Scenario: E9 Only the KRA column when only KRA is on
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with PAN "ABCDE1234F"
    Given the KYC with PAN "ABCDE1234F" has a kra lookup last updated on "2025-11-01"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx ends with the columns "KRA Last Updated"
    And the exported xlsx should not have a "CKYC Last Updated" column
    And the exported xlsx column "KRA Last Updated" for PAN "ABCDE1234F" should be the date "01-Nov-2025"

  # E10 — Edge case: neither registry on; no column is added
  Scenario: E10 No registry columns when neither registry is on
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "none" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with PAN "ABCDE1234F"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx ends with the columns "Form Tag"
    And the exported xlsx should not have a "CKYC Last Updated" column
    And the exported xlsx should not have a "KRA Last Updated" column

  # E11 — Edge case: a KYC never looked up, and a lookup with no date, give empty cells
  Scenario: E11 Empty cells when there is no lookup or no date
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "CKYC and KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with PAN "ABCDE1234F"
    Given there is an IndividualKyc for the investor with PAN "FGHIJ5678K"
    Given the KYC with PAN "FGHIJ5678K" has a kra lookup last updated on ""
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx column "CKYC Last Updated" for PAN "ABCDE1234F" should be empty
    And the exported xlsx column "KRA Last Updated" for PAN "ABCDE1234F" should be empty
    And the exported xlsx column "KRA Last Updated" for PAN "FGHIJ5678K" should be empty

  # E12 — Edge case: a lookup made for a PAN the KYC no longer has is not its record
  Scenario: E12 A lookup for an old PAN is not shown
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "CKYC and KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with PAN "ABCDE1234F"
    Given the KYC with PAN "ABCDE1234F" has a kra lookup for PAN "ABCDE9999Z" last updated on "2025-11-01"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx column "KRA Last Updated" for PAN "ABCDE1234F" should be empty

  # E13 — Edge case: with custom fields and AML on, the two columns are still last and no other column moves
  Scenario: E13 The registry columns come after the custom fields
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has aml enabled "true"
    Given the entity has the registries "CKYC and KRA" turned on
    Given the entity has custom fields "name=Notes;field_type=TextField" for "IndividualKyc"
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an IndividualKyc for the investor with custom field values "Notes:Screened"
    When I download the "IndividualKyc" xlsx export
    Then the exported xlsx ends with the columns "Notes, CKYC Last Updated, KRA Last Updated"
    And the exported xlsx column "Last AML Report Generated" comes right after "Expired"

  # E14 — Edge case: the NonIndividualKyc sheet gets the same columns
  Scenario: E14 The NonIndividualKyc xlsx shows when the record was last updated at KRA
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "CKYC and KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Given there is an NonIndividualKyc for the investor with PAN "ABCDE1234F"
    Given the KYC with PAN "ABCDE1234F" has a kra lookup last updated on "2025-11-01"
    When I download the "NonIndividualKyc" xlsx export
    Then the exported xlsx ends with the columns "CKYC Last Updated, KRA Last Updated"
    And the exported xlsx column "KRA Last Updated" for PAN "ABCDE1234F" should be the date "01-Nov-2025"

  # E15 — Edge case: the registry columns read the lookups in a fixed number of queries, however many KYCs
  Scenario: E15 The registry columns cost the same for 2 and 20 KYCs
    Given there is a user "" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given the entity has the registries "CKYC and KRA" turned on
    Given there is an existing investor "investor_name=Investor 1"
    Then the KYC xlsx export reads the lookups in the same number of queries for 2 and 20 KYCs
