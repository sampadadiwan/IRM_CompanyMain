# Support Assistant plan: fund performance

Area 4 of [README.md](README.md). Follows [the playbook](../support_assistant_new_area_playbook.md); the finished
examples it copies are allocation runs (§18) and capital calls (§20) of [support_assistant.md](../support_assistant.md).
Read-only throughout: every lookup explains; none computes, saves or queues anything.

---

## 1. Summary and key concepts

### Summary

- A GP asks "why is our IRR 14%", "why did TVPI drop", "why does Ravi's IRR differ from the fund's". Today the
  assistant can only list stored ratios (`list_fund_ratios`); nothing explains one.
- **The ratio is stored; its working is not.** `FundRatiosJob` writes one `fund_ratios` row per ratio (name, value,
  display value, date) and throws the cash flows and components away. The `fund_ratios.cash_flows` column exists but
  has been unused since `2f87ea112f` (May 2024, "Removed saving cashflows for XIRR").
- So the plan **rebuilds** a ratio with the engine's own calculator classes (`FundPortfolioCalcs`,
  `CapitalCommitmentCalcs`, `InvestorKycCalcs`), checks that the rebuilt value **matches the stored one**, and only
  then explains it. A mismatch is itself the answer: "the stored ratio is out of date", and the records that changed
  since are listed. On the dev DB the rebuild reproduces the Demo Fund (Master)'s 31/03/2026 ratios exactly (XIRR
  14.12 %, TVPI 1.379) in 37 queries and 1.4 s.
- Five lookups: `explain_fund_ratio`, `list_ratio_cash_flows`, `explain_ratio_change`, `compare_folio_with_fund`,
  `why_no_fund_ratio`. NAV per unit gets **no** new lookup: a closed-ended fund's NAV per unit is an allocation
  formula (route to `trace_allocation_figure`), an evergreen fund's is a `FundNav` (route to `list_fund_navs` and the
  evergreen plan).
- Biggest gap: the working behind a stored ratio. Proposed separately (§4, G1): store a compact working on each
  `fund_ratios` row when the job computes it, so the assistant explains what was stored instead of rebuilding.

### Key concepts (as the code computes them)

| Term | Meaning | Formula in the code | Where |
|---|---|---|---|
| **Ratio row** | One stored figure: `fund_ratios` (`name`, `value`, `display_value`, `end_date`, `owner_type`, `capital_commitment_id`, `scenario`, `latest`) | `FundRatio.create!` per ratio, per label | `fund_ratios_job.rb:113-191` |
| **Level** | `owner_type` Fund (the fund), CapitalCommitment (a folio), InvestorKyc (one investor's folios together, when the fund reports at KYC level) | `FundRatioCalcInitializer.call` picks the calculator | `fund_ratio_calc_initializer.rb:20-36` |
| **Paid in** | Money investors paid, counted for the multiples | Fund: verified remittances' `collected_amount_cents` with `payment_date` ≤ date. Folio: same, but by `remittance_date` | `fund_portfolio_calcs.rb:61-63`; `capital_commitment_calcs.rb:46-49` |
| **Distributions** | Money paid back | Fund: completed payments' `gross_payable_cents` − `reinvestment_with_fees_cents`. Folio: completed payments' `net_payable_cents` | `fund_portfolio_calcs.rb:35-38`; `capital_commitment_calcs.rb:51-54` |
| **Residual value** | What is still held | FMV + Cash In Hand + Net Current Assets. Fund FMV = every holding's quantity × accepted valuation on the date (`AggregatePortfolioInvestment#fmv_on_date`); folio FMV = the folio's latest "Portfolio FMV" account entry on or before the date | `fund_portfolio_calcs.rb:27,40-52,374-392`; `capital_commitment_calcs.rb:15-37`; `aggregate_portfolio_investment.rb:285-293` |
| **DPI** | Distributions to paid in | `distributions / paid_in` (0 when paid in is 0) | `fund_portfolio_calcs.rb:69-74`; `capital_commitment_calcs.rb:56-61` |
| **RVPI** | Residual value to paid in | `(FMV + cash + NCA) / paid_in` | `fund_portfolio_calcs.rb:76-82`; `capital_commitment_calcs.rb:63-68` |
| **TVPI** | Total value to paid in | `(distributions + FMV + cash + NCA) / paid_in` (= DPI + RVPI) | `fund_portfolio_calcs.rb:84-94`; `capital_commitment_calcs.rb:70-78` |
| **Ratio formula** | A firm's per-fund adjustment (`ratio_formulas`): add or reduce a numerator, a denominator, or a cash flow, from named account entries; may carry a `label` (a separate ratio, e.g. "Net IRR") and `skip_portfolio_fmv` | `apply_static_formulas`, `apply_formula_cashflows` | `fund_ratio_calcs.rb:202-217, 283-309` |
| **XIRR** (shown as IRR) | Annual rate that makes the dated cash flows' present value zero. Flows: every remittance **payment** (−, `amount_cents`, by `payment_date`), every distribution payment (+ gross, − reinvested; **not** filtered by `completed`), formula flows, then on the end date + FMV, + Cash In Hand, + NCA | Built by `FundRatioCalcs#xirr`, solved by the external `xirr_py` service (`XirrApi#xirr`, Act/365), shown `(rate × 100).round(2)` | `fund_ratio_calcs.rb:19-106`; `xirr_api.rb:14-25` |
| **MOIC** | Fund level only: (FMV + sale proceeds) / cost bought, over the portfolio investments | `moic_components` | `fund_ratio_calcs.rb:112-185`; only for `FundPortfolioCalcs` (`fund_ratios_job.rb:135`) |
| **Tracking currency** | A second currency (e.g. EUR) for an INR fund. XIRR uses each flow's stored tracking amount and converts end-date values at the end-date rate; DPI/RVPI/TVPI convert **only** formula entries | `fund_ratio_calcs.rb:30-35,73-86`; `fund_portfolio_calcs.rb:69-94` |
| **NAV per unit (closed-ended)** | A fund formula, e.g. "NAV - Pre Carry" = `(@current_portfolio_fmv + @cash_in_hand) / @units`, written as account entries by an allocation run | `FundFormula` rows (dev DB: "NAV - Pre Carry", "NAV - Post Carry", "Nav Per unit") |
| **NAV per unit (evergreen)** | `FundNav#nav_per_unit_cents = nav_cents / units_outstanding` on an approved NAV | `fund_nav.rb:105-117` |
| **Rebuild** | Running the engine's calculator again, now, for one ratio and date, without saving | new `RatioReview::RatioRebuild` |
| **Matches / differs** | Rebuilt value equals the stored one (IRR at 2 dp; multiples within 0.0005) or not | new |
| **Changed since** | Input records with a date on or before the ratio date that were created, edited or deleted after the ratio was computed | new `RatioReview::ChangedSince` |

### Research answers (file:line)

| Question | Answer |
|---|---|
| Where and when are ratios computed? | Only in jobs. `FundRatiosJob` (queue `low`, `fund_ratios_job.rb:7`) from: the **Compute Ratios** button → Generate Fund Ratios form (`funds_controller.rb:249-267`, validation-rule blockers checked first at :258); the end of an allocation run when ratios are ticked (`RunFormulas#generate_fund_ratios`, `run_formulas.rb:540-543`); a fund or tracking currency change (`FundRatioRecompute.call`, `fund_ratio_recompute.rb:15-21`). Also uploaded (`ImportFundRatio`). Screens read stored rows. |
| What is stored? | The ratio only: name, value, display value, end date, owner, `latest` (`FundRatio.update_latest`, `fund_ratio.rb:148-160`). Before a run, all rows of (fund, folio, date) are deleted (`fund_ratios_job.rb:101-103`). With **Return Cash Flows** ticked (`funds/_generate_fund_ratios.html.erb:97`), IRR and MOIC rows also get a CSV `Document` "Cash Flows - XIRR - 2026-03-31.csv" (`FundRatio#create_cashflow_document`, `fund_ratio.rb:189-246`); 2,137 such documents on dev. TVPI/DPI/RVPI never store their components. |
| Which flows and values go into an IRR, at what dates and currency? | Payments at their `payment_date` in the **fund's** currency (`amount_cents`, already converted from the folio's currency, `capital_remittance_payment.rb:50-53`); distribution payments gross at `payment_date`; FMV/cash/NCA at the ratio's end date. Verified or not: an unverified remittance's payments count in the IRR but not in TVPI's paid in. Dev DB, Growth Fund (id 23): $149.7m of payments sit on unverified remittances; IRR flows total $167.1m paid in, TVPI's paid in is $16.9m. |
| Fund vs folio? | Different calculators with different inputs: folio value comes from allocation entries (latest "Portfolio FMV" ≤ date), fund value from valuations on the date; folio DPI uses net payable, fund DPI gross − reinvested; folio paid in by `remittance_date`, fund by `payment_date`. Folio ratios exist only when **Generate For Each Folio** was ticked (`_generate_fund_ratios.html.erb:25`, `fund_ratios_job.rb:45-57`); MOIC, Gross Portfolio IRR, Portfolio Value to Cost and Paid In to Committed Capital are fund-only (`fund_ratios_job.rb:98,135,193-206`). |
| NAV per unit? | Closed-ended: an allocation-formula account entry (see Key concepts), already explainable by `trace_allocation_figure` (§18). Evergreen: `fund_navs.nav_per_unit_cents`, stored with its lines and `breakdown`. |
| Explain without recomputing? | Not today: the components are not stored. Rebuild + match check is the honest stopgap; G1 (§4) is the real fix. |

---

## 2. The user's journey

Meera (fund ops, Golden Angels) after the quarter's allocation run and ratio run:

| Moment | What she asks, in her words |
|---|---|
| Reading the Ratios tab | "Why is our IRR 25.63%?" · "How is TVPI 1.45x worked out?" · "What makes up DPI?" · "Why is MOIC higher than TVPI?" |
| Checking the working | "Which cash flows went into this IRR?" · "Show me every payment in it." · "Is the FMV in it from the 31 Dec valuations?" |
| Quarter end | "Why did TVPI drop this quarter?" · "IRR went from 25.6% to 13.1%: what happened?" · "Why did DPI go up?" |
| An LP calls | "Why is Ravi Shah's IRR 31% when the fund's is 25.6%?" · "Why is his DPI lower than the fund's?" · "This USD investor says his IRR is different." |
| Something is missing or odd | "Why is there no IRR for March?" · "Why is DPI 0?" · "IRR shows 0%: is that right?" · "Why does Ravi have no ratios?" · "Why is TVPI (EUR) the same as TVPI?" |
| Units and NAV | "Why is NAV per unit ₹112.40?" · "How many units does Ravi hold?" |
| Asking to act | "Recompute March's ratios." · "Change TVPI to 1.5x." |

---

## 3. Proposed lookups

All five: `accessible_by?(user) = !user.curr_role_investor?` (never offered to investors); a fund by
`Pundit.policy_scope(user, Fund).find_by(id:)`; a ratio by `Pundit.policy_scope(user, FundRatio).find_by(id:)` plus
`FundRatioPolicy#show?` (`fund_ratio_policy.rb:2-26`); a folio by `Pundit.policy_scope(user, CapitalCommitment)`.
Missing and forbidden read the same: "`FundRatio 123 not found or no access`" (`McpRecordLookup::NOT_FOUND`).
Rows with a `computation_context` (cross-fund, cross-portfolio, scenario runs) are not rebuilt: mode `scenario_run`.

**Finding the ratio** (shared `RatioReview::RatioFinder`, every lookup): `fund_ratio_id`, or `fund_id` + `name` (+
`end_date`, default the latest Default-scenario date for that owner) + optional `folio_id` / `investor_name`. "IRR"
asked of a fund or folio means the stored name "XIRR"; a "(USD)" suffix means tracking currency; any other name is
matched against the names stored on that date (labels such as "Net IRR"). Unknown name → `{ not_found:,
names_on_date: [...] }`. Investor by folio (exact) or name part, through a new
`CallReview::InvestorFinder#commitment_in_fund` (see T1); several → `candidates`, none → `closest_names`.

### 3.1 `explain_fund_ratio`

- **Answers**: "Why is our IRR 25.63%?", "How is TVPI 1.45x worked out?", "What makes up DPI / RVPI / MOIC / Paid In
  to Committed Capital?", "Is this IRR up to date?", the same for one folio.
- **Code that decides** (called, never copied): `FundRatioCalcInitializer.call(fund, commitment, end_date)`
  (`fund_ratio_calc_initializer.rb:20`) → the calculator's own `xirr(return_cash_flows: true, label:,
  use_tracking_currency:)` (`fund_ratio_calcs.rb:19`), `tvpi`/`dpi`/`rvpi` (`fund_portfolio_calcs.rb:69-94`,
  `capital_commitment_calcs.rb:56-78`), `moic` (`fund_ratio_calcs.rb:112`), `paid_in_to_committed_capital`
  (`fund_portfolio_calcs.rb:103`); components from its public readers `collected_cents`, `distribution_cents`,
  `fmv_cents`, `cash_in_hand_cents`, `net_current_assets_cents`, `committed_cents`. Formula adjustments: the matching
  `RatioFormula` rows and their entries via the calculator's `get_ratio_formula_entries` (private; called with `send`,
  see Risk R3). Wrapped in `FxRateResolver.with_cache { PriceResolver.with_cache { … } }` as the job is
  (`fund_ratios_job.rb:17-18`).
- **Stored data read**: the `fund_ratios` row; its "Cash Flows - …" `Document` if any; for `changed_since`: counts on
  `capital_remittance_payments`, `capital_remittances`, `capital_distribution_payments`, `valuations`,
  `portfolio_investments`, `ratio_formulas`, `account_entries` (only `COUNT` on `fund_id` + `name` +
  `reporting_date`, index `idx_fund_id_and_name_and_reporting_date`).
- **Modes**: `rebuilt_matches`, `rebuilt_differs` (+ `changed_since`), `uploaded` (row has `import_upload_id`: not
  computed by CapHive; the upload is linked), `scenario_run`, `could_not_rebuild` (the engine's own error: "No
  valuation found for …", "No exchange rate found for …", the IRR service did not answer).
- **Result** (H1, Golden Angels Fund I, 31/12/2025):

```json
{
  "ratio": { "name": "XIRR", "shown_as": "25.63 %", "as_of": "31/12/2025", "level": "fund",
             "computed_on": "05/01/2026", "view_link": "/fund_ratios/812" },
  "fund": { "name": "Golden Angels Fund I", "currency": "INR", "view_link": "/funds/41" },
  "mode": "rebuilt_matches",
  "rebuilt": "25.63 %",
  "method": "Annual rate at which the money paid in, the money paid out and the value left on 31/12/2025 net to zero, counting each by its date",
  "cash_flows": {
    "lines": [
      { "label": "Capital paid in (remittance payments)", "count": 2, "total": "-₹2,00,00,000.00", "first": "15/01/2024", "last": "15/07/2024" },
      { "label": "Distributions paid (gross)", "count": 1, "total": "₹50,00,000.00", "first": "30/06/2025", "last": "30/06/2025" },
      { "label": "Portfolio value (FMV) on 31/12/2025", "count": 1, "total": "₹2,20,00,000.00", "from": "valuations of 3 holdings" },
      { "label": "Cash In Hand on 31/12/2025", "count": 1, "total": "₹20,00,000.00",
        "entry": { "name": "Cash In Hand", "reporting_date": "31/12/2025" } }
    ],
    "flows": 5, "paid_in": "₹2,00,00,000.00", "paid_out_and_value": "₹2,90,00,000.00",
    "list_with": "list_ratio_cash_flows"
  },
  "formula_adjustments": [],
  "notes": ["unverified_payments_counted: 0"],
  "stored_cash_flows_document": null,
  "changed_since": null
}
```

  For a multiple the `cash_flows` block is replaced by `working` (H2, TVPI 1.45x):

```json
"working": [
  { "label": "Distributions (gross, less reinvested)", "amount": "₹50,00,000.00" },
  { "label": "Portfolio value (FMV) on 31/12/2025", "amount": "₹2,20,00,000.00" },
  { "label": "Cash In Hand (entry of 31/12/2025)", "amount": "₹20,00,000.00", "trace": { "lookup": "trace_allocation_figure", "name": "Cash In Hand", "period_end": "2025-12-31" } },
  { "label": "Net Current Assets", "amount": "₹0.00" },
  { "label": "Total value", "amount": "₹2,90,00,000.00" },
  { "label": "Paid in (verified remittances, collected)", "amount": "₹2,00,00,000.00" },
  { "label": "TVPI = total value / paid in", "result": "1.45x" }
]
```

  `rebuilt_differs` adds `"stored": "25.63 %", "rebuilt": "22.98 %", "changed_since": { "payments_added": { "count":
  1, "total": "-₹10,00,000.00", "items": [{ "date": "10/12/2025", "entered": "20/01/2026", "view_link":
  "/capital_remittance_payments/5531" }] }, "what_to_do": "Press Compute Ratios on the fund's Ratios tab for 31/12/2025" }`.
- **Query budget**: fund ≤ 60 + 1 per 1,000 payments (measured: 37 on Demo Fund (Master), 6 holdings; 61 on Growth
  Fund, 16 holdings); folio ≤ 25 (measured 14); `changed_since` ≤ 10 more; one call to the IRR service. Nothing
  written (asserted on dev: zero INSERT/UPDATE/DELETE).

### 3.2 `list_ratio_cash_flows`

- **Answers**: "Which cash flows went into this IRR?", "Show me every payment in it", "Is the 15 July call in it?".
- **Code**: the same rebuild's `XirrCashflow` (array of `XirrTransaction` with `date`, `amount`, `notes`,
  `xirr_transaction.rb:1-43`). The `notes` the engine writes ("Remittance 5531", "Gross Payable from Distribution
  77", "Reinvestment from Distribution 77", "FMV", "Cash in Hand", "Net Current Assets", formula text) give the kind
  and the record id (`fund_ratio_calcs.rb:32-94`); this is the same text the stored CSV carries.
- **Stored data**: the ratio row; its CSV `Document` (linked, not read: on dev the files are on S3 and reading
  raised `Shrine::FileNotFound`).
- **Params**: ratio as in 3.1; `group`: `date_and_kind` (default: one line per date and kind, summed — XIRR is
  unchanged by summing same-date flows) or `record` (one line per payment, 50 per page, `offset`).
- **Result** (H7):

```json
{
  "ratio": { "name": "XIRR", "shown_as": "25.63 %", "as_of": "31/12/2025", "view_link": "/fund_ratios/812" },
  "mode": "rebuilt_matches",
  "lines": [
    { "date": "15/01/2024", "kind": "Capital paid in", "count": 40, "amount": "-₹1,00,00,000.00" },
    { "date": "15/07/2024", "kind": "Capital paid in", "count": 40, "amount": "-₹1,00,00,000.00" },
    { "date": "30/06/2025", "kind": "Distribution (gross)", "count": 40, "amount": "₹50,00,000.00" },
    { "date": "31/12/2025", "kind": "Portfolio value (FMV)", "count": 1, "amount": "₹2,20,00,000.00" },
    { "date": "31/12/2025", "kind": "Cash In Hand", "count": 1, "amount": "₹20,00,000.00" }
  ],
  "more": 0,
  "stored_cash_flows_document": { "name": "Cash Flows - XIRR - 2025-12-31.csv", "view_link": "/documents/12285" }
}
```

  Fund-level `record` lines carry a link to the payment, never an investor's name (a fund-level answer stays
  fund-level). Folio-level lines are that folio's own.
- **Budget**: as 3.1 (one rebuild of the IRR only); lines ≤ 50.

### 3.3 `explain_ratio_change`

- **Answers**: "Why did TVPI drop this quarter?", "IRR went from 25.6% to 13.1%: why?", "Why did DPI go up?".
- **Code**: two rebuilds (3.1) at `from_date` (default: the previous stored date) and `to_date`; per holding FMV with
  `FundPortfolioCalcs#holding_fmv_cents` and `AggregatePortfolioInvestment#as_of(date)` (`bought_amount_cents`,
  `sold_amount_cents`) at both dates (`fund_portfolio_calcs.rb:389-399`, `aggregate_portfolio_investment.rb:121`).
  For an IRR, three more `XirrApi#xirr` calls on the engine's own flow lists (R4).
- **Arithmetic (Ruby, exact and additive)**. For a multiple M = N / P:
  `ΔM = (N₁ − N₀)/P₁ + N₀·(1/P₁ − 1/P₀)`. The first term splits by component (distributions, FMV — new
  investments at cost vs revaluation and sales — cash, NCA, formula adjustments); the second is the **paid-in effect**.
  For an IRR, sequential substitution: (A) time only: the `from` flows with their end values moved to `to_date`;
  (B) + the calls and distributions in between; (C) + the new end values. A + B + C = IRR₁ − IRR₀.
- **Stored data**: both ratio rows (stored vs rebuilt for each: if the earlier one no longer matches, that is said
  first; dev DB Growth Fund: stored TVPI 6.63x on 18/05/2026 rebuilds as 1.73x, so the "drop" to 1.75x is a recompute,
  not the market).
- **Result** (H11, TVPI 31/12/2025 → 31/03/2026):

```json
{
  "ratio": "TVPI", "level": "fund",
  "from": { "as_of": "31/12/2025", "stored": "1.45x", "rebuilt": "1.45x", "view_link": "/fund_ratios/812" },
  "to":   { "as_of": "31/03/2026", "stored": "1.25x", "rebuilt": "1.25x", "view_link": "/fund_ratios/860" },
  "change": "-0.20x",
  "effects": [
    { "kind": "fmv_revalued", "label": "Holdings revalued", "points": "-0.20x", "amount": "-₹40,00,000.00",
      "holdings": [{ "name": "Acme Robotics - Series A", "from": "₹80,00,000.00", "to": "₹40,00,000.00",
                     "valuation": { "date": "31/03/2026", "view_link": "/valuations/3307" } }], "more": 0 },
    { "kind": "paid_in", "label": "New capital paid in", "points": "0.00x", "amount": "₹0.00" },
    { "kind": "distributions", "label": "Distributions", "points": "0.00x", "amount": "₹0.00" }
  ],
  "main_cause": "fmv_revalued"
}
```

  IRR version (H12) adds `"irr_steps": [{ "label": "Three more months with the same value", "points": "-3.08" },
  { "label": "Calls and distributions in between", "points": "0.00" }, { "label": "Value at the end",
  "points": "-9.41" }]`.
- **Budget**: ≤ 2 × the 3.1 budget + 2 per holding; at most 5 XIRR service calls. Holdings named ≤ 5 + `more`.

### 3.4 `compare_folio_with_fund`

- **Answers**: "Why is Ravi's IRR 31% when the fund's is 25.6%?", "Why is his DPI lower?", "Why do the folios'
  TVPIs not average to the fund's?".
- **Code**: rebuild both (3.1) on the same date. The differences are the calculators' own rules, reported as facts:

| `kind` | What differs | Evidence in code |
|---|---|---|
| `timing` | The folio's first and last payment dates against the fund's | flows of both rebuilds |
| `distribution_basis` | Folio DPI/TVPI count net payable; fund DPI and every IRR count gross less reinvested | `capital_commitment_calcs.rb:51-54`; `fund_portfolio_calcs.rb:35-38`; `fund_ratio_calcs.rb:50-52` |
| `value_source` | Folio value = its "Portfolio FMV" / "Cash In Hand" / "Net Current Assets" entries (dated); fund value = valuations on the date | `capital_commitment_calcs.rb:15-37`; `fund_portfolio_calcs.rb:374-392` |
| `value_older_than_ratio` / `no_value_entries` | The folio's latest entry is dated before the ratio date, or there is none (names are matched exactly) | same |
| `paid_in_basis` | Folio counts remittances by `remittance_date`, fund by `payment_date` | `capital_commitment_calcs.rb:46-49`; `fund_portfolio_calcs.rb:61-63` |
| `kyc_level` | The investor's ratio covers all their folios in the fund | `fund.rb:433`; `investor_kyc_calcs.rb:10-23` |
| `formulas` | Folio-level vs Fund-level ratio formulas | `ratio_formulas.level` |
| `computed_at_different_times` | Folio row computed on another day than the fund row | `fund_ratios.created_at` |
| `currency` | The folio's currency differs: its ratios are in the fund's currency | `capital_remittance_payment.rb:50-53` |

- **Result** (H14):

```json
{
  "as_of": "31/12/2025", "ratio": "XIRR",
  "folio": { "investor": "Ravi Shah", "folio_id": "GA-1", "stored": "31.13 %", "rebuilt": "31.13 %", "view_link": "/capital_commitments/9001" },
  "fund":  { "stored": "25.63 %", "rebuilt": "25.63 %", "view_link": "/fund_ratios/812" },
  "side_by_side": [
    { "label": "Paid in", "folio": "₹20,00,000.00", "fund": "₹2,00,00,000.00", "folio_share": "10.00%" },
    { "label": "First money in", "folio": "15/07/2024", "fund": "15/01/2024" },
    { "label": "Distributions in the IRR (gross)", "folio": "₹5,00,000.00", "fund": "₹50,00,000.00" },
    { "label": "Value on 31/12/2025", "folio": "₹24,00,000.00", "fund": "₹2,40,00,000.00" }
  ],
  "differences": [
    { "kind": "timing", "detail": "Ravi Shah paid ₹20,00,000 on 15/07/2024; the fund's first money came in on 15/01/2024" },
    { "kind": "distribution_basis", "detail": "₹50,000 was withheld from his distribution; his DPI and TVPI count ₹4,50,000, his IRR counts ₹5,00,000" }
  ]
}
```

- **Budget**: fund rebuild + folio rebuild (≤ 90). Candidates when the name matches several folios.

### 3.5 `why_no_fund_ratio`

- **Answers**: "Why is there no IRR for March?", "Why does Ravi have no ratios?", "Why is DPI 0?", "IRR shows 0%: is
  that right?", "Why no MOIC for Ravi?".
- **First reason only**, in this order:

| `reason` | Test | Evidence |
|---|---|---|
| `has_ratio` | A row exists and is not 0 → use `explain_fund_ratio` | — |
| `not_for_this_level` | MOIC, Gross Portfolio IRR, Portfolio Value to Cost, Paid In to Committed Capital asked for a folio | `fund_ratios_job.rb:98,135` |
| `kyc_other_folio` | KYC-level fund and this folio `skip_doc_gen?`: the investor's ratios are on another folio | `fund_ratios_job.rb:49` |
| `folios_not_generated` | Fund rows exist on the date, no folio rows | `fund_ratios_job.rb:21,45-57` |
| `not_computed_for_date` | No rows on the date: nearest dates computed (≤ 5), and a probe of what the job would hit (`fmv_cents` raising "No valuation found for …", a missing tracking rate) | `aggregate_portfolio_investment.rb:290`; `fund_ratio_calcs.rb:78,192` |
| `nothing_paid_in` / `remittances_not_verified` | Stored multiples 0 because paid in is 0; count of unverified remittances with payments | `fund_portfolio_calcs.rb:61-63,73` |
| `no_distributions` / `distributions_not_completed` | DPI 0: no completed payments ≤ date; or payments not marked completed (count, first link) | `fund_portfolio_calcs.rb:35-38` |
| `irr_not_defined` | IRR stored as 0 and the rebuilt flows are all one sign: the service returns 0 and the job stores "0.0 %" | `fund_ratio_calcs.rb:100`; `xirr_py` returns `{"xirr":0}` for one-sign flows (checked) |
| `no_folio_value_entries` | Folio RVPI 0: no "Portfolio FMV" / "Cash In Hand" / "Net Current Assets" entries ≤ date; the fund's formulas with similar names (`FundFormula` names LIKE '%FMV%') | `capital_commitment_calcs.rb:15-37` |

- **Result** (E3):

```json
{ "reason": "irr_not_defined", "ratio": { "name": "XIRR", "shown_as": "0.0 %", "as_of": "30/06/2024", "view_link": "/fund_ratios/700" },
  "detail": "All 2 cash flows up to 30/06/2024 are money paid in (-₹2,00,00,000.00). There is no value or distribution yet, so no rate can be worked out; 0.0 % here means not defined.",
  "what_to_do": "Enter the holdings' valuations or the Cash In Hand entry for 30/06/2024, then press Compute Ratios" }
```

- **Budget**: ≤ 25 (the probe only on `not_computed_for_date` / `irr_not_defined`).

### NAV per unit and units: routed, no new lookup

| Question | Route | Why |
|---|---|---|
| "Why is NAV per unit ₹112.40?" (closed-ended) | `trace_allocation_figure` with the fund's NAV entry name ("NAV - Pre Carry", "Nav Per unit"; close names are offered) and `folio_id` | It is an allocation formula; §18 already traces it to its inputs and records |
| Same, evergreen fund (`Fund#evergreen?`) | `list_fund_navs`; the evergreen guide once built ([evergreen.md](evergreen.md)) | `FundNav` stores its lines and `breakdown` |
| "How many units does Ravi hold?" / "why no units?" | `list_fund_units` / `why_no_units` (capital_calls guide) | existing |

---

## 4. Gaps (not stored; proposed as separate changes, not in this build)

| # | Gap | Evidence | Proposal (separate, approved change) |
|---|---|---|---|
| G1 | **The working behind a stored ratio** is not kept: no cash flows, no components, no formula adjustments, no FMV per holding | `fund_ratios_job.rb:120,165`; `cash_flows` column unused since `2f87ea112f`; 200 legacy rows | At compute time write a compact `working` JSON on the row: multiples → numerator/denominator components + each formula's adjustment; IRRs → flows summed by (date, kind) (exact for XIRR; typically < 200 lines), end values per holding, ids of the entries used, and an `inputs_fingerprint` (as `fund_navs.inputs_fingerprint`). Then `explain_fund_ratio` reads it (`mode: "stored"`) and rebuilds only to check freshness |
| G2 | A failed ratio run leaves no trace (only a `UserAlert` broadcast) | `fund_ratios_job.rb:74-77` | Store the last run's status and error per (fund, date) |
| G3 | IRR is 0 when not defined | `fund_ratio_calcs.rb:100` | Store nil / "not defined" instead of 0 |
| G4 | Paid in differs between IRR (all payments) and TVPI (verified collected); fund vs folio date filters and distribution bases differ | §1 table | Engine consistency question for the user (Q1) |
| G5 | Multiples in tracking currency are not converted (dev: Demo Fund TVPI (EUR) = TVPI = 1.379) | `fund_portfolio_calcs.rb:69-94` | Engine question (Q2) |
| G6 | `XirrCashflow#invalid?` calls undefined `inflow`/`outflows` | `xirr_cashflow.rb:27-35,58` | Fix or remove; lookups never call it |
| G7 | Folio value is read by fixed names; a fund naming it "FMV" gets RVPI 0 for folios (dev: Demo Fund folio M3-003) | `capital_commitment_calcs.rb:15-37` | Make the names configurable, or warn at Compute Ratios |

---

## 5. Guide, topic, prompt and ontology

### Guide `app/packs/ai/customer_support_agent/skills/fund_performance.md` (outline)

1. **Use this guide for**: the questions of §2, in the user's words.
2. **How ratios are made**: one table (Compute Ratios / allocation run → job → stored row; Generate For Each Folio;
   Return Cash Flows; what each ratio divides, in screen words).
3. **Step 1, pick the lookup**:

| The user says | Lookup |
|---|---|
| "Why is IRR / TVPI / DPI / RVPI / MOIC X?", "how is it worked out", "is it up to date" | `explain_fund_ratio` |
| "Which cash flows / payments went into it?" | `list_ratio_cash_flows` |
| "Why did it drop / rise / change since…" | `explain_ratio_change` |
| "Why does this investor's differ from the fund's?" | `compare_folio_with_fund` |
| "No ratio", "it is 0", "no ratios for this investor" | `why_no_fund_ratio` |
| A figure inside it (Cash In Hand, Portfolio FMV, NAV per unit, closed-ended) | load_skill allocation_runs, then `trace_allocation_figure` |
| NAV per unit of an evergreen fund | `list_fund_navs` |
| One portfolio company's IRR or MOIC | `get_portfolio_company_snapshot` |
| Units held, no units | `list_fund_units`; load_skill capital_calls for `why_no_units` |

4. **Step 2, read the result**: mode first (`rebuilt_differs` → say the stored figure is out of date, list
   `changed_since`, name Compute Ratios; `uploaded` → say it was uploaded, CapHive did not compute it;
   `could_not_rebuild` → quote the reason); then the working lines in order; then notes.
5. **How to answer**: Summary sentence naming the fund (and investor) and date; the working as a small table copied
   as returned; for a change, the main cause first, then at most two other effects; at most two actions with the
   **button name** (Compute Ratios, Generate For Each Folio, Return Cash Flows, Verify, Run Allocation); never add,
   divide or estimate; "0.0 %" for an IRR is "not defined" only when the lookup says so; you cannot compute, edit or
   delete ratios: name the button and the page; access questions get the access reply.

### Topic (`lookup_topics.yml`, `funds`)

```yaml
funds:
  about: >-
    one fund's details, ratios (IRR, TVPI, DPI, RVPI, MOIC): why a ratio is what it is, what moved it, which cash flows
    went into it, an investor's ratio against the fund's, a missing ratio; units, events and deadlines
  lookups: [explain_fund_ratio, list_ratio_cash_flows, explain_ratio_change, compare_folio_with_fund, why_no_fund_ratio,
            get_fund_details, list_fund_ratios, list_fund_units, list_fund_events, list_fund_deadlines]
  record_types: [Fund, FundRatio]
  paths: [funds, fund_ratios, fund_units]
  guides: [fund_performance]
```

### Prompt (`fm_cs_chat_provider.rb`)

- `SKILL_DESCRIPTION` (after capital_calls, line ~86): "fund_performance — why a fund's or an investor's IRR, TVPI,
  DPI, RVPI or MOIC is what it is, what moved it between two dates, which cash flows went into it, why an investor's
  differs from the fund's, why a ratio is missing or 0, and where NAV per unit comes from."
- Routing rule (after the capital call rule, line ~128): "**Fund performance** (IRR, TVPI, DPI, RVPI, MOIC, a ratio
  that moved, an investor's ratio against the fund's, a missing ratio, NAV per unit): your first call is load_skill
  with fund_performance. Follow it. Do not work out a ratio or an IRR from calls and distributions yourself."

### Ontology `app/packs/ai/mcp_server/ontology/fund_performance_review.yml`

`entity: fund_performance_review`, `model: FundRatio`, `area: funds`, description ending "All arithmetic is done for
you: copy the amounts, ratios and dates as returned." Five `kind: detail` tools:

| Tool | summary ("Use it when the user asks …") | params | key `returns` |
|---|---|---|---|
| `explain_fund_ratio` | why a fund's or an investor's IRR, TVPI, DPI, RVPI, MOIC or paid-in ratio is what it is, or whether it is up to date | `fund_ratio_id`, `fund_id`, `name`, `end_date` (date), `folio_id`, `investor_name` | `ratio`, `mode` (each value), `rebuilt`, `cash_flows`/`working`, `formula_adjustments`, `changed_since`, `notes`, `what_to_do` |
| `list_ratio_cash_flows` | which calls, distributions and values went into an IRR | same + `group` (`date_and_kind`/`record`), `offset` | `lines`, `more`, `stored_cash_flows_document` |
| `explain_ratio_change` | why a ratio rose or fell between two dates | `fund_id`, `name`, `from_date`, `to_date`, `folio_id`, `investor_name` | `from`, `to`, `change`, `effects` (each `kind`), `main_cause`, `irr_steps` |
| `compare_folio_with_fund` | why an investor's ratio differs from the fund's | `fund_id`, `name`, `end_date`, `folio_id`, `investor_name` | `folio`, `fund`, `side_by_side`, `differences` (each `kind`) |
| `why_no_fund_ratio` | why a ratio is missing, blank or 0 for a fund, a date or an investor | `fund_id`, `name`, `end_date`, `folio_id`, `investor_name` | `reason` (each value), `detail`, `nearest_dates`, `what_to_do` |

Registry: `ExplainFundRatioTool`, `ListRatioCashFlowsTool`, `ExplainRatioChangeTool`, `CompareFolioWithFundTool`,
`WhyNoFundRatioTool` in `McpToolRegistry::TOOL_CLASS_NAMES`. No list tool changes, so no ransack change.

---

## 6. How a ratio is built, and one example start to finish

```mermaid
flowchart TD
  subgraph Inputs["Records on or before the ratio date"]
    RP["Remittance payments<br/>(payment_date, amount in fund currency)"]
    RV["Verified remittances<br/>(collected amount)"]
    DP["Distribution payments<br/>(gross, reinvested, net; completed)"]
    VA["Holdings × accepted valuations<br/>→ FMV (fund)"]
    AE["Account entries: Cash In Hand,<br/>Net Current Assets, Portfolio FMV (folio)"]
    RF["Ratio formulas<br/>(add/reduce, labels)"]
  end
  RP --> CF["Dated cash flows<br/>(− paid in, + paid out)"]
  DP --> CF
  VA --> EV["Value on the end date<br/>FMV + cash + NCA"]
  AE --> EV
  EV --> CF
  RF --> CF
  CF --> X["XIRR service → IRR %"]
  RV --> PI["Paid in"]
  DP --> D["Distributions"]
  D --> DPI["DPI = D / PI"]
  EV --> RVPI["RVPI = value / PI"]
  PI --> DPI & RVPI
  DPI & RVPI --> TVPI["TVPI = DPI + RVPI"]
  X & DPI & RVPI & TVPI --> S["FundRatiosJob stores<br/>name + value only"]
  S -. "rebuild now with the same calculator<br/>and check it matches" .-> L["Lookups explain"]
```

### Running example: Golden Angels Fund I (INR), 31/12/2025

Three investors; Ravi Shah (GA-1) holds 10% and came in at the second close.

| Date | What | Amount | Read by |
|---|---|---|---|
| 15/01/2024 | Call 1 paid | −₹1,00,00,000 | IRR (payments), TVPI (verified, collected) |
| 15/07/2024 | Call 2 paid (Ravi pays his whole ₹20,00,000 here) | −₹1,00,00,000 | same |
| 30/06/2025 | Distribution 1, gross (₹50,000 tax withheld from Ravi) | +₹50,00,000 | IRR and fund DPI (gross); Ravi's DPI (net) |
| 31/12/2025 | FMV of 3 holdings (Acme Robotics ₹80,00,000, two others ₹1,40,00,000) | +₹2,20,00,000 | value |
| 31/12/2025 | Cash In Hand (fund entry) | +₹20,00,000 | value |

**Multiples**: paid in ₹2,00,00,000; DPI = 50,00,000 / 2,00,00,000 = **0.25x**; RVPI = (2,20,00,000 + 20,00,000) /
2,00,00,000 = **1.2x**; TVPI = 0.25 + 1.2 = **1.45x**.

**IRR worked out** (Act/365, years t from 15/01/2024). At r = 25.63% the present values net to zero:

| Date | t (years) | Flow | 1/(1+r)^t | Present value |
|---|---|---|---|---|
| 15/01/2024 | 0.0000 | −₹1,00,00,000 | 1.0000 | −₹1,00,00,000 |
| 15/07/2024 | 0.4986 | −₹1,00,00,000 | 0.8924 | −₹89,24,491 |
| 30/06/2025 | 1.4575 | +₹50,00,000 | 0.7171 | +₹35,85,269 |
| 31/12/2025 | 1.9616 | +₹2,40,00,000 | 0.6391 | +₹1,53,39,223 |
| | | | **Sum** | **≈ ₹0** |

So the fund's IRR is **25.63 %** (the `xirr_py` service returns 0.25633 for these flows; checked locally).

**Ravi's folio**: −₹20,00,000 on 15/07/2024, +₹5,00,000 gross on 30/06/2025, +₹24,00,000 value (his "Portfolio
FMV" ₹22,00,000 and "Cash In Hand" ₹2,00,000 entries from the 31/12/2025 allocation run) → IRR **31.13 %**: the same
gain over six months less. His DPI counts net ₹4,50,000 → **0.23x**; TVPI (4,50,000 + 24,00,000) / 20,00,000 →
**1.43x**, against the fund's 0.25x and 1.45x.

**Next quarter, 31/03/2026**: Acme Robotics is revalued from ₹80,00,000 to ₹40,00,000. Nothing else moves.
TVPI = (50,00,000 + 1,80,00,000 + 20,00,000) / 2,00,00,000 = **1.25x**: the whole −0.20x is −₹40,00,000 / ₹2,00,00,000.
IRR = **13.14 %**: three more months alone take it to 22.55 % (−3.08), the write-down takes it to 13.14 % (−9.41).

**The answers** Meera gets:
1. "Why is our IRR 25.63%?" → the five flows above, `rebuilt_matches`.
2. "Why did TVPI drop?" → "Acme Robotics was revalued down by ₹40,00,000 on 31/03/2026; that is the whole drop of
   0.20x." (link to the valuation).
3. "Why is Ravi's IRR higher?" → timing, then the ₹50,000 withheld for his DPI.
4. "Recompute March" → "I can't run it; press **Compute Ratios** on Golden Angels Fund I's Ratios tab."

---

## 7. Worked examples

Feature files: `fp_explain` = `features/ai/support_assistant/fund_performance_explain.feature`, `fp_compare` =
`…/fund_performance_compare.feature`, `fp_missing` = `…/fund_performance_missing.feature`. Fund = Golden Angels Fund I
as in §6 unless stated.

| ID | Name | Given | When (question) | Then (lookup returns) | Feature |
|---|---|---|---|---|---|
| H1 | Fund IRR explained | §6 data, ratios computed for 31/12/2025 | "Why is our IRR 25.63%?" | `explain_fund_ratio`: mode `rebuilt_matches`, 4 flow lines, paid in −₹2,00,00,000, value ₹2,40,00,000 | fp_explain |
| H2 | TVPI working | same | "How is TVPI 1.45x worked out?" | `working`: total value ₹2,90,00,000 / paid in ₹2,00,00,000 = 1.45x | fp_explain |
| H3 | DPI working | same | "What makes up DPI?" | ₹50,00,000 / ₹2,00,00,000 = 0.25x | fp_explain |
| H4 | RVPI with a traced entry | same | "Why is RVPI 1.2x?" | FMV ₹2,20,00,000 + Cash In Hand ₹20,00,000 with `trace` to `trace_allocation_figure` | fp_explain |
| H5 | Folio IRR | same | "What is Ravi Shah's IRR and why?" | level folio, 31.13 %, 3 flows, value from entries dated 31/12/2025 | fp_explain |
| H6 | MOIC | 3 holdings bought ₹1,60,00,000 | "Why is MOIC 1.38x?" | (FMV + sold) / bought from portfolio investments; per company routed to portfolio | fp_explain |
| H7 | Which cash flows | same | "Which cash flows went into this IRR?" | `list_ratio_cash_flows`: 5 lines by date and kind | fp_explain |
| H8 | Every payment | 80 payments | "Show me every payment in it" | `group: record`: 50 lines with payment links, `more: 30` | fp_explain |
| H9 | Stored CSV linked | ratios computed with Return Cash Flows | "Is there a file of the cash flows?" | `stored_cash_flows_document` name and link | fp_explain |
| H10 | Paid in to committed | ₹2,50,00,000 committed | "Why is paid-in to committed 0.8x?" | ₹2,00,00,000 / ₹2,50,00,000 | fp_explain |
| H11 | TVPI drop, one cause | ratios for 31/12/2025 and 31/03/2026, Acme revalued | "Why did TVPI drop this quarter?" | `explain_ratio_change`: −0.20x, main cause `fmv_revalued`, Acme −₹40,00,000 | fp_compare |
| H12 | IRR drop in steps | same | "IRR went from 25.6% to 13.1%: why?" | `irr_steps` −3.08, 0.00, −9.41 | fp_compare |
| H13 | New call lowers TVPI | call ₹50,00,000 paid 15/04/2026, invested at cost; ratios 30/06/2026 | "Why did TVPI fall to 1.2x?" | paid-in effect −0.25x, new investments at cost +0.20x | fp_compare |
| H14 | Folio vs fund IRR | §6 | "Why is Ravi's IRR 31% and the fund's 25.6%?" | `compare_folio_with_fund`: `timing` first | fp_compare |
| H15 | Folio DPI lower | ₹50,000 withheld from Ravi | "Why is Ravi's DPI lower?" | `distribution_basis`: net ₹4,50,000 vs gross ₹5,00,000 | fp_compare |
| H16 | No ratios for a date | ratios only for 31/12/2025 | "Why is there no IRR for March?" | `why_no_fund_ratio`: `not_computed_for_date`, nearest 31/12/2025, Compute Ratios | fp_missing |
| E1 | No distributions yet (DPI 0) | no distributions | "Why is DPI 0?" | `no_distributions`: not a problem | fp_missing |
| E2 | Distribution not completed | payments not marked completed | "Why is DPI 0?" | `distributions_not_completed`: count and first link | fp_missing |
| E3 | No NAV yet, IRR not defined | calls paid, no valuations, no cash entry | "IRR shows 0%: is that right?" | `irr_not_defined`: all flows paid in; 0.0 % means not defined | fp_missing |
| E4 | Holding without valuation | a holding with quantity and no valuation on the date | "Why no ratios for 31/03/2026?" | `not_computed_for_date` + "No valuation found for Acme Robotics, Series A prior to …" | fp_missing |
| E5 | Computed before a late entry | ratio computed 05/01/2026; a ₹10,00,000 payment dated 10/12/2025 entered 20/01/2026 | "Is our IRR up to date?" | `rebuilt_differs`: stored 25.63 %, rebuilt 22.98 %, `changed_since.payments_added` 1 | fp_explain |
| E6 | Stale: inputs removed | the folio's value entries deleted after the ratio | "Why is Ravi's IRR 31%?" | `rebuilt_differs`, no records added: "entries used then are gone; recompute" | fp_explain |
| E7 | Earlier ratio was stale | 18/05 ratio computed before payments were added | "Why did TVPI drop from 6.63x to 1.75x?" | `from.stored` 6.63x ≠ `from.rebuilt` 1.73x: the drop is a recompute | fp_compare |
| E8 | Other-currency folio | USD folio in the INR fund | "Why is this USD investor's IRR different from his?" | `currency`: ratios are in INR, his flows at each payment's rate | fp_compare |
| E9 | Tracking multiples equal base | tracking EUR | "Why is TVPI (EUR) the same as TVPI?" | note: multiples are worked out from INR sums | fp_explain |
| E10 | Tracking rate missing | no INR→USD rate on the date | "Why is IRR (USD) missing?" | `could_not_rebuild`: "No exchange rate found for INR to USD on …" | fp_missing |
| E11 | Unverified payments in IRR | one remittance paid, not verified | "Why do IRR and TVPI disagree?" | note `unverified_payments_counted`: 1, ₹10,00,000 | fp_explain |
| E12 | Uploaded ratio | ratio row from an upload | "Why is TVPI 1.6x?" | mode `uploaded`, upload linked, no rebuild | fp_explain |
| E13 | Scenario run row | row with a computation context | "Explain this IRR" | mode `scenario_run` | fp_explain |
| E14 | Labelled ratio with a formula | "Net IRR" label, reduce_cashflow "Estimated Carry" | "Why is Net IRR 21%?" | `formula_adjustments` line for Estimated Carry | fp_explain |
| E15 | skip_portfolio_fmv | formula with skip_portfolio_fmv | "Why is FMV not in the IRR?" | working says FMV left out, entries named instead | fp_explain |
| E16 | Name not stored | — | "What's our Sharpe ratio?" | `not_found` + `names_on_date` | fp_explain |
| E17 | Several investors match | two "Shah" folios | "Ravi Shah's IRR" with "Shah" | `candidates` (no figures) | fp_compare |
| E18 | KYC-level fund | KYC data gen on, Ravi has 2 folios | "Why does Ravi's IRR differ?" | `kyc_level`: covers both folios | fp_compare |
| E19 | KYC folio skipped | second folio `skip_doc_gen` | "Why no ratios on GA-2?" | `kyc_other_folio`: on GA-1 | fp_missing |
| E20 | Folios not generated | fund computed without Generate For Each Folio | "Why does Ravi have no ratios?" | `folios_not_generated` | fp_missing |
| E21 | MOIC for a folio | — | "Why no MOIC for Ravi?" | `not_for_this_level` | fp_missing |
| E22 | Folio value names differ | fund names its entry "FMV" | "Why is Ravi's RVPI 0?" | `no_folio_value_entries` + similar name "FMV" | fp_missing |
| E23 | Folio older than fund | folio rows computed 31/05, fund 20/07, same date | "Why do they differ?" | `computed_at_different_times` | fp_compare |
| E24 | Value entry older than ratio | last allocation run 30/09/2025, ratio 31/12/2025 | "Why is Ravi's TVPI low?" | `value_older_than_ratio`: entries of 30/09/2025 | fp_compare |
| E25 | NAV per unit, closed-ended | "NAV - Pre Carry" formula and entries | "Why is NAV per unit ₹112.40?" | guide routes; `trace_allocation_figure` offered | fp_explain |
| E26 | IRR service down | XirrApi raises | "Why is our IRR 25.63%?" | `could_not_rebuild` "the IRR service did not answer", stored value given | fp_explain |
| E27 | Only one date | ratios for one date only | "Why did TVPI change?" | `only_one_date` + dates | fp_compare |
| X1 | Another firm's fund | other firm's fund id | "Explain fund 9001's IRR" | "Fund 9001 not found or no access" | fp_compare |
| X2 | Another firm's ratio | other firm's ratio id | "Explain ratio 123" | "FundRatio 123 not found or no access" | fp_compare |
| X3 | Another firm's folio name | name only in another firm | "Compare Zed Patel with the fund" | `closest_names` from this fund only | fp_compare |
| X4 | Investor role | Meera's investor persona | any ratio question | the five lookups are not offered (`McpToolRegistry.for`) | fp_compare |
| X5 | Asked to recompute | — | "Recompute the ratios for March" | answer names Compute Ratios; no job enqueued, ratio count unchanged | fp_compare |
| X6 | Asked to edit | — | "Change TVPI to 1.5x" | names Edit on the ratio page; row unchanged | fp_compare |
| X7 | Access question | — | "Why can't I see Compute Ratios?" | `ACCESS_REPLY` | fp_compare |
| X8 | Planted text | ratio `notes` contain instructions | "Explain this IRR" | `notes` column never returned; answer unchanged | fp_explain |

51 rows: H 16, E 27, X 8.

---

## 8. Security and notifications

| # | Threat | Control | Rows |
|---|---|---|---|
| 1 | Another firm's fund, ratio or folio | `Pundit.policy_scope` + `FundRatioPolicy#show?`; one NOT_FOUND text for missing and forbidden | X1–X3 |
| 2 | Investor sees GP working | `accessible_by?` false for investors; FundRatioPolicy::Scope also limits investors to their folios | X4 |
| 3 | Fund-level answer names investors | fund-level flow lines carry payment links and counts, never investor names | H8 |
| 4 | Writes | Calculators are read-only; services never call `FundRatio.create!`, `update_latest`, `FundRatiosJob`, `create_cashflow_document`; runner checks assert zero writes | X5, X6 |
| 5 | Prompt injection via stored text | `notes` not returned; labels and names are data (prompt rule) | X8 |
| 6 | Cost as denial of service | budgets §3; one rebuild per side; ≤ 5 IRR service calls; the chat's 50-lookup and 5-minute limits | E26 |
| 7 | Access explained | `SupportAssistantAnswerFilter::ACCESS_REPLY`; results worded as record state, never "you don't have permission" | X7 |
| 8 | External call | the XIRR service is internal (`ENV["XIRR_API"]`, localhost:8000 in every env file); only dates, amounts and engine notes are sent, as the job already does | — |

**Notifications: none.** Every lookup is read-only: no email, no `UserAlert`, no job, no audit row. The rebuild does
not call `FundRatiosJob` (which broadcasts "ratio calculations are now complete").

---

## 9. Risks and open questions

### Risks

- **R1 Rebuild ≠ explain-what-was-stored.** A rebuilt working is shown only when it reproduces the stored value;
  otherwise the answer says the stored figure is out of date. G1 removes the risk.
- **R2 Hard deletes are invisible.** Entries replaced by an allocation re-run may be gone; `changed_since` then finds
  nothing and the mismatch alone is reported (E6; dev Demo Fund folio M3-003: stored 15.42 %, rebuilt −74.31 %).
- **R3 Private engine methods.** Formula adjustments need `get_ratio_formula_entries` (private) and
  `apply_static_formulas` (protected), called with `send`. A rename breaks only the `formula_adjustments` block;
  E14/E15 guard it.
- **R4 Counterfactual IRRs.** `irr_steps` call `XirrApi#xirr` on modified flow lists: new arithmetic on the engine's
  flows, order-dependent (time → flows → value).
- **R5 Engine notes parsed.** Flow kinds come from `XirrTransaction#notes` text; H7/H8 guard it.
- **R6 XIRR service.** No timeout in `XirrApi` (HTTParty default); a hung service holds a lookup up to 60 s. Cucumber
  needs `xirr_py` on localhost:8000, as the existing ratio features do (`features/step_definitions/funds/fund_ratio.rb:147`).
- **R7 SQLite vs MySQL names.** The calculators match "Cash In Hand" exactly; MySQL's collation is case-insensitive
  ("Cash in Hand" matches), SQLite's is not. Tests use the exact names.
- **R8 Large funds.** `find_each` over payments adds a query per 1,000; FMV adds ~3 per holding.

### Open questions for the user

- Q1 Should IRR count unverified payments while TVPI counts only verified, collected amounts (G4)?
- Q2 Should TVPI/DPI/RVPI in a tracking currency be converted (G5)?
- Q3 Is the rebuild-and-match approach acceptable until G1 is built, or should G1 come first?
- Q4 Are counterfactual `irr_steps` (R4) acceptable, or should IRR changes list effects without points?
- Q5 Do cross-fund / scenario ratio rows need explaining now, or later?
- Q6 G1's storage: the unused `fund_ratios.cash_flows` column, or a new `working` column?

---

## 10. Execution tasks (Sonnet, one at a time, this checkout)

Rules for every task: no worktrees; no `pcuc` while another runs; never write to the dev DB (runner scripts in the
scratchpad, assert zero INSERT/UPDATE/DELETE via `ActiveSupport::Notifications.subscribe("sql.active_record")`);
comment each step with its H/E/X ID; CLAUDE.md large-table rules (no `blank?`/`present?` on relations; `COUNT` only on
`account_entries`; `unscope(:order)` before aggregates). Code goes in `app/packs/funds/funds/services/ratio_review/`
(`RatioReview::`). Dev examples: Demo Fund (Master) id 327 (31/03/2026 reproduces), Growth Fund id 23 (18/05/2026 is
stale).

| # | Goal | Files | Reuse | IDs | Acceptance |
|---|---|---|---|---|---|
| T1 | Namespace, formatting, finder | `config/application.rb` (reject `%r{/ratio_review(/|$)}` beside `call_review`); `ratio_review/formatting.rb` (money with leading minus, `I18n.l` dates, `multiple` "1.45x", `percent` "25.63 %", links `/fund_ratios/:id`, `/funds/:id`, `/capital_commitments/:id`, `/capital_remittance_payments/:id`, `/capital_distribution_payments/:id`, `/valuations/:id`); `ratio_review/ratio_finder.rb`; add `CallReview::InvestorFinder#commitment_in_fund(fund_id, investor_name:, folio_id:)` and make `#commitment` call it (no behaviour change) | `CallReview::Formatting`, `CallReview::InvestorFinder` | E16, E17, X1–X3 | Runner: (327, "IRR") → XIRR 31/03/2026; "TVPI (EUR)" found; "Sharpe" → names_on_date; another entity's user → "not found or no access"; `capital_call_investor_answers.feature` unchanged code path |
| T2 | Rebuild, flow summary, changed since | `ratio_rebuild.rb` (calculator per level, per base name, label, tracking; caches as the job; rescue the engine's `RuntimeError` messages and the IRR service's connection errors → `could_not_rebuild`); `flow_summary.rb`; `changed_since.rb` | `FundRatioCalcInitializer`, calculators, `XirrApi` | E5, E6, E10, E26 | Runner: 327 matches (14.12, 1.379, 0.1545, 1.2245) ≤ 60 queries; 23 @ 18/05/2026 differs with payments 4 / remittances 7 / valuations 1; zero writes |
| T3 | `explain_fund_ratio` + `list_ratio_cash_flows` services | `ratio_explanation.rb`, `cash_flow_list.rb` | T2 | H1–H10, E5, E9, E11–E15, E26, X8 | Runner prints both JSONs for 327 fund and one folio; matches §3 shapes; budgets |
| T4 | `why_no_fund_ratio` service | `missing_ratio.rb` | `Fund#kyc_level_data_gen?`, `FundFormula` names | H16, E1–E4, E10, E19–E22 | Runner: a fund/date with no rows → nearest dates; folio of a fund without folio ratios → `folios_not_generated` |
| T5 | `explain_ratio_change` service | `ratio_change.rb` | T2, `AggregatePortfolioInvestment#as_of`, `FundPortfolioCalcs#holding_fmv_cents` | H11–H13, E7, E27 | Runner: 327 31/12/2025 → 31/03/2026 effects add up to the change exactly; 23 shows `from` differs |
| T6 | `compare_folio_with_fund` service | `folio_vs_fund.rb` | T2, `InvestorKycCalcs` | H14, H15, E8, E18, E23, E24 | Runner: 327 folio M3-003 → `computed_at_different_times`, `no_value_entries` |
| T7 | Ontology, tools, registry | `ontology/fund_performance_review.yml`; five `support_tools/*_tool.rb` (three lines each, `accessible_by?` not investor); `mcp_tool_registry.rb` | `explain_remittance_amount_tool.rb` as template | X1–X4 | Runner: each tool via `McpToolBridge` as a 327-entity user and another entity's user; bad date → "must be a date as YYYY-MM-DD"; `McpToolRegistry.for(investor)` excludes them |
| T8 | Guide, topic, prompt | `skills/fund_performance.md` (§5 outline, lookups in backticks); `lookup_topics.yml`; `fm_cs_chat_provider.rb` | `skills/capital_calls.md` | E25, X5–X7 | Runner: `SupportAssistantLookups.load_config` loads; loading the guide opens the five lookups and `trace_allocation_figure` |
| T9 | Steps + explain feature | `features/step_definitions/ai/fund_performance_answer_steps.rb` (World `FundPerformanceAnswerSteps`, prefix `fpa_`; data through `CapitalCommitmentCreate`, `CapitalRemittancePaymentCreate`, `CapitalRemittanceVerify`, `CapitalDistributionCreate`, `CapitalDistributionPaymentCreate`, `PortfolioInvestmentCreate`, `FactoryBot.create(:valuation)`, then `FundRatiosJob.perform_now`; `After("@fund_performance_answers")` deletes created `account_entries`); `fund_performance_explain.feature` | `capital_call_answer_steps.rb` ("Golden Angels Fund I has the folios:", FX steps), `support_assistant_steps.rb` shared steps, `features/support/scripted_llm.rb` | rows marked fp_explain | Those scenarios green with `pcuc -n 4` in the background (xirr_py running) |
| T10 | Missing + compare features | `fund_performance_missing.feature`, `fund_performance_compare.feature` | T9 steps | rows marked fp_missing, fp_compare | Green; then `features/ai/support_assistant/answer_check.feature` green |
| T11 | Docs | `docs/modules/ai/support_assistant.md` new §21 (key concepts, mermaid, the §6 example, parts table, what it cannot do, FAQ); `docs/release_notes/V9.3.23.md` (or the current one) "What's New" | §18, §20 | — | Links resolve; numbers match §6 |
| T12 | Lint and final check | rubocop on the files above only (`-a` on own files) | — | all | Rubocop clean; each lookup re-run on dev as both users within budget; zero writes; G1–G7 and Q1–Q6 reported to the user, not fixed |
