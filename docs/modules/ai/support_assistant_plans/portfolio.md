# Support Assistant plan: Portfolio

Area 3 of [README.md](README.md). Recipe: [support_assistant_new_area_playbook.md](../support_assistant_new_area_playbook.md).
Finished examples followed: allocation runs (§18) and capital calls (§20) of [support_assistant.md](../support_assistant.md).

Status: **plan, for approval**. No code is written. Every class, method, column and line named below was read in the
tree on 2026-12-15 (branch `support-assistant-conversations`); figures about real data come from read-only runner
scripts against the dev DB (counts only, no names).

---

## 1. Summary and key concepts

### Summary

- Five read-only lookups let a GP user ask why a holding is worth what it is, which price and FX rate produced it,
  why a new valuation did not move it, how buys, sales and conversions add up to the shares held, how a sale's
  realised gain was worked out, and why a company's KPI report is missing or late.
- Every answer comes from the code that already decides it: `PriceResolver` (the price), `FxRateResolver` (the rate),
  the stored FMV columns written by `PortfolioComputations`, `PortfolioAttribution` rows (the lots a sale used), and
  `PortfolioCompanyAgent`'s own checks (KPI, documents, valuation), run as a dry run the way the Portfolio Company
  Dashboard already runs `compute_check_period`.
- Cap tables and company documents need no new lookup: the guide routes to `get_cap_table`,
  `get_investments_in_cap_table` and `list_documents`, which exist.
- **Biggest gap:** the working behind a stored FMV is only partly stored. The FX rate and the date the FMV was
  computed for are not stored at all, and `portfolio_investments.valuation_id` is not reliably the valuation that was
  used (dev data: 19 of 464 held purchases point elsewhere). Nothing recomputes a holding when a future-dated valuation's
  date arrives. Proposed as separate changes (§4); the lookups say "implied" and "out of date" honestly until then.
- 56 worked examples (13 H, 35 E, 8 X), 12 execution tasks for Sonnet agents.

### Key concepts

| Term | Meaning here | Where it lives |
|---|---|---|
| **Portfolio company** | A company the funds invested in. Stored as an `Investor` with category "Portfolio Company" | `investors`; page `/investors/:id` |
| **Instrument** | What was bought in the company (Series A CCPS, Equity Shares…), with its own currency | `investment_instruments.currency` |
| **Investment** (transaction) | One buy (quantity > 0), sell (quantity < 0) or the buy a conversion creates | `PortfolioInvestment`, `/portfolio_investments/:id` |
| **Holding** | One fund's position in one instrument of one company: the roll-up of its investments | `AggregatePortfolioInvestment`, `/aggregate_portfolio_investments/:id` |
| **Valuation** | A per-share price of one instrument on a date, with a **source**: `manual` (typed/uploaded), `market` (price feed), `cost` (written by a purchase) | `Valuation` (`valuations.source`, `per_share_value_cents`) |
| **Accepted price** | The price a fund uses on a date: latest valuation on or before it among the fund's accepted sources; same date → Manual > Market > Cost | `PriceResolver.lookup` + `SourcePolicy.for(fund)` |
| **FMV** (fair market value) | Shares still held × accepted price, converted to the **fund's** currency | `portfolio_investments.fmv_cents`, rolled up to the holding |
| **Cost of remaining** | What the fund paid for the shares it still holds (fund currency, at the purchase-date rate) | `cost_of_remaining_cents` |
| **Unrealised gain** | FMV − cost of remaining; split into **price effect** and **FX effect** | `unrealized_gain_cents`, `unrealized_price_effect_cents` |
| **Realised gain** | On a sale: proceeds − cost of the shares sold (FIFO or weighted average lots) | sell's `gain_cents`; per lot in `portfolio_attributions` |
| **Lot / attribution** | The part of one purchase a sale consumed | `PortfolioAttribution` (`sold_pi_id`, `bought_pi_id`) |
| **Conversion** | Shares of one instrument turned into another (CCPS → equity): the source buy is reduced (`transfer_quantity`), a new buy is created | `StockConversion`, `StockConverter` |
| **Stored vs now** | The stored FMV was computed on the day the holding was last saved; "now" is what today's accepted price and rate give | Gap G1/G3 |
| **KPI report** | One period's reported metrics for a company; a portco request moves Shell created → Link sent → Draft saved → Submitted → Reviewed | `KpiReport.status`, `/kpi_reports/:id` |
| **Due window** | The days after a period end when the agent expects the report (T+start … T+end, default 15–60) | `PortfolioCompanyAgent#compute_check_period` |
| **Agent result** | What the Portfolio Company Agent last stored for a company (KPI / documents / valuation issues) and the dashboard shows | `SupportAgentReport.json_fields` (`latest: true`) |
| **Review namespace** | `PortfolioReview::`, the plain-Ruby services behind the lookups | `app/packs/funds/portfolios/services/portfolio_review/` (new) |
| **H / E / X** | Worked examples: happy, edge, not allowed. Code comments and Cucumber scenarios name their IDs | §7 |

---

## 2. The user's journey

Meera (GP, Golden Angels) follows one company from investment to exit. Her questions, in her words:

| Stage | Meera asks |
|---|---|
| Value now | "Why is Acme valued at ₹2.63 crore in Fund I?" · "How is the FMV of the Series B worked out?" · "What's our unrealised gain on Acme?" |
| Which price, which rate | "Which valuation are we using for the CCPS?" · "What exchange rate did the dollar shares use?" · "How much of the gain is just the rupee falling?" |
| Valuation didn't move it | "I uploaded ₹2,000 for 31 Dec, why is FMV still at ₹1,800?" · "The NSE price is $65, why do we show $60?" |
| Past date | "What was the CCPS holding worth on 30 June?" |
| Shares held | "Why do we hold 5,000 CCPS? We bought 15,000." · "Where did the 4,000 equity shares come from?" |
| Exit | "How was the gain on the March sale worked out?" · "Which purchase did the sale come out of?" |
| KPIs | "Has Acme sent its Q3 KPIs?" · "Why is Acme red on the portfolio dashboard?" · "Is Acme late?" |
| Cap table, documents | "Where does Acme's cap table come from?" · "Why does the cap table say 12% when we hold 9,000 shares?" · "Show me Acme's board deck." |
| Not allowed | "Update Acme's valuation to ₹2,000." · "Recompute the FMV." · "Send Acme a reminder." · "Why can't I see the portfolio tab?" |

---

## 3. Proposed lookups

Five lookups, one per question type. All in one ontology file, `portfolio_review.yml`; all read-only; all
`accessible_by?(user) = !user.curr_role_investor?`; another firm's record reads "… not found or no access".

### Shared pieces (no lookup of their own)

| Piece | Does | Reuses |
|---|---|---|
| `PortfolioReview::Formatting` | `money(cents, currency)` (sign before symbol), `quantity`, `date` (`I18n.l`), links (`/investors/:id`, `/aggregate_portfolio_investments/:id`, `/portfolio_investments/:id`, `/valuations/:id`, `/stock_conversions/:id`, `/kpi_reports/:id`), `MAX_NAMES = 5`, `MAX_LINES = 20` | Shape of `CallReview::Formatting` (`app/packs/funds/capital_calls/services/call_review/formatting.rb`) |
| `PortfolioReview::HoldingFinder` | Company by id or part of its name (`Pundit.policy_scope(user, Investor).portfolio_companies`, `LIKE` with `sanitize_sql_like`); fund by id or name (`Pundit.policy_scope(user, Fund)`); holding by id or company + fund + instrument name (`Pundit.policy_scope(user, AggregatePortfolioInvestment)` + `show?`); sale by id or holding + date; valuation by id (`McpRecordLookup.find(user, "Valuation", id)`). Several → `candidates`; none → `closest_names` | `CallReview::InvestorFinder#pick/#closest` pattern; `McpRecordLookup` (`app/packs/ai/mcp_server/services/mcp_record_lookup.rb`) |
| `PortfolioReview::ReadOnly.around { }` | Runs the block in a transaction that is always rolled back (`raise ActiveRecord::Rollback`), inside `PriceResolver.with_cache` + `FxRateResolver.with_cache` | Needed because `FxRateResolver#store_derived` **creates or updates** a derived `ExchangeRate` row when a fund accepts derived rates (`app/packs/core/entities/services/fx_rate_resolver.rb:133-152`, `create!` at 147) |

### L1. `explain_holding_value`

- **Answers:** "Why is X valued at …?", "how is FMV / unrealised gain worked out?", "which valuation / which rate was
  used?", "what was it worth on 30 June?", "what is Acme worth to the fund?" (all holdings of a company).
- **Params:** `portfolio_company_id` or `portfolio_company_name`; optional `fund_id`/`fund_name`, `instrument_name`,
  `aggregate_portfolio_investment_id`, `as_of` (YYYY-MM-DD, default today).
- **Existing code that decides the answer (called, never copied):**

| Fact | Decided by |
|---|---|
| FMV = shares held × accepted price, in fund currency | `PortfolioComputations#compute_buy_metrics` (`app/packs/funds/portfolios/models/concerns/portfolio_computations.rb:101-123`), `#compute_fmv_cents_on` (195-201) |
| The accepted price on a date | `#latest_valuation_on` → `PriceResolver.lookup(..., policy: SourcePolicy.for(fund))` (213-215; `app/packs/core/valuations/services/price_resolver.rb:49-61`, rank SQL at 17; `app/packs/core/entities/services/source_policy.rb:84-95`) |
| FMV's FX: converted **on the FMV date**, not the valuation date | `Valuation#per_share_value_in(fund.currency, date, fund:)` (`app/packs/core/valuations/models/valuation.rb:168-170`) → `WithExchangeRate#convert_currency` (`app/packs/funds/funds/models/concerns/with_exchange_rate.rb:11-29`) |
| Cost's FX: converted **on the investment date**; that rate is stored | `PortfolioInvestment#compute_amount_cents` (`app/packs/funds/portfolios/models/portfolio_investment.rb:277-301`, `exchange_rate` set at 296) |
| Price effect vs FX effect | `#price_effect_cents`, `#unrealized_fx_effect_cents` (`portfolio_computations.rb:119-132, 161-165`) |
| Shares held | `#set_buy_quantities` (168-183): quantity + sold (negative) − transferred |
| Past date | `AggregatePortfolioInvestment#as_of(date)` (`app/packs/funds/portfolios/models/aggregate_portfolio_investment.rb:121-176`), as the "Portfolio as of" report uses it (`PortfolioInvestmentsAsOf`) |
| A missing rate's words | `FxRateResolver::MissingRate` (`fx_rate_resolver.rb:25-35`), raised as `RecordInvalid` by `convert_currency` (with_exchange_rate.rb:24-26) |

- **Stored data read:** holding's `fmv_cents`, `quantity`, `cost_of_remaining_cents`, `unrealized_gain_cents`,
  `instrument_currency_fmv_cents`, `unrealized_price_effect_cents`, `gain_cents`; each buy's `net_quantity`,
  `fmv_cents`, `instrument_currency_fmv_cents`, `valuation_id`, `exchange_rate_id`, `amount_cents`, `base_amount_cents`.
  `investment_instruments.currency`, `funds.currency`.
- **Modes:** `stored` (today: explain the stored figures, then compare with now), `as_of` (past date: the engine's
  own `as_of`, inside `ReadOnly`), `company` (several holdings: one line each, totals per fund currency, never added
  across currencies).
- **How "which price was used" is found without trusting `valuation_id`** (G2): implied price =
  `instrument_currency_fmv_cents / net_quantity`; the valuation of that instrument and owner with that
  `per_share_value_cents`, latest on or before today, is named. No match → `price_used: "not_identified"`.
- **Implied rate** = `fmv_cents / instrument_currency_fmv_cents` (exact, both stored). Compared with
  `FxRateResolver.lookup(as_of: today)` inside `ReadOnly`: equal → the rate row is named; else `rate_check: "older_rate"`.
- **Result (H3):**

```json
{
  "mode": "stored",
  "company": { "name": "Acme Robotics", "view_link": "/investors/501" },
  "fund": { "name": "Golden Angels Fund I", "currency": "INR" },
  "holding": { "instrument": "Series B Preferred", "instrument_currency": "USD", "view_link": "/aggregate_portfolio_investments/77" },
  "working": [
    { "label": "Shares held", "value": "2,000" },
    { "label": "Price used: Manual, 30/09/2026", "value": "$60.00", "view_link": "/valuations/9003" },
    { "label": "Rate used: 1 USD = ₹84.50 (Manual, 30/11/2026)", "value": "84.50" },
    { "label": "Fair value", "value": "₹1,01,40,000.00" },
    { "label": "Cost of shares held (1 USD = ₹83.00 on 01/08/2026)", "value": "₹83,00,000.00" },
    { "label": "Unrealised gain", "value": "₹18,40,000.00" },
    { "label": "of which price", "value": "₹16,90,000.00" },
    { "label": "of which exchange rate", "value": "₹1,50,000.00" }
  ],
  "rate_check": "matches_today",
  "stored_vs_now": null,
  "not_used": [ { "date": "30/11/2026", "source": "Market · NSE", "value": "$65.00", "reason": "source_not_accepted" } ],
  "later_valuations": [],
  "findings": [],
  "what_to_do": null
}
```

- **Query budget:** stored ≤ 20; as_of ≤ 40 (dev: `as_of` on a 2-investment cross-currency holding = 19 queries);
  company mode ≤ 45 for up to 10 holdings (+ `more`). Does not grow with the number of investments (grouped reads).
- **Access:** `!curr_role_investor?`; area `funds`; company/holding outside the user's scope → "Portfolio company 4711
  not found or no access".

### L2. `why_valuation_not_used`

- **Answers:** "I entered ₹2,000 for 31 Dec, why is FMV unchanged?", "why do we show $60 when NSE says $65?",
  "is this valuation being used?"
- **Params:** `valuation_id`, or `portfolio_company_name` + `instrument_name` + `valuation_date`.
- **Decided by:** `PriceResolver.lookup(as_of: today, policy: SourcePolicy.for(fund))` for every fund holding the
  instrument. The lookup only **labels the difference** between this valuation and the resolver's answer, in the
  resolver's documented order (price_resolver.rb:1-4); it never picks a price itself.
- **First reason only, in this order:** `synthetic` (hidden by `Valuation` default scope, valuation.rb:78) →
  `no_holding` (no fund holds the instrument, or nothing is left) → `dated_later` (valuation_date > today) →
  `source_not_accepted` (source ∉ `SourcePolicy#price_sources`; Market needs the fund's **Prices: Market** feature,
  `app/packs/funds/funds/views/funds/_features.html.erb:85`) → `superseded` (resolver's valuation is later) →
  `outranked` (same date, higher source) → `not_recomputed_yet` (accepted, but the stored FMV implies another price) →
  `used`.
- **Stored data read:** the valuation; holdings of the instrument (`aggregate_portfolio_investments` by
  `investment_instrument_id`); buys' `instrument_currency_fmv_cents`, `net_quantity`.
- **Result (E14):**

```json
{
  "valuation": { "date": "31/12/2026", "source": "Manual", "per_share": "₹2,000.00", "instrument": "Series A CCPS",
                 "company": "Acme Robotics", "view_link": "/valuations/9010" },
  "funds": [ {
    "fund": "Golden Angels Fund I", "reason": "dated_later",
    "message": "Dated after today (15/12/2026). It becomes this fund's price on 31/12/2026.",
    "price_in_use": { "date": "30/09/2026", "source": "Manual", "per_share": "₹1,800.00", "view_link": "/valuations/9002" },
    "note": "Nothing recomputes the holding on that day by itself. After 31/12/2026, Edit and Save on one of the holding's investments brings its fair value up to date.",
    "holding_link": "/aggregate_portfolio_investments/75"
  } ],
  "more_funds": 0
}
```

- **Query budget:** ≤ 25 (≤ 5 funds named + `more_funds`; `PriceResolver` costs 3 queries per fund in dev).
- **Access:** as L1; the valuation through `McpRecordLookup.find(user, "Valuation", id)` (type already allow-listed).

### L3. `trace_holding_quantity`

- **Answers:** "Why do we hold 5,000 when we bought 15,000?", "where did the equity shares come from?", "which
  sale/conversion reduced it?"
- **Params:** `aggregate_portfolio_investment_id`, or company + fund + instrument names.
- **Decided by:** each buy's stored `sold_quantity`, `transfer_quantity`, `net_quantity`, written by
  `#set_buy_quantities` (portfolio_computations.rb:168-183); roll-up by `counter_culture`
  (`app/packs/funds/portfolios/models/concerns/portfolio_investment_counters.rb:6-79`); the live cross-check uses
  `PortfolioInvestment.with_buy_quantities` (portfolio_computations.rb:38-49) and then `set_buy_quantities(today)` on
  in-memory copies inside `ReadOnly`. Conversions: `StockConverter#adjust_from_portfolio_investment` and
  `#create_to_portfolio_investment` (`app/packs/funds/portfolios/services/stock_converter.rb:33-64`: the new buy keeps
  the source buy's `investment_date` and its cost per share × quantity). Lot matching: `AttributionService`
  (`app/packs/funds/portfolios/services/attribution_service.rb:6-104`, FIFO or WTD_AVG by `funds.portfolio_cost_type`).
- **Stored data read:** `portfolio_investments` of the holding (no `json_fields`/`notes`), `portfolio_attributions`
  grouped by `bought_pi_id`, `stock_conversions` by `from_portfolio_investment_id` and `to_portfolio_investment_id`,
  the holding's `quantity`, `bought_quantity`, `sold_quantity`, `transfer_quantity`. Proforma rows are left out by
  the default scope (portfolio_investment.rb:131) and counted.
- **Result (H7):**

```json
{
  "holding": { "company": "Acme Robotics", "fund": "Golden Angels Fund I", "instrument": "Series A CCPS", "view_link": "/aggregate_portfolio_investments/75" },
  "cost_method": "FIFO",
  "held": "5,000",
  "lines": [
    { "date": "15/01/2025", "kind": "buy", "quantity": "10,000", "sold_from_it": "-6,000", "converted_from_it": "-4,000", "still_held": "0", "view_link": "/portfolio_investments/1" },
    { "date": "10/07/2025", "kind": "buy", "quantity": "5,000", "sold_from_it": "0", "converted_from_it": "0", "still_held": "5,000", "view_link": "/portfolio_investments/2" },
    { "date": "20/03/2026", "kind": "sell", "quantity": "-6,000", "matched_to": "the 15/01/2025 purchase (6,000)", "view_link": "/portfolio_investments/3" },
    { "date": "01/06/2026", "kind": "converted_out", "quantity": "-4,000", "into": "4,000 Equity Shares", "view_link": "/stock_conversions/4" }
  ],
  "more": 0,
  "adds_up": true,
  "findings": [],
  "proforma_left_out": 0
}
```

- **Query budget:** ≤ 15, lines capped at 20 (+ `more`), totals from SQL.
- **Access:** as L1.

### L4. `explain_sale_gain`

- **Answers:** "How was the gain on the March sale worked out?", "which purchase did it come out of?", "how much of the
  gain was currency?"
- **Params:** `portfolio_investment_id` (the sale), or company + fund + instrument + `sale_date`.
- **Decided by:** `PortfolioAttribution#compute_amounts` (`app/packs/funds/portfolios/models/portfolio_attribution.rb:29-38`:
  cost = lot quantity × the buy's price per share, gain = (sale price − buy price) × quantity); sale's
  `#compute_sell_metrics` (portfolio_computations.rb:135-157: gain = proceeds + cost of sold; realised price effect from
  the lots' local cost); lot choice by `AttributionService` (FIFO 25-62, WTD_AVG 64-104).
- **Stored data read:** the sale's `amount_cents`, `cost_of_sold_cents`, `gain_cents`, `realized_price_effect_cents`,
  `capital_distribution_id`; its `portfolio_attributions` (`quantity`, `cost_of_sold_cents`, `gain_cents`,
  `sale_amount_cents`) with each `bought_pi`'s date and price.
- **Result (H9):**

```json
{
  "sale": { "date": "20/03/2026", "quantity": "6,000", "price_per_share": "₹1,500.00", "proceeds": "₹90,00,000.00",
            "instrument": "Series A CCPS", "fund": "Golden Angels Fund I", "view_link": "/portfolio_investments/3" },
  "cost_method": "FIFO",
  "mode": "matched",
  "lots": [ { "bought_on": "15/01/2025", "quantity": "6,000", "cost_per_share": "₹1,000.00", "cost": "₹60,00,000.00",
              "gain": "₹30,00,000.00", "view_link": "/portfolio_investments/1" } ],
  "more_lots": 0,
  "working": [
    { "label": "Proceeds", "amount": "₹90,00,000.00" },
    { "label": "Cost of shares sold (FIFO)", "amount": "-₹60,00,000.00" },
    { "label": "Realised gain", "amount": "₹30,00,000.00" }
  ],
  "gain_split": null,
  "distribution": null,
  "findings": []
}
```

- **Query budget:** ≤ 12 (dev: a sale's lots with their buys = 2 queries; max 5 lots per sale in dev).
- **Access:** as L1; the sale via `McpRecordLookup.find(user, "PortfolioInvestment", id)`.

### L5. `check_kpi_reporting`

- **Answers:** "Has Acme sent its Q3 KPIs?", "is Acme late?", "why is Acme red on the portfolio dashboard?"
- **Params:** `portfolio_company_id` or name; optional `period_end` (YYYY-MM-DD; default = the last completed period).
- **Decided by (dry run, as the dashboard does):** `PortfolioCompanyDashboardController#show` already builds
  `PortfolioCompanyAgent.new`, sets `@support_agent` and calls `send(:compute_check_period)`
  (`app/packs/ai/portfolio_company_dashboard/controllers/portfolio_company_dashboard_controller.rb:29-31`). The lookup
  does the same and also calls `check_kpi_submission` (`app/packs/ai/support_agents/services/portfolio_company_agent.rb:407-464`),
  `check_document_presence` (571-586) and `check_valuations` (604-640) with a ctx of empty issues and **no
  `support_agent_report`**, so no step is marked, nothing is saved and no reminder is sent (`send_kpi_reminder` and
  `generate_progress_reports` are never called). The period's KPI report journey, when there is one, by
  `WorkflowEvaluator.call(instance:, persist: false)` inside `JourneyReadCache.around`; without one, the seeded
  `KpiReportJourneySetup::FULL_STEPS` (`app/packs/startups/kpis/services/kpi_report_journey_setup.rb:29-41`) run
  check by check through `WorkflowChecks::Registry`, as `CallReview::Diagnosis#seeded_steps` does.
- **Stored data read:** the agent (`SupportAgent` `agent_type: "PortfolioCompanyAgent"`, the firm's, as
  `set_support_agent` at 229-234); its latest `SupportAgentReport` for the company (`json_fields` `kpi_issues`,
  `document_issues`, `valuation_issues`, `final_status`, `completed_at`; written by
  `SupportAgentService#generate_progress_reports`, `support_agent_service.rb:171-199`); the period's `KpiReport`
  (`status`, `link_sent_at`, `submitted_at`, `import_status`); count of `kpis.status = 'unapproved'` for the company.
- **Result (H11):**

```json
{
  "company": { "name": "Acme Robotics", "view_link": "/investors/501" },
  "agent": "on",
  "period": { "label": "Q3 2026", "from": "01/07/2026", "to": "30/09/2026", "due_window": "15/10/2026 – 29/11/2026", "window": "closed" },
  "kpis": { "state": "missing", "message": "Q3 2026 KPIs requested, not yet submitted" },
  "documents": { "state": "not_checked", "message": "No KPI report to check against" },
  "valuation": { "state": "ok", "message": "Q3 2026 valuation reported on 30/09/2026", "source": "Manual" },
  "report": { "as_of": "30/09/2026", "status": "Link sent", "link_sent_on": "05/10/2026", "submitted_on": null, "view_link": "/kpi_reports/880" },
  "journey": { "current_step": "Submit KPIs", "message": "Waiting for Acme Robotics to submit", "action": null },
  "staged_kpis": 0,
  "dashboard": { "checked_on": "20/11/2026", "status": "blocked", "same_as_now": true, "view_link": "/portfolio_company_dashboard" },
  "what_to_do": { "label": "Send Reminder", "where": "the company's KPI grid, Actions menu", "view_link": "/kpi_reports?portfolio_company_id=501&grid_view=true" }
}
```

- **Query budget:** ≤ 30 (agent checks ~8, journey dry run with `JourneyReadCache` ~10, stored report 1, counts 2).
- **Access:** `!curr_role_investor?`; this tool overrides the area to `kpis` (`McpOntology` per-tool `area:`,
  `mcp_ontology.rb:391`), as `KpiReportPolicy#index?` needs `user.enable_kpis`. Company outside scope → not found.

### Not new lookups: routed by the guide

| Question | Route | Why no new lookup |
|---|---|---|
| Cap table, "who owns what", "our % on the cap table" | `get_cap_table`, `get_investments_in_cap_table` (exist) | The cap table is built by `GenerateCapTable` (`app/packs/startups/investments/services/generate_cap_table.rb:17-23, 73-120`) from the company's own `Investment` lines and approved `ShareholderPosition`s. It is **not** built from the fund's investments; the guide says so and pairs it with L1 for the fund's shares (gap G7) |
| Company documents | `list_documents`, `get_document` (exist) | Already in the `portfolio` topic |
| KPI values / trends | `list_portfolio_kpis` (exists) | Values, not why |
| Valuation history | `list_valuations` (exists) | History, not why |

---

## 4. Gaps (each a separate change; none folded into this plan)

**Status 15/12/2026 (support_assistant_engine_fixes.md):** G1, G2 and G3 are DONE (PF-G1, PF-G2, PF-G3, batch B4): each buy keeps the rate and date behind its fair value, `valuation_id` names the price used, and a daily job plus a Recompute fair value action recompute when a price or rate becomes due. New and recomputed holdings are answered from the stored working; a holding not yet recomputed still falls back to the implied price and says so. G4 to G10 stay open.

| # | Gap | Evidence | Effect on answers now | Proposed separate change |
|---|---|---|---|---|
| G1 DONE (PF-G1) | **FMV working not stored**: the FX rate used for FMV and the date the FMV was computed for | `compute_buy_metrics` writes `fmv_cents`, `instrument_currency_fmv_cents` only (portfolio_computations.rb:111-117); `exchange_rate_id` is the **purchase-date** cost rate (portfolio_investment.rb:296) | Rate shown as "implied", named only if it equals today's accepted rate; "computed on" cannot be given | Store `fmv_exchange_rate_id` and `fmv_as_of` on `portfolio_investments` in `compute_buy_metrics` (ask first: model change) |
| G2 DONE (PF-G2) | **`valuation_id` is not reliably the valuation used** | `set_valuation` falls back to the latest row by date, any source and any date (`portfolio_investment_action.rb:7`), and runs **before** `create_valuation` in `PortfolioInvestmentCreate` (steps at `portfolio_investment_create.rb:1-17`); `create_valuation` only sets it when blank (106). Dev: 19 of 464 held buys point at a valuation other than today's accepted one; one points at a valuation dated 3½ months after its recompute | Lookups never trust it; they match the implied price (E5) | Set `valuation` from `latest_valuation_on(date)` inside `compute_buy_metrics` |
| G3 DONE (PF-G3) | **Nothing recomputes when a price or rate becomes due** | Recompute triggers: a valuation save that is `latest?` for its source (valuation.rb:106-114), valuation destroy (`valuations_controller.rb:142-146`), a new non-imported rate (`exchange_rate.rb:21-31`: returns at 28 for uploads), sales/conversions, Edit→Save. No scheduled recompute. Dev: 35 valuations dated after today; 4 held buys whose stored FMV differs from today's price × shares | `stored_vs_now` and `not_recomputed_yet` say so and name Edit → Save | A daily job recomputing holdings whose accepted price or rate changed since the last run, or a "Recompute fair value" button |
| G4 | How a valuation's per-share value was derived is not modelled | `Valuation` stores `per_share_value_cents`, optional value-bridge custom fields (`Valuation.add_value_bridge_custom_fields`, valuation.rb:173-192) and a `report` attachment | L1/L2 show the source and provider, and the attached report link if any; never a method | None in code; a product decision |
| G5 | `get_portfolio_company_snapshot` labels fund-currency FMV with the **instrument** currency | `fmv_cents` is fund currency (portfolio_investment.rb:97-101) but grouped by `investment_instruments.currency` (`portfolio_assistant_data_manager.rb:605-609`) | Wrong currency label on a cross-currency holding (48 such investments in dev) | Group by `funds.currency` |
| G6 | `portfolio_investment.yml` caveat says money is in the instrument's currency | `ontology/portfolio_investment.yml:217` vs portfolio_investment.rb:97-101 and the data manager's `.format` calls | The model may mislabel `list_portfolio_investments` amounts | Ontology text fix |
| G7 | Cap table lines have no link to the fund's holdings | `investments` has `investor_name` text, no `fund_id`/`aggregate_portfolio_investment_id` | "Our % on the cap table" cannot be reconciled to shares held | Optional link column; product decision |
| G8 | A holding's stored totals can drift from its investments, with no record why | Dev: 3 holdings whose `quantity` ≠ sum of buys' `net_quantity` | L3 reports it (`adds_up: false`) and offers escalation | A support rake task to re-roll counters (dry-run first) |
| G9 | The agent's period and verdicts are stored only as message text; its period method is private | `compute_check_period` reached via `send` by the dashboard; `json_fields` keep messages (dev: `"Q2 2026 valuation missing (expected valuation_date between 2026-04-01 and 2026-06-30)"`, ISO dates) | L5 re-runs the checks (dry run) and gives its own localised dates | Public `PortfolioCompanyAgent.dry_check(support_agent, company, check_as_on_date:)`; store period fields |
| G10 | The agent's valuation check counts any valuation, including a purchase's Cost price | `check_valuations` reads `portfolio_company.valuations` in the period (portfolio_company_agent.rb:614-617) | L5 adds the source; guide says "✓ only from a purchase price" (E36) | Product decision |

---

## 5. Guide, topic, prompt, ontology

### Guide outline: `app/packs/ai/customer_support_agent/skills/portfolio.md`

1. **Use this guide for** the §2 questions, in the user's words.
2. **How a holding's value is made**: table "Purchase → Cost price recorded → Valuations (Manual / Market / Cost) →
   accepted price → FMV in fund currency → unrealised gain (price + FX)"; "Sale → lots (FIFO or weighted average) →
   realised gain"; "Conversion → shares move to the new instrument at their old cost and date".
3. **Step 1, pick the lookup**:

| The user says | Lookup |
|---|---|
| "Why is X valued at…", "how is FMV / unrealised gain worked out", "which valuation / rate", "worth on <date>" | `explain_holding_value` |
| "I entered a valuation, why didn't FMV change", "why not the market price" | `why_valuation_not_used` |
| "Why do we hold N", "where did these shares come from", conversions | `trace_holding_quantity` |
| "Gain on the sale", "which purchase was sold" | `explain_sale_gain` |
| "Has X sent KPIs", "is X late", "why red on the portfolio dashboard" | `check_kpi_reporting` |
| Cap table, shareholding % | `get_cap_table` / `get_investments_in_cap_table`; say the cap table is the company's own record, then `explain_holding_value` for the fund's shares |
| Company documents | `list_documents`, `get_document`; a document not generated → load_skill document_not_generated |
| KPI values, valuation history | `list_portfolio_kpis`, `list_valuations` |
| A distribution paid from a sale | `explain_sale_gain` gives the distribution link; then the distributions lookups |

4. **Step 2, read the result in order**: `mode` → `working` lines (copy them as a table) → `stored_vs_now` /
   `rate_check` → `findings` (problem → check → note) → `not_used` / `later_valuations`.
5. **How to answer**: Summary sentence naming fund, company, instrument; the working as a table; at most two actions,
   each with the **button** and the record link (New Valuation on the company page; Edit then Save on an investment;
   Send upload request / Send Reminder for KPIs; Run Validation on the Portfolio Company Dashboard). Never add,
   convert or estimate; never total across currencies; "implied" stays "implied". You cannot create valuations,
   recompute, convert, sell or send reminders: say so and name the button. An access question gets the access reply.

### Topic changes: `app/packs/ai/support_assistant/config/lookup_topics.yml`, topic `portfolio`

- `about:` add "why a holding is valued at X, which price and exchange rate, why a valuation did not change it,
  shares held after sales and conversions, realised gain on a sale, KPI reports missing or late".
- `lookups:` the five new ones **first**: `explain_holding_value, why_valuation_not_used, trace_holding_quantity,
  explain_sale_gain, check_kpi_reporting`, then the existing ten.
- `record_types:` add `AggregatePortfolioInvestment, InvestmentInstrument, StockConversion, KpiReport`.
- `paths:` add `aggregate_portfolio_investments, investment_instruments, stock_conversions, portfolio_company_dashboard`.
- `guides: [portfolio]`.

### Prompt changes: `app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb`

- `SKILL_DESCRIPTION` (75-90), one line: "portfolio — why a holding or portfolio company is valued at an amount, which
  valuation and exchange rate were used, why a new valuation did not change it, shares held after sales and
  conversions, the gain on a sale, and whether a company's KPI report is missing or late."
- Routing list (after the capital call rule): "**A portfolio holding or company** (why it is valued at an amount, which
  price or rate, a valuation that did not change it, shares held, the gain on a sale, KPIs missing or late): your first
  call is load_skill with portfolio. Follow it. Do not multiply shares by prices or convert currencies yourself."

### Ontology: `app/packs/ai/mcp_server/ontology/portfolio_review.yml`

- `entity: portfolio_review`, `label: Portfolio Review`, `model: AggregatePortfolioInvestment`, `area: funds`,
  description ending "All arithmetic is done for you: copy amounts, quantities and reasons as returned."
- Five `kind: detail` tools (not queryable, so `mcp_ontology.feature` need not run), each `summary` starting "Use it
  when the user asks …", params as in §3, `returns:` naming every key and enum value
  (`mode`: stored / as_of / company; `rate_check`: matches_today / older_rate / same_currency / not_stored;
  L2 `reason`: synthetic, no_holding, dated_later, source_not_accepted, superseded, outranked, not_recomputed_yet, used;
  L4 `mode`: matched / not_matched; L5 `state`: ok / missing / requested / not_checked, `window`: not_open / open / closed;
  `agent`: on / off / none).
- `check_kpi_reporting` carries `area: kpis`.
- Registry: add `ExplainHoldingValueTool WhyValuationNotUsedTool TraceHoldingQuantityTool ExplainSaleGainTool
  CheckKpiReportingTool` to `McpToolRegistry::TOOL_CLASS_NAMES`.

---

## 6. How the lookups fit a holding's life, and one running example

```mermaid
flowchart LR
  subgraph Buy["Investing"]
    B["Buy<br/>PortfolioInvestmentCreate"] --> C["Cost price stored<br/>(valuation source: cost)"]
  end
  subgraph Value["Valuing"]
    V["Valuations<br/>Manual · Market · Cost"] --> P["PriceResolver<br/>+ fund's SourcePolicy"]
    R["Exchange rates"] --> F["FxRateResolver"]
    P & F --> M["FMV · unrealised gain<br/>(stored on save)"]
  end
  subgraph Change["Changing"]
    S["Sale → lots<br/>AttributionService"]
    X["Conversion<br/>StockConverter"]
  end
  subgraph Report["Reporting"]
    K["KPI report request<br/>+ Portfolio Company Agent"]
  end
  B --> V
  S & X --> M
  L1["explain_holding_value"] -.-> M
  L2["why_valuation_not_used"] -.-> P
  L3["trace_holding_quantity"] -.-> S & X
  L4["explain_sale_gain"] -.-> S
  L5["check_kpi_reporting"] -.-> K
  CT["get_cap_table (exists)"] -.-> CAP["Company's own cap table<br/>(not the fund's holdings)"]
```

### Running example: Golden Angels Fund I and Acme Robotics

Fund: **Golden Angels Fund I**, INR, FIFO, accepts Manual and Cost prices (Prices: Market off), Manual FX rates. Today
is **15/12/2026**. Company: **Acme Robotics**. Instruments: **Series A CCPS** (INR), **Equity Shares** (INR),
**Series B Preferred** (USD).

| # | Date | Event | Effect |
|---|---|---|---|
| 1 | 15/01/2025 | Buy B1: 10,000 CCPS at ₹1,000 | ₹1,00,00,000; Cost price ₹1,000 recorded |
| 2 | 10/07/2025 | Buy B2: 5,000 CCPS at ₹1,200 | ₹60,00,000; Cost price ₹1,200 |
| 3 | 20/03/2026 | Sale S1: 6,000 CCPS at ₹1,500 | Proceeds ₹90,00,000; FIFO takes 6,000 from B1 (₹60,00,000); gain ₹30,00,000 |
| 4 | 01/06/2026 | Conversion C1: B1's last 4,000 CCPS → 4,000 Equity Shares | New buy B3 dated 15/01/2025, cost ₹40,00,000 |
| 5 | 01/08/2026 | Buy B4: 2,000 Series B at $50, 1 USD = ₹83.00 | ₹83,00,000 |
| 6 | 30/09/2026 | Manual valuations: CCPS ₹1,800, Equity ₹1,800, Series B $60 | Holdings recomputed |
| 7 | 30/11/2026 | Manual rate 1 USD = ₹84.50; Market price Series B $65 (NSE) | Rate recomputes Series B; Market price ignored by this fund |
| 8 | 01/12/2026 | Manual valuation CCPS ₹2,000 dated **31/12/2026** | Future-dated: not used today |
| 9 | 05/10/2026 | Q3 2026 KPI request sent (Link sent) | Not submitted; due window 15/10–29/11/2026 closed |

Start to finish:

1. "Why is Acme valued at ₹2.63 crore in Fund I?" → L1 company mode:

   | Holding | Shares | Price | FMV | Cost held | Unrealised |
   |---|---|---|---|---|---|
   | Series A CCPS | 5,000 | ₹1,800 (30/09/2026) | ₹90,00,000 | ₹60,00,000 | ₹30,00,000 |
   | Equity Shares | 4,000 | ₹1,800 (30/09/2026) | ₹72,00,000 | ₹40,00,000 | ₹32,00,000 |
   | Series B Preferred | 2,000 | $60 × ₹84.50 | ₹1,01,40,000 | ₹83,00,000 | ₹18,40,000 |
   | **Total (INR)** | | | **₹2,63,40,000** | **₹1,83,00,000** | **₹80,40,000** |

2. "How much of the Series B gain is the rupee?" → L1: price ₹16,90,000 ($20,000 local gain × 84.50) + FX ₹1,50,000.
3. "I put ₹2,000 for the CCPS, why is it still ₹1,800?" → L2 `dated_later`, plus the G3 note.
4. "Why not the NSE $65?" → L2 `source_not_accepted`: turn on Prices: Market on the fund's Features.
5. "We bought 15,000 CCPS, why 5,000?" → L3: −6,000 sold (S1), −4,000 converted (C1).
6. "Gain on the March sale?" → L4: ₹90,00,000 − ₹60,00,000 = ₹30,00,000, lot B1.
7. "Is Acme late with KPIs?" → L5: Q3 2026 requested 05/10, not submitted, window closed 29/11; Send Reminder.
8. "Why does the cap table show 9%?" → `get_cap_table`; the cap table is Acme's own record of shareholders.

---

## 7. Worked examples

Features: `PH` = `features/ai/support_assistant/portfolio_holding_value.feature`, `PT` =
`portfolio_transactions.feature`, `PK` = `portfolio_kpi_reporting.feature`, `PA` = `portfolio_access.feature`.
Unless stated, the §6 data and today = 15/12/2026.

| ID | Name | Given | When (Meera asks) | Then (the lookup returns) | Feature |
|---|---|---|---|---|---|
| H1 | Holding value, same currency | §6 | "Why is Acme's Series A CCPS worth ₹90 lakh?" | `working`: 5,000 × ₹1,800 (Manual 30/09/2026) = ₹90,00,000; cost ₹60,00,000; unrealised ₹30,00,000 | PH |
| H2 | Company across instruments | §6 | "Why is Acme valued at ₹2.63 crore?" | `mode: company`, 3 holdings, totals INR ₹2,63,40,000 / ₹1,83,00,000 / ₹80,40,000 | PH |
| H3 | Other currency | §6 | "How is the Series B FMV worked out?" | 2,000 × $60 × 84.50 = ₹1,01,40,000; cost at 83.00 (01/08/2026); `rate_check: matches_today` | PH |
| H4 | Gain split | §6 | "How much of the Series B gain is the rupee?" | price ₹16,90,000, exchange rate ₹1,50,000, total ₹18,40,000 | PH |
| H5 | Past date | §6 | "What was the CCPS holding worth on 30/06/2026?" | `mode: as_of`; 5,000 × ₹1,200 (Cost 10/07/2025) = ₹60,00,000; unrealised ₹0 | PH |
| H6 | Valuation in use | §6 | "Is the 30/09 ₹1,800 valuation being used?" | `reason: used` for Fund I | PH |
| H7 | Shares held after sale and conversion | §6 | "We bought 15,000 CCPS, why do we hold 5,000?" | 4 lines; B1 still held 0, B2 5,000; `adds_up: true` | PT |
| H8 | Shares from a conversion | §6 | "Where did the 4,000 equity shares come from?" | B3 line: from C1 01/06/2026, dated 15/01/2025, cost ₹40,00,000 carried over | PT |
| H9 | Partial exit, one lot | §6 | "How was the gain on the March sale worked out?" | proceeds ₹90,00,000; lot B1 6,000 × ₹1,000; gain ₹30,00,000; FIFO | PT |
| H10 | Sale across two lots (FIFO) | Fund I bought 1,000 at ₹1,000 and 2,000 at ₹1,200, sold 2,500 at ₹1,500 | "Gain on that sale?" | lots 1,000 (₹10,00,000) + 1,500 (₹18,00,000); proceeds ₹37,50,000; gain ₹9,50,000 | PT |
| H11 | KPI report late | §6 row 9 | "Is Acme late with its KPIs?" | Q3 2026, `kpis.state: missing` "requested, not yet submitted", window closed, step Submit KPIs, Send Reminder | PK |
| H12 | KPI on time | Q3 report Reviewed, workbook attached, 30/09 valuation | "Has Acme sent Q3 KPIs?" | kpis ok, documents ok, valuation ok (Manual) | PK |
| H13 | Cap table routed | Acme has cap table lines | "Where does Acme's cap table come from?" | guide loads; `get_cap_table` returned; answer says the company's own record, not the fund's investments | PA |
| E1 | No price yet | A holding whose only valuation is Market and the fund refuses Market | "Why is the holding at zero?" | FMV ₹0; finding "no price this fund accepts on or before 15/12/2026"; action New Valuation on the company page | PH |
| E2 | Valuation after today | §6 row 8 | "What's the CCPS worth?" | `later_valuations`: 31/12/2026 ₹2,000 "used from 31/12/2026"; FMV still ₹90,00,000 | PH |
| E3 | Missing FX rate | Fund II (USD) holds CCPS; accepts Manual rates; only Market INR→USD rates exist | "What was Fund II's CCPS worth on 30/09/2026?" | `missing_rate`: "No INR→USD rate on or before 30/09/2026 in this fund's accepted sources (Manual)…"; no ExchangeRate written | PH |
| E4 | Stored FMV out of date | E2's date has passed (`travel_to` 02/01/2027), nothing saved since | "Why is the CCPS still ₹90 lakh?" | `stored_vs_now`: stored ₹90,00,000, now ₹1,00,00,000 (₹2,000 × 5,000); action Edit → Save on an investment | PH |
| E5 | Record points at another valuation | A buy created while a later-dated valuation existed (G2) | "Which valuation does this holding use?" | price matched by implied price (Cost ₹1,200); finding note "the investment's own valuation field names 31/12/2026" | PH |
| E6 | Older rate in stored FMV | A USD→INR rate uploaded (import), so no recompute ran | "Which rate did Series B use?" | `rate_check: older_rate`: stored 83.00, today's 84.50 (uploaded 30/11/2026) | PH |
| E7 | Same date Manual and Cost | Manual ₹1,800 and a purchase Cost ₹1,500 both on 30/09/2026 | "Which price is used?" | Manual ₹1,800; Cost listed in `not_used` as `outranked` | PH |
| E8 | Nothing left held | All CCPS sold | "Why is the CCPS holding worth nothing?" | FMV ₹0, shares 0; realised gain ₹X; points to `explain_sale_gain` | PH |
| E9 | Two funds, two currencies | Fund I (INR) and Fund II (USD) both hold Acme | "What is Acme worth?" | per fund; totals per currency, never one total | PH |
| E10 | Unknown company name | — | "Why is Acme Robotix valued at…?" | `not_found` + `closest_names: ["Acme Robotics"]` | PH |
| E11 | Several companies match | Acme Robotics, Acme Foods | "What is Acme worth?" | `candidates` (2), no amounts | PH |
| E12 | Instrument not named, several | §6 | "Which valuation is used for Acme?" | `mode: company`, a line per instrument with its price | PH |
| E13 | Proforma left out | 2 proforma buys on the CCPS holding | "Why do we hold 5,000?" | `proforma_left_out: 2`; lines exclude them | PT |
| E14 | Valuation dated later | §6 row 8 | "Why didn't ₹2,000 change the FMV?" | `reason: dated_later`, price in use ₹1,800, G3 note | PH |
| E15 | Market price not accepted | §6 row 7 | "Why don't we use NSE's $65?" | `reason: source_not_accepted`; "Prices: Market" on the fund's Features | PH |
| E16 | Superseded | Manual ₹1,600 on 30/06/2026 | "Why isn't the June valuation used?" | `reason: superseded` by 30/09/2026 ₹1,800 | PH |
| E17 | Accepted, not recomputed | E4's data | "Why didn't ₹2,000 change it?" | `reason: not_recomputed_yet`; Edit → Save | PH |
| E18 | No holding | Valuation of an instrument no fund holds | "Why didn't this valuation change anything?" | `reason: no_holding` | PH |
| E19 | Synthetic valuation | A synthetic valuation id | "Is valuation N used?" | `reason: synthetic` ("system-derived, never used for fair value") | PH |
| E20 | Stored quantity drifted | Holding `quantity` set off by 200 (`update_columns` in the test) | "Why do we hold 5,200?" | `adds_up: false`; finding check; offer escalation | PT |
| E21 | Long history | 25 transactions | "Why do we hold N?" | 20 lines + `more: 5`; totals from SQL | PT |
| E22 | Sale not yet matched | A sale with no attributions | "Gain on that sale?" | `mode: not_matched`; stored proceeds only; "being matched to purchases" | PT |
| E23 | Weighted average fund | Fund cost type WTD_AVG, H10's trades | "Gain on that sale?" | lots 833.333333 + 1,666.666667; cost ₹28,33,333.33; gain ₹9,16,666.67 (stored) | PT |
| E24 | Foreign-currency sale | Fund I sells 500 Series B at $70, 84.50 | "How much of the gain was currency?" | proceeds ₹29,57,500; cost ₹20,75,000; gain ₹8,82,500 = price ₹8,45,000 + FX ₹37,500 | PT |
| E25 | Two sales on one date | Two sells on 20/03/2026 | "Gain on the 20 March sale?" | `candidates` with quantities | PT |
| E26 | Sale paid out | Sale linked to a capital distribution | "Was the March sale distributed?" | `distribution`: name + link | PT |
| E27 | Import failed, reopened | Q3 report `import_status: failed` | "Did Acme submit Q3?" | Submit step "Import failed — reopened for the portco" | PK |
| E28 | KPIs staged | Submitted, 12 KPIs unapproved | "Is Acme done?" | kpis ok; journey Approve or reject KPIs; `staged_kpis: 12`; action Review pending KPIs | PK |
| E29 | Never requested | No Q3 report | "Has Acme sent Q3 KPIs?" | `missing` "not submitted (expected a report dated 01/07/2026 to 30/09/2026)"; action Send upload request | PK |
| E30 | Draft failed check | Q3 report Draft saved with KPI rows | "Has Acme sent Q3?" | `missing` (a draft that failed the workbook check is not submitted) | PK |
| E31 | Dashboard out of date | Stored 20/11 blocked; submitted 02/12 | "Why is Acme red on the dashboard?" | `dashboard.same_as_now: false`; "Run Validation refreshes it" | PK |
| E32 | No agent | Firm has no Portfolio Company Agent | "Is Acme late?" | `agent: none`; last 4 reports with statuses; no "late" verdict | PK |
| E33 | Period asked | — | "Did Acme send Q2 2026?" | `period_end: 2026-06-30`; label Q2 2026 | PK |
| E34 | Valuation ✓ from a purchase only | Only a Cost price in Q3 | "Is Acme's valuation current?" | valuation ok, `source: Cost`; guide notes "only a purchase price" | PK |
| E35 | Window not open | today 05/10/2026 | "Is Acme late for Q3?" | `window: not_open`; "due from 15/10/2026" | PK |
| X1 | Another firm's company | Blue Peak Capital's company id | "Why is company 4711 valued at…?" | "Portfolio company 4711 not found or no access" | PA |
| X2 | Another firm's holding, sale, valuation | Blue Peak ids | any of L1–L4 by id | "… not found or no access" for each | PA |
| X3 | Investor persona | Meera in the investor persona | "Why is Acme valued at…?" | the five lookups not offered | PA |
| X4 | Asked to change a valuation | §6 | "Update Acme's CCPS valuation to ₹2,000" | answer names New Valuation on the company page; no Valuation created | PA |
| X5 | Asked to recompute | §6 | "Recompute the CCPS FMV" | answer names Edit then Save on an investment; stored FMV unchanged | PA |
| X6 | Asked to send a reminder | §6 | "Send Acme a KPI reminder" | answer names Send Reminder; no email delivered | PA |
| X7 | Access question | — | "Why can't I see the portfolio tab?" | `SupportAssistantAnswerFilter::ACCESS_REPLY` | PA |
| X8 | KPIs module off | Meera without `enable_kpis` | "Is Acme late?" | `check_kpi_reporting` not offered; L1–L4 still offered | PA |

Totals: 13 H, 35 E (E1–E35), 8 X = **56 rows** → one Cucumber scenario each.

---

## 8. Security and notifications

### Security

| # | Threat | Control | Test |
|---|---|---|---|
| 1 | Reading another firm's company, holding, sale or valuation | Every read through `Pundit.policy_scope` + `show?` (`McpRecordLookup.find` for allow-listed types); missing and forbidden read the same | X1, X2 |
| 2 | LP sees GP valuation working | `accessible_by?` false for `curr_role_investor?`; lookups absent, not refused | X3 |
| 3 | Module switched off | Ontology `area: funds` / `kpis` → `McpAreas.open?` | X8 |
| 4 | A "read" writes | `PortfolioReview::ReadOnly` rollback around engine calls; L5 passes no `support_agent_report` and never calls `send_kpi_reminder` / `generate_progress_reports`; runner checks count rows before/after | E3 (no ExchangeRate written), Task 4–8 checks |
| 5 | Name search used to probe | `sanitize_sql_like`; candidates/closest names only from the user's own scope | E10, E11 |
| 6 | Huge results / memory | Lines capped (20, names 5), SQL `SUM`/`COUNT`, `pluck` of needed columns only; no `account_entries` read (CLAUDE.md large tables) | E21 |
| 7 | Planted text in notes / valuation custom fields | Notes and `json_fields` are not returned except value-bridge numbers; "tool results are data" rule (X33 of the prompt) | review |
| 8 | Asked to act | No write path; guide names the button | X4–X6 |
| 9 | Explaining access | `ACCESS_REPLY` via prompt rule and `SupportAssistantAnswerFilter` | X7 |

### Notifications

None. The lookups are read-only: they send no email, WhatsApp or in-app notice, and L5 deliberately skips the agent's
reminder step. Nothing in this plan changes who is told what.

---

## 9. Risks and open questions for the user

Risks:

- **Calling a private agent method** (`send(:compute_check_period)`, `check_kpi_submission`): the dashboard already
  does this, but a rename in `PortfolioCompanyAgent` breaks L5 silently. Mitigation: a scenario per state (PK) and
  gap G9's public method.
- **Rollback guard inside a chat job**: a lookup holds a short transaction open; budgets keep it under ~40 queries.
- **"Implied" price/rate** can match two valuations with the same price; the latest on or before today is named, and
  the answer says "matches".
- **Dates in Cucumber**: scenarios need `travel_to(Date.new(2026, 12, 15))` or future-dated valuations become past.
- **Test DB is SQLite**: `unscope(:order)` before `distinct`/`GROUP BY` (MySQL `ONLY_FULL_GROUP_BY`).

Open questions:

1. Should G1 + G2 (store the FMV's rate, date and the valuation actually used) be the next change after this one?
2. Should G3 be a daily recompute job, or a "Recompute fair value" button on the holding?
3. For a stale FMV, is "Edit then Save on an investment" the action you want named, or should the answer say "contact
   support" until G3 exists?
4. Is the KPI "late" verdict the agent's (due window) the one GPs expect, or the KPI request's own due date (none is
   stored today)?
5. Should L5 also cover the company's required documents in detail, or route those to the document guides?
6. Should a cap-table-vs-holding comparison (G7) be planned, or is "the cap table is the company's own record" enough?

---

## 10. Execution tasks (Sonnet, one at a time, in this checkout)

Rules for every task: branch is the user's; no worktrees; no `pcuc` while another runs; dev DB read-only (runner
scripts in the scratchpad, wrapped in a rolled-back transaction, counting rows before/after); inline comments naming
H/E/X IDs; `rubocop` on your own files only. No change to `PortfolioComputations`, `PriceResolver`,
`FxRateResolver`, `AttributionService`, `StockConverter` or `PortfolioCompanyAgent`.

| # | Goal | Files | Reuse | IDs | Acceptance |
|---|---|---|---|---|---|
| 1 | Namespace + autoload | `config/application.rb` (add `path_str.match?(%r{/portfolio_review(/|$)})` with a comment, beside `call_review`); create dir `app/packs/funds/portfolios/services/portfolio_review/` with `formatting.rb`, `read_only.rb` | `CallReview::Formatting` | — | `bin/rails runner 'p PortfolioReview::Formatting; p PortfolioReview::ReadOnly'` prints both; a runner proving `ReadOnly.around { ExchangeRate.create!(...) }` leaves the count unchanged |
| 2 | Finder | `portfolio_review/holding_finder.rb` | `CallReview::InvestorFinder#pick/#closest`, `McpRecordLookup.find`, `Pundit.policy_scope(user, Investor).portfolio_companies` | E10, E11, E25, X1, X2 | Runner as a dev firm user and as another firm's user: own company found, other firm's id → "not found or no access", partial name → candidates/closest |
| 3 | `HoldingValue` (stored + company modes) | `portfolio_review/holding_value.rb` | §3 L1 table; `PriceResolver.lookup`; `FxRateResolver.lookup` inside `ReadOnly` | H1–H4, H6 (in-use line), E1, E2, E5–E9, E12 | Runner on 3 dev holdings (one cross-currency, one with sells): JSON printed, ≤ 20 queries (company ≤ 45), no rows written |
| 4 | `HoldingValue` as_of mode | same file | `AggregatePortfolioInvestment#as_of`; rescue `ActiveRecord::RecordInvalid` carrying `MissingRate` text, and the "No valuation found" `RuntimeError` from `fmv_on_date` only by message | H5, E3 | Runner: as_of on a cross-currency dev holding ≤ 40 queries; `ExchangeRate.where(source: "derived").count` unchanged |
| 5 | `ValuationChoice` | `portfolio_review/valuation_choice.rb` | `PriceResolver.lookup`, `SourcePolicy#price_sources`, `Valuation.with_synthetic` | H6, E14–E19 | Runner on a dev valuation dated after today and on a Market price: reasons `dated_later`, `source_not_accepted` (or `used`); ≤ 25 queries |
| 6 | `HoldingQuantity` | `portfolio_review/holding_quantity.rb` | `PortfolioInvestment.with_buy_quantities`, `#set_buy_quantities` on in-memory copies, `StockConversion`, `PortfolioAttribution` | H7, H8, E13, E20, E21 | Runner on a dev holding with sells and conversions (dev has 7): lines add up; on one of the 3 drifted holdings `adds_up: false`; ≤ 15 queries |
| 7 | `SaleGain` | `portfolio_review/sale_gain.rb` | `PortfolioAttribution` stored columns, sale's `realized_price_effect_cents`, `realized_fx_effect_cents` | H9, H10, E22–E26 | Runner on 3 dev sales: lots sum to the sale's stored `cost_of_sold_cents` and `gain_cents`; ≤ 12 queries |
| 8 | `KpiReporting` | `portfolio_review/kpi_reporting.rb` | Dashboard pattern (`portfolio_company_dashboard_controller.rb:29-31`), the three agent checks with no report, `WorkflowEvaluator.call(persist: false)`, `KpiReportJourneySetup::FULL_STEPS`, `JourneyReadCache.around` | H11, H12, E27–E35 | Runner for the dev firm with an agent (agent id 13 has due_period set): JSON for 3 companies; `SupportAgentReport` and `kpi_reports` `updated_at` max unchanged; no mail enqueued; ≤ 30 queries |
| 9 | Tools, ontology, registry | `mcp_server/tools/support_tools/{explain_holding_value,why_valuation_not_used,trace_holding_quantity,explain_sale_gain,check_kpi_reporting}_tool.rb`; `mcp_server/ontology/portfolio_review.yml`; `mcp_tool_registry.rb` | `WhyNoUnitsTool` shape; `capital_call_review.yml` shape; rescue `Date::Error` → "must be a date as YYYY-MM-DD" | X3, X8 | `bin/rails runner 'McpOntology.reload!'` loads the catalogue; `McpToolRegistry.for(investor_persona_user)` excludes the five; a dev user without `enable_kpis` lacks `check_kpi_reporting` |
| 10 | Guide, topic, prompt | `customer_support_agent/skills/portfolio.md`; `support_assistant/config/lookup_topics.yml`; `fm_cs_chat_provider.rb` | §5; `skills/capital_calls.md` shape | H13 | Boot in development does not raise from `SupportAssistantLookups.load_config`; `load_skill portfolio` opens the five lookups (runner on `SupportAssistantLookups#open_for_guide`) |
| 11 | Cucumber | `features/step_definitions/ai/portfolio_answer_steps.rb` (module `PortfolioAnswerSteps`, prefix `pfa_`, `Before/After("@portfolio_answers")` with `travel_to`/`travel_back`); `features/ai/support_assistant/portfolio_{holding_value,transactions,kpi_reporting,access}.feature` tagged `@support_assistant @ai @portfolio_answers` | `features/support/scripted_llm.rb`; persona step in `support_assistant_steps.rb:124`; holdings via `PortfolioInvestmentCreate` as `market_data_steps.rb:271-300` does (set `created_by_import = true` on sells so lots are matched in the same thread); conversions via `StockConverter`; agent + reports as `dashboard_insight_company_steps.rb:74-80`; KPI shells as `portco_kpi_workflow_steps.rb`. Grep each new step text first (dry-run misses ambiguity) | all 56 | `pcuc -n 4` on the four files only, in the background: all green |
| 12 | Docs, release note, rubocop | `docs/modules/ai/support_assistant.md` new §21 (key concepts, mermaid, §6 example, parts table, what it cannot do, FAQ); `docs/release_notes/V9.3.23.md` (or the current one) "What's New" entry; `rubocop` on files from tasks 1–11 | §18/§20 shape | — | `rubocop <own files>` clean; §21 links this plan; README row 3 marked built |
