@ai
Feature: The MCP tools a CFO's questions need: positions, KPI units, dry powder, income, conversions and FX rates
  As the CFO of a multi-fund manager (INR funds and a USD feeder) asking Jarvis or the Support Assistant
  I want positions, units and totals computed by the tool, split by currency, and only for funds I may see
  So that I can put the number in front of an IC or an LP without checking it

  # docs/modules/ai/jarvis/jarvis_cfo_review.md §2. Money on holdings, cashflows and conversions is a plain number in
  # major units next to the FUND's currency; existing aggregates on funds and commitments are in cents.

  Background:
    Given there is a user "first_name=CFO" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund 1" in INR
    And the firm has the fund "US Feeder" in USD
    And the fund "Fund 1" holds "Alpha" with "quantity=100;bought_quantity=100;bought=1000;fmv=2500;cost_of_remaining=1000;unrealized=1500;sector=Fintech;income=40"
    And the fund "Fund 1" holds "Beta" with "quantity=0;bought_quantity=100;bought=800"
    And the fund "Fund 1" holds "Gamma" with "quantity=0;bought_quantity=50;sold_quantity=50;bought=600;sold=900;gain=300"
    And the fund "Fund 1" holds "Delta" with "quantity=0;bought_quantity=40;transfer_quantity=40;bought=400;transfer=400"
    And the fund "Fund 1" holds "Zeta" with "quantity=10;bought_quantity=10;bought=500;fmv=700;cost_of_remaining=500;unrealized=200;sector=Health"
    And the fund "US Feeder" holds "Epsilon" with "quantity=20;bought_quantity=20;bought=2000;fmv=3000;cost_of_remaining=2000;unrealized=1000;sector=Fintech"
    And another firm has the fund "Rival Fund" holding "Rival Co" worth 9999

  # ---- list_portfolio_holdings ---------------------------------------------------------------------------

  # PH-H1 — Happy path: a company with nothing left, never sold for anything and never converted is written off
  #   Why: "gone to zero" was answered from transaction rows (net_quantity 0), which also matches exits and conversions
  Scenario: Which companies in Fund 1 are written off
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "written_off", "query": {"fund_id_eq": {{fund:Fund 1}}}}'
    Then the MCP rows should name exactly "Beta"

  # PH-H2 — Happy path: a realised exit has proceeds, so it is exited and not written off
  Scenario: Which companies in Fund 1 have been fully exited
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "exited", "query": {"fund_id_eq": {{fund:Fund 1}}}}'
    Then the MCP rows should name exactly "Gamma"
    And the MCP row for "Gamma" should have status "exited"
    And the MCP row for "Gamma" should have sale_proceeds "900.0"
    And the MCP row for "Gamma" should have moic "1.5"

  # PH-E1 — Edge case: units converted into another instrument are neither an exit nor a write-off, and have no multiple
  Scenario: What happened to the compulsorily convertible debentures that went to zero
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "converted", "query": {"fund_id_eq": {{fund:Fund 1}}}}'
    Then the MCP rows should name exactly "Delta"
    And the MCP row for "Delta" should have status "converted"
    And the MCP row for "Delta" should have moic ""

  # PH-H3 — Happy path: cost, FMV, gains, income and MOIC per company, in the fund's currency
  Scenario: What do we hold in Fund 1 at cost and FMV, and what is the MOIC per company
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "query": {"fund_id_eq": {{fund:Fund 1}}}, "sort": "moic desc"}'
    Then the MCP rows should name exactly "Alpha, Zeta"
    And the MCP row for "Alpha" should have fmv "2500.0"
    And the MCP row for "Alpha" should have cost_of_remaining "1000.0"
    And the MCP row for "Alpha" should have unrealized_gain "1500.0"
    And the MCP row for "Alpha" should have portfolio_income "40.0"
    And the MCP row for "Alpha" should have moic "2.5"
    And the MCP row for "Alpha" should have currency "INR"
    And the MCP row for "Zeta" should have moic "1.4"
    And the MCP row for "Alpha" should have instrument_category "Unlisted"

  # PH-H4 — Happy path: filter on MOIC (a computed column) and on the instrument's attributes
  Scenario: Which holdings are above two times invested
    When I call the list_portfolio_holdings MCP tool with arguments '{"query": {"moic_gt": 2, "investment_instrument_sector_eq": "Fintech"}}'
    Then the MCP rows should name exactly "Alpha"

  # PH-H5 — Happy path: exposure by sector, totalled in SQL, in major units
  Scenario: What is our FMV exposure by sector in Fund 1
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "query": {"fund_id_eq": {{fund:Fund 1}}}, "aggregate": "group_by", "group_by_field": "investment_instrument_sector", "aggregate_field": "fmv"}'
    Then the MCP groups should be "Fintech=2500, Health=700"

  # PH-H6 — Happy path: INR and USD funds are never added into one number
  Scenario: What is our total FMV across all funds when one is in dollars
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "aggregate": "sum", "aggregate_field": "fmv"}'
    Then the MCP payload should report separate totals for "INR" and "USD"
    And the MCP total for "INR" should be 3200.0
    And the MCP total for "USD" should be 3000.0

  # PH-H7 — Happy path: one total when the question is about one fund
  Scenario: What is Fund 1's total cost of remaining holdings
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "query": {"fund_id_eq": {{fund:Fund 1}}}, "aggregate": "sum", "aggregate_field": "cost_of_remaining"}'
    Then the MCP total for "INR" should be 1500.0

  # PH-X1 — Error case: another firm's positions never appear, in rows or in totals
  Scenario: Another firm's holdings are not ours
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held"}'
    Then the MCP payload should not include "Rival Co"
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "aggregate": "count"}'
    Then the MCP payload should include "3"

  # PH-X2 — Error case: a fund the user has no access right on contributes no rows
  Scenario: A user who may open only Fund 1 sees no position of the US feeder
    Given the user can open only the fund "Fund 1"
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held"}'
    Then the MCP rows should name exactly "Alpha, Zeta"
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "held", "aggregate": "sum", "aggregate_field": "fmv"}'
    Then the MCP total for "INR" should be 3200.0
    And the MCP payload should not include "USD"

  # PH-X3 — Error case: status is derived, so filtering on it is refused with the scopes to use (never silently ignored)
  Scenario: Asking for a status as a filter is refused
    When I call the list_portfolio_holdings MCP tool with arguments '{"query": {"status_eq": "written_off"}}'
    Then the MCP response should be an error mentioning "written_off"

  Scenario: An unknown scope is refused
    When I call the list_portfolio_holdings MCP tool with arguments '{"scope": "dead"}'
    Then the MCP response should be an error mentioning "not a valid scope"

  # ---- list_portfolio_kpis units -------------------------------------------------------------------------

  # KU-H1 — Happy path: companies name revenue differently and report it in different scales; the standard name
  #   finds both and the unit says they are not the same size
  Scenario: Compare revenue across portfolio companies
    Given "Alpha" reports the KPI "Revenue from operations" as "93" with "standard=Revenue;denomination=crores;display=93 Cr"
    And "Zeta" reports the KPI "Net sales" as "9300" with "standard=Revenue;denomination=lakhs;display=9,300 L"
    And "Zeta" reports the KPI "Headcount" as "120" with "standard=Headcount;data_type=numeric"
    When I call the list_portfolio_kpis MCP tool with arguments '{"query": {"investor_kpi_mapping_standard_kpi_name_eq": "Revenue"}}'
    Then the MCP rows should name exactly "Alpha, Zeta"
    And the MCP row for "Alpha" should have unit "crores"
    And the MCP row for "Alpha" should have display_value "93 Cr"
    And the MCP row for "Alpha" should have standard_kpi_name "Revenue"
    And the MCP row for "Zeta" should have unit "lakhs"
    And the MCP row for "Zeta" should have denomination "lakhs"

  # KU-H2 — Happy path: filter to one denomination so only comparable figures come back
  Scenario: Revenue reported in crores only
    Given "Alpha" reports the KPI "Revenue from operations" as "93" with "standard=Revenue;denomination=crores"
    And "Zeta" reports the KPI "Net sales" as "9300" with "standard=Revenue;denomination=lakhs"
    When I call the list_portfolio_kpis MCP tool with arguments '{"query": {"investor_kpi_mapping_standard_kpi_name_eq": "Revenue", "investor_kpi_mapping_denomination_eq": "crores"}}'
    Then the MCP rows should name exactly "Alpha"

  # KU-H3 — Happy path: the firm's own red / amber / green is returned with its rule
  Scenario: Which companies are red on revenue
    Given "Alpha" reports the KPI "Revenue" as "93" with "denomination=crores;rag=red;rag_direction=higher_is_better;red=80;green=100"
    When I call the list_portfolio_kpis MCP tool with arguments '{"query": {"investor_kpi_mapping_standard_kpi_name_eq": "Revenue"}}'
    Then the MCP row for "Alpha" should have rag_status "red"
    And the MCP row for "Alpha" should have rag_direction "higher_is_better"

  # KU-E1 — Edge case: a KPI with no mapping has no known unit; the tool says so instead of guessing
  Scenario: A KPI with no mapping has an unknown unit
    Given "Alpha" reports the KPI "Burn" as "12" with no mapping
    When I call the list_portfolio_kpis MCP tool with arguments '{"query": {"name_eq": "Burn"}}'
    Then the MCP row for "Alpha" should have unit ""
    And the MCP row for "Alpha" should have standard_kpi_name ""

  # KU-X1 — Error case: the bare mapping attributes are not silently ignored
  Scenario: A bare standard KPI name filter is refused with the key to use
    When I call the list_portfolio_kpis MCP tool with arguments '{"query": {"standard_kpi_name_eq": "Revenue"}}'
    Then the MCP response should be an error mentioning "investor_kpi_mapping_standard_kpi_name"

  # ---- uncalled (dry powder) ------------------------------------------------------------------------------

  # UC-H1 — Happy path: dry powder per currency, summed in SQL, in major units (aggregates were in cents until Dec 19, 2026)
  Scenario: What is our uncalled commitment across funds
    Given the fund "Fund 1" has committed 1000 and called 400
    And the fund "US Feeder" has committed 500 and called 100
    When I call the list_funds MCP tool with arguments '{"aggregate": "sum", "aggregate_field": "uncalled"}'
    Then the MCP payload should report separate totals for "INR" and "USD"
    And the MCP total for "INR" should be 600.0
    And the MCP total for "USD" should be 400.0

  # UC-H2 — Happy path: the figure is on every fund row and can be filtered and sorted
  Scenario: Which funds still have more than 500 to call
    Given the fund "Fund 1" has committed 1000 and called 400
    And the fund "US Feeder" has committed 500 and called 100
    When I call the list_funds MCP tool with arguments '{"query": {"uncalled_gt": 500}}'
    Then the MCP payload should include "Fund 1"
    And the MCP payload should not include "US Feeder"
    And the MCP payload should include "\"uncalled\""

  # UC-H3 — Happy path: per investor
  Scenario: Which investors have more than 500 uncalled in Fund 1
    Given the fund "Fund 1" has an investor committed 1000 and called 400
    When I call the list_capital_commitments MCP tool with arguments '{"fund_ids": [{{fund:Fund 1}}], "query": {"uncalled_gt": 500}}'
    Then the MCP rows should number 1
    When I call the list_capital_commitments MCP tool with arguments '{"fund_ids": [{{fund:Fund 1}}], "query": {"uncalled_gt": 700}}'
    Then the MCP rows should number 0

  # ---- list_valuations currency ---------------------------------------------------------------------------

  # VC-H1 — Happy path: a valuation is filterable by the currency of its instrument
  Scenario: Which valuations are in dollars
    Given the fund "US Feeder" holds "Eta" with "quantity=1;bought_quantity=1;bought=10;fmv=10;instrument_currency=USD"
    And the company "Eta" has a valuation of 12 per share
    When I call the list_valuations MCP tool with arguments '{"query": {"investment_instrument_currency_eq": "USD"}}'
    Then the MCP payload should include "\"currency\":\"USD\""
    When I call the list_valuations MCP tool with arguments '{"query": {"investment_instrument_currency_eq": "INR"}}'
    Then the MCP payload should be empty

  # ---- list_portfolio_cashflows ---------------------------------------------------------------------------

  # PC-H1 — Happy path: income totals cover every matching cashflow, split by tag, so Actual is never mixed with projections
  Scenario: How much dividend income did Fund 1 receive
    Given the fund "Fund 1" received a "Actual" cashflow of 40 from "Alpha" on "2026-06-30"
    And the fund "Fund 1" received a "Actual" cashflow of 60 from "Alpha" on "2026-09-30"
    And the fund "Fund 1" received a "Projected" cashflow of 500 from "Alpha" on "2027-03-31"
    When I call the list_portfolio_cashflows MCP tool with arguments '{"fund_ids": [{{fund:Fund 1}}]}'
    Then the MCP cashflow total for "INR" tagged "Actual" should be 100.0
    And the MCP cashflow total for "INR" tagged "Projected" should be 500.0
    And the MCP rows should number 3

  # PC-H2 — Happy path: a period and a tag narrow rows and totals alike; totals are not cut by the row limit
  Scenario: Income received in the second half of the year
    Given the fund "Fund 1" received a "Actual" cashflow of 40 from "Alpha" on "2026-06-30"
    And the fund "Fund 1" received a "Actual" cashflow of 60 from "Alpha" on "2026-09-30"
    When I call the list_portfolio_cashflows MCP tool with arguments '{"from_date": "2026-07-01", "tag": "Actual", "limit": 1}'
    Then the MCP cashflow total for "INR" tagged "Actual" should be 60.0

  # PC-H3 — Happy path: funds in different currencies come back as separate totals
  Scenario: Income across an INR fund and a USD feeder
    Given the fund "Fund 1" received a "Actual" cashflow of 100 from "Alpha" on "2026-09-30"
    And the fund "US Feeder" received a "Actual" cashflow of 7 from "Epsilon" on "2026-09-30"
    When I call the list_portfolio_cashflows MCP tool with arguments '{}'
    Then the MCP cashflow total for "INR" tagged "Actual" should be 100.0
    And the MCP cashflow total for "USD" tagged "Actual" should be 7.0

  # PC-X1 — Error case: a fund the user may not open contributes no rows and no totals
  Scenario: A user who may open only Fund 1 does not see the feeder's income
    Given the fund "Fund 1" received a "Actual" cashflow of 100 from "Alpha" on "2026-09-30"
    And the fund "US Feeder" received a "Actual" cashflow of 7 from "Epsilon" on "2026-09-30"
    And the user can open only the fund "Fund 1"
    When I call the list_portfolio_cashflows MCP tool with arguments '{}'
    Then the MCP payload should not include "Epsilon"
    And the MCP payload should not include "USD"

  # PC-E1 — Edge case: a date that is not a date is refused, not ignored
  Scenario: A bad date is refused
    When I call the list_portfolio_cashflows MCP tool with arguments '{"from_date": "last quarter"}'
    Then the MCP response should be an error mentioning "YYYY-MM-DD"

  # ---- list_stock_conversions -----------------------------------------------------------------------------

  # SC-H1 — Happy path: what converted into what, and at what ratio
  Scenario: What did the debentures in Delta convert into
    Given the fund "Fund 1" converted 40 units of "Delta" into 80 units of equity on "2026-03-31"
    When I call the list_stock_conversions MCP tool with arguments '{"fund_ids": [{{fund:Fund 1}}]}'
    Then the MCP payload should include "Delta Equity"
    And the MCP payload should include "Delta Equity (converted)"
    And the MCP payload should include "\"ratio\":2.0"

  # SC-X1 — Error case: a fund the user may not open has no conversions to show
  Scenario: A user who may open only the feeder does not see Fund 1's conversions
    Given the fund "Fund 1" converted 40 units of "Delta" into 80 units of equity on "2026-03-31"
    And the user can open only the fund "US Feeder"
    When I call the list_stock_conversions MCP tool with arguments '{}'
    Then the MCP rows should number 0

  # ---- list_exchange_rates --------------------------------------------------------------------------------

  # FX-H1 — Happy path: the latest rate of a pair, with its date and source
  Scenario: What rate do we use for dollars to rupees
    Given the firm has the exchange rate USD to INR of 83.5 as of "2026-12-01"
    And an older USD to INR rate of 82.0 as of "2026-01-01"
    When I call the list_exchange_rates MCP tool with arguments '{"from_currency": "usd", "to_currency": "INR"}'
    Then the MCP rows should number 1
    And the MCP payload should include "83.5"
    And the MCP payload should include "2026-12-01"
    And the MCP payload should include "manual"

  # FX-H2 — Happy path: a window asks for history
  Scenario: How has the dollar rate moved this year
    Given the firm has the exchange rate USD to INR of 83.5 as of "2026-12-01"
    And an older USD to INR rate of 82.0 as of "2026-01-01"
    When I call the list_exchange_rates MCP tool with arguments '{"from_currency": "USD", "to_currency": "INR", "from_date": "2026-01-01", "to_date": "2026-12-19"}'
    Then the MCP rows should number 2

  # FX-X1 — Error case: another firm's rates never appear
  Scenario: Another firm's exchange rate is not ours
    Given another firm has the exchange rate EUR to INR of 91.0
    When I call the list_exchange_rates MCP tool with arguments '{}'
    Then the MCP payload should not include "EUR"

  # FX-E1 — Edge case: a window longer than a year is refused
  Scenario: A window of more than a year is refused
    When I call the list_exchange_rates MCP tool with arguments '{"from_date": "2020-01-01", "to_date": "2026-12-19"}'
    Then the MCP response should be an error mentioning "366 days"
