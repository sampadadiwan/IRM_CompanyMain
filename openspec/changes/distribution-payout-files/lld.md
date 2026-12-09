# Distribution Payout Files — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Spec](specs/funds/distribution-payout-files/spec.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This adds to [design.md](design.md); boxes ①–⑧ are the design's.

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

- **No FK from `payout_batch_items` to payments** (design D9): a deleted payment leaves a dangling id, read as
  "Payment deleted". Check this is acceptable, since it means no `dependent:` change on `CapitalDistributionPayment`. See
  [Schema Detail](#schema-detail).
- **Download runs in the request under `capital_distribution.with_lock`**, including the S3 upload of the file. See
  [Transactions](#transactions-locking-and-concurrency).
- **Own NACHA writer, no gem** (D6). Golden files are the proof. See [Method Contracts](#method-contracts).
- **`InvestorKyc::DEFAULT_BANK_ACCOUNT_TYPES`** is extracted from `investor_kycs/_form.html.erb`. This is the only
  existing-model edit and **needs the user's approval**.
- **"Closed" is derived** with one grouped query (D10). See [Queries](#queries-and-indexes).

---

## File Map

All new code is under `app/packs/funds/payout_files/` (inside the `funds` pack).

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `payout_files/models/payout_file_format.rb` | New | Settings, validations, `for_fund`, `pending_changes`, `account_type_code`, `audited` |
| ① | `payout_files/services/payout_sources.rb` | New | Allowlisted catalogue of fillings + value lambdas |
| ① | `payout_files/services/template_column_reader.rb` | New | Header row + preamble from xlsx/csv (≤ 20 rows) |
| ① ② | `payout_files/controllers/payout_file_formats_controller.rb` | New | edit, update, template_columns, template, confirm |
| ① ② | `payout_files/policies/payout_file_format_policy.rb` | New | `edit?`, `update?`, `confirm?`, `only_approver_confirm?`; Scope |
| ① | `payout_files/views/payout_file_formats/edit.html.erb` | New | FormCard page |
| ① | `payout_files/views/payout_file_formats/_nacha_fields.html.erb` | New | NACHA settings + account-type table |
| ① | `payout_files/views/payout_file_formats/_template_fields.html.erb` | New | Upload + header row |
| ① | `payout_files/views/payout_file_formats/_mapping_table.html.erb` | New | Column → filling rows + example row |
| ① | `payout_files/views/payout_file_formats/template_columns.turbo_stream.erb` | New | Replace `#payout_mapping_table` |
| ② | `payout_files/views/payout_file_formats/_confirm_modal.html.erb` | New | Action-summary cards |
| ② | `payout_files/helpers/payout_files_helper.rb` | New | Badges, confirm cards, refusal tooltips |
| ③ | `core/investor_kycs/models/investor_kyc.rb` | Modified | Add `DEFAULT_BANK_ACCOUNT_TYPES` constant (needs approval) |
| ③ | `core/investor_kycs/views/investor_kycs/_form.html.erb` | Modified | Read the constant instead of the inline list |
| ④ | `payout_files/services/payout_eligibility.rb` | New | Ready / left out + totals |
| ④ | `payout_files/services/aba_routing.rb` | New | `valid?(str)`, `normalize(str)` (checksum) |
| ⑤ | `payout_files/services/payout_file_writer.rb` | New | `.for(format)` → writer |
| ⑤ | `payout_files/services/nacha_file_writer.rb` | New | NACHA layout |
| ⑤ | `payout_files/services/bank_template_writer.rb` | New | xlsx (rubyXL) / csv writer |
| ⑥ | `payout_files/models/payout_batch.rb` | New | Status, `with_progress`, `closed?`, `cancel!`, file attachment, `audited` |
| ⑥ | `payout_files/models/payout_batch_item.rb` | New | Snapshot row |
| ⑥ | `payout_files/services/payout_batch_create.rb` | New | Trailblazer op (download) |
| ⑦ | `payout_files/controllers/payout_batches_controller.rb` | New | index, new, create, show, download, cancel, complete |
| ⑦ | `payout_files/policies/payout_batch_policy.rb` | New | Delegates to `CapitalDistributionPolicy`; `refusal_reason` |
| ⑦ | `payout_files/views/payout_batches/{index,new,show,_batch,_items,_cancel_modal,_complete_modal}.html.erb` | New | Tab, preview popup, batch view |
| ⑦ | `payout_files/views/payout_batches/{cancel,complete}.turbo_stream.erb` | New | Row replace + flash |
| ⑦ | `payout_files/jobs/payout_notify_job.rb` | New | Approver alerts with claim |
| ⑦ | `payout_files/mailers/payout_file_notifier.rb` | New | Noticed notifier |
| ⑦ | `payout_files/mailers/payout_file_mailer.rb` + `views/payout_file_mailer/*.html.erb` | New | Two emails |
| ⑦ | `app/javascript/controllers/payout_download_controller.js` | New | Close modal, reload tab frame |
| ⑦ | `app/javascript/controllers/payout_format_controller.js` | New | Kind switch show/hide, example row refresh |
| ⑦ | `funds/capital_distributions/views/capital_distributions/show.html.erb` | Modified | Actions item "Download Payout File" |
| ⑦ | `funds/capital_distributions/views/capital_distributions/_details.html.erb` | Modified | "Payout Files" pill + lazy frame |
| ⑦ | `funds/funds/views/funds/_card_actions_menu.html.erb` | Modified | "Payout File Format" item |
| ⑦ | `config/routes/fund.rb` | Modified | Routes below |
| ⑧ | `payout_files/jobs/payout_batch_complete_job.rb` | New | Completes ticked payments |
| — | `db/migrate/*_create_payout_file_formats.rb`, `*_create_payout_batches.rb`, `*_create_payout_batch_items.rb` | New | Tables |
| — | `config/initializers/filter_parameter_logging.rb` | Modified | `:offset_account_number` |
| — | `core/base/services/dev_pii_scrubber.rb` | Modified | `payout_file_formats.offset_account_number => :empty` |
| — | `core/security_events/...` | Unchanged | `data.exported` kind exists |
| — | `features/funds/payout_files/*.feature`, `features/security/payout_files_access.feature`, `features/step_definitions/funds/payout_file_steps.rb`, `test/fixtures/payout_files/*` | New | Tests |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout and Packwerk boundaries (`funds` already depends on `core`)

---

## Schema Detail

**`payout_file_formats`** (new): one fund's payout format.

| Column | Change | Type | Limit | Null | Default | Index | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | idx | Tenant; readonly |
| `fund_id` | Added | bigint | — | no | — | **unique** idx | One per fund |
| `kind` | Added | string | 20 | no | — | — | `nacha` / `bank_template` |
| `status` | Added | string | 20 | no | `"awaiting"` | — | Confirmation state |
| `bank_routing_number` | Added | string | 9 | yes | — | — | Digits only after normalize |
| `bank_name` | Added | string | 23 | yes | — | — | NACHA field width |
| `company_id` | Added | string | 10 | yes | — | — | NACHA field width |
| `company_name` | Added | string | 16 | yes | — | — | NACHA field width |
| `entry_description` | Added | string | 10 | yes | `"DISTRIB"` | — | NACHA field width |
| `routing_source` | Added | string | 100 | yes | — | — | `ifsc_code` or `field:<name>` (field names ≤ 100) |
| `account_type_map` | Added | json | — | yes | — | — | {type => checking/savings/none} |
| `offset_debit` | Added | boolean | — | no | false | — | Balancing debit |
| `offset_account_number` | Added | string | 255 | yes | — | — | `encrypts` ciphertext needs room; plain ≤ 17 validated |
| `template_data` | Added | text | — | yes | — | — | Shrine JSON |
| `header_row` | Added | integer | — | no | 1 | — | 1–20 |
| `column_mappings` | Added | json | — | yes | — | — | ≤ 60 entries validated |
| `changed_by_id` | Added | bigint | — | yes | — | — (model association) | Maker |
| `changed_at` | Added | datetime | — | yes | — | — | Shown in note |
| `confirmed_by_id` | Added | bigint | — | yes | — | — (model association) | Confirmer |
| `confirmed_at` | Added | datetime | — | yes | — | — | Shown |
| `only_approver` | Added | boolean | — | no | false | — | Recorded self-confirm |
| `approvers_notified_at` | Added | datetime | — | yes | — | — | Send-once claim |

**`payout_batches`** (new): one download.

| Column | Change | Type | Limit | Null | Default | Index | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | idx | Tenant |
| `fund_id` | Added | bigint | — | no | — | idx | Scope/report |
| `capital_distribution_id` | Added | bigint | — | no | — | **unique** (`capital_distribution_id`, `number`) | Parent + numbering |
| `number` | Added | integer | — | no | — | in unique idx | Batch #n |
| `kind` | Added | string | 20 | no | — | — | Format used |
| `status` | Added | string | 20 | no | `"open"` | — | open / cancelled |
| `effective_date` | Added | date | — | no | — | — | Payment date on complete |
| `payments_count` | Added | integer | — | no | 0 | — | Tab row |
| `total_cents` | Added | decimal | 20,2 | no | 0 | — | Same type as `net_payable_cents` |
| `currency` | Added | string | 3 | no | — | — | Fund currency at download |
| `file_data` | Added | text | — | no | — | — | Shrine JSON |
| `file_name` | Added | string | 255 | no | — | — | Served name |
| `format_version` | Added | integer | — | yes | — | — | `audits.version` of the format |
| `created_by_id` | Added | bigint | — | no | — | — (model association) | Downloader |
| `cancelled_by_id` | Added | bigint | — | yes | — | — (model association) | Canceller |
| `cancelled_at` | Added | datetime | — | yes | — | — | |
| `cancel_reason` | Added | string | 500 | yes | — | — | 10–500 validated |
| `approvers_notified_at` | Added | datetime | — | yes | — | — | Send-once claim |

**`payout_batch_items`** (new): snapshot per payment.

| Column | Change | Type | Limit | Null | Default | Index | Why it's needed |
|---|---|---|---|---|---|---|---|
| `payout_batch_id` | Added | bigint | — | no | — | idx | Parent |
| `capital_distribution_payment_id` | Added | bigint | — | no | — | idx (no FK — D9) | Hold check (D9) |
| `investor_kyc_id` | Added | bigint | — | yes | — | — | Link from batch view |
| `investor_name` | Added | string | 255 | no | — | — | Snapshot |
| `routing_number` | Added | string | 20 | yes | — | — | Snapshot (public code) |
| `account_last4` | Added | string | 4 | yes | — | — | Masked only |
| `amount_cents` | Added | decimal | 20,2 | no | — | — | As written |
| `sec_code` | Added | string | 3 | yes | — | — | PPD/CCD; null for templates |
| `created_at` | Added | datetime | — | no | — | — | `insert_all` sets it explicitly |

**Migration safety:** three new empty tables, no backfill, reversible (`create_table`). Update `db/schema.rb`
**and** `db/schema_test.rb` by hand and run `db:clean_schema` (memory: the local dev DB lags schema.rb). Don't migrate
the shared dev DB from a side branch.

**Reviewer checks**
- [ ] Every new column and index has a "why", and none is unjustified
- [ ] Every reference column has an index (no DB foreign keys — repo convention, design B2); "one format per fund" and "batch number per distribution" are unique indexes
- [ ] Column limits match validation limits (NACHA widths)
- [ ] Both schema files updated; the migrations reverse cleanly

---

## Method Contracts

**`PayoutFileFormat`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.for_fund(fund)` | Fund | format or nil | — | 1 query | Yes |
| `#nacha?` / `#active?` / `#awaiting?` | — | bool | — | — | Yes |
| `#save_change(by:)` | User | bool | — | Sets awaiting, maker, clears confirmer + `approvers_notified_at` only if `changed_for_confirmation?`; enqueues `PayoutNotifyJob` after commit | Yes (no change → no state change) |
| `#confirm!(by:, only_approver:)` | User, bool | self | `ActiveRecord::RecordInvalid` | active, confirmer, audit | No-op when not awaiting |
| `#pending_changes` | — | Array of `{label, from, to}` + fixed values | — | Reads the latest audit | Yes |
| `#account_type_code(type)` | String | `:checking` / `:savings` / nil | — | Case-insensitive lookup | Yes |
| `#routing_for(kyc)` | InvestorKyc | String or nil | — | Reads `ifsc_code` or `json_fields[name]` | Yes |

**`PayoutSources`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `CATALOGUE` | — | frozen Hash key → `{label, kind, formats}` | — | — | — |
| `.value(mapping, row, format)` | mapping Hash, `ReadyRow`, format | String / BigDecimal / nil | `KeyError` (unknown source: impossible after validation) | — | Yes |
| `.escape_formula(str)` | String | String prefixed `'` when it starts with `= + - @` | — | — | Yes |

**`TemplateColumnReader`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(io:, ext:, header_row:)` | IO, `"xlsx"`/`"csv"`, 1..20 | `{columns: [{index:, letter:, name:}], preamble_rows: n}` | `TemplateColumnReader::Unreadable` | Reads ≤ 20 rows | Yes |

**`PayoutEligibility`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(distribution, format)` | CapitalDistribution, PayoutFileFormat | `Result(ready: [ReadyRow], left_out: [LeftOutRow], ready_total_cents:, left_out_total_cents:)` | — | 3 reads | Yes |

`ReadyRow = Struct(payment_id, kyc_id, investor_name, investing_entity, folio_id, routing, account, account_type_label,
account_type_code, sec_code, amount_cents)` · `LeftOutRow = Struct(payment_id, investor_name, amount_cents, reason)`.

**`AbaRouting`** — `.normalize(str)` → digits-only string or nil; `.valid?(str)` → 9 digits and checksum ≡ 0 mod 10.

**`PayoutFileWriter` / `NachaFileWriter` / `BankTemplateWriter`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `PayoutFileWriter.for(format)` | format | writer instance | — | — | Yes |
| `#write(rows:, format:, effective_date:, batch_number:, distribution:, now:)` | as named | `{bytes:, file_name:, content_type:}` | `BankTemplateWriter::Unreadable` (template) | none | Yes (pure; same input → same bytes) |

**`PayoutBatch`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.with_progress` | — | relation with `items_count`, `done_count` | — | 1 grouped query | Yes |
| `.held_payment_ids(distribution_id)` | id | Hash payment_id → number | — | 1 pluck | Yes |
| `#closed?` | — | bool (open && done == items) | — | uses loaded counts | Yes |
| `#cancel!(by:, reason:)` | User, String | self | `RecordInvalid` | status, canceller, audit | No-op if already cancelled? No: raises "not cancellable" (X29) |

**`PayoutBatchCreate`** (Trailblazer operation)

| Step | Does | Fails with |
|---|---|---|
| `validate_date` | `effective_date >= Date.current` (entity time zone) | "Effective date can't be in the past" |
| `lock_and_check` | `distribution.with_lock`; format active; `PayoutEligibility.call` | "…awaiting confirmation" / "Nothing ready to pay" / "Batch #n was just created by X — refresh…" |
| `write_file` | `PayoutFileWriter.for(format).write(...)` | "Couldn't write the file: …" |
| `save_batch` | batch + `PayoutBatchItem.insert_all` + attach | "Couldn't save the payout file — nothing was recorded, try again" |
| `record_event` (after commit) | `SecurityEvents.record("data.exported", user:, details: { what: "payout_batches#download", name: "Batch #n — <title>" })` | never fails the op |
| `enqueue_notify` (after commit) | `PayoutNotifyJob.perform_later("batch", id)` | — |

Input `ctx`: `capital_distribution:`, `user:`, `effective_date:`, `preview_at:`. Output `ctx[:batch]`, `ctx[:file]`.

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Writers are pure (no DB, no `Time.now` inside; `now:` passed in)
- [ ] Anything a retry can repeat is idempotent

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `PayoutFileFormatsController#edit` | — | `edit?` | FormCard page | 403 redirect |
| `#update` | `payout_file_format: [:kind, :bank_routing_number, :bank_name, :company_id, :company_name, :entry_description, :routing_source, :offset_debit, :offset_account_number, :header_row, :template, { account_type_map: {} }, { column_mappings: [:column, :index, :source, :value, :format] }]` | `update?` | redirect edit + flash "Saved — awaiting confirmation by another approver" | 422 render edit |
| `#template_columns` | `template` file, `header_row` | `update?` | turbo_stream replace `#payout_mapping_table` | turbo_stream with field error |
| `#template` | — | `edit?` | `send_data` stored template | 403 |
| `#confirm` | — | `confirm?` | redirect + flash "Payout file format confirmed" | redirect + alert |
| `PayoutBatchesController#index` | `capital_distribution_id` | `index?` (on distribution) | frame `payout_batches_frame` | 403 |
| `#new` | `capital_distribution_id` | `new?` | frame `modal` | frame with refusal message |
| `#create` | `effective_date`, `preview_at` | `create?` | `send_data` (form `data-turbo=false`) | redirect distribution + alert |
| `#show` | `id` | `show?` | frame | 403 |
| `#download` | `id` | `download?` | `send_data` stored bytes | 403 |
| `#cancel` | `cancel_reason` | `cancel?` | turbo_stream replace `dom_id(batch)` + flash; HTML redirect fallback | turbo_stream modal errors |
| `#complete` | `payment_ids: []` | `complete?` | turbo_stream flash "Marking 2 payments completed…" | turbo_stream alert |

- `payment_ids` are intersected with the batch's own not-completed item ids in the job. Foreign ids are ignored.
- `column_mappings[].source` is validated against `PayoutSources::CATALOGUE` in the model (X14), not just in params.
- Breadcrumbs: `fund_bread_crumbs(@fund)` + "Payout File Format". Batch frames are tab content (no breadcrumbs).

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `fund_id`, `status`, `changed_by_id`, `confirmed_by_id`, `only_approver`
- [ ] Row actions answer `turbo_stream` with an HTML fallback
- [ ] Lazy frames render only their frame for `turbo_frame_request?`

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `PayoutFileFormat.for_fund` | `where(fund_id:).first` | unique fund_id | 1 | — |
| `PayoutEligibility` payments | `distribution.capital_distribution_payments.select(:id, :investor_name, :net_payable_cents, :completed, :folio_id, :capital_commitment_id, :fund_id).includes(capital_commitment: :investor_kyc)` | `capital_distribution_id` | ≤ 5,000 | includes (2 extra queries) |
| awaiting KYC ids | `BankDetailChange.awaiting.where(investor_kyc_id: ids).unscope(:order).distinct.pluck(:investor_kyc_id)` | `investor_kyc_id` | ≤ 5,000 ids | — |
| held ids | `PayoutBatchItem.joins(:payout_batch).where(payout_batches: { capital_distribution_id:, status: "open" }).pluck(:capital_distribution_payment_id, "payout_batches.number")` | items.batch_id + batches unique | ≤ 5,000 | — |
| payout keys | `FormCustomField.payout_keys_for(form_type_ids)` | existing | ≤ 50 | — |
| `with_progress` | `LEFT JOIN payout_batch_items LEFT JOIN capital_distribution_payments ... GROUP BY payout_batches.id` selecting `COUNT(items.id)`, `SUM(CASE WHEN payments.id IS NULL OR payments.completed THEN 1 ELSE 0 END)` | items.batch_id, payments PK | ≤ 50 batches | `includes(:created_by)` |
| approvers | `entity.employees.with_role(:approver).where(active: true)` then `FundPolicy#update?` per user (cached roles) | roles | ≤ 50 | — |
| other approver (policy) | same query, `.where.not(id: maker).find_each` stop at first allowed | roles | ≤ 50 | memoised |

- `BankDetailChange.awaiting.where(investor_kyc_id:)` uses the existing `[investor_kyc_id, status]` index, so no new index is needed.
- New `DISTINCT` queries run once on dev MySQL (memory: SQLite hides MySQL DISTINCT/ORDER errors).

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` or by a parent loaded through a policy scope
- [ ] No N+1: the preview, tab and batch view budgets (E78–E81) pass under `PROSOPITE=1`
- [ ] `capital_distribution_payments` is read with `select` (large-table rule)

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Download (`PayoutBatchCreate`) | batch + items + file attach | `capital_distribution.with_lock` (row lock) | Two clicks / two users double-paying (E62, E63) | unique (`capital_distribution_id`, `number`) |
| Format save | format row + audit | none (last write wins, then awaiting) | — | — |
| Confirm | format row + audit | `format.with_lock` | Confirming a version changed in the meantime | status must be awaiting inside the lock |
| Cancel | batch row + audit | `batch.with_lock` | Cancel vs complete race | status open inside the lock |
| Completion job | per payment (existing op) | none new | — | skips `completed: true` |

- The S3 upload happens inside the lock and transaction (Shrine promotes after save). Accepted: it's a single object of
  ≤ 1 MB, and the alternative (upload first, then lock) leaves orphan files on refusal. If the upload fails, the
  transaction rolls back (X26).
- No email is sent inside a transaction. The notify job is enqueued `after_commit`.
- Lock order: distribution, then nothing else. Batch and format locks are never taken together.

**Reviewer checks**
- [ ] No external HTTP call other than the S3 put inside the lock; it's bounded by the Shrine/S3 timeout
- [ ] Lock order is consistent

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `PayoutNotifyJob(kind, id)` | `:default` | after_commit of format save / batch create | Sidekiq default (25) | `RecordNotFound` | conditional UPDATE claim on `approvers_notified_at` | — |
| `PayoutBatchCompleteJob(batch_id, payment_ids, user_id)` | `:default` | Batch › Mark Completed | 3 | `RecordNotFound` | skips completed payments; `batch.with_lock` only to re-check status | — |

**Reviewer checks**
- [ ] Running either job twice is harmless (E22, E76, E87)
- [ ] The completion job re-checks `PayoutBatchPolicy#complete?` for the user (X36)
- [ ] No cron

---

## External Integrations

N/A — no third-party API. Files go to the existing Shrine storage.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `TemplateColumnReader::Unreadable` | template upload | controller `template_columns` | Field error (X9–X11) | info log |
| `BankTemplateWriter::Unreadable` | download | op `write_file` | Flash "Couldn't write the file: …" (X24) | `ExceptionNotifier` |
| `Shrine::Error`, `Aws::S3::Errors::ServiceError` | `save_batch` | op rescues, fails | Flash X26 | `ExceptionNotifier` with batch context (distribution id) |
| `ActiveRecord::RecordNotUnique` (number) | `save_batch` | op fails as "just created" | E62 message | info log |
| `Pundit::NotAuthorizedError` | any | `ApplicationController` | Standard refusal | existing |
| Job failures | jobs | Sidekiq retry | Bell on final failure (completion) | `ExceptionNotifier` |

- Logs carry `entity_id`, `capital_distribution_id`, `payout_batch_id`. They never carry account numbers or file bytes.

**Reviewer checks**
- [ ] No bare `rescue => e` that swallows errors
- [ ] No account numbers in log lines or exception emails

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `PayoutFileFormatPolicy` → `FundPolicy#update?`; `PayoutBatchPolicy` → `CapitalDistributionPolicy#update?` / `#payments_completed?` |
| Tenant isolation | Formats loaded by `policy_scope(PayoutFileFormat).find_by!(fund_id: @fund.id)` after `@fund = policy_scope(Fund).find(params[:fund_id])`; batches via `policy_scope(PayoutBatch)` |
| Secrets | `offset_account_number` `encrypts`, filtered, shown `••last4` |
| Input / output sanitisation | ERB escaping; `PayoutSources.escape_formula` for xlsx/csv cells; upload type + size |
| Mass assignment | Permit list above; status fields never permitted |

**Reviewer checks**
- [ ] A user from another entity can't reach a format, batch or file through any route or job (X31)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None. The feature is inert until a fund has a format. |
| Cron / schedules | None |
| Deploy order | migrations → code |
| Rollback | Revert code; the tables can stay (unused) or be dropped. No existing data changed. |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `payout_file_format.feature` (F1) | — | existing fund, user (approver role), form type + `FormCustomField` with `payout_field` | `Given the fund's KYC form has a bank-code payout field "ABA Routing Number"`, `When I save the NACHA settings`, `Then the payout format is "Awaiting confirmation"` |
| `payout_file_download.feature` (F2) | Freeze time Thu Dec 10, 2026 | distribution + payments + KYCs (existing steps) | `Given an active NACHA payout format`, `When I open Download Payout File`, `Then the ready list is …` |
| `payout_nacha_file.feature` (F3) | `test/fixtures/payout_files/alpha-q3-batch-1.ach` etc. | — | `Then the downloaded file matches "…"` (line by line, fixed creation time) |
| `payout_bank_template.feature` (F4) | `test/fixtures/payout_files/bulk_ach_upload.xlsx`, `bulk_neft_upload.csv`, `with_preamble.xlsx` | — | `When I upload the bank template "…"`, `Then row 2 of the payout file is …` |
| `payout_batches.feature` (F5) | — | — | `When I cancel batch 1 with reason "…"`, `When I mark batch 1 completed except "…"` (Sidekiq inline) |
| `features/security/payout_files_access.feature` (F6) | — | other firm (existing security steps) | reuse `tenant_isolation_batch1` direct-request steps |

- Downloads: Playwright `page.expect_download` captures the file. Every When-step drives the real screen (memory: E2E through UI);
  direct-request rows only in F6.
- Query budget rows use the existing "runs at most N database queries" step.
- Ruby helpers live in `test/fixtures/`, never `.rb` under `features/` (memory).

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `PayoutFileFormat` | Model | funds | as above | `BankDetailChange` (status + confirm!) |
| `PayoutBatch`, `PayoutBatchItem` | Model | funds | as above | `CapitalDistributionPayment` (money cents) |
| `PayoutBatchCreate` | Trailblazer operation | funds | `.call(ctx)` | `CapitalDistributionPaymentUpdate` |
| `PayoutEligibility` | Service | funds | `.call` | `CapitalDistributionWarnings` |
| `NachaFileWriter`, `BankTemplateWriter`, `PayoutFileWriter` | Service (pure) | funds | `#write` | — |
| `PayoutSources`, `TemplateColumnReader`, `AbaRouting` | Service | funds | class methods | — |
| `PayoutFileFormatsController`, `PayoutBatchesController` | Controller (thin) | funds | REST + member actions | `CapitalDistributionsController` |
| `PayoutFileFormatPolicy`, `PayoutBatchPolicy` | Policy (parent delegation) | funds | predicates + Scope | `CapitalDistributionPaymentPolicy#payments_completed?` |
| `PayoutNotifyJob`, `PayoutBatchCompleteJob` | Job | funds | `perform` | `BankDetailChangeNotifyJob`, `payments_completed` |
| `PayoutFileNotifier`, `PayoutFileMailer` | Notifier / Mailer | funds | `email_method` | `InvestorKycNotifier` |
| `payout_download_controller.js`, `payout_format_controller.js` | Stimulus | app/javascript | targets/actions | existing modal controllers |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Format edit/template | `edit?` | `policy_scope(Fund).find` → `for_fund` | — | format.entity_id = fund.entity_id | X31, X32 |
| Format update | `update?` | same | list above | entity/fund readonly | X20, X32 |
| Template columns | `update?` | same | file, header_row | — | X9, X10 |
| Confirm | `confirm?` | same | — | — | X17, X18, X31 |
| Batches index/new/show | `index?`/`new?`/`show?` | `policy_scope(CapitalDistribution).find` / `policy_scope(PayoutBatch).find` | — | batch.entity_id | X30, X31, X34 |
| Batch create | `create?` | distribution via scope | effective_date, preview_at | distribution in scope | X30, X33 |
| Batch download | `download?` | `policy_scope(PayoutBatch).find` | — | — | X30, X31 |
| Cancel / complete | `cancel?` / `complete?` | same | reason / payment_ids | ids ∩ batch items | X28, X35 |
| `PayoutBatchCompleteJob` | `complete?` re-checked | `PayoutBatch.find` + user reload | — | user.entity_id = batch.entity_id | X36 |
| `PayoutNotifyJob` | recipients filtered by `FundPolicy#update?` | `find` | — | recipients from batch's entity only | H24, H8 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | `routing_source` validated against `FormCustomField.payout_keys_for`; read `json_fields[name]` | `payout_file_format.rb` | X5, X6 |
| 14 File names from data | `parameterize` fund + distribution titles; `send_data filename:` | `nacha_file_writer.rb`, `bank_template_writer.rb` | H17 |
| 16 Enforce at the endpoint | same policy predicates in menu helper, actions, job | policies | X22, X33, X34 |
| 17 Impersonation | `SecurityEvents.record` default `actor: :current` records the support user | op | E77 |
| 18 Second person on money | `PayoutFileFormatPolicy#confirm?`; `BankDetailChange.awaiting` exclusion | policy, eligibility | H7, H9, X17, H11 |
| 19 Verification flags | `status`, `confirmed_by_id` not permitted | controller | X20 |
| 20 Security events | `SecurityEvents.record("data.exported", details: { what:, name: })` (existing kind) | op, `#download` | H19, E65 |
| 21 PII and secrets | `encrypts :offset_account_number`; `filter_parameters += [:offset_account_number]`; `DevPiiScrubber` `payout_file_formats => { offset_account_number: :empty }` | model, initializer, scrubber | H4 |
| 22 Emails that carry access | No attachments; link to the distribution page | mailer views | H24 |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`/`none?` for "has batches" / "has format" |
| Dedup in SQL, batch bulk operations | Applies | `distinct.pluck` for awaiting ids; `find_each` in the completion job |
| Select only needed columns for large tables | Applies | `capital_distribution_payments` read with `select` |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | `l(batch.effective_date)` on screens; mailer views use bare `l(...)` (EmailDateLocalization); file dates use the format's own strftime (machine format, allowed) |
| Date inputs via `f.date_field` / `date_field_tag` | Applies | Effective date in the popup uses `date_field_tag` |
| Every query entity-scoped; Pundit on every action | Applies | See Security Detail |
| MCP ontology | N/A | No MCP tool changes |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | F1–F6 |
| rubocop clean incl. `IRM/RelationBlankPresent` | Applies | Run on changed files |
| No query in row loops; `PROSOPITE=1` clean | Applies | Query budget E78–E81 |
| Screens copy reference screens | Applies | design.md Screen standards; mocks in `mocks/` |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
