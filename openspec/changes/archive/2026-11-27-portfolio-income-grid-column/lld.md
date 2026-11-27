# Portfolio Income Column on the Holdings Table — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/funds/portfolio-holdings-income-column/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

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

- Column goes in `ADDITIONAL_COLUMNS`, not `STANDARD_COLUMNS` — that is what keeps defaults and the transactions grid unchanged ([D1](design.md#d1-optional-column-not-standard), [D2](design.md#d2-holdings-table-only)).
- The model includes `RansackerAmounts` **twice**; `portfolio_income` goes in the second (line ~192) list only — see [Method Contracts](#method-contracts).
- `ransackable_attributes` gets `portfolio_income` (the ransacker name), not `portfolio_income_cents`.
- No decorator method: relies on `RansackTableRow`'s `Money` branch ([D4](design.md#d4-no-decorator-method)).
- Cashflows in tests use blank tag → `before_save` sets "Actual"; non-Actual uses tag "Projected".

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ③ Holding column list | `app/packs/funds/portfolios/models/aggregate_portfolio_investment.rb` | Modified | `ADDITIONAL_COLUMNS` entry; `COLUMN_HELP` entry |
| ⑤ Sort rule | `app/packs/funds/portfolios/models/aggregate_portfolio_investment.rb` | Modified | 2nd `RansackerAmounts` fields; `ransackable_attributes` |
| Tests | `features/fund/portfolio_income_column.feature` | New | H1–H3, E1–E6, X1 |
| Tests | `features/step_definitions/portfolio_income_column_steps.rb` | New | Holdings/cashflow setup, cell, order, offered/not-offered steps |

Unchanged and relied on: `GridColumnOptions`, `GridColumnsSave`, `RansackTableHeader`, `RansackTableRow`, `AggregatePortfolioInvestmentList`, `PortfolioCashflow`.

**Reviewer checks**
- [ ] Only one app file changes
- [ ] `PortfolioInvestment` and its AG grid files are untouched
- [ ] No `STANDARD_COLUMNS*` / `INVESTOR_TAB_STANDARD_COLUMNS` constant changes

---

## Schema Detail

N/A — `aggregate_portfolio_investments.portfolio_income_cents` (decimal 20,2, default 0.0) already exists; no migration.

**Reviewer checks**
- [ ] `db/schema.rb` and `db/schema_test.rb` are not in the diff

---

## Method Contracts

**`AggregatePortfolioInvestment`** (Model)

| Method / constant | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `ADDITIONAL_COLUMNS` | — | adds `"Portfolio Income; num-col" => "portfolio_income; num-col"` (last entry) | — | — | Yes |
| `COLUMN_HELP` | — | adds `"portfolio_income" => "Cash received from this holding (dividends, interest…): Actual cashflows only"` | — | — | Yes |
| `ransacker :portfolio_income` (via `RansackerAmounts.new(fields: [..., "portfolio_income"])`) | `v` formatted `to_d` | `Arel.sql("aggregate_portfolio_investments.portfolio_income_cents / 100.0")` | — | — | Yes |
| `.ransackable_attributes` | `_auth_object` | adds `"portfolio_income"` (alphabetical order kept) | — | — | Yes |
| `#portfolio_income` (existing, `monetize`) | — | `Money` in fund currency | — | — | Yes |

**Reviewer checks**
- [ ] The first `RansackerAmounts` include (line ~14) is left as is; adding to the second is enough because the later ransacker definition wins
- [ ] Ransacker expression references only the model's own column

---

## Controllers, Params and Responses

N/A — no controller or action changes. Sorting uses the existing `q[s]` on `AggregatePortfolioInvestmentsController#index`; the columns save uses the existing `GridViewPreferences` save.

**Reviewer checks**
- [ ] No controller file in the diff

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `AggregatePortfolioInvestmentList#call` with `q[s]=portfolio_income desc` | `policy_scope(...).where(fund_id:).order(portfolio_income_cents / 100.0 DESC)` | `fund_id` (existing); order on expression, no index needed | ≤ a few hundred per fund, paginated | Existing |
| `RansackTableRow` cell | none — attribute read | — | per row | — |

**Reviewer checks**
- [ ] No new query per row (Prosopite clean on the feature)
- [ ] Sort still applied to the policy-scoped relation

---

## Transactions, Locking and Concurrency

N/A — no writes added.

**Reviewer checks**
- [ ] None

---

## Background Jobs

N/A — no jobs.

**Reviewer checks**
- [ ] None

---

## External Integrations

N/A — none.

**Reviewer checks**
- [ ] None

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Unoffered key on save (not an exception; validation error) | `GridColumnsSave` | existing 422 response | "aggregate_portfolio_investment.portfolio_income cannot be added" (X1) | No |
| `SafeAttributePath::Refused` | `RansackTableRow` | existing | n/a — `portfolio_income` is a valid segment | Existing |

**Reviewer checks**
- [ ] No new rescue blocks

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged: index `policy_scope`; columns save `GridViewPreferencePolicy#inline_columns?` |
| Tenant isolation | Rows loaded through existing policy scope; columns stored on the firm's form type |
| Secrets | N/A — none |
| Input / output sanitisation | Money string escaped by ERB; no `html_safe` |
| Mass assignment | N/A — no params added |

**Reviewer checks**
- [ ] A user of another entity sees neither the rows nor the saved columns (existing isolation feature still green)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — opt-in by adding the column |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the commit; any saved `portfolio_income` preference then renders via `SafeAttributePath` (attribute still exists) — or remove it in the panel |

**Reviewer checks**
- [ ] Safe to deploy with the column unused, and to roll back with it saved

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/fund/portfolio_income_column.feature` | Redis up (fund creation) | existing portfolio steps (`there is an existing portfolio company`, `there is an investment instrument…`, `there are {string} portfolio investments {string}`) | see below |

New steps in `features/step_definitions/portfolio_income_column_steps.rb`:

| Step | Purpose |
|---|---|
| `Given the holding {string} has Actual cashflows {string}` | `PortfolioCashflow.create!` with blank tag (→ Actual), `|`-separated amounts |
| `Given the holding {string} has a {string} cashflow of {string}` | Non-Actual cashflow (tag e.g. "Projected") |
| `When I open the holdings table of the fund` | visit `aggregate_portfolio_investments_path(fund_id:, grid_only: true)` |
| `When I sort the holdings table by {string} {string}` | visit with `q[s]=<key> <dir>` |
| `Then the holding {string} should show {string} under {string}` | cell lookup by heading index |
| `Then the holdings table rows should be in the order {string}` | company order check |
| `Then {string} should be offered in Add a column` / `should not be offered…` | options of `#grid_columns_add` |
| `Then Configure Grids should (not) offer {string}` | Configure Grids option list |

Reused from `grid_columns_inline_settings_steps.rb`: `my firm's {string} columns are {string}`, `my firm has no saved {string} columns`, `I open the columns panel`, `I add the column {string}`, `I save the columns`, `the {string} table headings should be/include {string}`, `I open Configure Grids for my firm's {string} form type`, `I save the {string} columns {string} directly`, `the columns save should be refused with {string}`, `I am signed in as a plain employee of my firm`.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `AggregatePortfolioInvestment` (changed) | Model constants + ransacker | funds/portfolios | `ADDITIONAL_COLUMNS`, `ransackable_attributes` | `PortfolioInvestment::ADDITIONAL_COLUMNS`, existing `fmv` ransacker |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| None new | — | — | — | — | existing `features/security/grid_columns_inline_settings_isolation.feature` |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | `SafeAttributePath.read(model, "portfolio_income", context: "grid column")` (existing call) | `app/packs/core/components/ransack_table_row.html.erb` | H1 |
| 16 Enforce at the endpoint | `GridColumnOptions#allowed_key?` in `GridColumnsSave` | `app/packs/misc/grid_view_preferences/services/grid_columns_save.rb` | X1 |
| 5 Injection (Ransack allowlist) | explicit `ransackable_attributes` entry | `aggregate_portfolio_investment.rb` | H2, E2 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | No relation code |
| Dedup in SQL, batch bulk operations | N/A | No bulk work |
| Select only needed columns for `account_entries` | N/A | Not touched |
| Screen dates via `l(...)` | N/A | No dates shown |
| Date inputs | N/A | No inputs |
| Entity-scoped queries; Pundit on every action | Applies | Existing scope/policies, no new actions |
| MCP tool surfaces via ontology YAML | N/A | LP assistant already reads `portfolio_income_cents`; no tool change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One new feature |
| `rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | Run on the model and step file |
| No query in a row loop; `PROSOPITE=1` clean | Applies | Cell reads a column |
| Screens copy the reference screen | N/A | No screen layout change |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
