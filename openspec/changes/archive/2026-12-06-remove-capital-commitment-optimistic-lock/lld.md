# Stop "stale object" failures on commitments — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/funds/capital-commitment-concurrent-updates/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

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

- **The switch is `self.lock_optimistically = false` on `CapitalCommitment`, not a migration.** Confirm
  that nothing reads `lock_version` — see [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency).
- **The transfer keeps `from_commitment.reload.lock!` and drops its `rescue ActiveRecord::StaleObjectError`.**
  Concurrent transfers stay serialised by the row lock — see [Controllers, Params and Responses](#controllers-params-and-responses).
- **`model.reload` in `DocumentGeneratorBase#upload` is removed.** It was a lock_version workaround
  (added 26 Jun 2026); the generator does not need fresh commitment attributes at that point — see
  [Method Contracts](#method-contracts).
- **The tests must fail on today's code.** Each new scenario reproduces the race deterministically with a
  second `CapitalCommitment` object (no threads/sleeps) — see [Test Plumbing](#test-plumbing).
- Resolves design open question 1 for this release: the column is **kept**; dropping it is deferred
  ([design Risks and open questions](design.md#risks-and-open-questions)).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ③ Commitment record | `app/packs/funds/capital_commitments/models/capital_commitment.rb` | Modified | Add `self.lock_optimistically = false` with a one-line comment saying why (concurrent document touches; transfers use `lock!`) |
| ④⑤ Unit transfer | `app/packs/funds/capital_commitments/controllers/capital_commitments_controller.rb` | Modified | `transfer_fund_units`: remove the `begin/rescue ActiveRecord::StaleObjectError/end` and the lock_version comment; keep `from_commitment.transaction { from_commitment.reload.lock! ... }` |
| ① Document activity | `app/packs/core/documents/helpers/document_generator_base.rb` | Modified | `upload`: remove `model.reload` and its lock_version comment |
| Tests (support) | `features/step_definitions/investor.rb` | Modified | Remove the two `@capital_commitment.reload # avoid StaleObjectError…` lines (≈885, ≈892) |
| Tests (new) | `features/fund/capital_commitment_concurrent_updates.feature` | New | H1, E1, E3, E4, E5, E6 |
| Tests (new) | `features/step_definitions/capital_commitment_concurrency_steps.rb` | New | "Changed by another process" steps, stale-run steps |
| Tests (extend) | `features/core/zoho_esign.feature` + `features/step_definitions/zoho_esign_steps.rb` | Modified | H2 scenario; commitment-owned Zoho document step |
| Tests (extend) | `features/fund/fund_unit.feature` + `features/step_definitions/fund.rb` | Modified | H3, X3 |
| ② ⑥ | `Document`, `FundRatiosJob`, `DocGenJob`, `ZohoEsignHelper`, `ZohoWebhookJob`, `DocumentsController` | Unchanged | Behaviour changes only because ③ stops raising |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] No file outside this table changes (in particular no migration, no `schema.rb` / `schema_test.rb` diff)
- [ ] Files follow the pack layout (`app/packs/<domain>/<sub_domain>/...`) and Packwerk boundaries

---

## Schema Detail

N/A — no table or column changes. `capital_commitments.lock_version` (integer, default 0, not null) stays
in `db/schema.rb` and `db/schema_test.rb`; Rails ignores it once `lock_optimistically` is false.

**Reviewer checks**
- [ ] `git diff db/` is empty

---

## Method Contracts

**`CapitalCommitment`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.locking_enabled?` (Rails) | — | `false` (was `true`) | — | — | Yes |
| `#save` / `#update` / `#touch` / `#destroy` | unchanged | unchanged | No longer `ActiveRecord::StaleObjectError` | SQL loses `lock_version` predicate and `SET lock_version = n+1` | Yes |
| `#lock!` (Rails, pessimistic) | — | self (reloaded with `FOR UPDATE`) | unchanged | Row lock until transaction end | Yes |

**`DocumentGeneratorBase`** (helper concern)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#upload(doc_template, model, …)` | unchanged | unchanged | unchanged (minus StaleObjectError) | Destroys same-name non-signed docs, saves the new one; **no `model.reload`** | Yes — replaces the same-name document |

Why dropping the reload is safe: between the destroy and `save!`, `upload` reads from `model` only
`entity` (for `esign.entity`), `e_signatures_for(model)` / `stamp_papers_for(model)` (signatory lookups
via associations, queried fresh) and the owner reference. None depend on commitment columns another
process could have changed. This is the pre-20 May 2026 behaviour.

**Reviewer checks**
- [ ] No caller rescues `ActiveRecord::StaleObjectError` for `CapitalCommitment` after this change (`grep -rn StaleObjectError app lib` → no hits)
- [ ] `upload` reads no commitment column after the destroy that would need a reload

---

## Controllers, Params and Responses

`CapitalCommitmentsController#transfer_fund_units` (POST branch) — modified, no new actions.

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `transfer_fund_units` (POST) | unchanged (`to_folio_id`, `transfer_ratio`, `transfer_date`, `price`, `premium`, `transfer_account_entries`, `account_entries_excluded`) | unchanged (`authorize to_commitment, :transfer_fund_units?` plus the existing before-action authorize on `@capital_commitment`) | redirect to `capital_commitment_url(..., tab: "fund-units-tab")`, "Units transferred successfully" | redirect back with `result[:error]` (unchanged); the "Another transfer is in progress…" redirect is **removed** |

Shape after the change: `from_commitment.transaction do from_commitment.reload.lock!; …; raise ActiveRecord::Rollback if result.failure? end`
— no surrounding `begin/rescue`, no early `return`.

**Reviewer checks**
- [ ] `reload.lock!` is still the first statement inside the transaction, before any units are read
- [ ] The `return` that followed the removed rescue is gone with it, and `result` is still assigned before the success/failure branch
- [ ] No action loses its `authorize`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Commitment touch (②) | `UPDATE capital_commitments SET updated_at = ? WHERE id = ?` (was `…, lock_version = n+1 WHERE id = ? AND lock_version = n`) | PK | 1 | — |
| `DocumentGeneratorBase#upload` | One `SELECT capital_commitments … WHERE id` fewer per generated document | PK | — | — |

**Reviewer checks**
- [ ] No new query; no query loses `entity_id` scoping

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Fund-unit transfer | `from_commitment.transaction` around `FundUnitTransferService.call` | `from_commitment.reload.lock!` (`SELECT … FOR UPDATE`) — unchanged | Two transfers spending the same units | Row lock; second transfer re-validates units |
| Document save/destroy on a commitment | The document's own transaction (or the caller's) | **None** on the commitment (was: optimistic version check at commit) | — (touch is a timestamp) | — |
| `ZohoEsignHelper#cancel_esign` | `ActiveRecord::Base.transaction` around signer + document updates — unchanged | None | — | Status transitions are idempotent (`cancelled` → `cancelled`) |
| `ZohoWebhookJob` | Unchanged | None | — | `record_webhook_event` replay guard — unchanged |

Writers to `capital_commitments` and their relation to `lock_version` (evidence for dropping the check):

| Writer | Mechanism | Uses `lock_version`? |
|---|---|---|
| counter_culture (remittances, payments, distributions, adjustments, fund units) | `update_all`; gem sets `lock_version = lock_version` when `locking_enabled?` | No |
| `acts_as_list scope: :fund, column: :ppm_number` | `update_all` | No |
| `link_document_folder` | `update_column` (persisted) | No |
| Forms, imports, API (`CapitalCommitmentAction`) | `save` | Only the narrow in-request window; no `lock_version` in forms/JSON |
| `Fund` approvals loop (`properties["approvals"]`) | `save` | Only the narrow in-request window |
| Document / `FundRatiosJob` touches | `touch` | Yes — this is what fails today |

**Reviewer checks**
- [ ] No external HTTP call is moved into a transaction (the Zoho `recall` stays before `cancel_esign`'s transaction)
- [ ] The transfer is the only place that locks a commitment row, so there is no lock-order concern

---

## Background Jobs

N/A — no job is added or changed. `DocGenJob` (`doc_gen`, `retry: 1`), `FundRatiosJob` (`low`, `retry: 1`),
`ZohoWebhookJob` (`default`, `retry_on` Zoho transient errors) keep their settings; they simply stop
hitting `StaleObjectError`.

**Reviewer checks**
- [ ] No job config diff

---

## External Integrations

N/A — no change to Zoho Sign or DocuSign calls. The recall is still called before the local transaction.

**Reviewer checks**
- [ ] `zoho_sign_stub.rb` unchanged except, if needed, a commitment-owned document fixture

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ActiveRecord::StaleObjectError` (CapitalCommitment) | Rails touch/save at commit | — | — | **Can no longer occur** |
| Real doc-gen error (template / footer) | Generator | `DocGenJob#generate` `rescue Exception` → `@error_msg` | Error alert + "completed with N errors" email | Unchanged |
| `ZohoSignClient::Error` on recall | `ZohoEsignHelper#cancel_esign` | `log_failed_action`, returns false | "Error cancelling eSignature(s)" | Unchanged |
| Transfer service failure | `FundUnitTransferService` | `raise ActiveRecord::Rollback`, redirect with `result[:error]` | Validation message | Unchanged |

Post-release monitor: `grep -c "stale object: CapitalCommitment"` on both production boxes'
`production.log` → expected 0 (baseline ~11 since 1 Jul 2026).

**Reviewer checks**
- [ ] No new bare `rescue`; the removed rescue is not replaced by a broader one
- [ ] Real generation errors still reach `@error_msg` (X2 passes)

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged; transfer still authorises both commitments |
| Tenant isolation | Unchanged; no query or scope changes |
| Secrets | N/A |
| Input / output sanitisation | N/A |
| Mass assignment | `lock_version` was never permitted; nothing changes |

**Reviewer checks**
- [ ] `bundle exec brakeman` shows no new warning for `capital_commitments_controller.rb`

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None — a model-level switch; revert the line to restore checking |
| Cron / schedules | None |
| Deploy order | Code only; IN and US independently; no migration |
| Rollback | Revert the commit. `lock_version` values are untouched while off, so re-enabling resumes from each row's last value without data cleanup |

**Reviewer checks**
- [ ] Safe to deploy mid-day: in-flight jobs on old code may still raise once; new code never does
- [ ] Rollback needs no data fix

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/fund/capital_commitment_concurrent_updates.feature` (H1, E1, E3, E4, E5, E6) | `allow_any_instance_of(CapitalCommitmentDocJob).to receive(:models).and_return([...preloaded objects])` to keep the run's commitments old; `allow_any_instance_of(FundRatiosJob).to receive(:calc_fund_ratios).and_wrap_original` (one-shot touch) for E5, with `XirrApi#xirr` stubbed to `0.0` (the xirr_py service is not part of the suite); for E6 a one-shot `allow_any_instance_of(Document).to receive(:e_signatures_for).and_wrap_original` — call the original, then `CapitalCommitment.find(id).touch` — and `KycDocGenJob.perform_now(kyc.id, [template.id], start, end, user.id, entity_id:, options: { fund_id:, capital_commitment_id: })`, as `generate_soa` enqueues it; existing doc-gen template steps from `features/step_definitions/investor.rb` | `:capital_commitment`, `:investor_kyc`, `:document` (E6: template tagged "Investor Statement") | `Given a generation run for the commitment has loaded it` · `Given the commitment is changed by another process` · `When the loaded generation run for {string} finishes` · `Then the commitment has exactly one unsigned {string} document` · `When the commitment is saved twice from separately loaded copies` · `Given the commitment's KYC has an investor statement template {string}` · `When the Investing Entity statement {string} is generated from the commitment while it is changed by another process` · `Then the commitment's Investor Statements folder has the {string} statement` |
| `features/core/zoho_esign.feature` (H2) | `zoho_fake`; one-shot `allow_any_instance_of(Document).to receive(:update).and_wrap_original` — on the first call with `esign_status: "cancelled"`, call the original (which loads the commitment to touch at commit), then `CapitalCommitment.find(id).touch`. (A hook on `ESignature#update` does not reproduce: the signer's save re-saves an unchanged document, which does not load the owner.) | existing | `Given there is an approved Zoho document {string} for a capital commitment` · `Given the commitment is changed by Zoho's recall notice while the cancellation is saved` |
| `features/fund/fund_unit.feature` (H3, X3) | none | existing transfer setup | `Given a document is uploaded to the source commitment after the transfer page loads` |

H1, H2, E1, E3, E4, E5 and E6 are first run against the unchanged code and must fail with
`Attempted to touch a stale object: CapitalCommitment`; then the fix is applied and they must pass.
H3 and X3 are regression guards: the POST reloads and locks the commitment, so the old rescue cannot be
reached from a browser and these pass before and after. Run with `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <file>`,
Redis up on 6379.

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | N/A | No relation checks added |
| Dedup in SQL (`distinct.pluck`), batch bulk operations (`find_each`/`in_batches`) | N/A | No bulk operations added |
| Select only needed columns when loading many `account_entries`; no speculative `includes` of big associations | N/A | No account entry loads |
| Screen dates via `l(...)`; emails render `Mon dd, yyyy` via `EmailDateLocalization`; no human-format `strftime` | N/A | No dates rendered |
| Date inputs use `f.date_field` / `date_field_tag`; JS dates via `locale_date_format.js` | N/A | No inputs |
| Every query entity-scoped; Pundit `authorize`/`policy_scope` on every action | Applies | No query or action added; transfer keeps its `authorize` calls |
| MCP tool surfaces changed only via the ontology YAML (run the ontology drift feature) | N/A | No MCP surface changes |
| Cucumber only (no RSpec); `TEST_ENV_NUMBER=$RANDOM` on every run | Applies | All tests are Cucumber, see Test Plumbing |
| `bundle exec rubocop` clean, including the `IRM/RelationBlankPresent` cop | Applies | Run on the 3 app files and the step files |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
