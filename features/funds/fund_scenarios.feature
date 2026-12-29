@funds @import
Feature: Scenario Studio (FundScenario)
  A fund scenario is the fund's actuals as of a date plus ordered assumptions, run through one
  engine. These scenarios exercise the engine against FundPortfolioCalcs and the staff-only access.

@import
Scenario: Engine parity, assumption effects, publish and investor isolation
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
  # Paid-in capital, so DPI/RVPI/TVPI have a denominator
  Given there is a capital call "percentage_called=50"
  And the fund's remittances are paid and verified on its first investment date
  When I create a fund scenario "Studio check" as of the last portfolio investment date
  Then the fund scenario with no assumptions matches the fund's computed ratios
  When I add a fund scenario "revalue" assumption on portfolio company 1 with "mode=percent;percent=-25"
  And I add a fund scenario "exit" assumption on portfolio company 2 in 6 months with "portion_pct=100;price_basis=multiple_of_cost;price_value=3"
  And I add a fund scenario "distribute" assumption with "pct_of_proceeds=80;lag_days=30"
  Then a fund scenario assumption dated before the as-of date is rejected
  When I run the fund scenario
  Then the fund scenario result is ok
  And portfolio companies without assumptions keep their base IRR and MOIC
  And the distribute step raises DPI and leaves TVPI unchanged
  And the result stores compact cash flows that reproduce its fund IRR
  When I publish the fund scenario
  Then the published ratios carry the scenario name and not "Default"
  When I download the fund scenario PDF from its page
  Then the fund scenario PDF has every section of this scenario only
  And an investor cannot see the fund scenario or its published ratios
