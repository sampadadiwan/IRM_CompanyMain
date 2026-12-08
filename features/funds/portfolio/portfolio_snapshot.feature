@funds @import
Feature: Portfolio snapshot — the same quantities, prices and FMV from fewer queries
  A fund-ratio run values every holding several times (RVPI, TVPI, XIRR, per company, tracking currency).
  AggregatePortfolioInvestment.net_quantity_parts_by_id reads every holding's bought / converted / sold
  quantities in three grouped queries, FundPortfolioCalcs values each holding once per run, and
  PriceResolver.with_cache reuses each price for the run. The numbers must be exactly the old ones.

  Background:
    Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
    Given the user has role "company_admin"
    Given there is a fund "name=SAAS Fund;currency=INR" for the entity
    Given there is an existing portfolio company "name=Apple;primary_email=tc@apple.com;category=Portfolio Company"
    Given there is an investment instrument for the portfolio company "name=Stock;investment_domicile=Domestic"
    Given there is a valuation "per_share_value_cents=10000" for the portfolio company
    And Given I upload "portfolio_investments2.xlsx" file for "Portfolio" of the fund
    Then I should see the "Import in progress"
    Then There should be "2" portfolio investments created

  # PS1 — Happy path + edge case: after a stock conversion (converted quantity on the source holding, a new
  # target holding), every holding's batch quantities and FMV equal the per-holding path today and in the past;
  # PS2 — Edge case: before any investment every holding has no buys and the batch returns only buy_qty 0
  Scenario: Batch quantities and FMV equal the per-holding path, with a stock conversion
    Given there is an investment instrument for the portfolio company "name=CCPS;investment_domicile=Domestic"
    Given I create a new stock conversion "from_quantity=1000;to_quantity=2000;notes=Test"  from "name=Stock;investment_domicile=Domestic" to "name=CCPS;investment_domicile=Domestic"
    Then the snapshot check has a holding with a converted quantity
    And the batch quantities and FMV of every holding match the per-holding path on "today"
    And the batch quantities and FMV of every holding match the per-holding path on "2000-01-01"
    And the batch quantities and FMV of every holding match the per-holding path on "last quarter end"

  # PS3 — Edge case: a price saved during a cached run (PriceResolver.with_cache) is seen by the next lookup
  Scenario: A valuation saved mid-run is picked up by the cached price lookup
    Then a valuation saved during a cached price run is seen by the next lookup
