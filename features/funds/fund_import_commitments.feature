@funds @import
Feature: Import Fund — commitments and fund formulas
  Can import fund details

@import
Scenario Outline: Import capital commitments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  Then There should be "8" capital commitments created
  And the import upload must be updated correctly for capital commitments
  And the imported data must have the form_type updated
  And the capital commitments must have the data in the sheet
  And the capital commitments must have the percentages updated
  And the fund must have the counter caches updated
  And the investors must have access rights to the fund
  # No folio here came in through a feeder fund, so the export leaves the column out entirely.
  When I download the commitments xlsx export for the fund
  Then the commitments xlsx export must not have a feeder fund column
  And Given I upload "account_entries.xlsx" file for Account Entries
  Then There should be "19" account_entries created
  And the account_entries must have the data in the sheet


@import
Scenario: Import capital commitments with a feeder fund
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And there is a feeder fund "SAAS Fund Feeder" of the fund
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_feeder_fund.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  Then There should be "2" capital commitments created
  And the capital commitments must have the correct feeder fund data
  # Feeder Fund is an optional column: a sheet built from an older template does not carry it,
  # and an Update Only row from such a sheet must not silently unlink the feeder fund.
  And Given I upload "capital_commitments_feeder_fund_update.xlsx" file for "Commitments" of the fund
  Then There should be "2" capital commitments created
  And the capital commitments must keep their feeder fund data when the column is absent
  When I download the commitments xlsx export for the fund
  Then the commitments xlsx export must show feeder fund "SAAS Fund Feeder" for folio "201"
  And the commitments xlsx export must show feeder fund "" for folio "202"


@import
Scenario Outline: Import capital commitments - Large set
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C,Series C1" for the entity
  And Given I upload an investors file large for the fund
  And Given I upload "capital_commitments_multi_currency_large.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  Then There should be "100" capital commitments created
  And the capital commitments must have the data in the sheet
  And the capital commitments must have the percentages updated
  And the fund must have the counter caches updated
  And the investors must have access rights to the fund
  And Given I upload "capital_calls.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "4" capital calls created
  And the capital calls must have the data in the sheet
  And the remittances are generated for the capital calls
  And the capital commitments are updated with remittance numbers
  And the funds are updated with remittance numbers


@import
Scenario Outline: Import Fund Formulas
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload fund formulas for the fund
  Then I should see the "Import in progress"
  Then There should be "9" fund formulas created
  And the fund formulas must have the data in the sheet
  And Given I upload fund formulas update only sheet for the fund
  Then There should be "9" fund formulas created
  And the fund formulas must have the data in the update only sheet
