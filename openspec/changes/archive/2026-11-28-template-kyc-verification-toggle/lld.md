# Template setting: generate without verified KYC — Low-Level Design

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
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- `validate(model, template = nil)` signature change across `DocGenJob` and 6 subclasses: every override must
  accept the second argument. See [Method Contracts](#method-contracts).
- Policy predicates now call `generatable_templates`, which runs queries inside a policy. See
  [Queries and Indexes](#queries-and-indexes).
- `KycLevelSoaGenJob` loads its template scoped to the commitment's entity. See [Security Detail](#security-detail).
- The migration adds a defaulted NOT NULL column to the large `documents` table. See [Schema Detail](#schema-detail).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `db/migrate/<ts>_add_require_kyc_verified_to_documents.rb` | New | add column |
| ① | `db/schema.rb`, `db/schema_test.rb` | Modified | schema (test schema via `bin/sync_schema_test.rb`) |
| ① | `app/packs/core/documents/views/documents/_form.html.erb` | Modified | toggle in Template card |
| ① | `app/packs/core/documents/views/documents/show.html.erb` | Modified | "KYC verification required" row |
| ① | `app/packs/core/documents/controllers/documents_controller.rb` | Modified | permit `:require_kyc_verified` |
| ② | `app/packs/core/documents/models/document.rb` | Modified | `allows_generation_for?` |
| ③ | `app/packs/core/documents/jobs/doc_gen_job.rb` | Modified | pass template to `validate` |
| ③ | `app/packs/funds/capital_commitments/jobs/capital_commitment_doc_job.rb` | Modified | condition |
| ③ | `app/packs/funds/capital_commitments/jobs/capital_commitment_soa_job.rb` | Modified | condition |
| ③ | `app/packs/core/investor_kycs/jobs/kyc_doc_gen_job.rb` | Modified | condition |
| ③ | `app/packs/core/investor_kycs/jobs/kyc_level_soa_gen_job.rb` | Modified | pre-check via template |
| ③ | `app/packs/funds/capital_remittances/jobs/capital_remittance_doc_job.rb` | Modified | condition |
| ③ | `app/packs/funds/capital_distribution_payments/jobs/capital_distribution_payment_doc_job.rb` | Modified | condition |
| ③ | `app/packs/funds/investment_opportunities/jobs/eoi_doc_job.rb` | Modified | condition |
| ③ | `offer_spa_job.rb`, `allocation_spa_job.rb`, `interest_doc_job.rb`, `portfolio_report_doc_gen_job.rb`, `fund_doc_gen_job.rb` | Modified | `validate(model, _template = nil)` signature only (changed during the build) |
| ① | `app/javascript/controllers/docform_controller.js` | Modified | show/hide `#require_kyc_verified_div` with Template |
| ④ | `app/packs/funds/capital_commitments/models/concerns/commitment_documents.rb` | Modified | `generatable_templates` |
| ④ | `app/packs/funds/capital_commitments/policies/capital_commitment_policy.rb` | Modified | two predicates |
| ④ | `app/packs/funds/capital_commitments/views/capital_commitments/show.html.erb` | Modified | iterate generatable list |
| ④ | `app/packs/funds/capital_commitments/views/capital_commitments/generate_soa_form.html.erb` | Modified | filtered select |
| ⑤ | `app/packs/funds/capital_calls/workflow_checks/capital_call/generate_notices.rb` | Modified | `how` text |
| ⑤ | `app/packs/funds/capital_distributions/workflow_checks/capital_distribution/generate_notices.rb` | Modified | `how` text |
| tests | `features/documents/template_kyc_verification.feature` | New | H1–H4, H6, E1–E6, E8, X1–X3 |
| tests | `features/fund/capital_call_journey_kyc_template.feature` | New | H5, E7 |
| tests | `features/step_definitions/template_kyc_verification_steps.rb` | New | setting steps |
| deploy | `post_deploy_steps/template-kyc-verification-toggle.md` | New | `None — …` |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] Every `validate` override in `app/packs/**/jobs/*_job.rb` that subclasses `DocGenJob` is listed (grep `< DocGenJob`)

---

## Schema Detail

**`documents`** (existing): holds the per-template choice.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `require_kyc_verified` | Added | boolean | — | no | true | none | read on loaded rows only; true keeps today's behaviour |

**Migration safety:**
- `add_column :documents, :require_kyc_verified, :boolean, null: false, default: true`.
- MySQL 8 adds this instantly (`ALGORITHM=INSTANT`). No table copy, no backfill.
- Reversible (`remove_column` in `down`).
- `schema.rb` updated by the migration. `schema_test.rb` updated via `bin/sync_schema_test.rb`, then
  `db:test:load_schema`. Never through `db:migrate`'s auto-sync, which wipes the test schema.

**Reviewer checks**
- [ ] Default and null match the model's expectations (no `nil` path in `allows_generation_for?`)
- [ ] Migration reversible

---

## Method Contracts

**`Document`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#allows_generation_for?(investor_kyc)` | `InvestorKyc` or nil | bool: `investor_kyc.present? && (investor_kyc.verified \|\| !require_kyc_verified)` | — | none, no query | Yes |

**`DocGenJob`** (Job base)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#validate(model, template = nil)` | record, template `Document` | `[bool, msg]` | — | none | Yes |

Subclass `validate` shape (each keeps its messages):

```ruby
return false, "<existing blank msg>" if kyc.blank?
allowed = template ? template.allows_generation_for?(kyc) : kyc.verified # nil template: today's rule
[allowed, "<existing not-verified msg>"]
```

- The `template.nil?` path keeps the old "must be verified" rule for any caller that still passes one argument.
  `DocGenJob#generate` always passes the template.

**`CommitmentDocuments`** (Concern on `CapitalCommitment`)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#generatable_templates(owner_tags)` | String or Array | `Array<Document>` = `templates(owner_tags).select { _1.allows_generation_for?(investor_kyc) }` | — | ≈3 queries (from `templates`) | Yes |

**`CapitalCommitmentPolicy`**

| Method | Returns |
|---|---|
| `#generate_documentation?` | `update? && !record.esign_completed && record.investor_kyc.present? && (record.investor_kyc.verified \|\| record.generatable_templates("Commitment Template").any?)` |
| `#generate_soa?` | `update? && record.investor_kyc.present? && (record.investor_kyc.verified \|\| record.generatable_templates(["SOA Template", "Investor Statement Template"]).any?)` |

**Reviewer checks**
- [ ] `update?` and `verified` are evaluated before `generatable_templates`, so verified commitments and users without update pay no queries
- [ ] A verified commitment with no templates still shows "Generate All Documents" (E9)
- [ ] Evergreen folio `generate_soa?` (same policy) still works for folios: `features/fund/evergreen/*` stays green

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `DocumentsController#update` / `#create` | + `:require_kyc_verified` | `update?` / `create?` (unchanged) | redirect as today | 422 form as today |
| `CapitalCommitmentsController#generate_documentation` | unchanged | `generate_documentation?` | job + flash | job skips ticked pairs |
| `CapitalCommitmentsController#generate_soa` | unchanged | `generate_soa?` | job + flash | job skips ticked pairs |

**Reviewer checks**
- [ ] No action without `authorize`
- [ ] Permitted params can't set ownership fields (none added)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `generatable_templates` | `fund.documents.templates.where(owner_tag:)` + overrides | `index_documents_on_owner` | ≤ 20 | in-memory select |
| `KycLevelSoaGenJob` | `Document.templates.find_by(id: template_id, entity_id:)` once per commitment | PK | 1 | memo per `entity_id` |
| Jobs | unchanged | — | — | existing `includes(:investor_kyc)` |

**Reviewer checks**
- [ ] The rule never issues a query
- [ ] Features green under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

N/A — no new multi-row writes. A template edited mid-run affects only the pairs processed after the edit, which is
acceptable.

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| all `DocGenJob` subclasses | `doc_gen` | unchanged | unchanged (`retry: 1`) | — | existing signed/approved guards | — |
| `KycLevelSoaGenJob` | `doc_gen` | allocation run | `retry: 0` | — | — | — |

**Reviewer checks**
- [ ] Running a job twice regenerates the same documents and skips the same pairs

---

## External Integrations

N/A — no external calls.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| none new | — | existing `rescue` in `DocGenJob#generate` | existing alert | existing |

**Reviewer checks**
- [ ] No new `rescue`

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | unchanged policies, predicates narrowed by the rule |
| Tenant isolation | template lookups stay scoped (M9); `KycLevelSoaGenJob` adds `entity_id:` to its lookup |
| Secrets | N/A |
| Input / output sanitisation | N/A — boolean only |
| Mass assignment | one boolean on documents |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route or job

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none (default true acts as off) |
| Cron / schedules | none |
| Deploy order | migration → code |
| Rollback | revert code; the column can stay (default true) |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/documents/template_kyc_verification.feature` | doc-gen as in `kyc_level_doc_gen.feature` | `:document` (template), `:investor_kyc`, `:capital_commitment` | `Given the template {string} is set to generate without verified KYC`, `Then the template {string} shows KYC verification required {string}` |
| `features/fund/capital_call_journey_kyc_template.feature` | journey steps | `:capital_call` | reuse `capital_call_journey` steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `Document#allows_generation_for?` | model predicate | core/documents | one method | `Document#template?` |
| `CommitmentDocuments#generatable_templates` | concern method | funds/capital_commitments | one method | `#templates` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `DocumentsController#update` | `DocumentPolicy#update?` | existing | + `require_kyc_verified` | existing | X1 (No KYC), existing document security features |
| `generate_documentation` | `generate_documentation?` | existing `set_capital_commitment` | unchanged | existing | X2 |
| `KycLevelSoaGenJob` | — (job) | `Document.templates.find_by(id:, entity_id: commitment.entity_id)` | — | entity match | X3 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 16 Enforce at the endpoint | job `validate` per pair | jobs | X2 |
| 18 Second person on money | unchanged payout flags; tooltip warning | `_form` | E7 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | `generatable_templates` returns an Array; `.any?` on Array |
| Dedup in SQL, batch bulk operations | N/A | no bulk change |
| Select only needed columns on `account_entries` | N/A | — |
| Screen dates via `l(...)` | N/A | no dates |
| Date inputs | N/A | — |
| Every query entity-scoped; Pundit on every action | Applies | lookups scoped; no new actions |
| MCP tool surfaces via ontology YAML | N/A | no MCP change |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | two feature files |
| Rubocop clean incl. `IRM/RelationBlankPresent` | Applies | run on modified files |
| No query inside a row loop; Prosopite clean | Applies | rule is query-free |
| Screens copy the reference screen | Applies | toggles via `documents/form_toggle` |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
