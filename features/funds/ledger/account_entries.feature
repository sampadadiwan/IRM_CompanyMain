@funds @import @notification @slow
Feature: Account Entries
  Can run allocation


@import @rack_test
Scenario Outline: Allocate account entries
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Comprehensive Test Fund Aug 2025 - Master Fund;currency=USD;unit_types=A,B,C,D,A4" for the entity
  Given there is a fund "name=Comprehensive Test Fund Aug 2025;currency=INR;unit_types=A,B,C,D,A4;master_fund_id=1" for the entity
  And Given import file "allocate_account_entries_2/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "allocate_account_entries_2/investors.xlsx" for "Investor"
  And Given import file "allocate_account_entries_2/valuations.xlsx" for "Valuation"
  And Given import file "allocate_account_entries_2/fund_unit_settings.xlsx" for "FundUnitSetting"
  And Given import file "allocate_account_entries_2/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "allocate_account_entries_2/capital_calls.xlsx" for "CapitalCall"
  And Given import file "allocate_account_entries_2/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  And Given import file "allocate_account_entries_2/capital_distributions.xlsx" for "CapitalDistribution"
  And Given import file "allocate_account_entries_2/portfolio_investments.xlsx" for "PortfolioInvestment"
  And Given import file "allocate_account_entries_2/account_entries.xlsx" for "AccountEntry"
  And Given import file "allocate_account_entries_2/fund_formulas.xlsx" for "FundFormula"
  And the Allocation Run "<allocation_run>" is created for the "Comprehensive Test Fund Aug 2025"
  Then the account entries generated match the account entries in "allocate_account_entries_2/generated_account_entries.xlsx"
  And the AllocationRun status is set to "Success"

  Examples:
    | allocation_run |
    | start_date=01/04/2023;end_date=30/06/2024, |

@rack_test
Scenario Outline: Allocate Account Entries
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

@rack_test
Scenario Outline: Formula reads a computed field without the cache flag set
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are chained Fund Formulas relying on a computed field without the cache flag set
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Then the dependent formula's account entry reflects the earlier formula's computed value

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

Scenario Outline: When AllocationRun is locked
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Given I lock the AllocationRun
  Given that Account Entries are allocated
  Then I get the error on AllocationRun creation

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

Scenario Outline: Unlocking one AllocationRun also unlocks other runs overlapping the same period
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Given I lock the AllocationRun
  Given there is another locked AllocationRun on the same fund overlapping the same period with a later end date
  When I unlock the AllocationRun
  Then both AllocationRuns should be unlocked

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

# Unlock asks for an "I understand" tick: the popup names the run it unlocks, Proceed stays disabled until
# the box is ticked, and Cancel leaves the run locked
Scenario Outline: Unlock needs the "I understand" tick before Proceed works
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Given I lock the AllocationRun
  When I click Unlock on the AllocationRun
  Then the unlock popup names the AllocationRun
  And Proceed in the popup is "disabled"
  And the unlock popup is signed off by me, undated
  When I tick the unlock acknowledgement
  Then Proceed in the popup is "enabled"
  And the unlock popup is signed off by me, dated
  When I cancel the popup
  Then the AllocationRun is still locked

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

# A lock never runs the rule engine: with every AllocationRun rule switched on — including the retired
# "already locked" blocker still in older databases, which used to refuse the lock itself ("Failed to lock") —
# Lock succeeds
Scenario Outline: Lock succeeds with every allocation run rule switched on
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Given the AllocationRun has finished
  Given the default validation rules are seeded
  And the retired rule "allocation_run_already_locked" is still in the database
  And the entity has opted in to all validation rules
  Given I lock the AllocationRun
  Then I should see "AllocationRun locked successfully." on the page
  And the AllocationRun is locked

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

# Re-running a period that already has generated entries asks first: the popup counts the entries the run
# deletes and names the last run, Cancel starts nothing, and only a ticked "I understand" starts the run.
# (The first run of the period, with nothing to delete, starts straight away: "that Account Entries are allocated")
Scenario Outline: Re-running a period asks before deleting its generated account entries
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there are Fund Formulas are added to the fund
  When I am at the fund details page
  Given that Account Entries are allocated
  Then I see AllocationRun created
  Given the AllocationRun has finished
  When I allocate the same period again
  Then the replace popup counts the generated account entries it deletes
  And "Delete and re-run" in the replace popup is "disabled"
  And the replace popup is signed off by me, undated
  When I cancel the replace popup
  Then no new AllocationRun is created
  When I allocate the same period again
  And I tick the replace acknowledgement
  Then "Delete and re-run" in the replace popup is "enabled"
  And the replace popup is signed off by me, dated
  When I click "Delete and re-run" in the replace popup
  Then a new AllocationRun is created

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

Scenario Outline: Create New Account Entry for commitment
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given I am at the capital commitment page
  Given I add a new account entry
  Then an account entry is created for the commitment

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |

Scenario Outline: Edit Account Entry parent
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given I am at the capital commitment page
  Given I add a new account entry
  Then an account entry is created for the commitment
  Then I edit the account entry with debug "true"
  Then the account entry parent is updated
  # Regression coverage: re-pointing the parent a SECOND time, after parent_name is already
  # cached from the first edit above, is what exposed the stale-parent_name bug -- the first
  # edit alone would pass even with the bug, since parent_name starts blank.
  Given there is a portfolio investment for the account entry parent test
  Then I re-point the account entry parent to the portfolio investment with debug "true"
  Then the account entry parent and parent name reflect the portfolio investment


  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |


@notification @import
Scenario Outline: AE download in a job
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given the user can receive emails
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  Then There should be "8" capital commitments created
  And Given I upload "account_entries.xlsx" file for Account Entries
  Given each investor has a "verified" kyc linked to the commitment
  Given I filter the AEs
  And I download all the AEs
  Then a new file is generated for the download
  Then the downloaded account entries file shows the investing entity names
  And I get an email with the file attached
  Given I filter and pivot the AEs
  And I download all the pivoted AEs
  Then a new file is generated for the download
  And I get an email with the file attached

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Test  |
