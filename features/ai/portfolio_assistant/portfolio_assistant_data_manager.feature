@ai
Feature: PortfolioAssistant data manager correctness fixes
  As a portfolio manager chatting with the Portfolio Assistant
  I want cross-portfolio queries and single-company summaries to be correct and not crash
  So that I can trust the numbers, charts, and reports the assistant gives me

  Background:
    Given there is a user "first_name=FM-Analyst" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And there is a portfolio company "name=AX" for the entity
    And the portfolio assistant data manager is initialized for the user

  # Regression test for: plot_chart_from_query(resource: "valuations"/"portfolio_investments"/
  # "documents") used to raise ArgumentError because these data manager methods required
  # portfolio_company_id, but the generic chart-from-query path never passes one.
  Scenario: Listing valuations across the whole portfolio without a company id does not crash
    Given the portfolio company has a valuation of 500000 cents per share
    When I list valuations with no portfolio_company_id
    Then the valuations should include the portfolio company's valuation

  Scenario: Listing portfolio investments across the whole portfolio without a company id does not crash
    Given the portfolio company has a portfolio investment
    When I list portfolio investments with no portfolio_company_id
    Then the portfolio investments should include the portfolio company's investment

  Scenario: Listing documents across the whole portfolio without a company id does not crash
    Given the portfolio company has a document named "Board Deck"
    When I list documents with no portfolio_company_id
    Then the documents should include "Board Deck"

  Scenario: A KPI with no prior period shows a blank percentage_change instead of a bare "%"
    Given the portfolio company has a KPI "Revenue" with no percentage change
    When I list portfolio KPIs for the portfolio company
    Then the "Revenue" KPI's percentage_change should be blank

  # The tool's own 12-month default must not turn "stopped reporting a while ago" into "has no KPIs" (Jarvis, 2026-12-18:
  # S Pvt Ltd's last report was 31 Jul 2025 and Jarvis said three times it had none). A window the caller sets stays strict.
  Scenario: A company whose last KPI report is over a year old still gets its newest KPIs
    Given the portfolio company has a KPI "Net Sales" last reported 18 months ago
    When I list portfolio KPIs for the portfolio company
    Then the KPI list should include "Net Sales" as of 18 months ago
    When I list portfolio KPIs for the portfolio company reported in the last 12 months
    Then the KPI list should be empty

  Scenario: A company held by two funds in different currencies gets one FMV per fund and no cross-fund total
    Given the portfolio company is held by a "INR" fund and a "USD" fund
    When I get the portfolio company snapshot
    Then the snapshot should report one FMV per fund in that fund's own currency
    And the snapshot should have no cross-fund current_fmv

  Scenario: A company held by one fund gets a single per-fund FMV row
    Given the portfolio company is held by a "INR" fund only
    When I get the portfolio company snapshot
    Then the snapshot should report exactly one fund FMV row

  Scenario: An employee who can read only one fund sees only that fund in the snapshot
    Given the portfolio company is held by a "INR" fund and a "USD" fund
    And an employee who can read only the "USD" fund and the portfolio company
    When the employee gets the portfolio company snapshot
    Then the snapshot should list only the "USD" fund

  Scenario: Summing FMV over funds in two currencies returns one total per currency
    Given the portfolio company is held by a "INR" fund and a "USD" fund, both buying "INR" instruments
    When I sum fmv of the portfolio company investments across funds
    Then the sum should be one total per fund currency

  Scenario: Unbounded relations are capped server-side by default
    When I bound a query relation with no explicit limit
    Then the resulting SQL should apply the default query limit of 500

  Scenario: An explicit limit still overrides the default cap
    When I bound a query relation with an explicit limit of 3
    Then the resulting SQL should apply a limit of 3

  Scenario: PortfolioAssistant has a non-empty scheduled report query list
    When I ask PortfolioAssistant for its default report queries
    Then it should return more than one query

  # Regression tests for the scope-based authorization bypass: `scope` used to be applied
  # via `relation.send(scope) if relation.respond_to?(scope)`, and every ActiveRecord
  # relation responds_to? destroy_all/delete_all/update_all, so a hallucinated or
  # prompt-injected scope value could delete every row the current user's Pundit scope
  # covers. It is now routed through a HasScope-declared allowlist instead.
  Scenario: An LLM-supplied scope cannot delete portfolio companies
    When I call list_portfolio_companies with scope "destroy_all"
    Then the portfolio company "AX" should still exist

  Scenario: An LLM-supplied scope cannot delete documents
    Given the portfolio company has a document named "Board Deck"
    When I call list_documents with scope "destroy_all"
    Then the document "Board Deck" should still exist

  # S-2 (docs/modules/ai/support_assistant_engine_fixes.md §7): the cap table and KPI lookups followed only the
  # firm scope (Investment and Kpi were not even scoped), so a user whose Investments / KPI module is off still
  # got the rows. They now follow the same rules as the Investments and KPI screens.
  Scenario: A user without the Investments module is refused the cap table, one with it gets the rows
    Given the portfolio company has an investment in the cap table
    When I ask for the cap table of the portfolio company
    Then the cap table should not be refused
    And the cap table should list the investment's investor
    Given the Investments module is switched off for the user
    When I ask for the cap table of the portfolio company
    Then the cap table answer should be "Portfolio Company not found or access denied"
    And the investments in the cap table should be empty for the portfolio company

  Scenario: KPIs the KPI screen hides stay hidden, and a user without the KPI module gets none
    Given the portfolio company has a KPI "Revenue" with no percentage change
    And the portfolio company has a KPI "Private" the KPI screen hides
    When I list portfolio KPIs for the portfolio company
    Then the KPI list should include "Revenue" and not "Private"
    Given the KPI module is switched off for me
    When I list portfolio KPIs for the portfolio company
    Then the KPI list should be empty
