# Jarvis from a CFO's chair — ontology and behaviour review

Dec 19, 2026. Written as the CFO of a real multi-fund manager (Indian AIF Category II and a USD feeder, ~20 funds, ~400 LPs,
~70 portfolio companies), asking Jarvis what I ask my team every week. Two sources:

- **The ontology** (`app/packs/ai/mcp_server/ontology/*.yml`, 56 files) and the models and tables behind it: what Jarvis *can* know.
- **Every recorded Jarvis turn on dev** (38 sessions, 130 turns, 153 lookups, Dec 18–19): what it *did*.

The question for each item: can Jarvis give me a number I would put in front of an IC or an LP, without me checking it?

---

## 1. Verdict

Jarvis is good at **listing records** (commitments, calls, remittances, distributions, investments, KPIs) and has strong
**explain tools** for calls, distributions, allocations and ratios. It is weak at what a CFO actually asks, because the ontology
is shaped like the database (one table per entity, transaction rows) and not like a fund (positions, capital accounts, cash,
exposure, period-over-period):

1. **No positions.** The portfolio is exposed only as transaction rows (`portfolio_investments`: buys, sells, conversions).
   "What do we hold in Fund 1, at cost and FMV, and what is the MOIC per company" needs per-company positions, which exist in
   `aggregate_portfolio_investments` (cost of remaining, FMV, unrealized gain, bought/sold, instrument, instrument-currency
   values) — and that table is in no tool. Jarvis sums transaction rows instead (S12, S24, S40) and gets "gone to zero" wrong
   (S40: `net_quantity_eq 0` on transaction rows is not "a position written off").
2. **Money words are not safe.** Amounts reach the model as raw numbers and it says them in mixed systems: "seven billion five
   hundred sixty crore rupees" (S3 — a wrong figure: 7,560 crore is 75.6 billion), "3 billion 600 million rupees" (S15),
   "eight point zero billion rupees" (S35). A CFO in India never hears "billion rupees". This is the single worst trust problem.
3. **KPIs have no units.** `kpis.value` is shown bare ("quarterly revenue is 9,300", S7); the unit and denomination live on
   `investor_kpi_mappings` (`data_type`, `denomination`, `numeric`) and on `kpis.display_value`, neither exposed. Revenue in
   lakhs vs crores vs USD cannot be compared, so "compare revenue across portcos" (asked 6 times) is not answerable correctly.
4. **The "This page" scope does not understand a fund.** On Fund 1's page, "the companies in this fund" and "the investors in
   this fund" are refused (S35, S40), because a company or an investor is not *owned* by a fund. They belong to it *through*
   investments and commitments.
5. **It claims actions it did not do.** "I am opening Fund 1" with no open tool (S38, S39); "plotted both realized and
   unrealized" (S18 T10) then "I cannot plot both" (T11); "restricted to Fund 1" while the table still showed every fund (S15).
6. **Voice loses the last word.** Many questions end mid-sentence ("plot them as a", "Open fund ID" → "11" as a separate turn).

---

## 2. The CFO's questions, one by one

Legend: ✅ answerable and right · ⚠️ answerable with a trap the model often falls into · ❌ not answerable from the ontology.

### Fund level

| Question | Today | Why |
|---|---|---|
| Committed, called, collected, distributed for Fund 1 | ✅ | `get_fund_details` / fund fields |
| **Uncalled (dry powder)** | ⚠️ → ✅ **Built** | No field: the model must subtract committed − called, which it is told never to do. Expose `uncalled` on Fund and commitment. **Built:** `uncalled` filter/sort/sum on `list_funds` and `list_capital_commitments`, returned on every fund and commitment row |
| **NAV today and its movement since last quarter** | ⚠️ | `list_fund_navs` exists, but there is no "NAV bridge" (calls + gains − distributions − fees) |
| TVPI / DPI / RVPI / IRR | ✅ | `list_fund_ratios` (latest), explain tools are strong |
| **Fees charged to date, and expenses** | ⚠️ | Only via `list_account_entries` aggregate by `entry_type`, whose names are the firm's own ledger names; no "management fee" concept. **Partly built:** fees billed on capital calls (`capital_fee`, `other_fee`) are sums on `list_capital_remittances` (measure `fees_billed`) with the caveat that ledger fees and expenses are a different source. No single "total fees" tool: see §5 |
| **Carry accrued / waterfall position** | ❌ | Only `carry` on a distribution. No hurdle, catch-up or accrued-carry view |
| **Cash in the fund / liquidity** | ❌ | No bank or cash entity at all. The first question of every CFO morning |
| FX exposure of a USD feeder into an INR master | ⚠️ → ✅ **Built** (rates) | `tracking_currency` exists; `exchange_rates` are in no tool. **Built:** `list_exchange_rates` (latest per pair, or a history window; the firm's recorded rates, not market quotes). Exposure maths is still the model's, not the tool's |
| Feeder vs master double counting | ✅ | caveat + scopes |

### LP level

| Question | Today | Why |
|---|---|---|
| Investor A's commitments across funds | ⚠️ | Works by `folio_ids`; by name the model used `investor_name_cont "A"` and got every name with an A (S37). Resolve first, then `investor_id_eq` |
| Capital account (opening, calls, distributions, share of P&L, closing) | ⚠️ | `explain_commitment_balance` exists; no period statement |
| Who is overdue, how much, how late | ✅ | remittances + review (phase 1) |
| **KYC status of the investors in Fund 1** | ❌ on a fund page | `investor_kyc` has no fund link; the page scope refuses it (S36) |
| LPs above 10% of the fund (concentration) | ⚠️ | needs `percentage` on commitment; fine if the model sorts, but no "share of fund" field |

### Portfolio level

| Question | Today | Why |
|---|---|---|
| **Holdings of Fund 1 at cost and FMV, MOIC per company** | ❌ → ✅ **Built** | Positions table not exposed (see §1.1). **Built:** `list_portfolio_holdings` |
| Realized vs unrealized gain | ⚠️ → ✅ **Built** | `gain` on sells; unrealized only `returned_only` per row. Positions table has `unrealized_gain_cents` directly. **Built:** `gain` / `unrealized_gain` filter, sort and sum on `list_portfolio_holdings` |
| **Written-off / fully exited companies** | ❌ → ✅ **Built** | needs positions (remaining quantity 0, with or without sale proceeds). **Built:** scopes `written_off`, `exited`, `converted`, `held` on `list_portfolio_holdings` |
| Exposure by sector, instrument, stage | ⚠️ → ✅ **Built** | `sector` yes; instrument category/sub-category (equity, CCPS, CCD, debt) on `investment_instruments` not filterable. **Built:** `investment_instrument_{category,sub_category,sector,currency,name}` filter, sort and group_by on holdings. "Stage" has no field |
| Latest valuation and its source | ⚠️ → ✅ **Built** | `valuation.currency` is **unavailable**, so a per-share value has no currency. **Built:** the currency is the valued instrument's; filter `investment_instrument_currency` on `list_valuations`, and each row says `currency` |
| Portfolio income (dividends, interest) | ❌ → ✅ **Built** | `portfolio_cashflows` not exposed. **Built:** `list_portfolio_cashflows` (rows plus totals per currency and tag; only tag Actual counts as income) and `portfolio_income` on holdings |
| Conversions (CCD → equity) | ❌ → ✅ **Built** | `stock_conversions` not exposed; rows appear as unexplained buys. **Built:** `list_stock_conversions`, and the `converted` status on holdings |
| Scenarios / projected exits | ❌ | `portfolio_scenarios`, proforma rows only via scope |

### KPI level

| Question | Today | Why |
|---|---|---|
| Revenue of S Pvt Ltd by quarter | ⚠️ → ✅ **Built** | values without unit; period via `kpi_report_period`. **Built:** every row carries `unit`, `denomination`, `currency`, `display_value` |
| **Compare revenue across portcos** | ❌ → ✅ **Built** | no unit/denomination/currency, no standard KPI name (`standard_kpi_name` on mappings not exposed) — "Revenue" vs "Revenue from operations" are different names. **Built:** filter `investor_kpi_mapping_standard_kpi_name_eq` plus `investor_kpi_mapping_denomination_eq`; the caveat says compare within one standard name and one denomination |
| Red/amber/green against thresholds | ❌ → ✅ **Built** (read) | `rag_status` and thresholds not exposed. **Built:** `rag_status`, direction and red/green thresholds on each KPI row. Not filterable (JSON column): ask for rows and read the status |
| Who has not submitted this quarter | ⚠️ | `kpi_reports.status` / `submitted_at` not exposed; the portco agent has it |

### Operations

| Question | Today |
|---|---|
| Calls not approved / notices not sent | ✅ (review phase 1) |
| Deadlines, side letter obligations | ✅ |
| Approvals waiting on me | ✅ |
| Deleted documents | ⚠️ the S25 answer: files on KPI reports are documents too, but a CFO means fund/LP documents; `kind: documents` should exclude KPI-report attachments or say so |

---

## 3. Behaviour problems seen in the 130 turns (ranked)

| # | Problem | Turns | Cause | Fix |
|---|---|---|---|---|
| B1 | Last word of a spoken question lost | ~15 turns end mid-sentence; S38 "Open fund ID" / "11" | `release()` stops capture and sends `activityEnd` the instant the key is up; people let go while still saying the last word | keep capturing ~400 ms after release, then `activityEnd` |
| B2 | Money said in mixed or wrong units | S3, S5, S13, S15, S35 | raw numbers to the model; INR spoken as billions | send each amount with a spoken form in the fund's convention (crore/lakh for INR, million/billion for USD) and tell the model to read that, never the raw value |
| B3 | "Fund one" always ambiguous with "Showcase Fund I"; "S Private Limited" with "SS" | S9, S18, S23, S33, S36, S38 | resolver returns every fuzzy match | an exact or normalised match (Pvt Ltd = Private Limited, one = 1 = I only as a whole word) wins alone; ask only when two match equally |
| B4 | Claims an action without doing it | S38, S39 (open), S15 (restricted), S18 T10, S33 T9 | no tool to do it, or the model guessed | (done today) one tool set everywhere; rule "never say done unless the tool said so"; record screen tools in `jarvis_lookups` so this can be audited (today show_chart / build_deck leave no row, so a made-up "I've plotted it" is invisible) |
| B5 | Refusal and app text read out verbatim, glued to the previous sentence | S25, S32, S36, S40 | the model speaks a filler, then reads the tool's refusal; the transcript joins parts with no space | refusals phrased for the user, with what Jarvis can do instead; model told to rephrase; join transcript parts with a space |
| B6 | Fund page scope refuses companies / investors / KYCs of the fund | S35, S36, S40 | scope knows only ownership | scope *through*: on a fund, companies = those with investments in it, investors = those with commitments in it |
| B7 | Wrong arguments the ontology should have caught | S15, S16, S37 (`query: {fund_id: 11}`, no scope) | the model guesses Ransack keys | the validation error should say the right key (`fund_id_eq`) so the model retries once correctly |
| B8 | Table on screen ≠ what was said | S34 T1 (said 2 sold, table showed 34 rows) | model filtered in its head | instruction: filter in the lookup; the table must be the answer |

---

## 4. What I would build, in order

1. **B1 voice tail** — small, fixes a third of the voice frustration.
2. **B2 spoken money** — highest trust risk; one formatter used for every amount sent to the model.
3. **Positions tool** (`list_portfolio_holdings` on `aggregate_portfolio_investments`): per fund × company × instrument, cost of
   remaining, FMV, unrealized and realized gain, quantity held, MOIC, instrument category and currency. Makes the portfolio
   questions in §2 answerable and fixes "gone to zero".
4. **B3 resolver** and **B6 scope-through**.
5. **KPI units**: expose `display_value`, the mapping's `standard_kpi_name`, `denomination`, `data_type`, `rag_status`; compare
   only on the standard name and one denomination.
6. **Fund cash and fees**: uncalled on Fund/commitment; a fee and expense summary by kind over a period; valuation currency;
   portfolio cashflows; exchange rates.
7. **B4/B5/B7/B8** instruction and runner fixes, with screen tools recorded in `jarvis_lookups`.
8. Carry / waterfall and cash are bigger product questions (no cash entity exists), listed so they are not forgotten.

Each step gets Cucumber scenarios on the questions in §2 (the CFO question as the scenario title), so the list above becomes the
regression suite.

---

## 5. Built on 19 Dec 2026, and what is still a gap

### Built (MCP tools, all read-only, scoped to the user)

| Tool | What it answers | How it is computed |
|---|---|---|
| `list_portfolio_holdings` (new) | positions per fund × company × instrument: cost, FMV, realised and unrealised gain, income, MOIC; written off / exited / converted / held; exposure by sector and instrument | rows of `aggregate_portfolio_investments`; money is a plain number in major units next to the **fund's** currency; sums and group_by are split by fund currency |
| `list_portfolio_cashflows` (new) | dividend and interest income by fund, company, period and tag | rows plus SQL totals per currency and tag (not cut by the row limit) |
| `list_stock_conversions` (new) | what converted into what, quantities, ratio | rows of `stock_conversions` |
| `list_exchange_rates` (new) | the firm's recorded rate for a pair, its date and source; history in a window | latest per pair/source by default |
| `list_portfolio_kpis` (changed) | unit, denomination, currency, display value, standard name, RAG | from the KPI's investor KPI mapping; filter by mapping standard name / category / data type / denomination |
| `list_valuations` (changed) | currency of a per-share value | the valued instrument's currency; filterable |
| `list_funds`, `list_capital_commitments`, `get_fund_details`, `get_commitment_details` (changed) | `uncalled` | committed − called |

**Definitions** (`portfolio_assistant_data_manager.rb`, `HoldingQuery` and `holding_*`):

- *Written off*: quantity ≤ 0, something was bought, **no sale proceeds and nothing converted out**. *Exited*: quantity ≤ 0 and
  sale proceeds ≠ 0 (possibly below cost: read the gain). *Converted*: quantity ≤ 0, no proceeds, units transferred out (CCD →
  equity); the cost moved to the new instrument's own row. The three are mutually exclusive.
- *MOIC* = (FMV + sale proceeds) / (bought amount + transfer amount), transfer being stored negative. Income is not in it. Empty
  (not 0) when nothing was invested, which is the case for a fully converted-out row. The same expression is the `moic` ransacker on
  `AggregatePortfolioInvestment`, so filter, sort and the returned value agree.
- *Uncalled* = committed − called, in the fund's currency: ransacker `uncalled` on `Fund` and `CapitalCommitment` (filter, sort) and
  `FundAssistantDataManager::DERIVED_MONEY_FIELDS` (sum, group_by).
- KPI unit: `denomination` for a money KPI (crores, lakhs, millions, thousands), `%` for a percentage, `number` otherwise, empty when
  the KPI has no mapping (unknown, never assumed).

### Still a gap, and why

| Gap | Why |
|---|---|
| **Cash in the fund / liquidity** | There is no bank, cash or treasury entity in the data model. Needs a product decision before any tool |
| **Carry accrued, hurdle, catch-up, waterfall position** | Only `carry` on a distribution exists; no waterfall state is stored |
| **NAV bridge** (calls + gains − distributions − fees) | Needs a fund-level period statement; the pieces exist, the bridge does not |
| **One "fees and expenses charged" figure** | Fees billed on calls (`capital_fee`, `other_fee` on remittances) and ledger fees/expenses (`account_entries`, firm-named entry types) are different sources with no shared "management fee" concept; the tools state which source an answer comes from |
| **FX exposure of the USD feeder** | `list_exchange_rates` gives the rates and holdings carry instrument-currency values; the exposure arithmetic (net assets by currency) is still the model's |
| **KYC status of a fund's investors** | `investor_kyc` has no fund link; belongs to the page-scope work (§4 item 4) |
| **Historical positions** | Holdings are as of their last recomputation; snapshots are excluded |
| **Money in aggregates of the older tools is in cents** | `perform_aggregation` sums `_cents` columns and returns them unconverted (fund, commitment, call, distribution, ledger sums); the new holdings and cashflow tools return major units. Worth fixing centrally and telling the model, because it is the likely source of the "wrong crore" answers of §1.2 |
| **Sums on commitments and remittances are `currency_unresolved`** | Deliberately left unresolved by an earlier product decision (folio vs fund currency); the new `uncalled` total is therefore exact on `list_funds` (split by currency) and indicative on `list_capital_commitments` |
