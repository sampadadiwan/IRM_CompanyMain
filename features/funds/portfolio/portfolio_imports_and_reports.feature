@funds @import
Feature: Portfolio — imports and fund reports
  Can create and view a fund pofrfolio investment

@import
Scenario Outline: Generate Fund Reports
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given import file "capital_commitments_multi_currency.xlsx" for "CapitalCommitment"
  And Given I upload the portfolio companies
  And Given import file "portfolio_investments3.xlsx" for "PortfolioInvestment"
  Then There should be "8" portfolio investments created
  Given The user generates all fund reports for the fund
  Then There should be "3" reports created
  And Sebi report should be generated for the fund


@import
Scenario Outline: Import portfolio investments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  And Given I upload the portfolio companies
  And Given I upload "portfolio_investments.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "8" portfolio investments created
  And the portfolio investments must have the data in the sheet
  And the aggregate portfolio investments must have cost of sold computed


@import
Scenario: Import portfolio investments stops at the first failed row
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given import file "capital_commitments_multi_currency.xlsx" for "CapitalCommitment"
  And Given I upload the portfolio companies
  And Given import file "portfolio_investments_fail_fast.xlsx" for "PortfolioInvestment" expecting failures
  # Row 1 (Buy) imports, row 2 fails (unknown company), row 3 (Sell) must be skipped
  Then There should be "1" portfolio investments created
  And the import upload should be stopped with "1" processed and "2" failed rows


@import
Scenario Outline: Import portfolio valuations
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  And Given I upload the portfolio companies
  And the portfolio companies have investment instruments "name=Common Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  And Given I upload "valuations.xlsx" file for portfolio companies of the fund
  Then I should see the "Import in progress"
  Then There should be "4" valuations created
  And the valuations must have the data in the sheet

@import
Scenario Outline: Import portfolio investments
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And Given I upload an investors file for the fund
  And Given I upload "capital_commitments_multi_currency.xlsx" file for "Commitments" of the fund
  Then I should see the "Import in progress"
  And Given I upload the portfolio companies
  And Given I upload "portfolio_investments.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "8" portfolio investments created
  And the portfolio investments must have the data in the sheet
  And the aggregate portfolio investments must have cost of sold computed
  Given I go to API show page
  Given I click on "New Investment"
  And I fill in the new investment form
  Given I click on "Save"
  Then I should see the "Portfolio investment was successfully created"
  Then I should see the PI details on the details page
  Given I go to API show page
  Given I click on "New Investment"
  And I fill in the new investment form with different Portfolio Company
  Given I click on "Save"
  Then I should see the "Portfolio investment was successfully created"
  Then I should see the PI details on the details page
