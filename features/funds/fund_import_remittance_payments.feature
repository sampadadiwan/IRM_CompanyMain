@funds @import
Feature: Import Fund — remittance payments
  Can import fund details

@import
Scenario Outline: Import capital remittance payments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  And Given I upload "capital_calls_no_remittances.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "3" capital calls created
  And Given I upload "capital_remittance_payments_multi_currency.xlsx" file for the remittances of the capital call
  Then There should be "5" remittance payments created
  And the capital remittance payments must have the data in the sheet
  # The sheet asks for Verified = Yes on rows whose calls were imported and so are not approved.
  # Verifying against an unapproved call is refused (CapitalRemittance#verified_requires_approval),
  # but the payments are facts and are still imported - so the import succeeds and warns rather
  # than silently dropping the flag, which is what it used to do.
  And the payments import should succeed with no failed rows
  And the payments import should warn that the remittances were not verified
  And the payments import results should mark the verified rows "Success with warnings"
  And none of the remittances should be verified
  And the remittances are generated for the capital calls
  And the capital commitments are updated with remittance numbers
  And the funds are updated with remittance numbers
  And if the last remittance payment is deleted
  Then the capital commitments are updated with remittance numbers
  And the funds are updated with remittance numbers
  And if the first remittance is deleted
  Then the capital commitments are updated with remittance numbers
  And the funds are updated with remittance numbers


@import
Scenario Outline: Import capital remittance payments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency_1.xlsx" file for "Commitments" of the fund
  And Given I upload "capital_calls_no_remittances_1.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "4" capital calls created
  And Given I upload "capital_remittance_payments_multi_currency_errors.xlsx" file for the remittances of the capital call with errors
  Then There should be "6" remittance payments created
  And I should see the remittance payments upload errors


@import
Scenario Outline: Update Imported capital remittance payments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  And Given I upload "capital_calls_no_remittances.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "3" capital calls created
  And Given I upload "capital_remittance_payments_multi_currency.xlsx" file for the remittances of the capital call
  Then There should be "5" remittance payments created
  And the capital remittance payments must have the data in the sheet
  When I edit the remittance payment with convert_to_fund_currency "false"
  Then the capital remittance payment amount is not recomputed
  When I edit the remittance payment with convert_to_fund_currency "true"
  Then the capital remittance payment amount is recomputed
