# Excluded Investors in a Capital Call — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.**

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- The plan **only overrides adjusted rows**; unadjusted rows keep the existing basis code's
  exact output and get `allocation_breakdown = nil` — see [Method Contracts](#method-contracts)
  (`apply_allocation_row`). This is what keeps E4/E5 identical to today.
- **Old calls never enter the plan**: `uses_allocation?` is `cap_at_undrawn && call_basis != "Upload"`,
  and `cap_at_undrawn` is false on every pre-release row — [Schema Detail](#schema-detail).
- **Room excludes this call** with one grouped sum over `capital_remittances` — [Queries and Indexes](#queries-and-indexes).
- **One FX lookup per folio currency**, not per row — [Method Contracts](#method-contracts) (`Inputs`).
- **Exclusions are create-only**: `update` strips `excluded_commitment_ids` and
  `cover_shortfall` even though the existing `capital_call_params` permits call basis and
  closes on update — [Controllers](#controllers-params-and-responses).
- The ICP "latest entry per commitment" query **breaks ties by highest id**; today's
  per-remittance `order(reporting_date: :desc).first` is unspecified on ties. A tie with
  different values could change a base vs a pre-release run — only for new calls.
- **Checked against dev data:** today's code recomputed on today's data matches the plan's base
  share for all 3,721 comparable remittances in 321 calls (fund and folio currency); the real
  jobs on a 104-folio fund left nobody above their room and every breakdown adding up. Two bugs
  this found are fixed (E27, E28; design "Changed during the build" 7, 8).
- **Built as:** flat class names (Zeitwerk roots every `app/packs/**` folder), so the plan is
  `CapitalCallAllocation`, `CapitalCallAllocationInputs`, `CapitalCallAllocationCalculator`,
  `CapitalCallAllocationPlan` — this document is updated to the built code.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/funds/capital_calls/views/capital_calls/_form.html.erb` | Modified | Step 3: picker, checkbox, preview frame; edit summary line |
| ① | `app/packs/funds/capital_calls/views/capital_calls/_allocation_preview.html.erb` | New | Preview frame body (checkbox line, table top 50, totals, shortfall) |
| ① ⑦ | `app/packs/funds/capital_calls/views/capital_calls/_allocation_table.html.erb` | New | Shared table used by preview and tab; `compact: true` (preview) shows Investor, Undrawn, ① Base, Change, ⑥ Final, Own % |
| ① ⑦ | `app/packs/funds/capital_calls/helpers/capital_call_allocation_helper.rb` | New | Table lines from a plan or from stored remittances, compact units (`allocation_units!`), total line, name truncation and masking |
| ① | `app/javascript/controllers/call_allocation_preview_controller.js` | New | Debounced `src` reload; checkbox touched/default logic |
| ① ⑦ | `app/packs/funds/capital_calls/controllers/capital_calls_controller.rb` | Modified | `allocation_preview`, `allocation`; create/update params |
| ① ⑦ | `app/packs/funds/capital_calls/policies/capital_call_policy.rb` | Modified | `allocation_preview?` → `new?`; `allocation?` → `show?` |
| ① ⑦ | `config/routes/fund.rb` | Modified | `get 'allocation_preview', on: :collection`; `get 'allocation', on: :member` |
| ② | `app/packs/funds/capital_calls/models/capital_call.rb` | Modified | Columns, normalise, validations, defaults, `participating_commitments`, `uses_allocation?`, `allocation_plan`, `APPROVAL_FIGURES` |
| ③ | `app/packs/funds/capital_calls/services/capital_call_allocation.rb` | New | `.call(call)` → `CapitalCallAllocationPlan` |
| ③ | `app/packs/funds/capital_calls/services/capital_call_allocation_inputs.rb` | New | `CapitalCallAllocationInputs`: grouped queries → rows |
| ④ | `app/packs/funds/capital_calls/services/capital_call_allocation_calculator.rb` | New | `CapitalCallAllocationCalculator`: spread, passes, rounding |
| ④ | `app/packs/funds/capital_calls/services/capital_call_allocation_plan.rb` | New | `CapitalCallAllocationPlan` value object (`Row` Struct, summary with column totals, breakdown json) |
| ⑤ | `app/packs/funds/capital_remittances/models/concerns/capital_remittance_call_basis.rb` | Modified | `apply_allocation_row` |
| ⑤ | `app/packs/funds/capital_remittances/models/capital_remittance.rb` | Modified | Calls `apply_allocation_row` at the end of `calc_call_amount_cents` (and clears a stale breakdown on calls without the allocation); the `allocation_plan` accessor is in `CapitalRemittanceCallBasis` |
| ⑤ | `app/packs/funds/capital_calls/jobs/capital_call_job.rb` | Modified | Use `participating_commitments`; build plan once; write summary |
| ⑤ | `app/packs/funds/capital_remittances/jobs/capital_remittances_recompute_fees_job.rb` | Modified | Build plan once; pass it; write summary |
| ⑤ | `app/packs/funds/capital_commitments/jobs/capital_commitment_remittance_job.rb` | Modified | `participating_commitments.exists?`; plan per call |
| ⑥ | `db/migrate/20261122153000_add_allocation_to_capital_calls.rb` | New | Columns on both tables |
| ⑥ | `db/schema.rb`, `db/schema_test.rb` | Modified | Hand-inserted columns (see memory: local migrate drift) |
| ⑦ | `app/packs/funds/capital_calls/views/capital_calls/_details.html.erb` | Modified | "Allocation" lazy pill |
| ⑦ | `app/packs/funds/capital_calls/views/capital_calls/_allocation_tab.html.erb` | New | Turbo-frame tab body (rendered as a partial by `#allocation`): stats cards + jqDataTable over every row |
| ⑦ | `app/packs/funds/capital_remittances/views/capital_remittances/_allocation_card.html.erb` | New | "How this amount was worked out" |
| ⑦ | `app/packs/funds/capital_remittances/views/capital_remittances/_show.html.erb` | Modified | Render the card |
| ⑧ | `app/packs/funds/capital_calls/workflow_checks/capital_call/create_remittances.rb` | Modified | Expected = `participating_commitments` |
| ⑧ | `app/packs/funds/capital_commitments/jobs/capital_commitment_remittance_job.rb` | Modified | Skips excluded commitments |
| tests | `features/fund/capital_call_exclusions.feature`, `_ui.feature`, `_journey.feature`, `features/security/capital_call_exclusions_security.feature`, `features/step_definitions/capital_call_exclusions_steps.rb` | New | business-rules rows (52) |
| tests | `features/step_definitions/capital_call.rb` | Modified | Existing ICP UI step scopes its Select2 click to **Applicable To** |
| docs | `docs/user_guides/capital_calls_user_guide.md` | Modified | "Excluding Investors From a Call" section + 14 FAQs |
| deploy | `post_deploy_steps/capital-call-excluded-investors.md` | New | FAQ import (all), QA checklist (staging_in) |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] New service files live flat in `funds/capital_calls/services` (no new folder → no restart needed;
      a sub-folder would be its own Zeitwerk root and define top-level constants)

---

## Schema Detail

**`capital_calls`** (existing, small): holds exclusions, the switch, the cap flag and the call's totals.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `excluded_commitment_ids` | Added | json | — | yes | NULL | none | D3; json like `portfolio_investments.excused_folio_ids`; NULL read as `[]` (MySQL json can't take a literal default portably) |
| `cover_shortfall` | Added | boolean | — | yes | NULL | none | D5; NULL until create fills it from the basis |
| `cap_at_undrawn` | Added | boolean | — | no | false | none | D4; false for every existing row with no backfill; `before_create` sets true |
| `allocation_summary` | Added | json | — | yes | NULL | none | D10 |

**`capital_remittances`** (existing, large): the working per remittance.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `allocation_breakdown` | Added | json | — | yes | NULL | none | D10; NULL on every unadjusted row, so the large table stays sparse |

**Migration safety:** both are `add_column` of nullable/defaulted columns, MySQL 8 instant
DDL (`ALGORITHM=INSTANT` is the default for trailing `ADD COLUMN`); no backfill; reversible
(`remove_column`). `capital_remittances` is large in production — no index is added so the
ALTER is metadata-only. `schema.rb` and `schema_test.rb` both updated by hand after
`db:migrate`, then `db:clean_schema`.

**Reviewer checks**
- [ ] No column without a "why"
- [ ] Migration uses `change` with plain `add_column` (instant), no `change_column_default` on the big table
- [ ] `schema_test.rb` (sqlite) has the same columns

---

## Method Contracts

**`CapitalCallAllocation`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(capital_call)` | persisted or unsaved `CapitalCall` | `Plan` | `FxRateResolver::MissingRate` (via Inputs) | none (read-only) | Yes — pure read |

**`CapitalCallAllocationInputs`** (Query object)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(capital_call)` | `CapitalCall` | `Array<CapitalCallAllocationPlan::Row>` with `commitment_id, investor_name, folio_id, folio_currency, folio_committed_cents, excluded, base_cents, base_folio_cents, room_cents, room_folio_cents, to_fund_rate` | `MissingRate` | none | Yes |

- Rows: commitments in `applicable_to` with `committed_amount_cents > 0` **and** `folio_committed_amount_cents > 0`
  (no remittance can be saved for a zero folio commitment — E27).

- `base_cents` (fund currency) and `base_folio_cents` follow the basis code's arithmetic:
  - Percentage of Commitment: `pct = close_percentages[fund_close].to_d` (0 if absent);
    `base_folio = pct * folio_committed / 100.0`; `base = base_folio * rate`.
  - Account-entry basis: `entry = latest[cc_id] || 0`; `base = amount_to_be_called_cents * entry / 100.0`;
    `base_folio = base / rate`.
- Rates: `FxRateResolver.resolve(entity_id:, from:, to:, as_of: call_date || today, policy: SourcePolicy.for(fund))`, using
  the row's rate (as `convert_currency` does), memoised per currency pair; 1 when equal. Raises `MissingRate`.
- `room_folio = max(folio_committed − other_calls_folio[cc_id], 0)`; `room = room_folio * to_fund_rate`.
  "Other calls" is skipped (room = commitment) when the call isn't capped; `CapitalCallAllocation.cap?` is true for an
  unsaved call (the preview) and otherwise `cap_at_undrawn`.

**`CapitalCallAllocationCalculator`** (pure)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(rows, cover:, cap:)` | rows; booleans | `Plan` | none | none | Yes |

Steps (all in fund-currency cents, BigDecimal):
1. `target = Σ base` (all rows); `final = base` for participants, 0 for excluded.
2. If `cover` and excluded base > 0: spread excluded base over participants with base > 0,
   weights = base → `excluded_share`.
3. Loop (≤ rows count): `over = participants where final > room` (E8: equal is not over); break if none; cut to
   **`floor(room)`** — whole cents, so the stored lines add up exactly (E28) — and mark `capped`; if `cover` spread
   Σcut over eligible (participant, !capped, base > 0) → `capped_share[pass]`; if no eligible, add to `no_room` and
   stop; if `!cover` add to `capped` shortfall and stop.
4. Round adjusted rows to whole cents (capped rows down, others `round(0, :half_up)`); unadjusted rows keep the exact
   base. If `cover`, `residual = target − Σ shortfall − Σ final`; add it to the eligible row with max base (ties: min
   commitment_id) that stays within room, as `rounding`, else to `no_room`.
5. Folio amounts: capped rows `final_folio = floor(room_folio)`; other adjusted rows `final / to_fund_rate`, rounded to
   whole folio cents.

**`CapitalCallAllocationPlan`** (value)

| Method | Returns |
|---|---|
| `row(commitment_id)` | `Row` or nil |
| `adjusted?(commitment_id)` | Boolean |
| `participants` / `excluded_rows` / `top(50)` | rows; `top` sorted by final desc |
| `called_cents` / `shortfall` / `shortfall_cents` | totals; shortfall `{excluded:, capped:, no_room:}` |
| `shortfall_possible?` / `any_adjustment?` | any excluded base or capped row / anything to explain |
| `breakdown_for(row, basis:, base_pct:)` | Hash for `allocation_breakdown` (names capped at 5 + "and N more") |
| `summary` | Hash for `allocation_summary`, incl. `excluded` rows and column `totals` |

**`CapitalCall`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `participating_commitments` | — | Relation: `applicable_to`, committed and folio committed > 0, not excluded | — | — | Yes |
| `uses_allocation?` | — | `cap_at_undrawn && call_basis != "Upload"` | — | — | Yes |
| `allocation_plan` / `reset_allocation_plan` | — | `CapitalCallAllocationPlan` (memoised on the instance) | `MissingRate` | — | Yes |
| `account_entry_basis?` | — | `call_basis` not in ["Percentage of Commitment", "Upload"] | — | — | Yes |
| `show_allocation?` | — | Allocation tab visible: uses the allocation and (excluded ids or a stored cap cut) — no query | — | — | Yes |
| `excluded_investors` | — | alias of `excluded_commitment_ids`; exclusion errors are reported on it so messages read "Excluded investors …" | — | — | Yes |

- `attr_readonly :excluded_commitment_ids, :cover_shortfall, :cap_at_undrawn`; normalised on create; `cover_shortfall`
  defaulted on create from the basis; `cap_at_undrawn` set in `before_create`.
- Validation `excluded_commitments_kosher` (create only, when ids present): Upload → this fund → the call's closes →
  someone remains (`:base`, type `:no_participants`).

**`CapitalRemittanceCallBasis#apply_allocation_row`** (concern)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `apply_allocation_row` | — (reads `allocation_plan \|\| capital_call.allocation_plan`) | nil | — | sets `computed_amount_cents`, `folio_call_amount_cents`, `call_amount_cents`, `percentage`, `allocation_breakdown` | Yes |

- Called only when the basis code computed this run (`call_amount_cents.zero? || recompute_call_amount`) and `capital_call.uses_allocation?`.
- Not adjusted → `self.allocation_breakdown = nil`, nothing else touched.
- Adjusted, Percentage of Commitment: `folio_call_amount_cents = row.final_folio + folio_capital_fee_cents + folio_investment_amount_cents`; `computed_amount_cents = row.final`; `call_amount_cents = computed + capital_fee_cents + investment_amount_cents`; `percentage = row.final_folio / folio_committed × 100`.
- Adjusted, account-entry: `computed_amount_cents = row.final`; `call_amount_cents = computed + fees`; `folio_call_amount_cents = convert_currency(fund→folio, call_amount_cents)` (as today's method); `percentage = row.final / amount_to_be_called_cents × 100`.
- `CapitalRemittance#calc_call_amount_cents` clears `allocation_breakdown` when it recomputes on a call that doesn't
  use the allocation (E11).

**Reviewer checks**
- [ ] `MissingRate` is handled by every caller (see Error Mapping)
- [ ] Recompute twice gives the same values (E12)

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `CapitalCallsController#allocation_preview` (GET, collection) | `fund_id`; `capital_call: [:call_basis, :amount_to_be_called, :call_date, :due_date, :cover_shortfall, fund_closes: [], close_percentages: {}, excluded_commitment_ids: []]` (closes derived from positive percentages when none picked, as on create) | `allocation_preview?` (= `create?`) | 200 partial `_allocation_preview` (`turbo_frame_tag "allocation_preview"`) | 200 frame with the exclusion messages or the FX message; refused → redirect via the `Pundit::NotAuthorizedError` handler |
| `CapitalCallsController#allocation` (GET, member) | `page` | `allocation?` (= `show?`) | 200 partial `_allocation_tab` (`turbo_frame_tag "allocation_tab"`) | as above |
| `#create` | existing + `excluded_commitment_ids: []`, `:cover_shortfall` | `create?` | as today | 422 form |
| `#update` | existing, with `excluded_commitment_ids` and `cover_shortfall` **deleted** from the permitted hash | `update?` | as today | as today |

- Fund for the preview: `policy_scope(Fund).find(params[:fund_id])`; the call is built with its fund **before** the
  form's fields are assigned (`amount_to_be_called` is monetized in the fund's currency — design log 11).
- Preview runs `call.valid?` and shows only errors on `:excluded_investors` and the `:no_participants` base error.
- Neither GET writes (DatabaseSelector read role).

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] `cap_at_undrawn`, `allocation_summary`, `entity_id` not permitted on any path
- [ ] Lazy frames render only their frame for a `turbo_frame_request?`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `Inputs` commitments | `call.applicable_to.where("committed_amount_cents > 0").where("folio_committed_amount_cents > 0").order(:id).pluck(:id, :investor_name, :folio_id, :fund_close, :folio_currency, :folio_committed_amount_cents)` | `capital_commitments(fund_id)` | ≤ 10k | pluck |
| `Inputs` ICP | `latest = AccountEntry.where(fund_id:, name: call_basis, capital_commitment_id: ids, reporting_date: ..due_date)`; `latest.joins("INNER JOIN (#{latest.group(:capital_commitment_id).select('capital_commitment_id, MAX(reporting_date) AS max_date').to_sql}) latest_ae ON …").order(:id).pluck(:capital_commitment_id, :amount_cents)` — last per id wins | `idx_fund_id_and_name_and_reporting_date`, `idx_ae_cc_name_date` | ≤ 10k (+ ties) | pluck two columns (CLAUDE.md account_entries rule) |
| `Inputs` other calls | `CapitalRemittance.where(fund_id:, capital_commitment_id: ids).where.not(capital_call_id: call.id).group(:capital_commitment_id).sum(:folio_call_amount_cents)` | `capital_remittances(fund_id)` / `(capital_commitment_id)` | ≤ 10k groups | SQL sum |
| `Inputs` FX | `FxRateResolver.lookup` per distinct currency | existing | ≤ 3 | memo |
| Validations | `fund.capital_commitments.where(id: ids).count`, `applicable_to.where(id: ids).count`, `participating_commitments.exists?` | PK / fund_id | — | — |
| Allocation tab | `call.capital_remittances.order(computed_amount_cents: :desc, id: :asc)`, all rows, `pluck(:investor_name, :folio_id, :folio_committed_amount_cents, :computed_amount_cents, :percentage, :allocation_breakdown, :id)`; totals and excluded rows from `allocation_summary` | `capital_call_id` | all (7 narrow columns) | pluck |
| Tab visibility | none — `CapitalCall#show_allocation?` reads the stored summary | — | — | — |

Measured budgets (features, 60 commitments): preview **10** queries (budget 12), tab **7** (budget 8), including the
three every signed-in request makes (entity, user, roles).

- Every query is scoped by fund (and so entity) through the call.
- Unsaved preview call has no id: `where.not(capital_call_id: nil)` is dropped → all remittances count.

**Reviewer checks**
- [ ] Nothing inside the calculator or the row loops queries
- [ ] Prosopite clean for F1–F3

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Generate | per remittance save (as today) | serial queue | double generation | `existing_commitment_ids` + unique folio per call |
| Recompute | per remittance (as today) | none | — | deterministic plan |
| Summary write | `update_column(:allocation_summary, …)` after the loop | none | last writer wins with the same plan | — |

**Reviewer checks**
- [ ] No email inside a transaction (unchanged)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `CapitalCallJob` (modified) | serial | call save | as today | — | serial | — |
| `CapitalRemittancesRecomputeFeesJob` (modified) | as today | Recompute Call | as today | — | — | — |
| `CapitalCommitmentRemittanceJob` (modified) | serial | commitment create | as today | — | serial | — |

**Reviewer checks**
- [ ] Running Generate or Recompute twice is harmless (E12)

---

## External Integrations

N/A — no third-party calls.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `FxRateResolver::MissingRate` | `CapitalCallAllocationInputs` | preview: rescued → message in the frame; `CapitalCallJob#generate`: `allocation_plan_or_report` logs and marks the run failed before any remittance is written; Recompute: rescued → "Recompute stopped for capital call …: <message>" notification | the resolver's message ("No USD→INR rate on or before 15/11/2026 in this fund's accepted sources …") | error log with call id |
| `ActiveRecord::RecordInvalid` on create | model | existing form flow | validation messages | — |

**Reviewer checks**
- [ ] No bare rescue that swallows errors

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | preview: `new?` on a call built for a policy-scoped fund; tab: `show?` |
| Tenant isolation | excluded ids validated against the call's own fund; Inputs queries scoped by call/fund |
| Secrets | none |
| Input / output sanitisation | ERB escaping; names never `html_safe` (E22) |
| Mass assignment | create-only exclusions; protected fields never permitted (X9) |

**Reviewer checks**
- [ ] A user from another entity cannot reach any figure via preview or tab (X6, X8)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none (D4 makes it new-calls-only) |
| Cron / schedules | none |
| Deploy order | migration → code → post-deploy `faq-import` (all) and `qa-checklist` (staging_in) |
| Rollback | revert code; columns are unused by old code and can stay |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused (E4, E11)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| F1 `features/fund/capital_call_exclusions.feature` (29) | jobs inline (test adapter) | fund / commitment (via `orig_folio_committed_amount_cents`) / account_entry / exchange_rate factories | `Given the Acme exclusions fund`, `Given earlier calls of "<key>=<cr>"` (an Upload call), `When an exclusions call "basis=…;excluded=C;cover=on" is created`, `Then the remittances are "<key>=<cr>"`, `Then the call shortfall is "…"`, `Then the breakdown of "<key>" is "…"` |
| F2 `features/fund/capital_call_exclusions_ui.feature` (13) | Playwright; Select2 picked by script + jQuery `change` | as F1 | form steps, preview/tab/card text checks, own query-count steps (blank page first, so background frame reloads aren't counted) |
| F3 `features/fund/capital_call_exclusions_journey.feature` (5) | `@rack_test` except E26 | as F1 + investor contacts | existing journey steps; `Noticed::Notification` recipients for notices and reminders |
| FS `features/security/capital_call_exclusions_security.feature` (5) | `@rack_test`; `ActionDispatch::Integration::Session` signed in through the form (as `bank_detail_change_steps.rb`) | second entity "Beacon Partners" | refused / allowed direct requests |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `CapitalCallAllocation` | service `.call` | funds/capital_calls | `.call(call)` | `CapitalCall.grid_totals` (call-level computation) |
| `CapitalCallAllocationInputs` | query object | funds/capital_calls | `.call(call)` | `FxRateResolver.lookup` |
| `CapitalCallAllocationCalculator` | pure function | funds/capital_calls | `.call(rows, cover:, cap:)` | — |
| `CapitalCallAllocationPlan` | value object | funds/capital_calls | `row`, `summary`, `top`, `breakdown_for` | `FxRateResolver` result |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `allocation_preview` | `allocation_preview?` → `new?` | `policy_scope(Fund).find` | see Controllers | excluded ids ⊂ fund | X6, X7 |
| `allocation` | `allocation?` → `show?` | `set_capital_call` (existing scoped load) | `page` | call scoped | X8 |
| `create` | `create?` | existing | + `excluded_commitment_ids`, `cover_shortfall` | validation | X9, X10 |
| `update` | `update?` | existing | exclusions stripped | — | E18 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13–15, 17, 19–22, 24 | N/A — no stored paths, files, hosts, credentials, flags, events, PII, email or inbound changes | — | — |
| 16 Enforce at the endpoint | `update` strips exclusion params | controller | E18 |
| 18 Second person on money | `APPROVAL_FIGURES` += exclusions, cover | `capital_call.rb` | review |
| 23 Front end | ERB escaping; Stimulus sets only `src` | `_allocation_table` | E22 |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` / `count` only; arrays use `present?` |
| Dedup in SQL, batch bulk operations | Applies | grouped sums; existing `find_each` loops kept |
| Select only needed columns on `account_entries` | Applies | ICP pluck of two columns |
| Screen dates via `l(...)` | Applies | no dates added except the FX error message (resolver formats it) |
| Date inputs via `f.date_field` | N/A | no date inputs added |
| Entity-scoped queries; Pundit on every action | Applies | Security Detail |
| MCP ontology | N/A | nothing exposed |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | F1–F3, FS |
| Rubocop clean incl. `IRM/RelationBlankPresent` | Applies | task in every phase |
| No query inside a row loop; Prosopite clean | Applies | plan built once per run |
| Screens copy the reference screen | Applies | design Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
