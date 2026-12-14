@funds @import @notification @slow
Feature: Capital Calls — creating calls and recomputing fees
  Calls to capital commitments


Scenario Outline: Create new commitment after capital call
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  Given there is a capital call "<call>"
  Given there is an existing investor "" with "1" users
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000" for the last investor
  Given the investors are added to the fund
  Then the corresponding remittances should be created
  Then I should see the remittances

Examples:
  	|entity                                 |fund                 | call |
  	|entity_type=Investment Fund;enable_funds=true;currency=INR  |name=Test  | percentage_called=20 |
    |entity_type=Investment Fund;enable_funds=true;enable_units=true;currency=USD  |name=Merger;unit_types=Series A,Series B| percentage_called=20;generate_remittances_verified=true |


@doc_gen @notification @import
Scenario Outline: Create new capital call
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a fund "<fund>" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given import file "capital_commitments.xlsx" for "CapitalCommitment"
  And Given the commitments have a cc "advisor@gmail.com"
  And Given import file "account_entries.xlsx" for "AccountEntry"
  When I create a new capital call "<call>"
  Then I should see the capital call details
  Then the corresponding remittances should be created
  Then I should see the remittances
  Given the remittance have a document "Sample" from "public/sample_uploads/sample_kyc1.pdf" attached
  Given there is a custom notification for the capital call with subject "<subject>" with email_method "notify_capital_remittance"
  Given each investor has a "verified" kyc linked to the commitment
  Given the fund has capital call template
  And when the capital call docs are generated
  Then the generated doc must be attached to the capital remittances
  And the generated call notices have as_of set to the remittance date
  Given the generated call notices are approved
  Then when the capital call is approved
  And the capital call notifications are sent
  And the investors must receive email with subject "<subject>" with the document "Sample.pdf" attached
  And the remittances must be marked with notification sent
  And the capital call collected amount should be "0"
  When I mark the remittances as paid
  Then I should see the remittances
  Then I should see the remittance payments with investing entity names
  And the capital call collected amount should be "0"
  When I mark the remittances as verified
  Then I should see the remittances
  And the capital call collected amount should be "<collected_amount>"
  And the remittance rollups should be correct


  Examples:
  	|entity                                         |fund                |msg	| call | collected_amount | subject |
  	|entity_type=Investment Fund;enable_funds=true;enable_units=true;currency=INR  |name=SAAS Fund;currency=INR      |Fund was successfully created| percentage_called=20;call_basis=Percentage of Commitment | 3520000 | This is a capital call for Fund 1 |
    |entity_type=Investment Fund;enable_funds=true;enable_units=true;currency=INR  |name=SAAS Fund;unit_types=Series A,Series B;currency=INR    |Fund was successfully created| call_basis=Investable Capital Percentage;amount_to_be_called_cents=10000000 | 40000 | This is a capital call for Fund 2 |


@import
Scenario Outline: Capital Call recompute fees
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a fund "<fund>" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the investors are added to the fund
  And Given import file "capital_commitments.xlsx" for "CapitalCommitment"
  And Given the commitments have a cc "advisor@gmail.com"
  And Given import file "test_files/account_entries_recompute_fees_1.xlsx" for "AccountEntry"
  When I create a new capital call "<call>" with fees
  Then I should see the capital call details
  Then the corresponding remittances should be created with fees
  Then I should see the remittances
  And The remittances should have the proper fees and call amount
  And Given import file "test_files/account_entries_recompute_fees_2.xlsx" for "AccountEntry"
  When I recompute the capital call fees
  Then The remittances should have the updated proper fees and call amount



  Examples:
  |entity                                         |fund                |msg	| call | collected_amount | subject |
  |entity_type=Investment Fund;enable_funds=true;enable_units=true;currency=INR  |name=SAAS Fund;currency=INR      |Fund was successfully created| percentage_called=20;call_basis=Percentage of Commitment | 3520000 | This is a capital call for Fund 1 |
  |entity_type=Investment Fund;enable_funds=true;enable_units=true;currency=INR  |name=SAAS Fund;unit_types=Series A,Series B;currency=INR    |Fund was successfully created| call_basis=Investable Capital Percentage;amount_to_be_called_cents=10000000 | 40000 | This is a capital call for Fund 2 |
