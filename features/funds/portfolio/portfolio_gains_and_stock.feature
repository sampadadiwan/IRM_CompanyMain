@funds @import
Feature: Portfolio — gains and stock events
  Can create and view a fund pofrfolio investment

@rack_test
Scenario Outline: FIFO
  Given there is a user "" for an entity "entity_type=Investment Fund;"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Common Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "name=Test fund" for the entity
  Given there is a valuation "per_share_value_cents=10000;valuation_date=01/01/2022" for the portfolio company
  Given there are "3" portfolio investments "quantity=200"
  Given there are "1" portfolio investments "<sell>"
  Then there must be "<attribution_count>" portfolio attributions created

  Examples:
    |sell                |attribution_count                |
    |quantity=-200       |1       |
    |quantity=-300       |2       |
    |quantity=-400       |2       |
    |quantity=-500       |3       |
    |quantity=-600       |3       |

@rack_test
Scenario Outline: WTD AVG
  Given there is a user "" for an entity "entity_type=Investment Fund;"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Common Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "name=Test fund;portfolio_cost_type=WTD_AVG" for the entity
  Given there is a valuation "per_share_value_cents=10000;valuation_date=01/01/2022" for the portfolio company
  Given there are "3" portfolio investments "quantity=200"
  Given there are "1" portfolio investments "<sell>"
  Then there must be "<attribution_count>" portfolio attributions created

  Examples:
    |sell                |attribution_count                |
    |quantity=-200       |3       |
    |quantity=-300       |3       |
    |quantity=-400       |3       |
    |quantity=-500       |3       |
    |quantity=-600       |3       |


@import @rack_test
Scenario Outline: Compute Gains
  Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "<Fund>" for the entity
  And Given import file "valuations_pi_gains.xlsx" for "Valuation"
  And Given import file "portfolio_investments_for_gains.xlsx" for "PortfolioInvestment"
  And the api "cost_of_sold" is "<cost_of_sold>"
  And the api "cost_of_remaining" is "<cost_of_remaining>"
  And the api "gain" is "<gain>"
  And the api "unrealized_gain" is "<unrealized_gain>"

  Examples:
    |Fund                           |cost_of_sold | cost_of_remaining | gain | unrealized_gain |
    |name=SAAS Fund;portfolio_cost_type=WTD_AVG;currency=INR|-8935714.29|864285.71|6264285.71|-359335.71|
    |name=SAAS Fund;portfolio_cost_type=FIFO;currency=INR   |-8600000   | 1200000 | 6600000 | -695050 |



@import
Scenario Outline: Stock Adjustment
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech;investment_domicile=Domestic;startup=true"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "2" portfolio investments created
  Given I create a new stock adjustment "<adjustment>"
  Then the valuations must be adjusted
  And the Portfolio investments must be adjusted
  And the Portfolio attributions must be adjusted
  Examples:
    |adjustment |
    |adjustment=2.0;category=Unlisted;sub_category=Equity          |
    |adjustment=0.5;category=Unlisted;sub_category=Equity          |
    |adjustment=3.0;category=Unlisted;sub_category=Equity          |


@import
Scenario Outline: Stock Conversion
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "<from_instrument>"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "2" portfolio investments created
  Given there is an investment instrument for the portfolio company "<to_instrument>"
  Given I create a new stock conversion "<conversion>"  from "<from_instrument>" to "<to_instrument>"
  Then the from portfolio investments must be adjusted
  And the to portfolio investments must be created
  And the APIs must have the right quantity post transfer
  And When I reverse the stock conversion
  Then the to portfolio investments must be deleted
  And the stock conversion must be deleted
  And the from portfolio investments must be adjusted
  Examples:
    |conversion                                     | from_instrument | to_instrument |
    |from_quantity=1000;to_quantity=2000;notes=Test  | name=Stock;investment_domicile=Domestic      | name=CCPS;investment_domicile=Domestic     |
    |from_quantity=2000;to_quantity=50000;notes=Test  | name=Stock;investment_domicile=Domestic;currency=INR| name=Debt;investment_domicile=Domestic ;currency=USD    |
