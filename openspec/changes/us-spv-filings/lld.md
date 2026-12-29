# US SPV Filings — Low-Level Design

> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md). Planning only.

## Contents

- [Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Transactions](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Review](#security-review) · [Configuration](#configuration-and-rollout) · [Test Plumbing](#test-plumbing) · [Pattern Conformance](#pattern-conformance) · [Security Detail](#security-detail) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- Own table instead of compliance duties ([design D1](design.md#d1-own-filing-table)).
- First sale proposed from signed copy `created_at`, counted only when confirmed ([D4](design.md#d4-first-sale-propose-then-confirm-user-decision)).
- Seed rules are unreviewed research ([state-rules-seed.csv](state-rules-seed.csv)).
- Sync may never modify a row that has proof.
- `FundPolicy#show?` is not used alone (it admits investors).

## File Map

Under `app/packs/funds/spv_filings/` unless a full path is given.

| Box | File | New/Mod | Responsibility |
|---|---|---|---|
| ① | `services/spv_first_sale.rb` | New | detect, change |
| ② | `services/spv_sales.rb`, `models/spv_sale.rb` | New | record sales + locations |
| ③ | `models/us_state_filing_rule.rb`, `controllers/us_state_filing_rules_controller.rb`, `policies/us_state_filing_rule_policy.rb`, views | New | rules |
| ③ | `lib/tasks/spv_filings.rake`, `data/state_rules_seed.csv` (copy of the change file) | New | `seed_rules`, dry run default; never overwrites an existing or reviewed rule |
| ④ | `services/spv_filing_sync.rb`, `services/us_business_day.rb`, `jobs/spv_filing_nightly_job.rb` | New | generate |
| ⑤ | `models/spv_filing.rb`, `models/spv_offering.rb`, `services/spv_filing_evidence.rb` | New | state + proof |
| ⑥ | `services/sec_edgar_client.rb`, `services/form_d_document.rb`, `services/spv_form_d_verification.rb`, `models/spv_filing_check.rb`, `jobs/spv_form_d_verify_job.rb`, `jobs/spv_form_d_sweep_job.rb` | New | verify |
| ⑦ | `controllers/spv_filings_controller.rb`, `controllers/spv_offerings_controller.rb`, `policies/spv_filing_policy.rb`, `policies/spv_offering_policy.rb`, `decorators/`, `views/` | New | screens |
| ⑦ | `notifiers/spv_filing_notifier.rb`, `mailers/spv_filing_mailer.rb`, `jobs/spv_filing_reminder_job.rb` | New | reminders |
| ⑦ | `app/packs/misc/events/services/fund_deadlines.rb`, events locale | Mod | filings source |
| ① | `app/packs/funds/funds/models/fund.rb` | Mod | three associations |
| ⑦ | fund page partial, `_company_menus.html.erb` | Mod | entry points |
| — | `config/routes/spv_filings.rb` (New), `config/routes.rb`, `config/schedule.rb`, `package.yml` | New/Mod | wiring |
| — | `db/migrate/*`, `db/schema.rb`, `db/schema_test.rb` | New/Mod | schema |

**Reviewer checks**
- [ ] Every class in the class diagram has a file
- [ ] Modified files match the design's approval table

## Schema Detail

| Column | Type | Limit | Null | Default | Notes |
|---|---|---|---|---|---|
| `funds.first_sale_date` | date | — | yes | — | no index: read per fund |
| `spv_offerings.cik` | string | 10 | yes | — | digits |
| `spv_sales.capital_commitment_id` | bigint | — | no | — | unique |
| `spv_sales.sold_on` | date | — | no | — | |
| `spv_sales.country_code`, `us_state_code` | string | 2 | yes | — | frozen once set |
| `spv_offerings.offering_amount_cents` | bigint | — | yes | — | nil = not compared |
| `spv_offerings.first_sale_source` | string | 10 | yes | — | `esign`, `manual` |
| `spv_offerings.first_sale_reason` | string | 500 | yes | — | |
| `spv_filings.kind` | string | 20 | no | — | `form_d`, `form_d_amendment`, `state_notice`, `state_renewal` |
| `spv_filings.state` | string | 2 | no | `""` | non-null so the unique key collides |
| `spv_filings.sequence` | integer | — | no | 1 | |
| `spv_filings.status` | string | 15 | no | `open` | `open`, `evidenced`, `verified`, `differs`, `not_required` |
| `spv_filings.accession_number` | string | 20 | yes | — | |
| `spv_filings.filed_by` | string | 10 | yes | — | `gp`, `counsel`, `partner` |
| `spv_offerings.proposed_first_sale_date`, `first_sale_alerted_on` | date | — | yes | — | |
| `spv_offerings.rejected_document_ids` | json | — | yes | — | |
| `spv_offerings.first_sale_confirmed_at` / `_by_id` | datetime / bigint | — | yes | — | |
| `us_state_filing_rules.required` | boolean | — | yes | — | nil = unknown |
| `us_state_filing_rules.*_note`, `filing_method` | string | 255 | yes | — | |
| `us_state_filing_rules.*_confidence` | string | 6 | yes | — | high, medium, low |
| `us_state_filing_rules.legal_reviewed_on` | date | — | yes | — | blank = pending |
| `spv_filings.due_assumed`, `not_required_manual`, `provisional` | boolean | — | no | false | |
| `spv_filing_checks.results` | json | — | no | — | |
| `us_state_filing_rules.state` | string | 2 | no | — | 50 states, DC, PR, VI, GU |
| `us_state_filing_rules.days_after_sale` | integer | — | no | 15 | 0–365 |
| `us_state_filing_rules.renewal_months` | integer | — | yes | — | |
| `us_state_filing_rules.fee_cents` | bigint | — | yes | — | USD |

- Uniqueness of a rule `(entity_id, state, effective_from)`: MySQL ignores null `entity_id` in unique indexes, so validate in the model under a lock.
- **Migration safety:** `funds` is small; nullable column, no backfill, reversible. New tables only otherwise. Do not migrate the dev DB from the side branch.

**Reviewer checks**
- [ ] Every unique rule is enforced
- [ ] Both schema files updated, unrelated drift not committed

## Method Contracts

| Method | Returns | Side effects | Idempotent |
|---|---|---|---|
| `SpvFirstSale.propose(fund)` | date or nil | proposal on offering; earlier-signature alert | yes |
| `SpvFirstSale.confirm(fund, user:, date:, reason:)` (also change) | Result | fund, offering, sync | yes |
| `SpvFirstSale.reject(fund, user:, reason:)` | Result | remembers document, re-proposes, sync | yes |
| `SpvSales.call(fund)` | `sales`, `unplaced` | upserts `spv_sales`, fills blanks only | yes |
| `SpvFilingSync.call(fund)` | created ids | rows, notification | yes (unique key + lock) |
| `UsStateFilingRule.pick(rules, entity_id, state, on)` | rule or nil | none | yes |
| `UsBusinessDay.roll(date)` | date | none | yes |
| `SpvFilingEvidence.call(filing:, user:, file:, filed_on:, filed_by:, accession:)` | Result | document, row, verify job | no — new document each time |
| `SecEdgarClient#submissions(cik)` / `#primary_doc(cik, accession)` | hash / string | HTTP | yes |
| `FormDDocument.parse(xml)` | struct | none | yes |
| `SpvFormDVerification.call(filing)` | check or `:unavailable`/`:not_found` | check row, status, alert | status yes; adds a row per successful compare |

**Reviewer checks**
- [ ] Every error is handled or listed below

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success / failure |
|---|---|---|---|
| `evidence` | `file, filed_on, filed_by, accession_number` | `update?` | stream / modal with error |
| `verify` | — | `update?` | stream "Checking…" |
| `not_required` | `reason` | `update?` | stream / alert |
| `spv_offering#update` | `cik, offering_amount` | `update?` | frame / 422 |
| `first_sale` | `decision (confirm, change, reject), date, reason` | `update?` | stream / alert |
| `close`, `refresh` | — | `update?` | stream |
| rules `create` | `state, required, days_after_sale, renewal_months, fee, fee_note, source_url, checked_on, effective_from` | `create?` | redirect / 422 |

- `entity_id` of a rule: support may create a default; a firm admin's row always takes their own entity — never a param.

**Reviewer checks**
- [ ] Breadcrumbs on every page action; lazy frame renders frame only

## Queries and Indexes

| Where | Query | Index |
|---|---|---|
| list | policy scope + `includes(:fund)` ordered by `due_on` | `(entity_id,status,due_on)` |
| investor counts | commitments grouped by fund and state, once per page | commitments fund index |
| signed copies | `Document.where(owner_type: "CapitalCommitment", owner_id: subquery, owner_tag: "Signed")` with source `esign_status="completed"`, `minimum(:created_at)` | documents owner index |
| nightly | `Fund.where(vehicle_type: "spv", market: "us").find_each` | sibling's index |
| sweep | filings with a CIK: open unfiled (`checked_at` > 7 days) or filed (> 30 days), `find_each` | status |

**Reviewer checks**
- [ ] No query inside a row loop; budgets asserted

## Transactions, Locking and Concurrency

| Operation | Transaction / lock | Race prevented |
|---|---|---|
| sync | `fund.with_lock` | button + nightly |
| evidence | transaction; `filing.lock!` | double click |
| verification | HTTP outside; `filing.lock!` to write | overlapping checks, double alert |

**Reviewer checks**
- [ ] No HTTP or mail inside a transaction

## Background Jobs

| Job | Queue | Trigger | Retry | Guard |
|---|---|---|---|---|
| `SpvFilingNightlyJob` | low | daily | per-fund rescue | unique key |
| `SpvFilingReminderJob` | low | daily | 3 | `reminded_on`, `first_sale_alerted_on` |
| `SpvFormDVerifyJob` | low | on save, button | 3, exponential; discard not found | 1/min |
| `SpvFormDSweepJob` | low | weekly | none; next run | stops on 403/429; 0.2 s between requests |

**Reviewer checks**
- [ ] Cron entries in `config/schedule.rb` and really loaded in deployed environments

## External Integrations

| Call | Path | Auth | Timeouts | Errors |
|---|---|---|---|---|
| submissions | `GET https://data.sec.gov/submissions/CIK{10}.json` | none; `User-Agent` from credentials | 5 s open, 15 s read | 404 `UnknownCik`; 403/429 `Throttled`; other `Unavailable` |
| document | `GET https://www.sec.gov/Archives/edgar/data/{int}/{18 digits}/primary_doc.xml` | same | same | same; parse `Unreadable` |

- Faraday; no redirects; response cap 5 MB.
- Only `filings.recent` is read (at least a year or 1,000 filings).
- Nokogiri strict, `NONET`, no `NOENT`.

**Reviewer checks**
- [ ] Only CIK and accession leave the app

## Error Mapping and Logging

| Exception | User sees | Logged |
|---|---|---|
| `Unavailable`, `Throttled` | "Could not reach the SEC. Nothing changed. Try again later." | warn with filing id |
| `UnknownCik` | "The SEC has no record for this CIK" | info |
| `Unreadable` | "The SEC record could not be read" | error tracker |
| no user agent configured | "SEC check is not set up here" | warn |

**Reviewer checks**
- [ ] No silent rescue

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `SpvFilingPolicy`/`SpvOfferingPolicy` delegate to `FundPolicy` after firm and not-investor tests; `Scope` = own entity, funds from `policy_scope(Fund)` |
| Tenant | `entity_id` readonly from fund |
| Secrets | none stored |
| Sanitisation | escaped output |
| Mass assignment | table above |

**Reviewer checks**
- [ ] Another firm's user cannot reach any record by any route

## Configuration and Rollout

| Item | Value |
|---|---|
| Credential | `sec_edgar.user_agent` per environment |
| Flag | none; only US SPVs are affected |
| Deploy order | sibling vehicle change → migrations → code → cron → seed rules |
| Rollback | remove cron and menu; tables can stay |

**Reviewer checks**
- [ ] Safe with no US SPV present

## Test Plumbing

| Feature | Stubs | Steps |
|---|---|---|
| `filings.feature`, `state_rules.feature` | clock travel; signed-copy documents | `features/step_definitions/spv_filing_steps.rb` |
| `verification.feature` | WebMock + `test/fixtures/edgar/` | same |
| `features/security/spv_filings.feature` | two firms | reuse tenant isolation steps |

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `SpvFilingSync` | service `.call` | `ComplianceDutyScheduler` |
| `SpvFilingEvidence` | service with Result | `ComplianceDutyComplete` |
| `SpvFiling` | model, `WithFolder`, `Trackable` | `ComplianceDuty` |
| `SpvFilingNotifier` | Noticed | `ComplianceNotifier` |
| jobs | idempotent Sidekiq | `ComplianceScheduleJob` |
| `SecEdgarClient` | plain client service | existing Faraday clients |

## Security Detail

| Action / job | Policy | Loaded through | Scenario |
|---|---|---|---|
| filings index/show | `index?`, `show?` | `policy_scope(SpvFiling)` | X7 |
| evidence, not_required | `update?` | scope then find | X7 |
| verify | `update?` | scope then find | X12 |
| offering actions | `update?` | `policy_scope(Fund).find` | X7 |
| rule create | `create?` | — | X4 |
| jobs | none (system) | id + entity | E4 |

| Item | Helper / rule | Covered by |
|---|---|---|
| 15 Hosts | constant hosts in client | X10 |
| 21 PII | checks hold issuer figures only | H10 |

## Project Rules Checklist

| Rule | Applies | How |
|---|---|---|
| `exists?`/`none?` | yes | cop |
| SQL dedup, batching | yes | `find_each`, `distinct` |
| `account_entries` | N/A | not read |
| Dates via `l`, email format | yes | |
| `f.date_field` | yes | filed date, first sale |
| Entity-scoped + Pundit | yes | above |
| MCP ontology | N/A | no tool added |
| Cucumber only, `TEST_ENV_NUMBER` | yes | |
| rubocop clean | yes | own files only |
| N+1 | yes | budgets |
| Reference screens | yes | design |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |

## Built differently from this plan

| Plan | Built | Why |
|---|---|---|
| Cron in `config/schedule.rb` | `config/initializers/sidekiq.rb` | That is where the app's Sidekiq cron jobs are loaded from |
| Menu entry in `_company_menus` | Sidebar, under SPVs | Beside the SPVs entry added by the vehicle change |
| Checks in each policy | `app/packs/funds/spv/services/spv_filing_access.rb`, used by the policies, menu, calendar and jobs | One rule for who sees filings. It also keeps the feature off until the tables exist |
| Associations on `Fund` | On the `SpvFund` concern | `fund.rb` itself is unchanged |
| User guide in `docs/user_guides` | [spv_filings_user_guide.md](spv_filings_user_guide.md) here | Guides there are shown to every firm |
| Migrations in `db/migrate` | [migrations/](migrations/) here, and by hand in both schema files | A pending migration stops the shared dev server. Move it when the branch is deployed |
| Filing documents under the fund's folder | Under `/SPV Filings` | Access granted on a fund folder is copied to everything below it, and investors never see filings |
| Search on the SPV's tab | None | A tab has a handful of rows; the Filings list has search |
| Non-accredited count compared with onboarding | Only the limit of 35 is checked | CapHive holds no such count yet |

## Manual SEC check (task 4.9), 2026-12-29

| Request | Client name sent | Answer |
|---|---|---|
| `data.sec.gov/submissions/CIK0000320193.json` | `Generic Form D reader` | 200; `accessionNumber`, `form`, `filingDate` are parallel arrays as `SecEdgarClient` reads them |
| `www.sec.gov/Archives/edgar/full-index/2026/QTR3/form.idx` | same | 403 "Undeclared Automated Tool" |

- **Not done:** reading a real `primary_doc.xml`. `www.sec.gov` answers only readers that name a contact mailbox (open question 6).
- Finish it once the mailbox is chosen: the `sec-contact-staging` post-deploy step, then Check again on one real filing.
