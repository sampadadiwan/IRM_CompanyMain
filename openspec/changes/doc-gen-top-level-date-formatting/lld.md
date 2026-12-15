# Configurable Top-Level Date Fields in Document Templates — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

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
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **Scope: seven generators.** `PortfolioReportDocGenerator` shipped first (commit `7b44b9c79e`);
  this pass adds `PortfolioReportConsolidatedDocGenerator`, `CapitalCommitmentDocGenerator`,
  `CapitalDistributionPaymentDocGenerator`, `CapitalRemittanceDocGenerator`, `SoaGenerator`,
  `KycDocGenerator` and `FundDocGenerator` — see the table in
  [design.md Overview](design.md#overview) for each one's `start_date`/`end_date`.
- **Template Check stays in step:** commitment, KYC and fund dates are added inside the builders
  `TemplateContextRegistry` calls (`context_for` / `prepare_context`), so the record check reads
  the same `dates` generation merges ([design.md Decision #9](design.md#design-decisions)).
- **Module function:** `top_level_dates_context` becomes a `module_function`, so the new call
  sites — one of them a class method — call `DocGeneratorHelper.top_level_dates_context(...)`
  without including the module (Decision #10). The included copy becomes private; the portfolio
  generator's implicit call is unaffected.
- **Implementation base:** `doc-gen-date-format` is unmerged and far behind `main`. Implement
  on a fresh branch off `main`, carrying over only its `TemplateDecorator` (`date_as_` branch)
  and `DocGeneratorHelper` (`TopLevelDates` + `top_level_dates_context`) changes — not its five
  generator call sites. Re-apply them against `main`'s current `template_decorator.rb`, which
  has moved on since.
- The new `date_as_` prefix is kept structurally separate from the existing `date_format_`
  prefix rather than extending it, to avoid ambiguously splitting an attribute name from a
  style suffix inside one prefix — see [Method Contracts](#method-contracts) and
  [design.md Design Decision #2](design.md#design-decisions).
- Portfolio report: `start_date`/`end_date` reach the generator as `PortfolioReportJob` arguments (the report
  period from the generate form) and are converted with `.to_date` before being wrapped. Both are
  always present in this flow — the form pre-fills the start date and the job rejects
  `start_date > end_date`.
- The generator's existing `current_date` key (`dd/mm/yyyy`) is untouched; the new `dates:` key
  sits beside it.
- The named-style table uses raw `strftime` patterns, not `I18n.l` locale symbols — verified
  this doesn't trip any RuboCop rule; see [Project Rules Checklist](#project-rules-checklist).
  So named and custom styles render identically on every deployment. Only the no-style form
  (`date_format_<attr>` / `date_as_<attr>`) goes through `I18n.l(..., format: :day_month_year)`
  and therefore follows `APP_LOCALE`: `en` → `"%d %B %Y"` ("30 September 2026"; production
  India, and the Cucumber test env, which sets no `APP_LOCALE`), `en-US` → `"%B %d, %Y"`
  ("September 30, 2026"; production US and both staging environments).
- `us` and `global` use `%-d` (no leading zero) — the old branch used `%d`, which gave "July 01,
  2026". `iso`, `short`, `banking` and the DSL `d` token keep `%d`. All patterns were checked in
  Ruby over 8 dates (1st/2nd/23rd/11th/12th/21st days, 29 Feb 2000): every output matches the
  spec.
- `ordinal`/`legal` styles reuse the existing `ApplicationHelper#ordinal` day-suffix helper
  (called as `ApplicationController.helpers.ordinal` — the decorator's `h` proxy is whatever view
  context Draper last set on the thread and, in a job, may lack app helpers; the first Cucumber run
  failed with `undefined method 'ordinal'` through `h`) rather than reimplementing ordinal-day math, but build the
  month/year portion directly rather than delegating to `ApplicationHelper#date_with_ordinal`
  — that helper's `:month_year` locale format is abbreviated (`"%b %Y"`), which would make
  `ordinal` show a different month format than `legal` instead of differing only by the comma.
- Rendered-text assertions are now possible: the portfolio report features already have a
  `docx_text(path)` helper and the `portfolio_report_template.docx` fixture, so the per-style
  checks previously deferred are in scope. The test template is built per scenario from that
  fixture (body replaced by one `<field>: «field»` line per field), so no binary fixture is added — see [Test Plumbing](#test-plumbing).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| core/documents pack | `app/packs/core/documents/helpers/doc_generator_helper.rb` | Modified | Add `TopLevelDates` struct and `top_level_dates_context(end_date:, start_date: nil, today: Time.zone.today)` |
| core/base pack | `app/packs/core/base/decorators/template_decorator.rb` | Modified | Add `date_as_` branch to `method_missing`, add `"date_as_"` to `METHODS_START_WITH`, add the DSL token and named-format tables |
| funds/portfolios | `app/packs/funds/portfolios/services/portfolio_report_doc_generator.rb` | Modified | Add `include DocGeneratorHelper`; in `generate`, `context.merge!(top_level_dates_context(end_date: end_date.to_date, start_date: start_date&.to_date))` next to the existing `current_date` key |
| core/documents pack | `app/packs/core/documents/helpers/doc_generator_helper.rb` | Modified (this pass) | `module_function :top_level_dates_context` |
| funds/portfolios | `app/packs/funds/portfolios/services/portfolio_report_consolidated_doc_generator.rb` | Modified | In `call`, merge `DocGeneratorHelper.top_level_dates_context(end_date: @end_date, start_date: @start_date)` into the context (both already `Date`s via `to_date`) |
| funds/capital_commitments | `app/packs/funds/capital_commitments/services/capital_commitment_doc_generator.rb` | Modified | In `self.context_for`, merge `DocGeneratorHelper.top_level_dates_context(end_date: capital_commitment.commitment_date)` |
| funds/capital_distribution_payments | `app/packs/funds/capital_distribution_payments/models/capital_distribution_payment_doc_generator.rb` | Modified | In `base_context`, merge `DocGeneratorHelper.top_level_dates_context(end_date: capital_distribution_payment.payment_date)` |
| funds/capital_remittances | `app/packs/funds/capital_remittances/models/capital_remittance_doc_generator.rb` | Modified | In `base_context`, merge `DocGeneratorHelper.top_level_dates_context(end_date: capital_remittance.remittance_date)` |
| funds/capital_commitments | `app/packs/funds/capital_commitments/services/soa_generator.rb` | Modified | After `@context` is built in `generate`, merge `DocGeneratorHelper.top_level_dates_context(end_date: Time.zone.parse(end_date).to_date, start_date: Time.zone.parse(start_date).to_date)` (its dates are strings) |
| core/investor_kycs | `app/packs/core/investor_kycs/services/kyc_doc_generator.rb` | Modified | In `prepare_context`, merge the same call with its string `start_date`/`end_date` parsed |
| funds/funds | `app/packs/funds/funds/services/fund_doc_generator.rb` | Modified | In `prepare_context`, merge `DocGeneratorHelper.top_level_dates_context(end_date: end_date&.to_date, start_date: start_date&.to_date)` (either may be `nil` or a string) |
| documents (tests) | `features/documents/doc_gen_date_fields.feature` | New | One scenario per document type: E6–E12, plus E13 (record check) |
| documents (tests) | `features/step_definitions/documents/doc_gen_date_fields_steps.rb` | New | Creates each document type's template from the shared builder (`date_fields_template`), calls the generator as its job does, asserts the generated text; runs `TemplateRecordCheck` for E13 |
| funds (tests) | `features/funds/reports/portfolio_report_date_formatting.feature` | New | One data-table scenario for H1–H13, E2, E4; scenarios for E1, E3 and E5; a Scenario Outline for X1–X3 |
| funds (tests) | `features/step_definitions/funds/portfolio_report_date_formatting_steps.rb` | New | Builds the test template from `portfolio_report_template.docx` with the fields a scenario lists; runs `PortfolioReportJob` for a period and run date; asserts each `<field>: <text>` line with the existing `docx_text` helper |

**Reviewer checks**
- [ ] Every class in [design.md's Class Diagram](design.md#class-diagram) has a row here
- [ ] Exactly the seven generators in design.md's Overview merge `top_level_dates_context`; the
      seven listed as not covered are untouched
- [ ] Commitment, KYC and fund dates are added inside the builders the Template Check shares
- [ ] Files stay within their existing pack (`app/packs/<domain>/<sub_domain>/...`); no new pack
      is introduced for a 2-file addition

---

## Schema Detail

N/A — no database tables or columns change (see [design.md Data Model](design.md#data-model)).

---

## Method Contracts

**`DocGeneratorHelper`** (Module; `top_level_dates_context` is a `module_function` — included by
`PortfolioReportDocGenerator`, called as `DocGeneratorHelper.top_level_dates_context` elsewhere)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `top_level_dates_context(end_date:, start_date: nil, today: Time.zone.today)` | `end_date` (`Date` or `nil` — keyword required, value may be `nil` for a fund document with no period), `start_date` (`Date` or `nil`), `today` (`Date`, defaults to current) | `Hash` — `{ dates: <TemplateDecorator-wrapped TopLevelDates> }` | None | None — pure construction, no queries | Yes |

**`TopLevelDates`** (`Struct`, `keyword_init: true`, defined alongside `AccountEntryBreakdown` in
`doc_generator_helper.rb`)

| Member | Type | Notes |
|---|---|---|
| `start_date` | `Date` (nil-tolerant) | The report period's start date; always set in the portfolio report flow |
| `end_date` | `Date` | The report period's end date |
| `today` | `Date` | Always `Time.zone.today` at generation time |

**`TemplateDecorator`** (new surface only — existing methods and the existing `date_format_`
branch are unchanged)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `date_as_<style>_<attr>` (dynamic, dispatched via `method_missing`; style first, the date field name always last) | none — values come from the decorated `TopLevelDates` or from the decorated record's own date columns | `String` if the attribute's value is present; `nil` if the attribute is a known member but its value is `nil` | Wrapped `StandardError` (the class's existing `rescue StandardError => e ... raise msg` pattern at the end of `method_missing`) when `<attr>` isn't one of `start_date`/`end_date`/`today` (on `dates`) or a date or date-and-time column of the decorated record, or `<style>` is neither a valid DSL token run nor a known named style | None | Yes |

Attribute/style resolution (pins the exact behavior of the flowchart in
[design.md Decision Flows](design.md#decision-flows)). The date field name is always the
**trailing** segment, so resolution matches from the end of the remainder, not the start:

1. Strip the `date_as_` prefix from the method name → `remainder`.
2. The candidate dates are `start_date`, `end_date`, `today` when the decorated object is not a
   record, or the names of the record's date and date-and-time columns (`columns_hash`, type
   `:date` or `:datetime`) when it is an `ActiveRecord::Base`. Longest name first, so a name that
   ends another (`date` and `due_date`) cannot take its place. For each: if `remainder == attr` → no style (`nil`), same as
   `date_format_<attr>` (H12); if `remainder.end_with?("_#{attr}")` → `style = remainder with that
   trailing "_#{attr}" removed`. First match wins. A remainder of `_<attr>` gives style `""`,
   which is a blank style, not "no style" (X3).
3. No attribute matched → raise (unrecognized date field).
4. `style` matched → resolve against the two tables below, in order: DSL first, named second.
   The style is split with `split("_", -1)`, so a stray or doubled underscore leaves an empty code
   that matches nothing, and at least one code is required. Neither matches → raise
   (unrecognized date style; a blank style is named `(blank)`). X3

DSL token table (single-letter, underscore-joined, underscore renders as a literal space):

| Token | `strftime` directive | Meaning |
|---|---|---|
| `d` | `%d` | Day of month, zero-padded |
| `m` | `%m` | Month number, zero-padded |
| `b` | `%b` | Month, abbreviated name |
| `B` | `%B` | Month, full name |
| `y` | `%y` | Year, 2-digit |
| `Y` | `%Y` | Year, 4-digit |

`NAMED_DATE_FORMATS` table:

| Name | Mechanism | Pattern / delegate |
|---|---|---|
| `us` | `strftime` | `"%B %-d, %Y"` (unpadded day: "July 1, 2026") |
| `global` | `strftime` | `"%-d %B %Y"` (unpadded day: "1 July 2026") |
| `iso` | `strftime` | `"%Y-%m-%d"` |
| `short` | `strftime` | `"%d/%m/%Y"` |
| `banking` | `strftime` | `"%d-%b-%y"` |
| `period` | `strftime` | `"%B %Y"` |
| `ordinal` | build directly | `"#{ApplicationController.helpers.ordinal(date_val.day)} #{date_val.strftime('%B')} #{date_val.year}"` |
| `legal` | build directly | `"#{ApplicationController.helpers.ordinal(date_val.day)} #{date_val.strftime('%B')}, #{date_val.year}"` |

**Reviewer checks**
- [ ] No error raised by the `date_as_` branch is rescued inside any of the seven generators —
      it must reach `DocGenJob`'s per-model error handling (and, for portfolio reports,
      `PortfolioReportJob`'s run summary) — see [Error Mapping and Logging](#error-mapping-and-logging)
- [ ] A valid attribute with a `nil` value returns `nil`, not an exception
- [ ] DSL resolution is attempted before named-style resolution, matching design.md's flowchart

---

## Controllers, Params and Responses

N/A — no controller actions or routes are added. Every document keeps its existing entry point
and job, unchanged.

---

## Queries and Indexes

N/A — no new database queries. Periods are the job arguments the generator already holds; record
dates (`commitment_date`, `payment_date`, `remittance_date`) are columns of the record the
generator already loaded; `today` is `Time.zone.today`. Nothing new is `SELECT`ed.

---

## Transactions, Locking and Concurrency

N/A — no multi-row writes, no concurrent mutation. Document generation remains read-only with
respect to these date values.

---

## Background Jobs

N/A — no new jobs, queues, or cron entries. Every doc-gen job (`PortfolioReportJob`,
`CapitalCommitmentDocJob`, `CapitalDistributionPaymentDocJob`, `CapitalRemittanceDocJob`,
`CapitalCommitmentSoaJob`, `KycDocGenJob`, `FundDocGenJob`) is unchanged.

---

## External Integrations

N/A — no third-party API calls are added.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `StandardError`: unrecognized `date_as_` field (e.g. `reporting_date` isn't `start_date`/`end_date`/`today`, or `committed_amount` is not a date column of the record) | `TemplateDecorator#method_missing`, `date_as_` branch, attribute-match step | `TemplateDecorator`'s existing `rescue StandardError => e ... raise msg`, then through Sablon to `DocGenJob#generate`'s per-model error collection in `PortfolioReportDocGenSilentJob`; `PortfolioReportJob#company_documents` folds it into `@errors` and carries on with the other companies | That company's report is missing from the run (and from the combined document); the run's single summary notification lists the error naming the bad field. Same surface any other bad template field already has in this flow | `Rails.logger.error` (existing lines in the decorator rescue and the silent job) — no new alert channel |
| `StandardError`: unrecognized date style (e.g. `xyz` in `date_as_xyz_today`, `Y_` in `date_as_Y__end_date`, blank in `date_as__end_date`) | Same branch, style-match step | Same | Same, naming the bad style (`(blank)` for a blank one) | Same |
| Either of the above, in a fund or investor document | Same | Same rescue, then `DocGenJob#generate`'s existing `rescue Exception` for that record | "Error generating <template> for <record> …" notification and the existing doc-gen error email; no document for that record | Existing `log_generation_error` |
| Either of the above, in the Template Check's record check | `TemplateRecordCheck` evaluating the field | Its existing per-field rescue | The field is listed as "could not be evaluated" | None new |

**Reviewer checks**
- [ ] No bare `rescue => e` is added anywhere in this change — both new failure modes go
      through the class's single existing `rescue StandardError => e ... raise msg`, so nothing
      is silently swallowed
- [ ] Error messages name the offending field/style text, so a template author's mistake is
      identifiable from the summary notification alone

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged — no new controller/route; each document's generation is still gated by its existing controller's Pundit checks |
| Tenant isolation | Unchanged — the dates are the requesting user's own period inputs or a date column of the record the generator already loaded for its own entity; `TopLevelDates` performs no query |
| Secrets | N/A |
| Input / output sanitisation | Two inputs: (1) the merge-field name, sourced from the Word template — the same trust boundary every existing `TemplateDecorator` prefix already has; (2) the form's start/end dates, already checked by the job (`start_date > end_date` is rejected) and only ever passed through `.to_date` and `strftime`. The new branch never interpolates into SQL (contrast with `where_`/`compare_`, which have `safe_filter_column` for exactly that reason) and never shells out |
| Mass assignment | N/A |

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None — no new configuration |
| Feature flag | None — dormant until a template is edited to reference a new field; safe to deploy unused |
| Cron / schedules | N/A |
| Deploy order | Single deploy — code only, no migration |
| Rollback | Revert the deploy. A template already edited to use `dates.*` fields would no longer have a `dates` context key until redeployed forward. Nothing is persisted, so no data cleanup is needed |

**Reviewer checks**
- [ ] Safe to deploy with zero templates using the new fields, and safe to roll back with no
      cleanup step

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/funds/reports/portfolio_report_date_formatting.feature` | Template built per scenario from `portfolio_report_template.docx` (no new binary fixture); time frozen with `travel_to`; dates passed as text, as the form sends them; no extract and generate-missing off, so no LLM call | Existing portfolio company step (`portfolio companies ... are created in that order`) | `a portfolio report with the template ... showing:` / `... showing the field ...`; `the report is run for ... from ... to ... on ...`; `the ... report for ... shows ...` (table or single line); `the combined ... document shows ... N times`. Reuses `has no ... report document`, `the completion message says ...`, `the completion message is an error` |
| `features/documents/doc_gen_date_fields.feature` | Same per-scenario template builder; the generator is called directly with the arguments its job passes (as `generated_document_name_steps.rb` already does); record dates set to 2026-09-30 before generating; time frozen at 2026-09-30 | Existing fund / commitment / KYC / capital call / distribution setup steps | `the <type> template ... shows the fields ...`; `the <type> document is generated ...`; `the generated <type> document shows ...` (blank fields compared after trimming); E13: `the record check of ... for the commitment ...` via `SablonFieldReader` + `TemplateRecordCheck` |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | N/A | `TopLevelDates` is a `Struct`, not an `ActiveRecord::Relation`; no relation `blank?`/`present?` call is introduced |
| Dedup in SQL (`distinct.pluck`), batch bulk operations (`find_each`/`in_batches`) | N/A | No bulk database operation is added |
| Select only needed columns when loading many `account_entries`; no speculative `includes` of big associations | N/A | This change touches no `account_entries` loading |
| Screen dates via `l(...)`; emails render `Mon dd, yyyy` via `EmailDateLocalization`; no human-format `strftime` | N/A | This rule targets screen views and mailer views. Doc-gen `.docx` output is neither, and raw `strftime` with human-readable patterns is the existing convention in this pipeline (`portfolio_report_doc_generator.rb`'s own `current_date`). No RuboCop cop enforces it |
| Date inputs use `f.date_field` / `date_field_tag`; JS dates via `locale_date_format.js` | N/A | No form input is added |
| Every query entity-scoped; Pundit `authorize`/`policy_scope` on every action | N/A | No new controller action or query is added |
| MCP tool surfaces changed only via the ontology YAML | N/A | No MCP tool surface is touched |
| Cucumber only (no RSpec); `TEST_ENV_NUMBER=$RANDOM` on every run | Applies | New tests are Cucumber-only, run as `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/reports/portfolio_report_date_formatting.feature` |
| `bundle exec rubocop` clean, including the `IRM/RelationBlankPresent` cop | Applies | `bundle exec rubocop` clean on `doc_generator_helper.rb`, `template_decorator.rb`, the seven generators and both new step files |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
