# Reporting Account Entries in Portfolio Reports — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/funds/portfolio-report-reporting-entries/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This adds to [design.md](design.md); it links to its
> pictures, decisions and worked examples instead of repeating them.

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

- **Company rows filter** — `parent_type: "Investor"`, `parent_id IN`, `capital_commitment_id: nil`;
  per-investor rows excluded ([D1](design.md#d1-company-figures-are-fund-level-rows-whose-parent-is-the-company)) — see [Queries and Indexes](#queries-and-indexes).
- **Fund rows = KYC's `fund_entries` read**, not the investor statement's `folio_id: nil`
  ([D2](design.md#d2-fund-figures-are-read-exactly-as-kyc-reads-them)).
- **Consolidated fund ids are plucked lazily** from the selected companies' investments up to the end
  date, so `company_data` (called directly by existing steps) works without `call` — see
  [Method Contracts](#method-contracts).
- **`fund_line` gains a `portfolio_company` argument** to look up the company's fields — the only
  signature change to existing private methods.
- **`order(:id)` + `select`** on both reads: deterministic "recorded last wins"
  ([D7](design.md#d7-id-order-the-type-recorded-last-wins)) and only the columns the fields need.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ②③ Figure reader, field builder | `app/packs/funds/portfolios/services/portfolio_reporting_figures.rb` | New | Two reads; group, add up, name, decorate |
| ④ Company report | `app/packs/funds/portfolios/services/portfolio_report_doc_generator.rb` | Modified | `add_fund_level_data` adds `reporting:` / `reporting_fund:` to each fund struct |
| ⑤⑥ Consolidated | `app/packs/funds/portfolios/services/portfolio_report_consolidated_doc_generator.rb` | Modified | `FundLine` / `FundTotal` gain `reporting`, `reporting_fund`; memoised `reporting_figures`; `fund_line` and `fund_total` fill them |
| Tests | `features/funds/reports/portfolio_report_reporting_entries.feature` | New | H1–H7, E1–E16 |
| Tests | `features/step_definitions/funds/portfolio_report_reporting_entries_steps.rb` | New | Figure setup table, read-count step, field checks |
| Post-deploy | `post_deploy_steps/portfolio-report-reporting-entries.md` | New | `qa-checklist` on `staging_in` |

**Reviewer checks**
- [ ] Every class in design.md's class diagram has a file here (`FundLine`/`FundTotal` live in the consolidated generator)
- [ ] The new service sits in `app/packs/funds/portfolios/services/`, beside the two generators
- [ ] `KycDocGenerator` and `SoaGenerator` are not in this list ([D4](design.md#d4-one-new-service-kyc-unchanged))

---

## Schema Detail

N/A — no tables or columns change.

---

## Method Contracts

**`PortfolioReportingFigures`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.new(entity_id:, fund_ids:, company_ids:, end_date:)` | Integer; Arrays of Integer; `Date` | instance | — | None (reads are lazy) | Yes |
| `#company(fund, portfolio_company)` | `Fund`, `Investor` | `TemplateDecorator(OpenStruct)`, empty when none | DB errors only | First call runs the company read | Yes |
| `#fund(fund)` | `Fund` | `TemplateDecorator(OpenStruct)`, empty when none | DB errors only | First call runs the fund read | Yes |
| `.fields(rows, fund)` | `AccountEntry` rows in id order, `Fund` | `Hash{String => TemplateDecorator(AccountEntry)}` | — | None | Yes |
| `.total(structs)` | `TemplateDecorator(OpenStruct)` list | `TemplateDecorator(OpenStruct)` | — | None | Yes |

- `.fields`: `rows.group_by { [name, entry_type] }` → per group
  `AccountEntry.new(name:, entry_type:, amount_cents: sum, fund:, reporting_date:)` → keyed by
  `template_field_name`; later groups overwrite earlier ones on the same key (E11).
- `.total`: for each field name across the structs, `amount_cents` added; `name`/`entry_type` from the
  first struct that has it; a struct without the name adds nothing (E12).
- `fund:` is the loaded `Fund`, so `amount` / `money_amount` use `fund.currency` with no query.

**`PortfolioReportDocGenerator`** (changed private method)

| Method | Change |
|---|---|
| `#add_fund_level_data(context, portfolio_company, start_date, end_date)` | Builds one `PortfolioReportingFigures(entity_id: portfolio_company.entity_id, fund_ids:, company_ids: [portfolio_company.id], end_date: end_date.to_date)` after `fund_ids`; each fund's `OpenStruct` gets `reporting:` and `reporting_fund:` |

**`PortfolioReportConsolidatedDocGenerator`** (changed private methods)

| Method | Change |
|---|---|
| `FundLine`, `FundTotal` | Two new members each: `reporting`, `reporting_fund` |
| `#reporting_figures` (new, private, memoised) | `PortfolioReportingFigures.new(entity_id:, fund_ids: <one pluck>, company_ids: @portfolio_companies.map(&:id), end_date: @end_date)` |
| `#add_funds(context, investments, fund_ids, ratios)` | Passes the company through to `fund_line` (company taken from `context[:portfolio_company].object`) |
| `#fund_line(fund, fund_investments, ratios, portfolio_company)` | New last argument; sets the two members |
| `#fund_total(funds, returns, custom_fields)` | `reporting: PortfolioReportingFigures.total(funds.map(&:reporting))`; `reporting_fund: first.reporting_fund` |

- The fund-id pluck: `PortfolioInvestment.where(portfolio_company_id: company_ids, investment_date: ..@end_date).distinct.pluck(:fund_id)` — the same rule `company_data` uses per company.

**Reviewer checks**
- [ ] `#company` / `#fund` never return `nil` (D9)
- [ ] `fund_line`'s new argument is passed from its only caller, `add_funds`
- [ ] `fund_total` adds no query (D6)
- [ ] Nothing here writes

---

## Controllers, Params and Responses

N/A — no controller actions.

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `PortfolioReportingFigures#company_rows` | `AccountEntry.where(entity_id:, fund_id: fund_ids, parent_type: "Investor", parent_id: company_ids, capital_commitment_id: nil, rule_for: "Reporting", reporting_date: end_date).order(:id).select(:id, :fund_id, :parent_id, :name, :entry_type, :amount_cents, :reporting_date)` | `idx_fund_id_and_entry_type_and_reporting_date` / `index_account_entries_on_fund_id` | ≤ ~30 names × companies × funds (hundreds) | One read, grouped by `[fund_id, parent_id]` in Ruby |
| `PortfolioReportingFigures#fund_rows` | `AccountEntry.fund_entries.where(entity_id:, fund_id: fund_ids, rule_for: "Reporting", reporting_date: end_date).order(:id).select(:id, :fund_id, :name, :entry_type, :amount_cents, :reporting_date)` | same | hundreds per fund and date | One read, grouped by `fund_id` |
| `#reporting_figures` (consolidated) | `PortfolioInvestment.where(portfolio_company_id:, investment_date: ..end_date).distinct.pluck(:fund_id)` | `portfolio_investments` portfolio company index | a few ids | One read per run |

- Budgets ([design Query budget](design.md#performance)): ≤ 2 `account_entries` reads per company
  report data (E14) and per consolidated run (E15).

**Reviewer checks**
- [ ] Both reads carry `entity_id`
- [ ] No read inside the fund loop of `add_fund_level_data` or the line loop of `add_funds`
- [ ] `select` lists every column `.fields` reads (`name`, `entry_type`, `amount_cents`, `reporting_date`, plus `fund_id` / `parent_id` for grouping)
- [ ] The new feature runs clean under `PROSOPITE=1` for this change's code

---

## Transactions, Locking and Concurrency

N/A — read only.

---

## Background Jobs

N/A — no new jobs; runs inside `PortfolioReportJob` → `PortfolioReportDocGenSilentJob` and the
consolidated part of the same run, unchanged.

---

## External Integrations

N/A — none.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ActiveRecord::StatementInvalid` / connection errors | `PortfolioReportingFigures` reads | Existing `DocGenJob#generate` rescue for that company; the consolidated part's existing rescue in `PortfolioReportJob` | That company's report (or the consolidated pages) missing; the run's existing summary lists the error | Existing `Rails.logger.error` lines |
| Missing figure / missing group key | Sablon lookup | Not an error: blank | Blank field | None |

**Reviewer checks**
- [ ] No new `rescue` in the service or the generators
- [ ] No figure lookup raises on a missing name

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged — report generation keeps its existing policies |
| Tenant isolation | Both reads filter `entity_id` (the company's) and fund ids from the company's own investments |
| Secrets | None |
| Input / output sanitisation | Amounts and names printed by Sablon as text |
| Mass assignment | None — no params |

**Reviewer checks**
- [ ] A fund id or company id from another entity cannot enter either read (ids come from the run's own records, plus `entity_id`)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — dormant until a template uses `reporting` / `reporting_fund` |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert; a template using the fields prints blanks after rollback, no data to clean |

**Reviewer checks**
- [ ] Safe with no template using the fields; safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/funds/reports/portfolio_report_reporting_entries.feature` | Template built per scenario by `date_fields_template` (portfolio date steps); docx read with `docx_text` | `:fund`, `:portfolio_investment`, `:investment_instrument` via "the Inflexor quarter data"; `AccountEntry.create!` directly (no factory) | `the fund recorded these reporting figures:` (table: for, name, type, crore, date, marked); `Company C also invested in the fund`; `a second fund "…" in which Company A invested`; `the report data shows …` / `the line of … shows …` / `the total of … shows …` for `reporting.<name>`; `building … reads account entries at most {int} times`; `… has no reporting field …` |

- Data-level scenarios call the existing "the company report data is built for …" and "the consolidated
  report data is built for …" steps (no document, seconds per scenario).
- H3, E9 use "a portfolio report with the template … showing the field …" + "the report is run for …";
  H7 uses the consolidated template step + "the consolidated pages are built for …" from
  `portfolio_report_date_formatting_steps.rb`; H7 needs a template with the field inside a
  `portfolio_companies:each(c)` / `c.funds:each(f)` loop — the builder gets a loop variant.
- Read counting: `ActiveSupport::Notifications.subscribed` on `sql.active_record`, counting `SELECT`s whose SQL mentions `account_entries`.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `PortfolioReportingFigures` | Service (plain Ruby, memoised reads) | funds/portfolios | `.new`, `#company`, `#fund`, `.fields`, `.total` | `PortfolioInvestmentsAsOf`; grouping from `KycDocGenerator#add_reporting_entries` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| None new | — | — | — | Reads filtered by `entity_id` and own fund/company ids | — |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths and merge fields | Keys from `AccountEntry#template_field_name`; values read by Sablon through `TemplateDecorator` (existing M27 guard) | `portfolio_reporting_figures.rb` | E16 |

Items 14–24: not applicable (no files, hosts, privileged actions, money approvals, flags, events, PII, emails, UI, inbound).

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Rows are loaded arrays; no relation predicates |
| Dedup in SQL (`distinct.pluck`), batch bulk operations | Applies | Fund-id pluck uses `distinct.pluck` |
| Select only needed columns when loading many `account_entries` | Applies | `select(...)` on both reads |
| Screen dates via `l(...)`; emails `Mon dd, yyyy`; no human-format `strftime` | N/A | No dates displayed |
| Date inputs use `f.date_field` / `date_field_tag` | N/A | No forms |
| Every query entity-scoped; Pundit on every action | Applies | `entity_id` on both reads; no new action |
| MCP tool surfaces only via the ontology YAML | N/A | No MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One new feature file |
| `bundle exec rubocop` clean, including `IRM/RelationBlankPresent` | Applies | Task in every phase |
| No query inside a row loop; Prosopite clean | Applies | Two reads before the loops; E14, E15 |
| Screens copy the reference screen | N/A | No screens |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
