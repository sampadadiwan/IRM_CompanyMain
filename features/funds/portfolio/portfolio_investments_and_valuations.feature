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


# ---------------------------------------------------------------------------------------------------------
# Fair value working (PF-G1, PF-G2, PF-G3): docs/modules/ai/support_assistant_engine_fixes.md section 5.
# Golden Angels Fund I (INR), Series B Preferred in USD: 2,000 shares at $60 (30 Sep 2026), 1 USD = Rs 84.50
# (30 Nov 2026) gives a fair value of Rs 1,01,40,000. Steps: features/step_definitions/funds/fair_value_working_steps.rb
# ---------------------------------------------------------------------------------------------------------

@rack_test
Scenario: A recomputed buy stores the date, price and rate its fair value used (PF-G1)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 2000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
    And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should be "10140000" as of "today" using a rate of "84.5" dated "30 Nov 2026"
    And recomputing the buys of "Series B Preferred" in "Golden Angels Fund I" should write no audit

@rack_test
Scenario: A buy in the fund's own currency stores a rate of 1 and no rate row (PF-G1)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 100 "Local Co" (INR) bought at "10" each on "01 Sep 2026"
    And "Local Co" has a valuation of "12" per share on "30 Sep 2026"
    Then the stored fair value of "Local Co" in "Golden Angels Fund I" should use no rate row and a rate of 1

@rack_test
Scenario: A buy made after an earlier price points at the price its fair value used (PF-G2)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 100 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
    And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
    Then the buy of "Series B Preferred" in "Golden Angels Fund I" on "01 Sep 2026" should be priced by the manual price dated "30 Sep 2026"
    # The purchase records its own Cost price, newer than the Manual one: that is the price the new buy is valued with
    When "Golden Angels Fund I" holds 10 "Series B Preferred" (USD) bought at "70" each on "05 Oct 2026"
    Then the buy of "Series B Preferred" in "Golden Angels Fund I" on "05 Oct 2026" should be priced by the cost price dated "05 Oct 2026"

@rack_test
Scenario: The nightly job applies a price when its date arrives, and only for the holdings it prices (PF-G3)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 1000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
    And "Golden Angels Fund I" holds 500 "Other Co" (USD) bought at "10" each on "01 Sep 2026"
    And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
    And "Series B Preferred" has a valuation of "80" per share dated tomorrow
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should be "5070000" as of "today" using a rate of "84.5" dated "30 Nov 2026"
    When the valuation dated tomorrow reaches its date
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should still be "5070000"
    When the fair value due job runs
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should be "6760000" as of "today" using a rate of "84.5" dated "30 Nov 2026"
    And the fair value due job should have recomputed only the buys of "Series B Preferred" in "Golden Angels Fund I"

@rack_test
Scenario: The nightly job applies a rate edited in place (PF-G3)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 1000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
    And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
    When the "USD→INR" rate dated "30 Nov 2026" is edited in place to "85.00"
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should still be "5070000"
    When the fair value due job runs
    Then the stored fair value of "Series B Preferred" in "Golden Angels Fund I" should be "5100000" as of "today" using a rate of "85" dated "30 Nov 2026"

@rack_test
Scenario: The nightly job does nothing when nothing is due, is on the low queue and is scheduled before the tracking job (PF-G3)
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And these funds exist with rate sources:
      | fund                 | currency | sources |
      | Golden Angels Fund I | INR      | manual  |
    And these exchange rates exist:
      | from | to  | rate  | as_of       | source | provider |
      | USD  | INR | 83.00 | 01 Apr 2026 | manual | User     |
      | USD  | INR | 84.50 | 30 Nov 2026 | manual | User     |
    And "Golden Angels Fund I" holds 1000 "Series B Preferred" (USD) bought at "50" each on "01 Sep 2026"
    And "Series B Preferred" has a valuation of "60" per share on "30 Sep 2026"
    When the fair value due job runs
    Then the fair value due job should have recomputed no buy
    And the fair value due job should run on the low queue
    And the sidekiq schedule registers the fair value due job before the tracking currency job
