# Capture from Slack: Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> **Depends on:** [`integration-connections` LLD](../integration-connections/lld.md).

> **Planning phase: no code changes.**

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

- **A sessionless controller excluded from `verify_authorized`.** Check the written reason and
  the per-record `Pundit.policy!` calls. See [Security Detail](#security-detail).
- **Signature verified on the raw body before any param use.** See [External Integrations](#external-integrations).
- **Identity by email, cached 24h, with the active-user check on every request.** See
  [Method Contracts](#method-contracts).
- **Fingerprint on `details.to_plain_text`** for "edited since". See [Transactions](#transactions-locking-and-concurrency).
- **A synchronous path under Slack's 3 s limit.** See [External Integrations](#external-integrations) for timeouts.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/integrations/connections/controllers/integration_inbound_controller.rb` | New | verify, rate-limit, dispatch, render |
| ① | `app/packs/integrations/connections/services/integration_inbound_rate_limit.rb` | New | per-workspace counter |
| ① | `app/packs/integrations/connections/services/inbound_request.rb` | New | value object (`Data.define`) |
| ① | `config/routes/integrations.rb` | Modified | `post "integrations/inbound/:provider"` |
| ① | `app/packs/integrations/connections/services/integration_provider.rb` | Modified | capture contract + `InboundInvalid` |
| ② | `app/packs/integrations/connections/services/integration_capture_connection_finder.rb` | New | routing |
| ③ | `app/packs/integrations/connections/services/integration_sender_matcher.rb` | New | identity |
| ④ | `app/packs/integrations/connections/services/integration_capture_kinds.rb`, `note_capture.rb` | New | catalogue |
| ⑤ | `app/packs/integrations/connections/services/integration_owner_picker.rb` | New | scoped search |
| ⑥ | `app/packs/integrations/connections/services/integration_capture_filer.rb`, `capture_result.rb` | New | save once |
| ⑦ | `app/packs/integrations/slack/services/slack_provider.rb` | Modified | scopes, capture members |
| ⑦ | `app/packs/integrations/slack/services/slack_capture_views.rb`, `slack_text_converter.rb` | New | modal JSON, text |
| ⑦ | `app/packs/integrations/slack/services/slack_client.rb` | Modified | `views_open`, `users_info`, short timeouts |
| ⑧ | `app/packs/integrations/connections/controllers/integration_connections_controller.rb` | Modified | `#capture` |
| ⑧ | `app/packs/integrations/connections/views/integration_connections/_capture.html.erb`, `capture.turbo_stream.erb`, show tabs | New / Modified | pane |
| ⑧ | `app/packs/integrations/connections/policies/integration_connection_policy.rb` | Modified | `configure_capture?` |
| ⑧ | `app/packs/integrations/connections/models/integration_connection.rb`, `integration_sync_run.rb` | Modified | readers; kind `capture`, trigger `inbound` |
| ⑧ | `app/packs/core/security_events/services/security_event_catalogue.rb` | Modified | 2 kinds |
| db | `db/migrate/…_add_inbound_account_key_to_integration_connections.rb`, schema files | New / Modified | column + index |
| db | `lib/tasks/integrations.rake` (`backfill_inbound_account_key`) | New | dry run / `EXECUTE=1` |
| test | `features/integrations/{inbound_capture,slack_capture}.feature`, `features/security/integrations_capture.feature` | New | scenarios |
| test | `features/support/integrations/test_messenger_provider.rb`, `slack_inbound_signing.rb`; `features/step_definitions/integrations_capture_steps.rb` | New | plumbing |
| docs | `post_deploy_steps/slack-capture.md`; `docs/modules/integrations/slack_app_manifest.md` | New | ops |

**Reviewer checks**
- [ ] Every class in the design's class diagram has a file here
- [ ] `bin/packwerk check` is clean (`integrations` → `core` for `Note`, `Investor`)

---

## Schema Detail

**`integration_connections`** (existing): inbound routing key.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `inbound_account_key` | Added | string | 100 | yes | — | `[provider, inbound_account_key]` | Slack team id; 100 leaves room for a Teams tenant GUID |

**Migration safety:** the table is small, so adding the column and index is instant. Reversible.
The backfill is a rake task.

**Reviewer checks**
- [ ] Index order matches the lookup (`provider` then key)
- [ ] Migration reversible; both schema files updated

---

## Method Contracts

**`IntegrationProvider` capture members**

| Method | Arguments | Returns | Raises | Notes |
|---|---|---|---|---|
| `verify_inbound!(request)` | request | true | `InboundInvalid` | raw body; constant-time compare |
| `parse_inbound(request)` | request | `InboundRequest` | `InboundInvalid` | no DB access |
| `render(result, inbound)` | `CaptureResult` or refusal | `[status, json]` | — | no DB writes |
| `capture_ready?(connection)` | connection | bool | — | scopes check |
| `lookup_user_email(connection, external_user_id)` | | String or nil | `Transient`, `Refused` | ≤ 1.2 s |
| `open_form(connection, inbound, defaults)` | | true | `Transient` | Slack `views.open` |

**`IntegrationCaptureConnectionFinder.call(provider_key, account_key)`** → `[connection, nil]` or
`[nil, reason]`, with reason ∈ `:not_connected`, `:capture_off`, `:ambiguous_firm`,
`:needs_attention`, `:integrations_off`, `:missing_permissions`. Read-only.

**`IntegrationSenderMatcher.call(connection, external_user_id)`** → `[user, nil]` or `[nil, [:no_user, email]]`.
- Upserts or removes the `IntegrationRecordLink` (local `User`).
- Re-looks up the email when `last_synced_at < 24.hours.ago`.
- Always confirms `user.active? && user.entity_id == connection.entity_id`.

**`IntegrationOwnerPicker`**

| Method | Returns | Notes |
|---|---|---|
| `.search(connection, user, kind, query)` | `[[id, name], …]` ≤ 20 | blank query → first 20 by name |
| `.find(connection, user, kind, id)` | `Investor` or nil | nil → `:no_access` |
| `.exact(connection, user, kind, name)` | `[Investor]` | `LOWER(investor_name) = LOWER(?)` in scope |

**`IntegrationCaptureFiler.call(connection:, user:, kind:, owner:, attrs:, source:)`** → `CaptureResult`
(`status` ∈ `:saved`, `:updated`, `:refused`; `record`; `message`).
- Writes the record, the link and a run. It never raises for refusals.
- Idempotent per source while the content is unchanged.

**`NoteCapture`**

| Method | Contract |
|---|---|
| `validate(attrs)` | text stripped, 1..10_000 chars; `on` a Date |
| `build(user:, owner:, attrs:)` | `Note.new(entity: owner.entity, user:, owner:, on:, tags: attrs[:tag], details: html)` |
| `apply(note, attrs)` | sets `on`, `details` |
| `policy_action(new_record)` | `:create?` / `:update?` (allowlist) |
| `fingerprint(note)` | `Digest::SHA256.hexdigest(note.details.to_plain_text.strip)` |
| `summary(note)` | "Note saved · #{investor_name} · by #{full_name}" |

**Reviewer checks**
- [ ] Every refusal reason has a user message and a run reason
- [ ] Nothing in ⑦ writes to the database

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `IntegrationInboundController#create` | none via strong params; the provider parses the raw body | excluded at controller level (reason below); per record `Pundit.policy!(user, record).public_send(action)`; owners via `Pundit.policy_scope!` | provider `render` | 401 invalid, 404 provider, 429 rate, 200 + text for business refusals |
| `IntegrationConnectionsController#capture` | `integration_connection: { capture_enabled:, capture_kinds: [] }` | `configure_capture?` | stream: pane + flash | 403; 422 "Reconnect Slack to allow saving messages into CapHive." when not ready |

- The inbound controller skips `authenticate_user!` and CSRF, and is listed in the
  `verify_authorized` / `verify_policy_scoped` exclusions with the comment "provider-signed;
  authorized per record as the matched user (slack-capture D1)".
- Business refusals return **200** with the message so Slack shows it.

**Reviewer checks**
- [ ] No session or cookie is read or written in the inbound controller
- [ ] `capture_kinds` filtered to the catalogue's keys

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| ② | `IntegrationConnection.where(provider:, inbound_account_key:).where.not(status: "disconnected")` | `[provider, inbound_account_key]` | 1–3 | — |
| ③ | `IntegrationRecordLink.find_by(integration_connection_id:, external_type: "User", external_id:)` | unique B | 1 | — |
| ③ | `entity.employees.active.where("LOWER(email) = ?", email.downcase).first` | `users.email` | 1 | — |
| ⑤ | `policy_scope!(user, Investor).where(entity_id:).where("investor_name LIKE ?", like).order(:investor_name).limit(20).pluck(:id, :investor_name)` | `investors.entity_id` | ≤ 20 | pluck |
| ⑥ | `IntegrationRecordLink.find_by(integration_connection_id:, external_type: "Message", external_id:)` | unique B | 0–1 | — |

**Reviewer checks**
- [ ] Every query is scoped by the connection or its entity

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Save note + link | one transaction | unique index B | double submit creating two notes | `(connection, "Message", channel/ts)`; on `RecordNotUnique` reload and treat as update |
| Sender link upsert | single write | unique index B | parallel first requests | `(connection, "User", U…)` |
| Run write | after commit | — | — | — |

**Reviewer checks**
- [ ] No Slack HTTP call inside the transaction

---

## Background Jobs

N/A. Capture is synchronous (design D7).

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Verify | `X-Slack-Signature` = `v0=` + HMAC-SHA256(secret, `"v0:#{ts}:#{raw_body}"`); `X-Slack-Request-Timestamp` within 300 s | app signing secret | — | — | mismatch → `InboundInvalid` (401) |
| User email | `GET slack.com/api/users.info?user=U…` | bot token | 1.0 s / 1.2 s | 429 → "Slack is busy, try again in a moment." | `user_not_found` → nil; `invalid_auth`/`token_revoked` → `Refused` (connection → Needs reconnecting) |
| Open form | `POST slack.com/api/views.open` | bot token | 1.0 s / 1.2 s | — | `expired_trigger_id` → warn + Skipped run |

- Slash command bodies are form-encoded. Interactivity sends a form-encoded `payload` JSON field.
  Both are parsed only after verification.

**Reviewer checks**
- [ ] Signing secret, tokens and raw bodies are never logged
- [ ] Every Slack `ok:false` error maps to a named outcome

---

## Error Mapping and Logging

| Exception / reason | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `InboundInvalid` | ⑦ | ① | 401/400 | info (provider, IP) |
| `IntegrationProviders::Unknown` | ① | ① | 404 | info |
| rate limited | ① | ① | 429 | info |
| ② reasons | ② | ① → ⑦ | proposal messages | Skipped run when a connection is known |
| `[:no_user, email]` | ③ | ① → ⑦ | "Your Slack email (…) doesn't match…" | Skipped run |
| `:no_access` | ⑤ | ① → ⑦ | "You don't have access to that investor in CapHive." | Skipped run |
| validation / edited since / unknown kind | ⑥ | ⑥ | spec messages | Skipped run |
| `Transient` / `expired_trigger_id` | ⑦ | ① | "Slack is busy, try again in a moment." | warn; Skipped run |
| other `StandardError` | any | ① rescue | "Something went wrong saving to CapHive." (200) | error + ExceptionNotifier |

**Reviewer checks**
- [ ] The top-level rescue reports; it never swallows silently
- [ ] Logs carry `provider`, `connection_id`, `account_key`, `external_user_id` (not email or text)

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Per record as the matched user; owners via policy scope; Capture tab `configure_capture?` |
| Tenant isolation | Entity only from the connection; user, owner and links constrained to it |
| Secrets | `integrations.slack.signing_secret` per region; bot token from encrypted connection credentials |
| Input / output sanitisation | Plain text escaped; permalink host fixed; modal text as Slack `plain_text` |
| Mass assignment | Inbound fields mapped by the kind; Capture tab two params |

**Reviewer checks**
- [ ] A request signed for workspace A can never write into entity B

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | `integrations.slack.signing_secret` per region |
| Feature flag | `enable_integrations` + per-connection `capture_enabled` (off) |
| Cron / schedules | none |
| Deploy order | migration → code → Slack app config + secret → backfill → admins reconnect → switch on |
| Rollback | switch capture off, or remove the command and shortcut from the Slack app; the column is harmless |

**Reviewer checks**
- [ ] Until the Slack app is updated nothing reaches the endpoint, so deploy is safe

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/integrations/inbound_capture.feature` | `@integrations_test_messenger` registers `TestMessengerProvider` (HMAC test secret, canned email map) | integration-connections factories | `When {sender} captures a note on {investor} …`, `Then the sender is told "…"` |
| `features/integrations/slack_capture.feature` | `SlackInboundSigning.sign(body, ts)`; WebMock `users.info`, `views.open` | same | `When Slack sends a message_action …`, `Then views.open was called with …` |
| `features/security/integrations_capture.feature` | as above | Beta entity | reuse tenant isolation steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `IntegrationInboundController` | sessionless controller | integrations | `create` | `ZohoSignWebhooksController` |
| finder, matcher, picker, filer | service `.call` | integrations | above | `IntegrationEventPublisher` |
| `IntegrationCaptureKinds`, `NoteCapture` | registry + strategy | integrations | kind contract | `IntegrationProviders` |
| `SlackCaptureViews`, `SlackTextConverter` | service | integrations/slack | `.form`, `.call` | `SlackMessageBuilder` |
| `InboundRequest`, `CaptureResult` | value objects | integrations | attributes | `IntegrationProvider::Grant` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| inbound `save` | `NotePolicy#create?` / `#update?` as matched user | owner via `policy_scope!(user, Investor)` | kind fields only | connection.entity = user.entity = owner.entity | X10, X11, X12 |
| inbound `search` | `InvestorPolicy::Scope` | policy scope | `query` | entity filter | H2, X17 |
| inbound `prepare` | read-only as matched user | — | — | ② and ③ | X5 |
| `capture` toggle | `configure_capture?` | `policy_scope(IntegrationConnection)` | `capture_enabled`, `capture_kinds` | scope | X13 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `Entity#safe_sub_domain`; Slack permalink with `team_domain =~ /\A[a-z0-9-]+\z/` | `NoteCapture`, `SlackCaptureViews` | H7 |
| 16 Enforce at the endpoint | `capture_ready?` and kind allowlist in ⑥⑧ | filer, controller | E9, E10 |
| 20 Security events | `SecurityEvents.record("integration.capture_on" / "_off", …)` | controller | H4 |
| 21 PII and secrets | email stored as SHA-256 fingerprint; `DevPiiScrubber` blanks capture-run `error_message`; `filter_parameters += [/payload/i]` | matcher, scrubber | E8 |
| 24 Inbound and switch-on | signature always enforced; capture off by default | ①⑧ | X1, H4 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` / `find_by` |
| Dedup in SQL; batch bulk operations | N/A | single-record requests |
| `account_entries` hygiene | N/A | not touched |
| Dates: screens `l(...)`; outgoing `Mon dd, yyyy` | Applies | Slack replies `I18n.l(date, format: :email, locale: :en)` |
| Date inputs / JS dates | N/A | Slack's date picker |
| Entity-scoped queries; Pundit on every action | Applies | Security Detail (documented exclusion) |
| MCP ontology | N/A | — |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | tasks |
| rubocop clean | Applies | each phase |
| No query in row loops; Prosopite clean | Applies | ≤ 20 rows via `pluck` |
| Screens copy reference screens; `.ios-toggle`; tooltips | Applies | design Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
