# Template Check — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its diagrams rather
> than repeating them.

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

- **Existing models change** (`Document` validation + association, three generators' `context_for`,
  `DocGenJob`, `DocumentGeneratorBase#convert`, `DocxWorkspace`) — needs explicit approval
  ([File Map](#file-map), design D4/D5/D7).
- **Staleness by Shrine file id**, not a content hash — cheap, but assumes every replace issues a new id
  ([Queries and Indexes](#queries-and-indexes)).
- **Fix reference = `MessageVerifier` token + unique `fix_nonce`** — no preview table; check the
  same-turn refusal (`request_id` in payload) ([Transactions](#transactions-locking-and-concurrency)).
- **Fixer word gate per operation** — undo + report, final whole-file backstop ([Method Contracts](#method-contracts)).
- **Upload validation reads the Shrine cached file** synchronously; 25 MB cap ([Error Mapping](#error-mapping-and-logging)).
- **Answer-filter carve-out** — exact-match terms only, set aside before rules 4–5 ([Security Review](#security-review)).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/core/documents/models/document.rb` | Modified | `has_many :template_checks`; `current_template_check`; `template_fields_check` validation; `store_template_check` after commit; `docx?` |
| ② | `app/packs/core/documents/services/sablon_field_reader.rb` | New | Reads fields/instructions/literal «…»/paragraphs; `words_outside_fields` |
| ③ | `app/packs/core/documents/services/sablon_template_check.rb` | New | Rules 1–10, keyword list, misspelling map, `expression_problem` |
| ③ | `app/packs/core/documents/services/template_check_result.rb` | New | Value objects `TemplateCheckResult`, `TemplateCheckResult::Problem` |
| ④ | `app/packs/core/documents/models/template_check.rb` | New | Append-only row; `record!`, `current_for` |
| ④ | `db/migrate/20261209000000_create_template_checks.rb` | New | Table + indexes |
| ④ | `db/schema.rb`, `db/schema_test.rb` | Modified | Schema |
| ⑤ | `app/packs/core/documents/views/documents/_template_check_problems.html.erb` | New | Problem rows table (shared by form and card) |
| ⑤ | `app/packs/core/documents/views/documents/_template_check.html.erb` | New | Card (status, rows, Check now) |
| ⑤ | `app/packs/core/documents/views/documents/_form.html.erb` | Modified | Render problems in the error area |
| ⑤ | `app/packs/core/documents/views/documents/show.html.erb` | Modified | Card + `turbo_stream_from [@document, :template_check]` |
| ⑤ | `app/packs/core/documents/controllers/template_checks_controller.rb` | New | `create` (Check now) |
| ⑤ | `config/routes/core.rb` | Modified | `resource :template_check, only: :create` under documents |
| ⑤ | `app/packs/core/documents/policies/document_policy.rb` | Modified | `check_template?` |
| ⑤ | `app/packs/core/documents/jobs/template_check_job.rb` | New | Check now job + broadcast |
| ⑤ | `app/packs/core/documents/jobs/doc_gen_job.rb` | Modified | `template_check_gate`, warnings in `completed` |
| ⑤ | `app/packs/core/documents/helpers/document_generator_base.rb` | Modified | `convert` guard when `doc_template:` given |
| ⑤ | `app/packs/core/documents/services/template_check_backfill.rb` | New | Backfill service |
| ⑤ | `lib/tasks/template_checks.rake` | New | `template_checks:backfill` |
| ⑤ | `app/packs/ai/support_agents/services/docx_workspace.rb` | Modified | Delegate `validate_sablon_expression!`; use `DocxFieldBuilder` |
| ⑤ | `app/packs/ai/support_agents/tools/docx_insert_merge_field_tool.rb` | Modified | Description: `:elsif`, no `=` on block fields |
| ⑤ | `app/packs/ai/support_agents/services/template_fix_agent.rb` | Modified | Draft's check in `write_report` / notes; prompt keyword fix |
| ⑤ | `app/packs/core/documents/views/documents/_fix_me.html.erb` | Modified | Show the draft's check summary |
| ⑥ | `app/packs/core/documents/services/sablon_template_fixer.rb` | New | Fix operations + word gate |
| ⑥ | `app/packs/core/documents/services/docx_field_builder.rb` | New | Complex-field runs (extracted from `DocxWorkspace`) |
| ⑦ | `app/packs/core/documents/services/template_record_check.rb` | New | Read-only evaluation |
| ⑦ | `app/packs/core/documents/services/template_context_registry.rb` | New | `register` / `context_for` |
| ⑦ | `config/initializers/template_context_registry.rb` | New | Registers CapitalCommitment, Fund, InvestorKyc |
| ⑦ | `app/packs/funds/capital_commitments/services/capital_commitment_doc_generator.rb` | Modified | `self.context_for(cc, images: true)`; `generate` calls it |
| ⑦ | `app/packs/funds/funds/services/fund_doc_generator.rb` | Modified | `self.context_for(fund, start_date, end_date)`; `prepare_context` delegates |
| ⑦ | `app/packs/core/investor_kycs/services/kyc_doc_generator.rb` | Modified | `self.context_for(kyc, start_date, end_date, fund_id)`; delegate |
| ⑧ | `app/packs/ai/mcp_server/tools/document_tools/check_document_template_tool.rb` | New | MCP detail tool |
| ⑧ | `app/packs/ai/mcp_server/ontology/document.yml` | Modified | `check_document_template` entry |
| ⑧ | `app/packs/ai/mcp_server/services/mcp_tool_registry.rb` | Modified | Register the tool |
| ⑧ | `app/packs/ai/support_assistant/tools/support_assistant_fix_template_tool.rb` | New | Chat-only preview/apply |
| ⑧ | `app/packs/ai/customer_support_agent/skills/document_templates.md` | New | The guide |
| ⑧ | `app/packs/ai/customer_support_agent/services/fm_cs_chat_provider.rb` | Modified | Tools (web only for fix), prompt block, progress labels, `keep_terms` |
| ⑧ | `app/packs/ai/lp_assistant/tools/load_skill_tool.rb` | Modified | `initialize(skills_dir: SKILLS_DIR)` |
| ⑧ | `app/packs/ai/support_assistant/services/support_assistant_answer_filter.rb` | Modified | `keep_terms:` set-aside |
| ⑧ | `app/packs/core/documents/mailers/template_fixed_notifier.rb` | New | Bell to the uploader |
| docs | `docs/user_guides/document_templates_user_guide.md` | Modified | Template check section + FAQ |
| docs | `docs/modules/documents/template_check.md` | New | Module note with mermaid |
| tests | `test/fixtures/sablon_check/docx_template_builder.rb`, `sablon_check_fixtures.rb`, `build_fixtures.rb` | New | Fixtures built per scenario at runtime (no .docx checked in) |
| tests | `features/step_definitions/template_check_steps.rb` | New | Steps |
| tests | 9 feature files (see [Test Plumbing](#test-plumbing)) | New / Modified | Scenarios |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here, and nothing here is missing from it
- [ ] `core` files reference no `ai` or `funds` constant (registry is filled from `config/initializers`)
- [ ] Notifier sits beside the other document notifiers (`core/documents/mailers`)

---

## Schema Detail

**`template_checks`** (new): append-only check results per template file.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `id` | Added | bigint | — | no | — | PK | — |
| `entity_id` | Added | bigint | — | no | — | idx (belongs_to; no DB FK) | Tenant scope; `attr_readonly` |
| `document_id` | Added | bigint | — | no | — | composite idx (belongs_to; no DB FK) | The template |
| `file_id` | Added | string | 255 | no | — | composite idx | Shrine ids are ≤ ~80 chars; 255 leaves room for prefixes |
| `status` | Added | string | 12 | no | — | — | `unreadable` = 10 chars |
| `problem_count` | Added | integer | — | no | 0 | — | Card / warning |
| `stop_count` | Added | integer | — | no | 0 | — | Gate without parsing json |
| `auto_fixable_count` | Added | integer | — | no | 0 | — | Assistant offer |
| `result` | Added | json | — | yes | — | — | Problems capped at 500 rows (rest counted); ≤ ~200 KB |
| `source` | Added | string | 12 | no | — | — | `check_now` = 9 chars |
| `user_id` | Added | bigint | — | yes | — | idx (optional belongs_to; no DB FK) | Who |
| `before_fix_document_id` | Added | bigint | — | yes | — | idx (optional belongs_to; no DB FK) | Copy link |
| `fix_nonce` | Added | string | 36 | yes | — | unique idx | UUID; MySQL unique allows many NULLs |
| `created_at` | Added | datetime | — | no | — | composite idx | Order; no `updated_at` |

**Indexes:** `index_template_checks_on_doc_file_created (document_id, file_id, created_at)`;
`index_template_checks_on_entity_id`; `index_template_checks_on_user_id`;
`index_template_checks_on_before_fix_document_id`; unique `index_template_checks_on_fix_nonce`.

**Migration safety:** new empty table; no lock on `documents`; reversible (`create_table`); add to both
`db/schema.rb` and `db/schema_test.rb` by hand after `db:migrate` (local schema-drift rule), then
`db:clean_schema`.

**Reviewer checks**
- [ ] Every reference column has an index (no DB foreign keys, as support_assistant_reads); `fix_nonce` unique
- [ ] `status`/`source` validated with `inclusion:` matching the limits
- [ ] `TemplateCheck` has no `update`/`update_all` path (`readonly?` true after create)

---

## Method Contracts

**`SablonFieldReader`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(io_or_path)` | IO or String path | `FieldReading` (fields, invalid_instructions, literals, paragraphs, parts) | `SablonFieldReader::Unreadable` (not a zip, no `word/document.xml`, > 25 MB) | none | Yes |
| `#words_outside_fields` | — | `Array<String>` | — | none | Yes |

**`SablonTemplateCheck`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(reading)` | `FieldReading` | `TemplateCheckResult` | — | none | Yes |
| `.call_file(io_or_path)` | IO/path | `TemplateCheckResult` (status `unreadable` on `Unreadable`) | — | none | Yes |
| `.expression_problem(expr)` | String | `Problem` or nil (rules 1–3 only) | — | none | Yes |

**`TemplateCheckResult`** (Value)

| Method | Returns |
|---|---|
| `#status` | `"clean" \| "problems" \| "unreadable"` |
| `#problems` | `Array<Problem>` (`rule`, `field`, `where`, `part`, `fix`, `stops_generation?`, `auto_fixable?`) |
| `#stop_count`, `#auto_fixable_count`, `#summary` | Integers; `{values:, conditions:, loops:}` |
| `#as_json` | Hash stored in `result` (problems capped at 500) |

**`TemplateCheck`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.record!(document, result, source:, user: nil, before_fix_document: nil, fix_nonce: nil)` | — | `TemplateCheck` | `ActiveRecord::RecordNotUnique` (nonce) | insert | No — each call adds a row (by design) |
| `.current_for(document)` | `Document` | `TemplateCheck` or nil | — | 1 query | Yes |

**`SablonTemplateFixer`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(path)` | path of a .docx copy | `FixResult` (`changes`, `skipped`, `remaining` problems, `words_before`, `words_after`, `accepted?`, `fixed_path`) | `SablonFieldReader::Unreadable` | writes `fixed_path` in a tmp dir | Yes (same input → same output) |

**`TemplateRecordCheck`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(reading, record:)` | `FieldReading`, record | `RecordCheckResult` (`available?`, `conditions: [{field, value: "Yes"/"No"/"Error"}]`, `missing: [field]`, `not_lists: [field]`) | — (errors per field) | none (writes prevented) | Yes |

**`TemplateContextRegistry`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.register(type_name, &block)` | `"CapitalCommitment"` etc. | — | `ArgumentError` on duplicate | registry write at boot | Yes |
| `.context_for(record)` | record | Hash or nil (not registered) | whatever the builder raises | builder reads | Yes |

**`SupportAssistantFixTemplateTool`** (RubyLLM::Tool)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#execute(document_id:, mode:, reference: nil)` | Integer, `"preview"`/`"apply"`, String | preview: `{warning:, reference:, changes:, remaining:}`; apply: `{changes:, remaining:, template_link:, copy_link:}`; or `{error:}` | none (errors returned as text) | apply: Document create + attach, TemplateCheck insert, notifier | Apply: single use (nonce) |

**`CheckDocumentTemplateTool`** (ApplicationMcpTool)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(server_context:, document_id: nil, document_name: nil, record_type: nil, record_id: nil)` | per ontology | JSON (see design card ⑧) | none | may insert `TemplateCheck` (`assistant`) when none for current file | Yes (extra rows harmless) |

**Reviewer checks**
- [ ] `Unreadable` is handled by every caller (validation, job, gate, tools, backfill)
- [ ] Fixer never writes to the source path
- [ ] `TemplateRecordCheck` wraps everything in `ActiveRecord::Base.while_preventing_writes`

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `TemplateChecksController#create` | `document_id` (route) only | `authorize @document, :check_template?` after `policy_scope(Document).find` | `turbo_stream.replace dom_id(@document, :template_check)` with "Checking…"; HTML: redirect to document | `Pundit::NotAuthorizedError` → existing handler; not found → 404 |
| `DocumentsController#create/update` (unchanged action) | unchanged | unchanged | unchanged | 422 render with `@document.template_check_result` rows |

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] No new permitted params
- [ ] Check now answers `format.turbo_stream` with an HTML redirect fallback
- [ ] Document page keeps its existing breadcrumbs

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `TemplateCheck.current_for` | `where(document_id:, file_id:).order(created_at: :desc).limit(1)` | `(document_id, file_id, created_at)` | 1 | — |
| `DocGenJob#template_check_gate` | `current_for` once per template id | same | 1 per template | `@template_checks ||= {}` memo |
| Fix preview counts | `document.generated_documents.group("sent_for_esign OR esign_status <> ''").count` (one grouped count) | `documents.from_template_id` — **missing**; see check | ≤ thousands | — |
| Backfill | `Document.where(template: true).where(entity_id: …)` `find_each(batch_size: 100)` | `index_documents_on_entity_id` | ~300 (staging) | `select(:id, :entity_id, :file_data, :template, :name)` |

- `documents.from_template_id` has no index today; the preview count would scan by entity. Add
  `index_documents_on_from_template_id` in the same migration (documents is large: online DDL,
  `algorithm: :inplace`). **Flag:** this touches an existing large table.

**Reviewer checks**
- [ ] Every query is scoped by `entity_id` or by a document loaded through `policy_scope`
- [ ] No per-record query in the generation loop (memo by template id)
- [ ] `from_template_id` index migration is online (`ALGORITHM=INPLACE, LOCK=NONE`) on MySQL
- [ ] Phase features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Fix apply | one transaction: create before-fix `Document` → attach fixed file to original + save (audit comment) → insert `TemplateCheck` with `fix_nonce` and `before_fix_document_id` | `document.lock!` (row lock on the template) | Two applies / an upload during apply | unique `fix_nonce` (a reuse raises and rolls the whole transaction back) |
| Upload validation + store | save transaction; `TemplateCheck` insert in `after_save_commit` | — | — | — |
| Check now | none (job inserts one row) | — | — | debounce: `Rails.cache.write("template_check:#{id}", 1, expires_in: 60, unless_exist: true)` |

- Order inside apply: `document.lock!` → verify file id still equals the token's → create copy → attach
  → save → `TemplateCheck.record!(… fix_nonce:)` (raises on reuse → rollback) → commit → notifier.
- Shrine: copy the stored file to the new Document by `file_attacher.attach(document.file.download)`
  before re-attaching the original; promotion happens after commit.

**Reviewer checks**
- [ ] No email/notifier inside the transaction
- [ ] A failure at any step leaves the template's file unchanged (test X20 + an injected failure)
- [ ] Same-turn refusal: token payload `request_id` ≠ current turn's `request_id`

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `TemplateCheckJob` | `:default` | Check now | 3, polynomial | `ActiveRecord::RecordNotFound` | cache debounce 60 s per document | 60 s |
| Backfill | rake (foreground) | Post-deploy | — | — | — | — |

**Reviewer checks**
- [ ] Running the job twice only adds a second row
- [ ] Job re-checks `DocumentPolicy#check_template?` for `user_id`; no row when refused (X7)
- [ ] No cron entry needed

---

## External Integrations

N/A — no third-party calls. (The Support Assistant's LLM calls are unchanged; the fix tool calls no
outside service.)

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `SablonFieldReader::Unreadable` | reader | validation / job / gate / tools | "not a readable Word document" or "too large to check (over 25 MB)" | info log with document id |
| `TemplateCheck::Stopped` | `DocumentGeneratorBase#convert` guard | `DocGenJob#generate` rescue (existing) | "'<name>' was not generated: …" | existing `log_generation_error` |
| `ActiveRecord::RecordNotUnique` (nonce) | fix apply | tool | "That fix was already applied." | info |
| `ActiveSupport::MessageVerifier::InvalidSignature` / expired | fix apply | tool | "That preview has expired — here is a fresh one." (assistant re-previews) | info with user id |
| `ActiveRecord::ReadOnlyError` | record check | per-field rescue | "could not be evaluated" | debug |
| Any error in gate | `DocGenJob#template_check_gate` | rescue → treat as unchecked | nothing extra | warn log with template id |

**Reviewer checks**
- [ ] No bare rescue that hides a fix failure from the user
- [ ] Logs carry entity id, document id, file id

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `check_template?` = `update? && record.template?`; card visible under `show?`; tools via `McpRecordLookup` + `update?` |
| Tenant isolation | Documents loaded via `policy_scope`; `TemplateCheck.entity_id` copied from the document, `attr_readonly`; copy inherits entity/folder/owner |
| Secrets | Fix token signed with `message_verifier(:template_fix)` (secret_key_base); never logged |
| Input / output sanitisation | Problem `where` text escaped in ERB; assistant output through the existing answer filter + markdown sanitiser |
| Mass assignment | No new params |

**Reviewer checks**
- [ ] A user from another entity cannot reach any template check through the controller, job or either tool

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none — the check is always on (design D15); Support Assistant parts follow its existing per-firm gate |
| Cron / schedules | none |
| Deploy order | migration (table + `from_template_id` index) → code → backfill rake per region |
| Rollback | code rollback; the table is left unused |

**Reviewer checks**
- [ ] Safe to deploy before the backfill (cards say "Not checked yet"; generation checks on demand)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/documents/template_check_upload.feature` | `sablon_check/*.docx` | `:document` (template) | `When she saves the template file "…"`, `Then the template check lists N problems`, `Then the template check card shows "…"` |
| `features/documents/template_check_rules.feature` | rule fixtures | — | `Then problem N is rule R for "…" with fix "…"` |
| `features/documents/template_check_sablon_drift.feature` | rule fixtures stored as "before release" (saved without validation) | commitment | `Then the generated document shows the effect of rule R` |
| `features/documents/template_check_generation.feature` | FATCA fixtures | 10 commitments | `Then the run warned once about "…"` |
| `features/documents/template_check_backfill.feature` | 3 templates | — | `When ops runs the template check backfill for "…"` |
| `features/ai/support_assistant/template_check.feature` | scripted model | — | reuses "the model will look up … with" |
| `features/ai/support_assistant/template_fix.feature` | scripted model, `travel_to` | — | `And the model will fix "…" in mode "…"`, `Then the template "…" has the fixed file` |
| `features/ai/mcp_server/check_document_template.feature` | MCP client steps (existing) | — | — |
| `features/ai/support_agents/template_fix_agent.feature` | existing Fix Me stubs | — | — |
| `features/security/template_check_security.feature` | — | Northwind firm | reuse tenant-isolation steps |

- Fixtures are generated by `build_fixtures.rb` (rubyzip + a minimal document.xml per rule) and
  committed; never Ruby under `features/`.
- Templates "stored before release" are created by a Given step that saves without validation and deletes any check row.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SablonFieldReader` | Service | core | `.call`, `#words_outside_fields` | `DocxFormattingPreserver` |
| `SablonTemplateCheck` | Service | core | `.call`, `.call_file`, `.expression_problem` | `DocxNumberingFixer` |
| `SablonTemplateFixer` | Service | core | `.call` | `DocxNumberingFixer.fix!` |
| `DocxFieldBuilder` | Service | core | `.runs` | extracted from `DocxWorkspace` |
| `TemplateRecordCheck` | Service | core | `.call` | `DocumentGeneratorBase#render_read_only` |
| `TemplateContextRegistry` | Registry service | core | `.register`, `.context_for` | `McpToolRegistry` |
| `TemplateCheck` | Model (append-only) | core | `.record!`, `.current_for` | `SupportAssistantRead` |
| `TemplateChecksController` | Controller | core | `#create` | `DocumentsController#run_fix` |
| `TemplateCheckJob` | Job | core | `#perform` | `TemplateFixJob` |
| `TemplateCheckBackfill` | Service (rake) | core | `.call(entity_id:, execute:)` | existing ops rake services |
| `TemplateFixedNotifier` | Notifier | core | Noticed | `DocumentNotifier` |
| `CheckDocumentTemplateTool` | MCP tool | ai | ontology-generated | `ExplainNoticeTemplateTool` |
| `SupportAssistantFixTemplateTool` | RubyLLM tool | ai | `#execute` | `SupportAssistantCodeTool` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `TemplateChecksController#create` | `check_template?` | `policy_scope(Document).find(params[:document_id])` | none | scope | X5, X6 |
| `TemplateCheckJob` | `check_template?` re-checked | `Document.find` then `user.entity` membership + policy | ids | entity of document = user's accessible | X7 |
| Upload validation | existing `create?`/`update?` | existing | existing | existing | H1 |
| `check_document_template` | `show?` (document, record) | `McpRecordLookup.find` | ontology-validated | lookup scope | X10, X12, E56 |
| Fix preview | `update?` | `McpRecordLookup.find(user, "Document", id)` | `document_id`, `mode` | lookup scope | X13, X15 |
| Fix apply | `update?` + token binding | same + `lock!` | `reference` | token user/session/file | X14, X16, X17, X19, X20 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths and merge fields | Template expressions evaluated only inside `ActiveRecord::Base.while_preventing_writes`, segment by `respond_to?` then `public_send` (Sablon's own rule) | `template_record_check.rb` | X11 |
| 14 File names from data | Copy name = `"#{document.name} (before fix #{I18n.l(Time.current, format: :short)})"`; attached filename = original's | fix tool | H14 |
| 16 Enforce at the endpoint | Policy in controller, job and tool; not the button | as above | X5, X13 |
| 17 Impersonation | Existing Support Assistant gate refuses impersonated sessions | `SupportAgentPolicy#support_assistant?` | X18 |
| 21 PII and secrets | No values returned by the record check; `where` ≤ 60 chars of template text | reader, record check | H12 |
| 15, 18, 19, 20, 22, 23, 24 | N/A — see design Security table | — | — |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Counts via grouped `count`; existence via `exists?` |
| Dedup in SQL, batch bulk operations | Applies | Backfill `find_each(batch_size: 100)` |
| Select only needed columns for `account_entries`; no speculative `includes` | N/A | No ledger reads |
| Screen dates via `l(...)`; emails `Mon dd, yyyy`; no human `strftime` | Applies | Card time `l(check.created_at, format: :abbr_date_time)`; copy name via `I18n.l` |
| Date inputs / JS dates | N/A | No date inputs |
| Every query entity-scoped; Pundit on every action | Applies | See Security Detail |
| MCP tool surfaces only via ontology YAML | Applies | `document.yml` entry; run `features/ai/mcp_server/mcp_ontology.feature` |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | All tests Cucumber |
| `rubocop` clean incl. `IRM/RelationBlankPresent` | Applies | — |
| No query inside a row loop; Prosopite clean | Applies | Gate memo; card rows from json |
| Screens copy the reference screen | Applies | Card copies `documents/_fix_me`; form error area reused |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
