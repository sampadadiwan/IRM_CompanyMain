@funds @import
Feature: Portfolio — investments and valuations
  Can create and view a fund pofrfolio investment

Scenario Outline: Create new portfolio investment
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is a fund "<fund>" for the entity
  Given there is an investment instrument for the portfolio company "<portfolio_instrument>"
  When I create a new portfolio investment "portfolio_company_name=MyFavStartup;base_amount_cents=1000000;quantity=200"
  Then a portfolio investment should be created
  Then I should see the portfolio investment details on the details page
  Then The PI should have a valuation attached

  Examples:
    |entity                             |fund                           | portfolio_instrument |
    |entity_type=Investment Fund;       |name=Test fund;currency=INR    | name=XYZ;currency=INR |
    |entity_type=Investment Fund;       |name=Merger Fund;currency=INR  | name=XYZ;currency=USD |


@rack_test
Scenario Outline: Create new PI and aggregate PI
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "<fund>" for the entity
  Given there are "3" portfolio investments "quantity=200"
  Given there are "3" portfolio investments "quantity=-100"
  Given the fund snapshot is created
  Then the total number of portfolio investments with snapshots should be "12"
  Then an aggregate portfolio investment should be created
  And the aggregate portfolio investment should have a quantity of "300"
  And the aggregate portfolio investment should have the right rollups
  Then I should see the aggregate portfolio investment details on the details page

  Examples:
    |entity                             |fund                |
    |entity_type=Investment Fund;       |name=Test fund      |
    |entity_type=Investment Fund;       |name=Merger Fund;unit_types=Series A,Series B    |


@rack_test
Scenario Outline: Proforma PI should not be rolled up to Aggregate PI
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "<fund>" for the entity
  Given there are "3" portfolio investments "quantity=200;proforma=true"
  Then the total number of portfolio investments with snapshots should be "3"
  Then an aggregate portfolio investment should be created
  And the aggregate portfolio investment should have a quantity of "0"
  And the aggregate portfolio investment should have the right rollups

  Examples:
    |entity                             |fund                |
    |entity_type=Investment Fund;       |name=Test fund      |
    |entity_type=Investment Fund;       |name=Merger Fund;unit_types=Series A,Series B    |


@rack_test
Scenario Outline: Create valuation and FMV
  Given there is a user "" for an entity "<entity>"
  # Given the user has role "company_admin"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=XYZ;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "<fund>" for the entity
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given there are "3" portfolio investments "quantity=-100;category=Unlisted;"
  Given there is a valuation "per_share_value_cents=12000" for the portfolio company
  Then the fmv must be calculated for the portfolio


  Examples:
    |entity                             |fund                |
    |entity_type=Investment Fund;       |name=Test fund      |
    |entity_type=Investment Fund;       |name=Merger Fund;unit_types=Series A,Series B    |

Scenario Outline: Delete valuation to recompute PI numbers
  Given Im logged in as a user "" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing portfolio company "name=MyFavStartup;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=XYZ;category=Unlisted;sub_category=Equity;sector=Tech"
  Given there is a fund "<fund>" for the entity
  Given there are "3" portfolio investments "quantity=200;category=Unlisted"
  Given there are "3" portfolio investments "quantity=-100;category=Unlisted;"
  Given there is a valuation "per_share_value_cents=12000" for the portfolio company
  Then the fmv must be calculated for the portfolio
  Given there is a valuation "per_share_value_cents=8000;valuation_date=20/01/2021" for the portfolio company
  Given The old valuations are deleted
  Then the fmv must be calculated for the portfolio


  Examples:
    |entity                             |fund                |
    |entity_type=Investment Fund;       |name=Test fund      |

@import
Scenario Outline: Aggregate Portfolio Investment As Of report
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
  Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic;currency=INR"
  Given there is a valuation "per_share_value_cents=10000;valuation_date=01/01/2022" for the portfolio company
  And Given I upload "portfolio_investments_for_as_of_report.xlsx" file for "Portfolio" of the fund
  Then I should see the "Import in progress"
  Then There should be "5" portfolio investments created
  Given I generate a portfolio as of report for "03/02/2024"
  Then the portfolio as of report should be generated for the date "03/02/2024" with expected data
  Given I generate a portfolio as of report for "04/03/2024"
  Then the portfolio as of report should be generated for the date "04/03/2024" with expected data
