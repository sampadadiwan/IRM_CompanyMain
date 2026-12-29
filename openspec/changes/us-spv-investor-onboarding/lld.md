# US SPV investor onboarding — Low-Level Design

> **Changed (user, 29 Dec 2026): US tax IDs are not encrypted in this release.** `tax_id` is only another name for the `PAN` column on the US site, stored as plain text, as typed. There is no new column and no move task. Where this file says otherwise, this note wins. To be revisited later.

> **Audience:** The developer reviewing the plan before coding.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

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

## Review Summary

- Gate sits in [EsignJob as well as the policy](#background-jobs); it fails closed.
- "Governing declaration" = latest reviewed, overridden by a newer pending one that discloses an event ([contracts](#method-contracts)).
- `investor_kycs.tax_id` is encrypted (deterministic) and exists only on the US site: elsewhere it is an ignored column (design D6).
- No TIN on the tax form: `masked_tin` reads `investor_kyc.tax_id`.
- IDfy company value stays unset ([integrations](#external-integrations)).

## File Map

| Box | File (under `app/packs/`) | New / Modified | Responsibility |
|---|---|---|---|
| ① | `core/investor_eligibility/models/residency_codes.rb` | New | ISO countries, US states |
| ① | `core/investor_kycs/models/investor_kyc.rb` | Modified | validations, associations |
| ① | `core/investor_kycs/{policies,views,services/import_investor_kyc.rb}` | Modified | fields, card, import columns |
| ① | `core/investor_eligibility/models/concerns/us_tax_identity.rb` | New | `tax_id`: encryption, normalising, validation, masking, India off-switch |
| ① | `core/investor_eligibility/services/us_tax_id_move.rb`, `lib/tasks/us_tax_ids.rake` | New | move SSNs from `PAN` |
| ② | `core/investor_eligibility/models/{investor_eligibility_declaration,investor_tax_form}.rb` | New | records |
| ② | `core/investor_eligibility/{controllers,policies,views}/…` | New | declarations, tax forms |
| ③ | `core/investor_eligibility/services/spv_eligibility.rb` | New | rules |
| ④ | `core/investor_eligibility/services/aml_entity_type.rb` | New | type choice |
| ④ | `core/investor_kycs/services/aml_api_response_service.rb` | Modified | use it |
| ⑤ | `core/documents/policies/document_policy.rb`, `jobs/esign_job.rb`, `views/documents/…` | Modified | refuse, banner |
| ⑥ | `core/investor_eligibility/controllers/spv_members_controller.rb`, `services/spv_limits.rb` | New | tab |
| ⑥ | `funds/funds/views/funds/_owner_fund_details.html.erb`, routes | Modified | tab |
| ⑦ | `core/investor_eligibility/{jobs,notifiers,models/spv_limit_alert.rb}` | New | alerts |
| — | `config/schedule.rb`, locales (incl. `en-US.yml` label), `db/schema.rb`, `db/schema_test.rb` | Modified | wiring |

**Reviewer checks**
- [ ] `investor_eligibility/package.yml` declares its dependencies

## Schema Detail

| Table.column | Change | Type | Null | Default | Index / FK | Why this type |
|---|---|---|---|---|---|---|
| `investor_kycs.country_code` | Added | string 2 | yes | — | — | ISO alpha-2 |
| `investor_kycs.us_state_code` | Added | string 2 | yes | — | — | USPS |
| `investor_kycs.tax_id` | Added | string 255 | yes | — | `(entity_id, tax_id)` | ciphertext, so no short limit; the value is limited to 15 |
| declarations `accredited_basis`, `qp_basis` | Added | string 40 | no / yes | — | — | enum |
| declarations booleans (`benefit_plan`, `borrowed_to_invest`, `disqualifying_event`, `excluded_from_headcount`, `gp_affiliate`) | Added | boolean | no | false | — | tri-state not needed |
| declarations `look_through_count` | Added | integer | no | 1 | — | ≥ 1 |
| declarations `status` | Added | string 20 | no | `pending_review` | `(entity_id, status)` | enum |
| declarations `valid_until`, `expiry_alerted_at` | Added | date, datetime | yes | — | `(valid_until)` | |
| declarations ids | Added | bigint | entity/investor/kyc no | — | `(investor_kyc_id, id)`, `investor_id` | tenant and latest |
| tax forms `tin_type` | Added | string 10 | no | — | — | kind only, no value |
| tax forms `signed_on`, `expires_on` | Added | date | no / yes | — | `(expires_on)` | W-9 has no expiry |
| tax forms `form_kind`, `treaty_country`, `fatca_status` | Added | string 10, 2, 60 | no/yes/yes | — | — | |
| tax forms ids | Added | bigint | as declarations | — | `(investor_kyc_id, id)` | |
| `spv_templates`, `spv_settings` `.declaration_terms` | Added | json | yes | — | — | NULL = standard words, version 1 |
| same, `declaration_valid_months`, `declaration_reuse` | Added | integer, boolean | no | 12, true | — | today's behaviour |
| declarations `fund_id`, `wording`, `wording_digest`, `accredited_choice`, `qp_choice`, `valid_months` | Added | bigint, json, string 64, string 50 ×2, integer | yes | — | `(fund_id)` | NULL on older rows; no backfill |
| `spv_acknowledgements` | New | see design | no | — | unique `(fund_id, investor_kyc_id, text_digest, agreed)` | answered once |
| `spv_limit_alerts` | New | entity_id, fund_id bigint; kind, level string 20 | no | — | unique `(fund_id, kind, level)` | alert once |

**Migration safety:** additive only; `investor_kycs` ~8k rows (India), instant add; no backfill; reversible; hand-edit `schema.rb` and `schema_test.rb`. The migration file waits in `migrations/` in this folder: a pending one would stop the running dev server.

**Reviewer checks**
- [ ] Every foreign key indexed; limits match validations

## Method Contracts

| Method | Arguments | Returns | Raises | Side effects | Idempotent |
|---|---|---|---|---|---|
| `SpvEligibility.for(commitments)` | relation or array | hash id → Result(status, reasons, warnings) | — | none | yes |
| `SpvEligibility.allows_esign?(document)` | Document | true for anything not a US SPV commitment document | — | none | yes |
| `declaration.review!(decision:, user:, note:, excluded:, affiliate:, look_through:)` | | record | `ActiveRecord::RecordInvalid` if not pending | sets `valid_until = today + 12 months` on accept; security event | second call refused |
| `tax_form.masked_tin` | | `•••••6789` from KYC `tax_id`, nil if blank | — | none | yes |
| `InvestorKyc.us_tax_id?` | — | true on the US site only | — | none | yes |
| `UsTaxIdMove.new(execute:).call` | | counts | `Refused` off the US site | writes only with execute | yes |
| `DeclarationWording#shown_to(audience)` | individual / non_individual | hash: exactly what is read | — | none | yes |
| `DeclarationWording.from_form(params)` | editor params | hash to store; wrong parts kept for `#errors` | — | none | yes |
| `SpvDeclarationRule#covers?(declaration)` / `#expires_on` | declaration | boolean / date | — | none | yes |
| `SpvAcknowledgement.answer(...)` | fund, KYC, user, open checkboxes, ticked | nil, or why not | — | rows, all or none | double click is a no-op |
| `KycSpvs#funds` / `#rows` | KYC, user | SPVs / their results | — | none | yes |
| `SpvLimits.for(fund)` | Fund | counts, limit, shares, levels | — | none | yes |
| `AmlEntityType.for(report)` | AmlReport | String | — | none | yes |

- Governing rule, in order: newest pending with `disqualifying_event` → Needs review; else newest reviewed; else pending → Needs review; else Blocked.
- ERISA comparison in integer cents: over when `benefit * 4 >= total`; warn when `benefit * 5 >= total`; total 0 → ok.
- Count warn when `count * 10 >= limit * 9`; over when `count > limit`.
- W-8 expiry: `Date.new(signed_on.year + 3, 12, 31)`.

**Reviewer checks**
- [ ] `for` issues a fixed number of queries whatever the member count

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `EligibilityDeclarations#new/create` | country, state, accredited_basis, qp_basis, benefit_plan, borrowed_to_invest, disqualifying_event, look_through_count, evidence | `create?` | redirect to KYC | 422 |
| `#accept / #reject` | review_note, gp_affiliate, excluded_from_headcount, look_through_count | `review?` | turbo replace card | flash |
| `InvestorTaxForms#new/create` | form_kind, tin_type, signed_on, treaty_country, fatca_status, file, tax_id (only when KYC's is blank) | `create?` | redirect to KYC | 422 |
| `SpvDeclarationTerms#edit/update` | intro, valid_months, reuse, questions, choices, checkboxes | `declaration?` on the template or SPV setting | redirect to it | 422 |
| `EligibilityDeclarations#wording` | — | `wording?` = `show?` | page | refused |
| `SpvAcknowledgements#show/create` | shown, ticked[] | `show?` / `create?` (investor only) | redirect to KYC | 422 |
| `SpvMembers#index` | status (enum) | `FundPolicy#show?` and staff only | frame | 403 redirect |

- Routes nest under `investor_kycs/:investor_kyc_id` and `funds/:fund_id`; breadcrumbs on each.

**Reviewer checks**
- [ ] KYC id comes from the route and is authorized; never from the body

## Queries and Indexes

| Where | Shape | Index | Rows |
|---|---|---|---|
| statement answers | `where(fund_id:, investor_kyc_id:)`, only when an SPV has checkboxes | unique index | members × checkboxes |
| `SpvEligibility` | latest reviewed and latest pending ids `group(:investor_kyc_id).maximum(:id)`, then `where(id:)` | `(investor_kyc_id, id)` | ≤ members |
| tax forms | same | same | ≤ members |
| AML company check | newest main report per KYC, selecting `id, investor_kyc_id, request_data` only | `investor_kyc_id` | ≤ company members |
| `SpvLimits` | commitments `select(:id, :investor_id, :investor_kyc_id, :committed_amount_cents)` | `fund_id` | ≤ a few hundred |

**Reviewer checks**
- [ ] No per-row query; clean under `PROSOPITE=1`

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race |
|---|---|---|---|
| Submit | declaration, residency, evidence document | — | — |
| Review | one row | `with_lock` | two approvers |
| Statements | all rows of one answer | unique index | double click |
| Settings | one row | none: last save wins, both in the audit trail | two admins |
| Limit alert | insert | unique index | two job runs |
| Expiry alert | `update_all where expiry_alerted_at is null`, notify only if 1 row | row | double run |

**Reviewer checks**
- [ ] No notification inside a transaction

## Background Jobs

| Job | Queue | Trigger | Retry | Guard |
|---|---|---|---|---|
| `SpvComplianceNightlyJob` | low | daily, `config/schedule.rb` | default; per-fund rescue | unique rows / claim column |
| `EsignJob` (modified) | existing | existing | existing | gate before `EsignHelper#sign`; refusal returns an alert naming the member, no raise |

**Reviewer checks**
- [ ] A gate error refuses the send (fail closed)

## External Integrations

| Call | Change | Unknown |
|---|---|---|
| IDfy AML `POST …/verify_with_source/aml` | `filters.entity_type` from `AmlEntityType` | company value, `birth_year` for companies (design Q1) |

- No new endpoint, timeout or credential except `IDFY_AML_COMPANY_ENTITY_TYPE` (unset by default).

**Reviewer checks**
- [ ] Stubbed in tests; payload for India byte-identical apart from task ids

## Error Mapping and Logging

| Case | Handled by | User sees | Logged |
|---|---|---|---|
| Gate closed | policy / job | "Cannot send for e-signature: {member} — {reason}" | info with document id |
| Gate raises | job / policy | send refused | `ErrorReport` |
| Review of a reviewed row | controller | "Already reviewed" | — |

**Reviewer checks**
- [ ] No TIN in any message or log line

## Security Review

| Concern | Decision |
|---|---|
| Authorization | per action, delegating to `InvestorKycPolicy` |
| Tenant isolation | `policy_scope`; ids copied from the KYC |
| Secrets | `tax_id` encrypted from day one |
| Sanitisation | ERB escaping; upload type and size |
| Mass assignment | table above |

**Reviewer checks**
- [ ] Other-firm user cannot reach any record, including evidence documents

## Configuration and Rollout

| Item | Value |
|---|---|
| Credential | `IDFY_AML_COMPANY_ENTITY_TYPE` per region, unset |
| Feature flag | none; `CURRENT_SITE=US` and fund data |
| Cron | nightly |
| Deploy order | after `us-spv-vehicle-and-conversion`; migrations, code, cron |
| Rollback | revert code; keep tables |

**Reviewer checks**
- [ ] Safe to deploy with no US SPV

## Test Plumbing

| Feature | Stubs | Data |
|---|---|---|
| `features/kyc/us_eligibility.feature` | `CURRENT_SITE=US` (restore after) | firm, SPV, KYCs |
| `features/kyc/us_tax_forms.feature` | same | PDF fixture in `test/fixtures/` |
| `features/funds/spv_countersignature_gate.feature` | eSign provider, IDfy (WebMock) | approved documents with signatories |
| `features/funds/spv_member_limits.feature` | — | commitments; query-count step |
| `features/kyc/spv_declaration_settings.feature` | — | SPV settings, seeded or set on screen |
| `features/security/us_spv_eligibility.feature` | — | second firm |

- Playwright, no `@rack_test`; grep step text before adding steps.

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `SpvEligibility`, `SpvLimits` | query object | `KycVerificationGate` |
| `AmlEntityType` | small service | `AmlApiResponseService` neighbours |
| Models | audited, append-only | `BankDetailChange` |
| Controllers | thin, RESTful | `AmlReportsController` |
| Job | idempotent cron | existing nightly jobs |

## Security Detail

| Action / job | Policy | Loaded through | Tenant check | Scenario |
|---|---|---|---|---|
| declaration create | `create?` → KYC update rights | scoped KYC | ids from KYC | X3 |
| accept / reject | `review?` → `kyc_approver?`, not investor, not support | `policy_scope` | same | X2 |
| declaration settings | `declaration?` | fund / template id, then policy | `belongs_to_entity?` | X16 |
| statements | KYC `show?`; create: investor side | `KycSpvs#funds` | KYC's own SPVs | X15, X17 |
| tax form create / show | KYC `show?` / update rights | scoped | same | X5 |
| members tab | fund staff | scoped fund | `entity_id` | security feature |
| `EsignJob` | gate | document id | owner's fund | X7, X8 |

| Item | Rule used | Covered by |
|---|---|---|
| 20 Security events | `SecurityEvents.record("eligibility.accepted"/"rejected")` + catalogue entries | security feature |
| 21 PII | `/\Atax_id\z/` log filter, `DevPiiScrubber`, encryption | E7, E23 |

## Project Rules Checklist

| Rule | Applies? | How |
|---|---|---|
| No `blank?`/`present?` on relations | Yes | `exists?` |
| SQL dedup, batching | Yes | `find_each` in job |
| `account_entries` | N/A | not read |
| Dates via `l(...)` | Yes | messages and tables |
| Date inputs `f.date_field` | Yes | signed date |
| Entity scope and Pundit | Yes | above |
| MCP ontology | N/A | nothing exposed |
| Cucumber only, random `TEST_ENV_NUMBER` | Yes | tasks |
| Rubocop | Yes | tasks |
| No query in row loops | Yes | budget |
| Copy reference screens | Yes | design Screen standards |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
