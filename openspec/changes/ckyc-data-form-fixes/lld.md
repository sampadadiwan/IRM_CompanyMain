# CKYC / KRA data form fixes — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/kyc/registry-data-form/spec.md) · [Tasks](tasks.md)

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

- The check must run **before** `KycData#save`: `reset_fetched_data` is a `before_save` and would wipe a verified KYC's record. See [Transactions](#transactions-locking-and-concurrency).
- "PAN changed" is judged against the **row**; "date changed" is judged against the **KYC**, and only for an own-PAN row. See [Method Contracts](#method-contracts).
- `find_or_prepare` keeps copying the KYC's date onto the row. It is not changed; the fix is that the KYC now holds the right date.
- The lookup endpoint is guarded on PAN and `birth_date` only; other permitted fields are deliberately untouched ([D4](design.md#d4-lookup-form-guarded-on-pan-and-date-only)).
- Renaming "Save" touches existing feature files and `ckyc_1_0_steps.rb`. See [Test Plumbing](#test-plumbing).

**Reviewer checks**
- [ ] Agrees that re-fetch and mobile corrections stay allowed on a verified KYC

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/core/investor_kycs/views/kyc_datas/_form.html.erb` | Modified | Fields per type, ⓘ beside submit, button text, readonly + reason |
| ① | `app/packs/core/investor_kycs/views/kyc_datas/compare_ckyc_kra.html.erb` | Modified | Re-fetch tooltip per source and type |
| ① | `app/packs/core/investor_kycs/controllers/kyc_datas_controller.rb` | Modified | Use ③ in `create` / `update`, prefill date in `new`, toast text, drop `carry_pan_to_kyc` |
| ② | `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` | Modified | Guard at the top of `compare_kyc_datas` |
| ③ | `app/packs/core/investor_kycs/services/kyc_data_correction.rb` | New | Lock and carry-over |
| ⑥ | `app/packs/core/investor_kycs/services/ckyc_kra_service.rb` | Modified | `:business_download` mismatch wording |
| Tests | `features/kyc/kyc_data_form_corrections.feature` | New | H1, H2, E1–E6, X1–X7, X10 |
| Tests | `features/kyc/kyc_data_form_screens.feature` | New | H3–H6, E7, X8, X9 |
| Tests | `features/step_definitions/kyc/kyc_data_form_steps.rb` | New | Steps for both |
| Tests | `features/kyc/ckyc_kra.feature`, `features/kyc/ckyc_kra_errors.feature`, `features/kyc/kyc_signed_link_lookup.feature`, `features/step_definitions/shared/ckyc_1_0_steps.rb` | Modified | New button label |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] All new code stays in the `core/investor_kycs` pack

---

## Schema Detail

N/A — no table or column changes.

**Reviewer checks**
- [ ] No migration appears in the diff

---

## Method Contracts

**`KycDataCorrection`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#save` | built with a `KycData` whose attributes are assigned and unsaved | `true` if saved; `false` with errors on the row | Nothing new | Saves the row; may write `PAN` / `birth_date` on its KYC with `save(validate: false)` | Yes — a second call with the same values writes nothing |
| `.locked_message` | `investor_kyc`, submitted attributes (may lack either key) | The refusal message, or `nil` | Nothing | None | Yes |

Order of checks in `#save`:

| # | Condition | Result |
|---|---|---|
| 1 | Company CKYC row and `birth_date` blank | Error "Date of incorporation is required: CKYC checks it against the company's record." |
| 2 | Date used and `birth_date` changed to after `Date.current` | Error "Date of birth can't be in the future" (or "Date of incorporation …") |
| 3 | KYC verified, row persisted, `PAN` changed | Error: verified message |
| 4 | KYC verified, own-PAN row, date used, date changed on the row and different from the KYC's | Error: verified message |
| 5 | Otherwise | Transaction: `row.save`; on success carry PAN / date |

- **Date used** = `kra? || ckyc_business?`.
- **Own-PAN row** = the row's normalised PAN equals the KYC's PAN *after* any PAN carry-over in the same call.
- **Date changed** on a new record = a date is present.
- **PAN carry-over** keeps today's condition: the row's PAN was changed and differs from the KYC's.
- **Verified message** field list: person's CKYC `its PAN`; person's KRA `its PAN and date of birth`; company `its PAN and date of incorporation`.
- `.locked_message` compares PAN after `KycData.normalize_value_for(:PAN, …)` and dates after casting both sides to `Date`; a key that was not submitted is not compared.

**Reviewer checks**
- [ ] A refusal at steps 1–4 leaves `kyc_datas.response` and `status` untouched
- [ ] A person's CKYC row never writes `investor_kycs.birth_date`

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `KycDatasController#create` | unchanged | `KycDataPolicy#create?` | unchanged redirects | 422, `:new` with errors; API: 422 errors JSON |
| `KycDatasController#update` | unchanged (`PAN`, `birth_date`, `phone`) | `KycDataPolicy#update?` | unchanged redirects | 422, `:edit` with errors; API: 422 errors JSON |
| `KycDatasController#new` | unchanged | `KycDataPolicy#new?` | Form; company date defaulted from the KYC when blank | unchanged |
| `InvestorKycsController#compare_kyc_datas` | unchanged | `InvestorKycPolicy#compare_kyc_datas?` | unchanged | Verified + differing PAN/date: redirect to the KYC page with the alert (link params kept); API: 422 `{ error: message }` |

- No new routes or actions.
- Breadcrumbs for a re-rendered `:edit` come from `set_kyc_data`, as today.

**Reviewer checks**
- [ ] `authorize` still runs before the guard in all four actions
- [ ] A refused email-link submission keeps the `signed_id` in its next URL

---

## Queries and Indexes

N/A — single-record reads of rows and KYCs already loaded by the actions; no new query shape.

**Reviewer checks**
- [ ] No query was added inside a loop

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Correct a row | Row save + KYC save | None (as today) | A saved row whose correction never reached the KYC | None needed |

- The registry call happens after the transaction has committed (`create` / `update` redirect or call the service afterwards).
- If the KYC save returns false, the transaction rolls back and `#save` returns false.
- A KYC verified by someone else between the check and the commit is the same window as any edit of the KYC today; no row lock is added.

**Reviewer checks**
- [ ] No external HTTP call inside the transaction

---

## Background Jobs

N/A — no jobs or cron entries.

**Reviewer checks**
- [ ] No job was added

---

## External Integrations

N/A — the CERSAI and CVL calls are unchanged; only which saved values they receive changes.

**Reviewer checks**
- [ ] No change under `services/ckyc/cersai/` or `services/kra/cvl/`

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| None (error on the row) | `KycDataCorrection#save`, checks 1–2 | Controller re-render | The date message | Not logged |
| None (error on the row) | `KycDataCorrection#save`, checks 3–4 | Controller re-render | The verified message | Info log: kyc_data id, investor_kyc id, user id |
| None (message) | `KycDataCorrection.locked_message` | `compare_kyc_datas` | The verified message as an alert | Info log: investor_kyc id, user id |

**Reviewer checks**
- [ ] No log line contains a PAN or a date of birth
- [ ] No new `rescue`

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Existing policies unchanged; the verified lock is an additional refusal after `authorize` |
| Tenant isolation | No new record loading |
| Secrets | None |
| Input / output sanitisation | Static tooltip strings through normal ERB escaping |
| Mass assignment | No change to permitted params |

**Reviewer checks**
- [ ] A user from another entity still cannot reach the data form (`features/security/kyc_data_access.feature` unchanged and green)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Code only |
| Rollback | Revert the release; no data to clean up |

**Reviewer checks**
- [ ] Safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `kyc_data_form_corrections.feature` | `cersai_ckyc` fake, KRA stubs from the `kra_lookup_*` features | Existing KYC setup steps | Submit the data form with a date / PAN; mark the KYC verified; assert the KYC's date; direct POST to the lookup endpoint |
| `kyc_data_form_screens.feature` | `cersai_ckyc` fake | Existing KYC setup steps | Assert the info icon's text, field presence, button label, pre-filled date, Re-fetch tooltip |

- Tags follow the source files: `@ckyc` / `@kra` as in the neighbouring features.
- Existing places that click "Save" on this form: `ckyc_kra_errors.feature`, `ckyc_kra.feature`, `kyc_signed_link_lookup.feature`, `shared/ckyc_1_0_steps.rb`. "Save" on other forms must not be renamed.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `KycDataCorrection` | Service | `core/investor_kycs` | `#save`, `.locked_message` | `InvestorKycUpserter` (plain service called from a controller) |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `KycDatasController#update` | `KycDataPolicy#update?` | `set_kyc_data` (find + authorize, unchanged) | unchanged | Via the KYC's policy | X1, X2, X3, X5 |
| `KycDatasController#create` | `KycDataPolicy#create?` | `KycData.new` + authorize (unchanged) | unchanged | Via the KYC's policy | X4 |
| `InvestorKycsController#compare_kyc_datas` | `InvestorKycPolicy#compare_kyc_datas?` | unchanged | unchanged | unchanged | X6, X7, E3 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 16 Enforce at the endpoint | `KycDataCorrection` on the server, readonly is display only | `kyc_data_correction.rb` | X1, X6, X7 |
| 17 Impersonation | Same lock, no user exception | `kyc_data_correction.rb` | X5 (same path) |
| 19 Verification flags | `verified` read only | `kyc_data_correction.rb` | X1, X2, X3 |
| 21 PII and secrets | No new column; ids-only log lines | `kyc_data_correction.rb` | Code review |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | No relations tested |
| Dedup in SQL, batch bulk operations | N/A | Single records |
| Large-table select rules | N/A | No `account_entries` |
| Screen dates via `l(...)` | N/A | Dates appear only in date inputs |
| Date inputs use `f.date_field` | Applies | Company date uses `form.date_field`, as the KRA branch does |
| Every query entity-scoped, Pundit on every action | Applies | Existing loading and `authorize` unchanged |
| MCP tool surfaces via ontology YAML | N/A | No MCP change |
| Cucumber only, `TEST_ENV_NUMBER` on every run | Applies | Two new feature files |
| `bundle exec rubocop` clean | Applies | Run on the touched files |
| No query inside a row loop | N/A | No loops |
| Screens copy the reference screen, no new CSS | Applies | Same partial, existing tooltip markup |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
