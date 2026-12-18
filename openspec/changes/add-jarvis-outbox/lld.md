# Jarvis Outbox (Phase 2a) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Specs](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links to its diagrams and worked examples rather than repeating them.

> **Reviewable, not descriptive.** Every section states concrete decisions and ends with **Reviewer checks**.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Algorithms](#algorithms)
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

- **Batched eligibility must equal `CapitalRemittance#notification_blocked_reasons`.** The single-record method issues ~6 queries; drafting 50 needs a batched twin that returns the same words. Drift guard E211. → [Algorithms › Eligibility](#eligibility-batched).
- **At-most-once sending** via the `sending` claim; an interrupted job becomes `failed/uncertain`, never a retry. → [Background Jobs](#background-jobs).
- **Challenge derivation and verification** with `webauthn` 3.x; RP id from `BASE_URL`, never the request host. → [Algorithms › Challenge](#digest-and-challenge), [External Integrations](#external-integrations).
- **Lock order** approval → entity_setting → messages (by id) in confirm; draft takes only entity_setting. → [Transactions](#transactions-locking-and-concurrency).
- **Existing-model edits** (flagged): `send_notification` / `send_kyc_form` / `SendKycFormJob` keyword, two notifiers' `email_data`, `ApplicationMailer` note, mailer layout, permissions flag append. → [File Map](#file-map).
- **New gem** `webauthn` (cedarcode, MIT) — bundler-audit and Brakeman in the gate.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Producers | `app/packs/ai/jarvis/services/jarvis_outbox_tools.rb` | New | Four outbox tools; `for_model` + cards |
| ① | `app/packs/ai/jarvis/services/jarvis_tool_runner.rb` | Modified | Dispatch `category: outbox` to `JarvisOutboxTools` |
| ① | `app/packs/ai/jarvis/services/jarvis_tool_allowlist.rb` | Modified | Drop outbox tools when flag off |
| ① | `app/packs/ai/jarvis/services/jarvis_tool_declarations.rb` | Modified | Four declarations |
| ① | `app/packs/ai/jarvis/config/jarvis_tools.yml` | Modified | `jarvis_tools:` entries with `category: outbox` |
| ① | `app/packs/ai/jarvis/config/jarvis_instruction.md.erb`, `services/jarvis_instruction.rb` | Modified | Outbox rule (on/off variants) |
| ① | `app/packs/ai/jarvis/views/jarvis/_outbox_batch.html.erb`, `_outbox_approval_card.html.erb` | New | Panel cards |
| ① | `app/javascript/controllers/jarvis_controller.js` | Modified | slot `outbox`; `relayOutboxUpdate` |
| ① | `app/packs/ai/jarvis/config/jarvis_outbox_questions.yml`, `services/jarvis_spike_score.rb` | New / Modified | Outbox question set; "claimed sent" check |
| ② Draft maker | `app/packs/ai/agent_outbox/services/agent_outbox_draft.rb` | New | Single entry point |
| ② | `…/services/agent_outbox_kinds.rb` | New | Registry + batched eligibility |
| ② | `…/services/agent_outbox_note_filter.rb` | New | Note rules |
| ② | `…/services/agent_outbox_fingerprint.rb` | New | Canonical JSON + SHA-256, batched inputs |
| ② | `…/services/agent_outbox_limits.rb` | New | Allowances |
| ③ Record | `app/packs/ai/agent_outbox/models/agent_outbox_message.rb` | New | Statuses, `transition!`, scopes |
| ④ Screens | `…/controllers/agent_outbox_messages_controller.rb` | New | index/show/preview/edit/update/hold/release/discard/bulk |
| ④ | `…/policies/agent_outbox_message_policy.rb` | New | Scope + actions |
| ④ | `…/views/agent_outbox_messages/{index,_tab,_row,_grid_stats,show,_history,edit,_discard_modal}.html.erb` | New | Screens |
| ④ | `…/helpers/agent_outbox_helper.rb`, `…/decorators/agent_outbox_message_decorator.rb` | New | Badges, money, reasons |
| ④ | `app/packs/core/base/views/layouts/modernize/_company_menus.html.erb` | Modified | "Outbox" entry |
| ⑤ Proposal | `…/models/agent_outbox_approval.rb`, `…/services/agent_outbox_proposal.rb` | New | Proposal row, digest, challenge |
| ⑤ | `…/controllers/agent_outbox_approvals_controller.rb`, `…/policies/agent_outbox_approval_policy.rb` | New | create/show/options/send_code/confirm |
| ⑤ | `…/views/agent_outbox_approvals/{_modal,_result,_code_form}.html.erb` | New | Action-summary popup |
| ⑤ | `app/javascript/controllers/outbox_approval_controller.js` | New | WebAuthn get, code form, relay |
| ⑥ Confirmation | `app/packs/core/users/services/approval_confirmation.rb`, `passkey_assertion.rb`, `passkey_registration.rb` | New | Verify passkey / code |
| ⑥ | `app/packs/core/users/models/webauthn_credential.rb` | New | Passkey |
| ⑥ | `app/packs/core/users/controllers/passkeys_controller.rb`, `policies/passkey_policy.rb`, `views/passkeys/*`, `views/users/_passkeys_card.html.erb` | New | Profile section |
| ⑥ | `app/packs/core/users/mailers/passkey_mailer.rb` + views | New | Added / removed emails |
| ⑥ | `app/javascript/controllers/passkey_controller.js` | New | WebAuthn create |
| ⑥ | `app/packs/core/users/models/user.rb` | Modified | `has_many :webauthn_credentials`; `webauthn_id` |
| ⑥ | `app/packs/core/security_events/…/security_event_catalogue.rb` | Modified | `passkey.added`, `passkey.removed` |
| ⑥ | `config/initializers/webauthn.rb`, `Gemfile`, `Gemfile.lock` | New / Modified | RP config; gem |
| ⑦ Send | `app/packs/ai/agent_outbox/operations/agent_outbox_confirm.rb` | New | Trailblazer op |
| ⑦ | `…/jobs/agent_outbox_send_job.rb` | New | Per-draft send |
| ⑦ | `app/packs/funds/capital_remittances/models/capital_remittance.rb` | Modified | `send_notification(reminder:, outbox_message_id: nil)` |
| ⑦ | `app/packs/funds/capital_remittances/mailers/capital_remittance_notifier.rb` | Modified | `email_data` + `agent_outbox_message_id` |
| ⑦ | `app/packs/core/investor_kycs/models/investor_kyc.rb`, `jobs/send_kyc_form_job.rb`, `mailers/investor_kyc_notifier.rb` | Modified | Thread `outbox_message_id` |
| ⑦ | `app/packs/core/base/mailers/application_mailer.rb`, `views/layouts/mailer.html.erb`, `app/packs/ai/agent_outbox/views/agent_outbox/_note.html.erb` | Modified / New | Note in email |
| ⑧ Upkeep | `…/jobs/agent_outbox_upkeep_job.rb`, `config/schedule.rb` | New / Modified | Hourly |
| Gate | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | append `enable_agent_outbox` |
| Gate | `app/packs/core/entities/models/entity_setting.rb`, `Admin::EntitiesController`, admin form | Modified | Allowances |
| Guard | `lib/rubocop/cop/irm/agent_direct_investor_send.rb`, `.rubocop.yml` | New / Modified | D38 |
| Rate limit | `config/initializers/rack_attack.rb` | Modified | confirm, passkeys throttles |
| Privacy | `config/initializers/filter_parameter_logging.rb`, `DevPiiScrubber` | Modified | assertion/credential/code; note |
| Routes | `config/routes.rb` (or pack routes) | Modified | below |
| Migrations | 5 files (below) | New | Schema |
| Docs | `docs/user_guides/agent_outbox_user_guide.md`, `jarvis_voice_user_guide.md`, `two_factor_authentication_user_guide.md`, `docs/modules/ai/jarvis/jarvis_voice_design.md` | New / Modified | Guides, design note |

**Reviewer checks**
- [ ] Every class in design's class diagram has a file here
- [ ] New pack `app/packs/ai/agent_outbox/` — no `package.yml` under `app/packs/ai` (matches Phase 0); server restart noted (new folder)
- [ ] Existing-model changes are only the keyword/param threading listed

---

## Schema Detail

**`agent_outbox_messages`** (new): one draft and its life.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | FK; composite | Tenant |
| `kind` | Added | string | 40 | no | — | unique slot | registry key; 40 fits future names |
| `record_type` | Added | string | 40 | no | — | `(record_type, record_id)` | polymorphic |
| `record_id` | Added | bigint | — | no | — | same | — |
| `investor_id` | Added | bigint | — | no | — | FK | name/search |
| `fund_id` | Added | bigint | — | yes | — | FK | KYC has none |
| `batch_ref` | Added | string | 12 | no | — | `(entity_id, batch_ref)` | "OB-" + 4 base32; unique per entity per day enforced in code with retry |
| `status` | Added | string | 12 | no | "pending" | `(entity_id, status, created_at)`; `(status, expires_at)` | lifecycle |
| `open_slot` | Added | tinyint | — | yes | 1 | unique `(entity_id, kind, record_type, record_id, open_slot)` | NULLs don't collide in MySQL/SQLite |
| `status_reason` | Added | string | 30 | yes | — | — | code: paid, changed, uncertain… |
| `status_detail` | Added | string | 255 | yes | — | — | shown sentence |
| `note` | Added | text | 600 (validated) | yes | — | — | D26 |
| `note_author` | Added | string | 5 | yes | — | — | agent / user |
| `quoted_figures` | Added | json | ≤ 2 KB | no | — | — | figures as strings (no float drift) |
| `recipient_user_ids` | Added | json | ≤ 200 ids | no | — | — | no email copies |
| `content_hash` | Added | string | 64 | no | — | — | hex SHA-256 |
| `source` | Added | string | 20 | no | — | — | jarvis (future: support_agent) |
| `requested_by_id` | Added | bigint | — | no | — | FK users | requester |
| `jarvis_session_id` | Added | bigint | — | yes | — | FK | link to activity |
| `turn_seq` | Added | int | — | yes | — | — | — |
| `approval_id` | Added | bigint | — | yes | — | FK | which approval |
| `expires_at` | Added | datetime | — | no | — | in status index | 72 h |
| `approved_at`, `sent_at` | Added | datetime | — | yes | — | `(entity_id, approved_at)` | allowance count; history |
| `lock_version` | Added | int | — | no | 0 | — | optimistic edits |
| `deleted_at` | Added | datetime | — | yes | — | index | Trackable paranoia |

**`agent_outbox_approvals`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id`, `user_id` | Added | bigint | — | no | — | FKs; `(user_id, status)` | owner |
| `status` | Added | string | 12 | no | "proposed" | — | lifecycle |
| `source` | Added | string | 8 | no | — | — | screen / jarvis |
| `jarvis_session_id`, `turn_seq` | Added | bigint / int | — | yes | — | FK | voice link |
| `send_items`, `hold_items`, `discard_items` | Added | json | ≤ 50 pairs total | no | [] | — | `[[id, hash]]` |
| `digest` | Added | string | 64 | no | — | — | D29 |
| `nonce` | Added | binary | 32 | no | — | — | random |
| `challenge` | Added | string | 64 | no | — | — | hex of 32 bytes (base64url sent to browser) |
| `challenge_expires_at` | Added | datetime | — | no | — | — | 5 min |
| `confirmation_method` | Added | string | 12 | yes | — | — | passkey / two_factor |
| `webauthn_credential_id` | Added | bigint | — | yes | — | FK nullify | which passkey |
| `code_attempts` | Added | int | — | no | 0 | — | ≤ 3 |
| `result` | Added | json | — | yes | — | — | sent / held / discarded / skipped |
| `ip`, `user_agent` | Added | string | 45 / 255 | yes | — | — | audit |
| `confirmed_at` | Added | datetime | — | yes | — | `(entity_id, confirmed_at)` | history |

**`webauthn_credentials`** (new): `user_id` bigint FK not null indexed; `external_id` string(255) unique not null; `public_key` text not null; `sign_count` bigint default 0; `nickname` string(60) not null; `last_used_at` datetime null; timestamps.

**`users`** (existing): `webauthn_id` string(64) null, unique index — random `WebAuthn.generate_user_id`, set on first registration.

**`entity_settings`** (existing): `outbox_drafts_per_day`, `outbox_sends_per_day` int null (validated 1..1000).

**Migration safety:** three new tables (empty); `users` and `entity_settings` add nullable columns (small tables, instant ADD COLUMN on MySQL 8). All reversible. Update `schema.rb` and `schema_test.rb`; per memory note, dev DB may drop tables on migrate — restore schema files and run `db:clean_schema`.

**Reviewer checks**
- [ ] Unique open-slot index present and NULL-based (not a status-based partial index — MySQL has none)
- [ ] Every FK indexed; `webauthn_credentials.external_id` unique
- [ ] Note limit 600 = validation; nickname 60 = validation
- [ ] Both schema files updated

---

## Method Contracts

**`AgentOutboxDraft`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(kind:, records:, user:, note: nil, source:, jarvis_session: nil, turn_seq: nil)` | kind String; records Relation already `policy_scope`d; user User | `Result(ok:, batch_ref:, drafted: [msg], skipped: [{record_id, name, reason, detail}], refusal:)` | `ArgumentError` unknown kind | inserts + audits; allowance lock | Yes — unique open slot turns repeats into `already_drafted` |

**`AgentOutboxKinds`** (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.fetch(kind)` | String | `Kind` (frozen struct) | `ArgumentError` | — | Yes |
| `.eligible(kind, records)` | ≤ 1,000 records | `{record_id => nil \| [reason_code, sentence]}` | — | reads only | Yes |
| `Kind#quoted_figures(record)` | preloaded record | Hash of strings | — | — | Yes |
| `Kind#recipient_ids(records)` | records | `{record_id => [user_id]}` (one grouped query) | — | — | Yes |
| `Kind#send!(message)` | message | nil | sender errors | enqueues notifier / job | No — guarded by D34 |

**`AgentOutboxNoteFilter.check(text)`** → `Result(ok:, text:, message:)`; pure.

**`AgentOutboxFingerprint`** — `.for(message)` → hex; `.batch(messages)` → `{id => hex}` using `Kind#fingerprint_inputs(records)` (≤ 5 queries per kind). Pure apart from reads.

**`AgentOutboxLimits`** — `.drafts_left(entity)`, `.sends_left(entity)` → Integer (count since `Time.zone.today.beginning_of_day`); `.draft_limit(entity)`, `.send_limit(entity)` → setting or 200.

**`AgentOutboxMessage`** (Model) — `#transition!(to, by: nil, reason: nil, detail: nil)` → self; raises `BadTransition`; writes `open_slot`, timestamps, actor ids; audited. `#expired?`. Scopes `open`, `closed`, `for_batch(ref)`, `visible_to(user)` (used by the policy scope).

**`AgentOutboxProposal.call(user:, send_ids:, hold_ids: [], discard_ids: [], source:, jarvis_session: nil, turn_seq: nil)`** → `Result(approval:, withdrawn:, refusal:)`. Side effects: withdraws ineligible open drafts; supersedes user's older proposals; writes approval. Not idempotent (each call a new proposal) — callers are user actions.

**`ApprovalConfirmation.call(approval:, user:, assertion: nil, code: nil, request:)`** → `Result(confirmed:, refusal:, attempts_left:)`. Side effects: approval `confirmed` (method, credential, ip, ua) or attempts++ / `refused`; credential `sign_count`, `last_used_at`. Idempotent: a second call on a non-`proposed` approval → refusal "already been used".

**`PasskeyAssertion`** — `.options(user:, challenge:)` → Hash (WebAuthn `PublicKeyCredentialRequestOptions` JSON); `.verify(user:, challenge:, response:)` → `Result(credential:, sign_count:)`; maps `WebAuthn::Error` subclasses to refusals.

**`PasskeyRegistration`** — `.options(user:)` → creation options (stores challenge in session, 5 min); `.create(user:, nickname:, response:, challenge:)` → credential; records event, emails.

**`AgentOutboxConfirm`** (Trailblazer operation) — steps `:check_allowance, :lock_rows, :recheck, :apply, :write_result`; `after_commit` enqueue. Returns ctx `result`, `for_model`.

**`AgentOutboxSendJob#perform(message_id)`** / **`AgentOutboxUpkeepJob#perform`** — see Background Jobs.

**`JarvisOutboxTools.call(session:, name:, args:, call_ref:, turn_seq:)`** → `JarvisToolRunner::Result`.

**Reviewer checks**
- [ ] `BadTransition` and `ArgumentError` are mapped (Error Mapping)
- [ ] Send path guarded so a retry cannot repeat `Kind#send!`

---

## Algorithms

### Eligibility (batched)

| Condition (`capital_call_reminder`) | Single-record source | Batched form |
|---|---|---|
| call approved, `send_call_notice_flag` | `capital_call` | one `CapitalCall.where(id:).pluck` |
| skip doc gen | `capital_commitment.skip_doc_gen?` | one pluck over commitments |
| notice pending approval | `Document.exists?(owner…, approved: false)` | one `Document.where(owner_type:, owner_id: ids, owner_tag: "Generated", approved: false).distinct.pluck(:owner_id)` |
| subscribers | `investor.capital_call_subscribers?(fund)` | one grouped query via `notification_users` building block (lld task 1.3 extracts it) |
| attachment size | `NotificationAttachmentPreflight` | per call template once + per remittance doc sizes in one pluck |
| notice sent, outstanding > 0 | columns | same pluck |

- Sentences come from the same constants the single method uses (refactor `notification_blocked_reasons` to read them), so words match (E211).
- `kyc_reminder`: one pluck of `verified, submission_status`; approved users via one grouped query.

### Note filter

```
refuse if length > 600
refuse if /https?:\/\/|www\./i, /[\w.+-]+@[\w-]+\.[\w.]+/, /(\+?\d[\d\s-]{7,}\d)/
refuse if /\d{9,}/ (after removing spaces), /\b[A-Z]{4}0[A-Z0-9]{6}\b/, IBAN /\b[A-Z]{2}\d{2}[A-Z0-9]{11,30}\b/, BIC /\b[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?\b/
refuse if /[₹$€£¥]|\b(INR|USD|EUR|GBP|SGD|AED)\b|\b(lakh|lac|crore|cr|million|mn|billion|bn)\b/i
refuse if any number token ≥ 1000 (commas removed)
then SupportAssistantAnswerFilter (code/path stripping) — refuse if it changed the text
```

### Digest and challenge

```
lines     = send/hold/discard items → "action:id:hash", sorted, joined "\n"
digest    = SHA256_hex(lines)
nonce     = SecureRandom.bytes(32)
challenge = SHA256("caphive.outbox.v1|#{approval.id}|" + nonce + "|" + digest)   (32 bytes; stored hex; sent base64url)
```

### Fingerprint

- Canonical JSON: `JSON.generate(deep_sort(hash))`, money as `BigDecimal#to_s("F")` of major units with 2 decimals, dates ISO, template `[id, updated_at.utc.iso8601]`, recipients `[[id, email.downcase]]` sorted by id.

**Reviewer checks**
- [ ] E211 compares batched vs single for each reason
- [ ] Challenge recomputed on confirm from stored fields, never taken from the request

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `AgentOutboxMessagesController#index` | `tab`, `q[fund_id_eq, kind_eq, batch_ref_eq, requested_by_id_eq, investor_name_cont]`, `page` | `index?` + `policy_scope` | page / frame | 403 page "not available" |
| `#show`, `#preview` | `id` | `show?` | page / email preview | 404 |
| `#edit`, `#update` | `agent_outbox_message: [:note, :lock_version]` | `update?` | redirect, flash "Note saved." | 422 form errors; stale → 409 message |
| `#hold`, `#release`, `#discard` | `id` | `update?` | `turbo_stream` row + cards + flash; HTML redirect | stream flash with refusal |
| `#bulk` | `ids[]` (≤ 50), `op` ∈ hold/discard | `update?` per record (preloaded) | stream | stream flash |
| `AgentOutboxApprovalsController#create` | `send_ids[] hold_ids[] discard_ids[]` | `create?` (+ `approve?` per send id) | stream popup | stream flash refusal |
| `#show` | `id` | `show?` (owner) | modal | 404 |
| `#options` | `id` | `confirm?` | JSON options | 404 / 422 JSON |
| `#send_code` | `id` | `confirm?` | stream "We sent a code…" | stream refusal |
| `#confirm` | `id`, `assertion` (raw JSON string) or `code` | `confirm?` | stream result + JSON `{for_model}` header for the panel | stream refusal (nothing sent) |
| `PasskeysController#new` | — | `create?` | JSON creation options | 403 under Login-as |
| `#create` | `nickname`, `credential` (raw JSON) | `create?` | stream list + flash "Passkey added." | stream refusal |
| `#destroy` | `id` | `destroy?` (owner) via `current_user.webauthn_credentials.find` | stream list | 404 |
| `Admin::EntitiesController#update` | + `entity_setting: [:outbox_drafts_per_day, :outbox_sends_per_day]` only for super admins | existing | existing | existing |

Routes: `resources :agent_outbox_messages, only: %i[index show edit update] { member { get :preview; patch :hold, :release, :discard }; collection { patch :bulk } }`; `resources :agent_outbox_approvals, only: %i[create show] { member { get :options; post :send_code, :confirm } }`; `resources :passkeys, only: %i[new create destroy]`.

**Reviewer checks**
- [ ] No action without `authorize`/`policy_scope`
- [ ] Params never carry status, hash, entity, user
- [ ] Row actions answer `turbo_stream` with redirect fallback
- [ ] Breadcrumbs set on index/show/edit

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Scope | `AgentOutboxMessage.where(entity_id:).where("(record_type='CapitalRemittance' AND record_id IN (?)) OR (record_type='InvestorKyc' AND record_id IN (?))", rem_scope.select(:id), kyc_scope.select(:id))` | `(entity_id, status, created_at)` + subqueries on PKs | ≤ a few hundred | — |
| Cards | `scope.group(:status).count` + `where(sent_at: today).count` | entity/status | 1 row/status | — |
| Tab frame | `scope.where(status: tab).order(created_at: :desc).includes(:investor, :fund, :requested_by)` + records per kind `where(id:)` | same | 25 | records indexed by id |
| Draft | `Call.capital_remittances.where("call_amount_cents > collected_amount_cents")` → ids | existing | ≤ 51 (limit 51 to detect "too many") | pluck |
| Allowance | `where(entity_id:).where(created_at: today..).count`, `where(approved_at: today..).count` | `(entity_id, status, created_at)`, `(entity_id, approved_at)` | count | — |
| Upkeep | `where(status: %w[pending held]).where("expires_at <= ?")` then per kind `find_each(200)` | `(status, expires_at)` | ≤ 1,000/run | batched eligibility |
| History | `audits.includes(:user).limit(50)` + approvals `where(id: approval_ids)` | auditable index | ≤ 50 | — |

**Reviewer checks**
- [ ] Every query scoped by `entity_id` (upkeep: grouped by entity in memory, each record reloaded through its entity)
- [ ] No `present?`/`blank?` on relations; `exists?`/`none?`
- [ ] Query budgets (design) asserted (E235, E236, E281)
- [ ] `PROSOPITE=1` clean for this change's code

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Draft | allowance check + inserts + audits | `EntitySetting#lock!` | two drafts passing the allowance | unique open slot |
| Note edit | one row | optimistic `lock_version` | lost edits | — |
| Hold/release/discard | one / ≤ 50 rows | `lock!` per row by id order | discard vs confirm | `transition!` validity |
| Proposal | withdraws + supersede + insert | user's proposed rows `lock` | two tabs | single proposed per user |
| Confirm | approval + allowance + messages + result | approval `lock!` → `EntitySetting#lock!` → messages `lock` ordered by id | double confirm; allowance race; edit during confirm | approval status `proposed` |
| Send claim | message row | `lock!` | two jobs | `approved → sending` |
| Upkeep transition | per row | `lock!` | upkeep vs confirm | `transition!` validity |

**Reviewer checks**
- [ ] No email, HTTP (Twilio/WATI) or `perform_later` inside a transaction (enqueue `after_commit`; code start via `TwoFactorVerifier.start` outside)
- [ ] Lock order identical everywhere: approval → entity_setting → messages (by id)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `AgentOutboxSendJob` | `:default` | after confirm commit; upkeep re-enqueue | 3 (Sidekiq default backoff) **only before the claim** | `ActiveRecord::RecordNotFound` | row lock + status claim | 60 s |
| `AgentOutboxUpkeepJob` | `:low` | cron `7 * * * *` | 1 | — | `with_lock` on a Redis key `agent_outbox_upkeep` (skip if held) | 10 min |

- Send job flow: reload by id → (closed? return) → (`sending`? → `failed/uncertain`, alert, return) → re-check eligibility + fingerprint + approver's `approve?` → claim `sending` (commit) → `Kind#send!` → `sent` (commit). Errors after claim → `failed/sender_error` + alert, **no re-raise** (prevents retry).
- `Chewy.strategy(:sidekiq)` wrap like `SendKycFormJob`.

**Reviewer checks**
- [ ] Running the send job twice or out of order is harmless (E271, E272)
- [ ] Cron registered where schedules actually run (`config/schedule.rb` / sidekiq-cron as the app uses)

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| WebAuthn (browser API, no server HTTP) | `navigator.credentials.create/get` | — | browser `timeout: 120000` | — | `NotAllowedError` → "Approval cancelled. Nothing was sent." |
| `webauthn` gem verification | in-process | RP id / origin from config | — | — | `WebAuthn::ChallengeVerificationError`, `OriginVerificationError`, `UserVerifiedVerificationError`, `SignCountVerificationError`, `SignatureVerificationError` → named refusals |
| WhatsApp / SMS codes | existing `SendOtpToWhatsappJob`, Twilio Verify via `TwoFactorVerifier` | existing | existing | existing cooldowns | existing |
| Reminder delivery | existing notifiers (SES, WATI, Expo) | existing | existing | existing | existing |

**Reviewer checks**
- [ ] Assertions, public keys and codes never logged (filter params)
- [ ] Every gem error class maps to a refusal; none leaks a 500

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ArgumentError` (kind) | `AgentOutboxKinds.fetch` | `AgentOutboxDraft` | "That kind of message can't be drafted." | warn |
| `AgentOutboxMessage::BadTransition` | `transition!` | controllers / op | "This draft is closed." | info |
| `ActiveRecord::StaleObjectError` | note update | controller | "This draft was changed by someone else. Reload and try again." | — |
| `WebAuthn::*VerificationError` | `PasskeyAssertion` | `ApprovalConfirmation` | "This passkey response doesn't match this approval." / "This passkey couldn't be verified." | warn with approval id, user id |
| `ActiveRecord::RecordNotUnique` (open slot) | insert | `AgentOutboxDraft` | skipped "already drafted" | — |
| Sender `StandardError` | `Kind#send!` | send job | row failed; bell | `ExceptionNotifier` with message id, entity id |
| Upkeep error | job | Sidekiq | — | `ExceptionNotifier` |

**Reviewer checks**
- [ ] No bare `rescue => e` without logging and a recorded outcome
- [ ] Log lines carry entity id, message/approval id

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `AgentOutboxMessagePolicy` (scope + `update?`/`approve?` delegating to kind policy), `AgentOutboxApprovalPolicy` (owner + `AiSelfGpUser`), `PasskeyPolicy` (owner + not impersonating) |
| Tenant isolation | entity scope + per-kind record subqueries; approvals/credentials by `user_id`; mailer note by `entity_id` |
| Secrets | `public_key` not secret but filtered from logs; no private keys server-side; codes never stored |
| Input / output sanitisation | Note filter; ERB escaping; preview iframe `sandbox` with `srcdoc`; WebAuthn JSON parsed by the gem |
| Mass assignment | note + lock_version; ids arrays; nickname + credential |

**Reviewer checks**
- [ ] A user from another entity cannot reach any draft, approval or passkey through any route, job or Jarvis tool (X209, X217, X227, X230, X231, X233)

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | `BASE_URL` (exists, per region) → `WebAuthn.configuration.allowed_origins = [BASE_URL]`, `rp_id = URI(BASE_URL).host`, `rp_name = "CapHive"`; dev/test: `http://localhost:3000`/test host |
| Feature flag | `enable_agent_outbox` (permissions); allowances in `entity_settings` |
| Cron / schedules | `AgentOutboxUpkeepJob` hourly at :07 |
| Deploy order | migrations → code → restart web + Sidekiq (new pack folder) → cron |
| Rollback | switch flag off (screens and tools disappear); open drafts expire; tables can stay |

**Reviewer checks**
- [ ] Safe with the flag off everywhere (no menu, no tools, no jobs doing work)
- [ ] IN and US `BASE_URL` checked separately (post-deploy step)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/ai/agent_outbox/agent_outbox_drafting.feature` | Call 4 seed | `:agent_outbox_message` | `Given Demo Capital's Call 4 with 7 unpaid remittances`, `When <user> drafts <kind> for <call>`, `Then <n> drafts are pending in one batch` |
| `…/agent_outbox_screens.feature` | — | — | `Then the outbox cards read …`; reuse "runs at most N database queries" |
| `…/agent_outbox_approval.feature` | Playwright CDP virtual authenticator (`WebAuthn.addVirtualAuthenticator`, `isUserVerified: true`); two-factor helpers | `:webauthn_credential` (registered through FakeClient) | `Given <user> has a passkey "<name>"`, `When <user> approves <n> drafts with the passkey` |
| `…/agent_outbox_sending.feature` | `ActionMailer::Base.deliveries`; Noticed delivery records; Sidekiq inline per step | — | `Then <n> reminder emails went to <investor>'s contacts with the note` |
| `…/agent_outbox_upkeep.feature` | `travel_to` | — | `When the outbox upkeep runs at <time>` |
| `features/auth/passkeys.feature` | `WebAuthn::FakeClient.new(origin)` | — | `When <user> adds a passkey named "<n>"` |
| `features/ai/jarvis/jarvis_outbox.feature` | Phase 0 text harness, WebMock token stub | — | reuse `jarvis_steps.rb` tool-call steps |
| `features/security/agent_outbox_isolation.feature` | — | — | direct-request steps (style of `tenant_isolation_batch1.feature`) |

- Redis on 6379; `TEST_ENV_NUMBER=$RANDOM` every run; no real email, WhatsApp forced off in test, Gemini never called.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `AgentOutboxDraft` | service `.call` | ai/agent_outbox | `call(...)` | `JarvisToolRunner` |
| `AgentOutboxKinds` | registry service | ai/agent_outbox | `fetch`, `eligible` | `SecurityEventCatalogue` (frozen hash) |
| `AgentOutboxNoteFilter` | pure service | ai/agent_outbox | `check` | `SupportAssistantAnswerFilter` |
| `AgentOutboxFingerprint` | pure service | ai/agent_outbox | `for`, `batch` | — |
| `AgentOutboxLimits` | service | ai/agent_outbox | `drafts_left`, `sends_left` | `JarvisLimits` |
| `AgentOutboxMessage` | model | ai/agent_outbox | `transition!` | `BankDetailChange` |
| `AgentOutboxApproval` | model (append-only after confirm) | ai/agent_outbox | — | `SupportAssistantRead` |
| `AgentOutboxProposal` | service | ai/agent_outbox | `call` | — |
| `AgentOutboxConfirm` | Trailblazer operation | ai/agent_outbox | `call(approval:)` | `TwoFactorReset` |
| `AgentOutboxSendJob`, `AgentOutboxUpkeepJob` | jobs | ai/agent_outbox | `perform` | `SendKycFormJob` |
| Controllers | thin controllers | ai/agent_outbox, core/users | REST | `SecurityEventsController` |
| Policies | Pundit | same | as listed | `JarvisSessionPolicy` |
| `ApprovalConfirmation`, `PasskeyAssertion`, `PasskeyRegistration` | services | core/users | as listed | `TwoFactorVerifier` |
| `WebauthnCredential` | model | core/users | — | `ApiToken` |
| `PasskeyMailer` | mailer | core/users | `added`, `removed` | two-factor mails |
| `JarvisOutboxTools` | service | ai/jarvis | `call` | console `JarvisBriefing` dispatch |
| `IRM::AgentDirectInvestorSend` | RuboCop cop | lib | — | `IRM::RelationBlankPresent` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| messages#index | `index?` | `policy_scope(AgentOutboxMessage)` | filters | entity + record scope | X208, X209, X211 |
| messages#show/preview | `show?` | scope `.find` | — | same | X208, X209 |
| messages#update/hold/release/discard/bulk | `update?` (kind policy) | scope `.find` / `where(id:)` | note, lock_version / ids, op | same | X210, X212, X213 |
| approvals#create | `create?`, `approve?` per send id | scope `where(id:)` | id arrays | same | X216 |
| approvals#show/options/send_code/confirm | owner + `confirm?` | `AgentOutboxApproval.where(user: current_user).find` | assertion / code | owner | X215, X217, X218, X221, X222 |
| passkeys#new/create/destroy | `create?`/`destroy?` | `current_user.webauthn_credentials` | nickname, credential | owner | X222, X233 |
| Jarvis outbox tools | `JarvisSessionPolicy#create?` + flag + kind policy | session's user `policy_scope` | tool args validated | session entity | X226, X227, X230 |
| `AgentOutboxSendJob` | re-checks `approve?` for approver | `AgentOutboxMessage.find` + `entity_id` | — | record's entity = row's | X224 |
| `AgentOutboxUpkeepJob` | system | per entity | — | per row | E278 |
| Mailer note | — | `AgentOutboxMessage.where(entity_id: params[:entity_id]).find_by(id:)` | — | entity | X231 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `WebAuthn.configuration` from `ENV["BASE_URL"]` only | `config/initializers/webauthn.rb` | X219 |
| 17 Impersonation | `AiSelfGpUser` refusal | policies | X213, X222 |
| 20 Security events | `SecurityEvents.record("passkey.added"/"passkey.removed", user:, details: { name: })` + catalogue entries (credential, no alert, "normal: when you add a laptop or phone"; "what to do: remove it if you didn't") | `PasskeyRegistration`, `PasskeysController` | H214, H215 |
| 21 PII and secrets | `filter_parameters += [/assertion/i, /credential/i, /\bcode\b/i]`; `DevPiiScrubber`: blank `agent_outbox_messages.note`, delete `webauthn_credentials` | initializers, scrubber | E249 |
| 10 Rate limiting | rack-attack `throttle("outbox/confirm", limit: 10, period: 60) { user id }`, `throttle("passkeys", 10, 60)` | `rack_attack.rb` | X221 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`/`none?`; cop on |
| Dedup in SQL, batch bulk ops | Applies | `distinct.pluck` for pending-notice owners; `find_each(200)` in upkeep |
| `account_entries` columns / no speculative includes | N/A | ledger never read |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies | expiry/added dates `l(...)`; passkey emails via `EmailDateLocalization`; reminder emails unchanged |
| Date inputs | N/A | no date inputs |
| Entity-scoped queries; Pundit everywhere | Applies | Security Detail |
| MCP ontology | N/A | no MCP tool added (Jarvis tools, not MCP) |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | Test Plumbing |
| RuboCop clean incl. `IRM/RelationBlankPresent` | Applies | + new `IRM/AgentDirectInvestorSend` |
| No query in row loops; Prosopite clean | Applies | Query budget rows E235, E236, E281 |
| Screens copy references | Applies | design Screen standards; FormCard in NewCard for note; action-summary popup |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
