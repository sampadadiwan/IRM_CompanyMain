@funds @import
Feature: Import Fund — calls and remittances
  Can import fund details

@import
Scenario Outline: Import capital calls
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B, Series C, Series C1" for the entity
  And Given I upload an investors file for the fund
  # And Given I upload an investors file large for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  # And Given I upload "capital_commitments_multi_currency_large.xlsx" file for "Commitments" of the fund
  And Given I upload "capital_calls.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "4" capital calls created
  And the capital calls must have the data in the sheet
  And the remittances are generated for the capital calls
  And the capital commitments are updated with remittance numbers
  And the remittance rollups should be correct
  And when the exchange rate changes
  Then the commitment amounts change correctly
  # Given the last investor has a user "phone=7721046692"
  # And the capital remittance whatsapp notification is sent to the first investor
  # Then the whatsapp message should be send successfully to "917721046692"

@import
Scenario: Import capital calls fails when call basis is blank
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  Then Given I upload "capital_calls_blank_basis.xlsx" file for "Calls" of the fund with errors
  Then the capital call should fail with error "Call Basis is required"

@import
Scenario Outline: Import capital remittance
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a fund "<fund>" for the entity
  And Given I upload an investors file for the fund
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  When I create a new capital call "<call>"
  Then I should see the capital call details
  Then when the capital call is approved
  Then the no remittances should be created
  And Given I upload "capital_remittances.xlsx" file for Call remittances of the fund
  Then the corresponding remittances should be created
  Then I should see the remittances
  And the remittance rollups should be correct
  And if the first remittance is deleted
  Then the capital commitments are updated with remittance numbers
  And the funds are updated with remittance numbers
  Given there are payments for each remittance
  Given I filter the "capital_remittances" by "verified=true"
  And I trigger the bulk action for "Toggle Verify"
  # Then I should see the "Verify completed"
  And the remittances have verified set to "false"
  And the remittance rollups should be correct
  Given I filter the "capital_remittances" by "verified=false"
  And I trigger the bulk action for "Toggle Verify"
  # Then I should see the "Verify completed"
  And the remittances have verified set to "true"
  And the remittance rollups should be correct

  Examples:
  	|entity                                         |fund                |msg	| call | collected_amount |
  	|entity_type=Investment Fund;enable_funds=true  |name=SAAS Fund;currency=INR      |Fund was successfully created| name=Call 1;call_basis=Upload | 2120000 |


@import
Scenario Outline: Import capital remittances with non-breaking spaces in the lookup columns
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a fund "<fund>" for the entity
  And Given I upload an investors file for the fund
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  When I create a new capital call "<call>"
  Then I should see the capital call details
  Then when the capital call is approved
  When I import capital remittances using an XLSX with non-breaking spaces in the lookup columns
  Then the remittance import should succeed with no failed rows
  And the imported remittances should be linked to the fund and capital call

  Examples:
  	|entity                                         |fund                        | call |
  	|entity_type=Investment Fund;enable_funds=true  |name=SAAS Fund;currency=INR | name=Call 1;call_basis=Upload |

@import
Scenario Outline: Import capital remittance fund documents
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency_1.xlsx" file for "Commitments" of the fund
  And The commitments have investor kycs linked
  And Given I upload "capital_calls_no_remittances_1.xlsx" file for "Calls" of the fund
  Then I should see the "Import in progress"
  Then There should be "4" capital calls created
  Given I upload fund documents "remittance_fund_docs.zip"
  Then I should see the "Import in progress"
  Then The proper documents must be uploaded for the remittances
  And I should see the remittance docs upload errors
