@funds @import
Feature: Fund Ratio
  Manage fund ratios

@import
Scenario Outline: Compute Fund Ratios
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  And Given import file "fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "fund_ratios/investors.xlsx" for "Investor"
  And Given import file "fund_ratios/valuations.xlsx" for "Valuation"
  And Given import file "fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "fund_ratios/capital_distributions.xlsx" for "CapitalDistribution"
  And Given import file "fund_ratios/portfolio_investments.xlsx" for "PortfolioInvestment"
  And Given import file "fund_ratios/account_entries.xlsx" for "AccountEntry"
  And Given import file "fund_ratios/capital_calls.xlsx" for "CapitalCall"
  Given the capital calls are approved
  And Given import file "fund_ratios/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  And given the fund_ratios are computed for the date "31-03-2024"
  Then the fund ratios computed must match the ratios in "fund_ratios/fund_ratios.xlsx"
  And the cashflow CSV documents should be created for the fund ratios

@import
Scenario Outline: Compute Fund Ratios in tracking currency
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2;tracking_currency=USD" for the entity
  And Given import file "fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "fund_ratios/investors.xlsx" for "Investor"
  And Given import file "fund_ratios/valuations.xlsx" for "Valuation"
  And Given import file "fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "fund_ratios/capital_distributions.xlsx" for "CapitalDistribution"
  And Given import file "fund_ratios/portfolio_investments.xlsx" for "PortfolioInvestment"
  And Given import file "fund_ratios/account_entries.xlsx" for "AccountEntry"
  And Given import file "fund_ratios/capital_calls.xlsx" for "CapitalCall"
  And Given import file "fund_ratios/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  And given the fund_ratios are computed for the date "31-03-2024"
  Then the fund ratios must be computed in tracking currency also
  Given I log in as user "Test"
  And The Portfolio company MOIC ratio can be viewed properly

@import
Scenario Outline: Compute KYC Fund Ratios
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  Given The fund has kyc level data generation enabled
  And Given import file "kyc_fund_ratios/exchange_rates.xlsx" for "ExchangeRate"
  And Given import file "kyc_fund_ratios/investors.xlsx" for "Investor"
  And Given import file "kyc_fund_ratios/valuations.xlsx" for "Valuation"
  And Given import file "kyc_fund_ratios/investor_kycs.xlsx" for "InvestorKyc"
  And Given import file "kyc_fund_ratios/capital_commitments.xlsx" for "CapitalCommitment"
  And Given import file "kyc_fund_ratios/capital_distributions.xlsx" for "CapitalDistribution"
  And Given import file "kyc_fund_ratios/portfolio_investments.xlsx" for "PortfolioInvestment"
  And Given import file "kyc_fund_ratios/account_entries.xlsx" for "AccountEntry"
  And Given import file "kyc_fund_ratios/capital_calls.xlsx" for "CapitalCall"
  Given the capital calls are approved
  And Given import file "kyc_fund_ratios/capital_remittance_payments.xlsx" for "CapitalRemittancePayment"
  Given the second commitment of the kyc has custom_fields "skip_doc_gen:yes"
  Given the KYC has commitments in different funds also
  And given the fund_ratios are computed for the date "31-03-2024"
  Then KYC ratios must be computed for the commitments except for commitment with skip_doc_gen
  Then the fund ratios computed must match the ratios in "kyc_fund_ratios/fund_ratios.xlsx"
  And the cashflow CSV documents should be created for the fund ratios

@import
Scenario Outline: Import Fund Ratio
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios.xlsx"
  Then I should find Fund Ratios created with correct data for Fund
  Then I should find Fund Ratios created with correct data for API
  Then I should find Fund Ratios created with correct data for Capital Commitment

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |

@import
Scenario Outline: Bulk update Fund Ratio
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios.xlsx"
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_update.xlsx"
  Then the Fund ratios must be updated

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |


@import
Scenario Outline: Import Fund Ratio sets latest flag correctly
  # Verifies that post_process calls update_latest_fund_ratios so the latest flag
  # ends up on the most-recent end_date record, not on the stale older one.
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  # fund_ratios.xlsx also has folio DF1 and portfolio company rows: set them up so no row fails
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_older.xlsx"
  Then all FundRatios for the fund should have latest set to true
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios.xlsx"
  Then only FundRatios with end date "31/03/2022" should have latest set to true for the fund

  Examples:
      |user     |entity                                                        |fund            |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |

@rack_test
Scenario: Calculate XIRR from XLS sheets
  Given I have an Excel file "public/sample_uploads/xirr/xirr_scenarios.xlsx"
  When I read all sheets and compute XIRR
  Then each computed XIRR should match the expected output

@import
Scenario Outline: Import Fund Ratio with Portfolio Scenario
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given there is a PortfolioScenario "name=Base Case" for the fund
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_portfolio_scenario.xlsx"
  Then the FundRatios should be linked to the PortfolioScenario "Base Case" from file "fund_ratios_portfolio_scenario.xlsx"
  Given there is a PortfolioScenario "name=Bull Case" for the fund
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_update_portfolio_scenario.xlsx"
  Then the FundRatios should be linked to the PortfolioScenario "Bull Case" from file "fund_ratios_update_portfolio_scenario.xlsx"

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |

@import
Scenario Outline: Import Fund Ratio for portfolio company
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given there is a PortfolioScenario "name=Base Case" for the fund
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_portfolio_company.xlsx"
  Then the FundRatios should be have owner from file "fund_ratios_portfolio_company.xlsx"

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |


@import
Scenario Outline: Import Fund Ratio with Scenario
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there is a fund "<fund>" for the entity
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  And there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given my firm is an investor in the fund
  Given there are capital commitments of "committed_amount_cents=100000000" from each investor
  Given there is a CapitalCommitment with "folio_id=DF1"
  Given there is a PortfolioScenario "name=Base Case" for the fund
  Given a Bulk Upload is performed for FundRatios with file "fund_ratios_scenario.xlsx"
  Then the FundRatios should be have owner from file "fund_ratios_scenario.xlsx"
  Given I go to fund ratio show page
  And I click on "Edit"
  And I fill the fund ratio form with "scenario=Updated Scenario;name=Updated Ratio;value=9999;display_value=99.99;end_date=31-12-2024;label=Updated Label;notes=Updated Notes"
  And I click on "Save"
  Then the FundRatio should be updated with correct data

  Examples:
      |user     |entity                                 |fund                 |
      |           |entity_type=Investment Fund;enable_funds=true  |name=Demo Fund  |

@rack_test
Scenario: Fund Ratio changes are recorded in the audit trail
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  Given the fund has "1" Fund Ratios
  Then the fund ratio should have a "create" audit trail entry
  When the fund ratio notes is updated to "Updated Notes For Audit"
  Then the fund ratio should have an "update" audit trail entry for "notes"

Scenario: Fund Ratios deleted through bulk actions are recorded in the audit trail
  Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
  Given the user has role "company_admin"
  Given there is a fund "name=Demo Fund 2;currency=INR;unit_types=A1,A2" for the entity
  Given the fund has "3" Fund Ratios
  Given I log in as user "Test"
  When I bulk delete all fund ratios for the fund via the UI
  Then all fund ratios for the fund should be soft deleted with a "destroy" audit trail entry
