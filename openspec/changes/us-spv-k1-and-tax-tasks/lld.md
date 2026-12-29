# US SPV K-1 Delivery and Tax Tasks — Low-Level Design

> **Companions:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md). Planning only. Only what the design does not already say.

## Contents

- [Review Summary](#review-summary) · [File Map](#file-map) · [Schema Detail](#schema-detail) · [Method Contracts](#method-contracts) · [Controllers](#controllers-params-and-responses) · [Queries](#queries-and-indexes) · [Transactions](#transactions-locking-and-concurrency) · [Jobs](#background-jobs) · [Integrations](#external-integrations) · [Errors](#error-mapping-and-logging) · [Security Review](#security-review) · [Configuration](#configuration-and-rollout) · [Tests](#test-plumbing) · [Patterns](#pattern-conformance) · [Security Detail](#security-detail) · [Project Rules](#project-rules-checklist) · [Sign-off](#sign-off)

## Review Summary

- Visibility rests on one policy ([D1](design.md#d1-document-owned-by-the-tax-document)). Review `SpvTaxDocumentPolicy` first.
- `SpvFilingSync` must be scoped to securities kinds **before** any tax row is created ([D2](design.md#d2-tax-tasks-are-filings)).

**Reviewer checks**
- [ ] Both points agreed

## File Map

| Box | File | New/Mod |
|---|---|---|
| ① | `funds/spv_tax/services/import_spv_tax_docs.rb`, `import_spv_tax_docs_service.rb` | New |
| ① | `misc/import_uploads/models/import_upload.rb` | Mod |
| ② | `funds/spv_tax/models/spv_tax_document.rb`, `services/spv_tax_release.rb` | New |
| ③ | `models/spv_tax_consent.rb`, `policies/spv_tax_document_policy.rb`, `policies/spv_tax_consent_policy.rb` | New |
| ④ | `services/spv_tax_delivery.rb`, `services/spv_tax_opens.rb` | New |
| ⑤ | `funds/spv_filings/models/us_tax_rule.rb`, `policies/us_tax_rule_policy.rb`, `controllers/us_tax_rules_controller.rb`, `data/tax_rules_seed.csv` | New |
| ⑥ | `funds/spv_filings/services/spv_tax_task_sync.rb` | New |
| ⑥ | `spv_filing.rb`, `spv_filing_sync.rb`, `spv_filing_nightly_job.rb`, `spv_filing_reminder_job.rb`, `funds/spv/models/spv_setting.rb` | Mod |
| ⑦ | `spv_tax_documents_controller.rb`, `spv_tax_consents_controller.rb`, views, notifier, mailer; `spv_filings_controller.rb`; two fund tab partials | New/Mod |
| — | `config/routes/spv_tax.rb`, `lib/tasks/spv_filings.rake`, migrations, both schema files | New/Mod |

**Reviewer checks**
- [ ] `spv_tax` depends on `spv_filings`; the reverse call goes through one public method only

## Schema Detail

| Column | Type | Limit | Null | Default | Change / why this type |
|---|---|---|---|---|---|
| `spv_tax_documents.tax_year`, `spv_filings.tax_year`, `spv_settings.final_tax_year` | integer | — | no / yes / yes | — | a year, not a date |
| `spv_tax_documents.kind` | string | 12 | no | `k1_federal` | `k1_federal`, `k1_state`, `other` |
| `spv_tax_documents.state`, `us_tax_rules.state` | string | 2 | no | `""` | not null, so comparisons work |
| `spv_tax_documents.status` | string | 10 | no | `unmatched` | five values |
| `spv_tax_documents.matched_by` | string | 10 | yes | — | `file_name`, `index`, `person` |
| `spv_tax_documents.delivery_method` | string | 10 | yes | — | `electronic`, `paper` |
| `spv_tax_documents.withdrawn_reason`, `us_tax_rules.source_url` | string | 500 | yes | — | |
| `spv_tax_consents.action` | string | 10 | no | — | `given`, `withdrawn` |
| `spv_tax_consents.wording_version` | string | 20 | no | — | text kept in the locale file |
| `us_tax_rules.due_month`, `due_day`, `extension_months` | integer | — | no, no, yes | — | |
| `us_tax_rules.rolls` | boolean | — | no | false | |
| `us_tax_rules.applies` | string | 20 | no | `always` | three values |
| `us_tax_rules.legal_reviewed_on`, `spv_filings.original_due_on`, `extension_filed_on` | date | — | yes | — | |
| `spv_filings.label` | string | 100 | yes | — | hand-added tasks |

- `sequence` = tax year for generated kinds; for `other_tax`, tax year × 100 + n, so several fit the unique key.
- All columns nullable or defaulted; no backfill; reversible. No migration on the shared dev DB from a side branch.

**Reviewer checks**
- [ ] Both schema files updated without unrelated drift

## Method Contracts

| Method | Returns | Side effects | Idempotent |
|---|---|---|---|
| `SpvTaxRelease.release(fund, year, user)` | Result (count, refused) | status, notices | yes |
| `SpvTaxRelease.withdraw(doc, reason, user)` | Result | status, security event, progress | yes |
| `SpvTaxDelivery.record(doc)` / `.paper(doc, date, user)` | Result | delivery fields | yes |
| `SpvTaxDelivery.progress(fund, year)` | delivered, expected | none | yes |
| `SpvTaxOpens.for(docs)` | doc id → people | none | yes |
| `UsTaxRule.pick(rules, kind, state, entity_id, on)` | rule or nil | none | yes |
| `SpvTaxTaskSync.call(fund)` | created ids | rows, notice | yes |
| `SpvTaxTaskSync.k1_progress(fund, year)` | — | closes or reopens the K-1 row | yes |

**Reviewer checks**
- [ ] `k1_progress` reopens only rows it closed (`filed_by` blank)

## Controllers, Params and Responses

| Action | Permitted | Policy | Failure |
|---|---|---|---|
| upload | `file, tax_year` | `create?` | modal with error |
| match | `capital_commitment_id` (in this fund) | `update?` | row error |
| release | `tax_year` | `release?` | alert |
| paper / withdraw | `delivered_on` / `reason` | `update?` | modal |
| consent | `decision` | `SpvTaxConsentPolicy#create?` | alert |
| extension | `filed_on, file` | `SpvFilingPolicy#update?` | modal |
| add task | `label, state, tax_year, due_on` | same | modal |

**Reviewer checks**
- [ ] Upload goes through our controller and `ImportUploadPolicy` also refuses a direct upload of this type without `fund_editable?`

## Queries and Indexes

- Tab: `(fund_id, tax_year, status)`; preload commitment, KYC, document.
- Expected: `capital_commitments` of the fund dated by Dec 31 of the year, `distinct.count(:investor_kyc_id)`; no `present?` on relations.
- Opens: one `viewed_bies` read by `owner_type` and ids.

**Reviewer checks**
- [ ] Budgets in the design have a query-count step on 100+ rows

## Transactions, Locking and Concurrency

- Release, correction, withdraw: `fund.with_lock`. Duplicate check inside the lock (a unique index cannot express "one current").
- `SpvTaxTaskSync` uses the same lock as `SpvFilingSync`; run one after the other, never nested.

**Reviewer checks**
- [ ] No email or file work inside a lock

## Background Jobs

| Job | Queue | Retry | Safe to repeat |
|---|---|---|---|
| Import (existing job) | existing | existing | held rows replaced |
| Notice job per document | default | 3 | consent notice: `delivered_on` checked first; no-consent notice: `notified_at` |
| Nightly, reminders (existing) | low | existing | yes |

**Reviewer checks**
- [ ] A retry sends nothing; consent after a no-consent notice sends one more (E8)

## External Integrations

N/A — no outside service is called.

## Error Mapping and Logging

- Messages: proposal › Behavior Rules, in `en` and `en-US`.
- Logs carry ids only, never file names (they may hold names or tax IDs).

**Reviewer checks**
- [ ] Import results file is staff-only

## Security Review

See [design › Security](design.md#security).

**Reviewer checks**
- [ ] A company admin of the firm is the only extra reader through `DocumentPolicy#show?`; confirm that is acceptable for held files

## Configuration and Rollout

- No new flag: `enable_spv` and a US SPV. Phases 1–3 ship K-1 delivery; phase 4 ships tasks.

**Reviewer checks**
- [ ] The investor tab stays hidden until the consent wording is approved

## Test Plumbing

- Reuse the US SPV steps in `features/step_definitions/funds/spv_steps.rb`; PDFs under `test/fixtures/spv_tax/`.

**Reviewer checks**
- [ ] No Ruby files added under `features/` as fixtures

## Pattern Conformance

As the design's [patterns table](design.md#architecture-and-design-patterns); no deviations.

**Reviewer checks**
- [ ] Agreed

## Security Detail

| Action | Loads through | Policy | Scenario |
|---|---|---|---|
| open a file | `DocumentsController#show` | `DocumentPolicy#show?` → `SpvTaxDocumentPolicy#show?` | X1, X5 |
| list, row actions | `policy_scope(SpvTaxDocument)` | as above | X6 |
| consent | investor's own KYC | refused for advisors and for support signed in as the user | X5 |
| tasks | `policy_scope(SpvFiling)` | `SpvFilingPolicy` | X10 |

- `import_file_path` for index names; `SecurityEvents.record` on release and withdraw (new kinds in `SecurityEventCatalogue`).

**Reviewer checks**
- [ ] Any other route that serves a document (JSON, mobile, search, zip download, share link) refuses a held file

## Project Rules Checklist

| Rule | Applies |
|---|---|
| No `present?`/`blank?` on relations; dedupe in SQL | Applies |
| `l(date)` on screens; email format in mail | Applies |
| Both schema files | Applies |
| MCP ontology | N/A — tables not exposed; `spv_filings` stays as it is |
| No base mailer change | Applies |

**Reviewer checks**
- [ ] Rules confirmed

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
