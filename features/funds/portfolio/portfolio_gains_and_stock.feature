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


# Merger: Apple merges into Orchard. Apple's holding becomes Orchard's instrument as a transfer,
# not a sell in Apple + buy in Orchard (which would misstate the portfolio schedule).
@import
Scenario: Stock Conversion to a different portfolio company (merger)
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "2" portfolio investments created
  Given Apple has merged into "Orchard" with an instrument "Orchard Equity" valued at "25000"
  When I convert every Apple holding into "Orchard Equity" with confirmation
  Then each converted holding must belong to "Orchard" and keep its original investment date
  And no cost valuation must be written for "Orchard Equity"
  And the APIs must have the right quantity post transfer
  And the Apple aggregate must hold nothing and the Orchard aggregate the converted quantity
  And the merger must not be recorded as a sale in Apple or a purchase in Orchard
  And the portfolio company agent must not target "Apple"
  When I reverse every stock conversion
  Then the Orchard aggregate must hold nothing
  And the portfolio company agent must target "Apple"

@import
Scenario: Partial merger keeps the old company monitored
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then There should be "2" portfolio investments created
  Given Apple has merged into "Orchard" with an instrument "Orchard Equity" valued at "25000"
  When I convert "100" of one Apple holding into "Orchard Equity" with confirmation
  Then the cross-company conversion must succeed
  And the portfolio company agent must target "Apple"

@import
Scenario Outline: Cross-company conversion is blocked without <missing>
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then There should be "2" portfolio investments created
  Given Apple has merged into "Orchard" with an instrument "Orchard Equity" valued at "<valuation>"
  When I convert "100" of one Apple holding into "Orchard Equity" <confirmation>
  Then the cross-company conversion must fail with "<message>"
  And no holding must exist for "Orchard"
  Examples:
    | missing       | valuation | confirmation      | message                                 |
    | confirmation  | 25000     | without confirmation | Please confirm the transfer from Apple to Orchard |
    | a valuation   | none      | with confirmation | Orchard has no valuation for Orchard Equity |

@import @javascript
Scenario: Converting to a different company in the browser warns and asks to confirm
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic"
  Given there is a valuation "per_share_value_cents=10000" for the portfolio company
  And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
  Then There should be "2" portfolio investments created
  Given Apple has merged into "Orchard" with an instrument "Orchard Equity" valued at "25000"
  When I open the stock conversion form for one Apple holding
  Then the cross-company warning must be hidden
  When I choose "Orchard" as the to portfolio company
  Then the cross-company warning must be shown for "Orchard"
  And the to instrument list must offer only "Orchard Equity"
  When I fill the conversion with "100" to "200" and save
  Then the transfer popup must explain the impact of moving "100" Apple into "200" "Orchard Equity" of "Orchard"
  When I cancel the transfer popup
  Then no stock conversion must have been created
  When I fill the conversion with "100" to "200" and save
  And I click "Transfer holding" in the transfer popup
  Then I should see the "Stock conversion was successfully created."
  And I should see the "Transfer to a different company"
