# Jarvis Wow (Phase 3) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/jarvis-voice/spec.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Additive to [design.md](design.md); links rather than repeats.

> **Kept lean on purpose (owner, 18/12/2026).** Sections that add nothing beyond design.md say so.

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

- **Sweep cursor vs window** ([D60](design.md#d60-sweep-not-callbacks)): payments and documents use `created_at > briefing_swept_at`; calls and KYCs use a 7-day date window + dedupe. Check the cursor only moves after a successful commit.
- **Heard marker** ([D62](design.md#d62-one-heard-marker-per-user)): `max(briefed_through)` over the user's sessions; Dismiss `through` must be clamped server-side.
- **Navigation provenance** ([D71](design.md#d71-navigate_to-built-on-server-lists)): id must appear in the session's cache entries; the scan is bounded (≤ 12 entries × 500 rows).
- **Turbo-permanent carry-over** ([D73](design.md#d73-carry-over-across-navigation)): first task of phase 5 is a spike proving the controller instance survives; fallback documented.
- **Deck snapshot size** ([D67](design.md#d67-deck--snapshot-of-phase-1-builders)): 64 KB cap, 12 rows per table slide.

**Reviewer checks**
- [ ] Each bullet above has a task and a business-rules row.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① | `app/packs/ai/jarvis/jobs/jarvis_briefing_sweep_job.rb` | New | Loop enabled firms, call sweep, rescue per firm |
| ① | `app/packs/ai/jarvis/services/jarvis_briefing_sweep.rb` | New | One firm: kinds → rows → `insert_all` → cursor |
| ① | `app/packs/ai/jarvis/services/jarvis_briefing_kinds.rb` | New | `ALL`, per-kind query + dedupe key + figure reader + label |
| ② | `app/packs/ai/jarvis/models/jarvis_briefing_event.rb` | New | Model, scopes `recent`, `for_kinds` |
| ③ | `app/packs/ai/jarvis/services/jarvis_briefing_inbox.rb` | New | `for`, `since_for`, `mark_heard` |
| ③ | `app/packs/ai/jarvis/controllers/jarvis_briefings_controller.rb` | New | `show`, `dismiss` |
| ③ | `app/packs/ai/jarvis/views/jarvis/_briefing_card.html.erb` | New | Card |
| ④ | `app/javascript/controllers/jarvis_controller.js` | Modified | Card, Brief me, reveal, navigate, ring, carry-over, resume, stage |
| ④ | `app/packs/ai/jarvis/views/jarvis/_panel.html.erb` | Modified | `id`, `data-turbo-permanent` (floating), surface value, card and resume targets |
| ④ | `app/packs/ai/jarvis/views/jarvis/_answer_chart.html.erb` | Modified | `data-jarvis-reveal` (x labels) |
| ④ | `app/assets/stylesheets/custom/jarvis.scss` | Modified | `.jarvis-ring`, `.jarvis-stage`, print rules for decks |
| ④ | `app/javascript/jarvis_test/fake_live_client.js` (Phase 0 test client) | Modified | spoken chunks, text turns for tests |
| ⑤ | `app/packs/ai/jarvis/services/jarvis_tool_runner.rb` | Modified | Dispatch five new tools; surface checks |
| ⑤ | `app/packs/ai/jarvis/services/jarvis_tool_declarations.rb` | Modified | `READ_BRIEFING`, `BUILD_DECK`, `NAVIGATE_TO`, `HIGHLIGHT`, `CURRENT_PAGE`; `for(…, surface:)` |
| ⑤ | `app/packs/ai/jarvis/config/jarvis_tools.yml` | Modified | `jarvis_tools:` + `read_briefing` |
| ⑤ | `app/packs/ai/jarvis/services/jarvis_navigation.rb` | New | `TYPES`, `resolve` |
| ⑤ | `app/packs/ai/jarvis/services/jarvis_highlights.rb` + `config/jarvis_highlights.yml` | New | Key allowlist per page type |
| ⑤ | `app/packs/ai/jarvis/controllers/jarvis_sessions_controller.rb` | Modified | `surface` at create; `#page` |
| ⑤ | `app/packs/ai/jarvis/config/jarvis_instruction.md.erb` | Modified | Rules: brief me, deck, navigation (floating only) |
| ⑤ | capital_calls/show, funds/show, investors/show partials | Modified | `data-jarvis-key` attributes only |
| ⑦ | `app/packs/ai/jarvis/models/jarvis_deck.rb` | New | Status, `review!`, `retitle!`, size validation, audited |
| ⑦ | `app/packs/ai/jarvis/services/jarvis_deck_builder.rb` | New | Snapshot from cache via Phase 1 builders |
| ⑦ | `app/packs/ai/jarvis/controllers/jarvis_decks_controller.rb`, `policies/jarvis_deck_policy.rb` | New | show/update/review/destroy |
| ⑦ | `app/packs/ai/jarvis/views/jarvis_decks/show.html.erb`, `_slide.html.erb`, `_review_modal.html.erb` | New | Deck page |
| ⑦ | `app/javascript/controllers/ppt_export_controller.js` | Modified (only if needed) | Optional `rootSelector` / per-slide title hook |
| ⑧ | `app/packs/ai/jarvis/controllers/jarvis_stage_controller.rb`, `views/jarvis_stage/show.html.erb` | New | Stage page |
| ⑧ | `app/packs/ai/jarvis/policies/jarvis_session_policy.rb` | Modified | `stage?` |
| ⑧ | `Admin::EntitiesController`, entity Jarvis allowances partial | Modified | `jarvis_stage_allowed` (super admin) |
| ⑧ | `SecurityEventCatalogue` | Modified | `jarvis_stage_allowed` |
| shared | `db/migrate/*_add_jarvis_wow.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | Schema below |
| shared | `config/routes/ai.rb`, `config/schedule.rb` | Modified | Routes; cron every 15 min |
| shared | `JarvisRetentionJob`, `JarvisDemoSeed`, `DevPiiScrubber` | Modified | Events/decks retention; seed; blank `slides` |

**Reviewer checks**
- [ ] No file outside `app/packs/ai/jarvis` except the listed shared/view attribute edits.

---

## Schema Detail

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `jarvis_briefing_events.entity_id` | Added | bigint | — | no | — | FK; part of both indexes | Tenant |
| `.kind` | Added | string | 20 | no | — | — | Kind |
| `.subject_type` | Added | string | 40 | no | — | — | Model name from `JarvisBriefingKinds` |
| `.subject_id` | Added | bigint | — | no | — | — | Record id |
| `.fund_id` | Added | bigint | — | yes | — | — | Label/order |
| `.occurred_at` | Added | datetime | — | no | — | `(entity_id, occurred_at)` | Since/order/retention |
| `.dedupe_key` | Added | string | 80 | no | — | unique `(entity_id, dedupe_key)` | Idempotency |
| `jarvis_decks.entity_id`, `user_id`, `jarvis_session_id` | Added | bigint | — | no | — | FKs; `(user_id, created_at)` | Owner |
| `.title` | Added | string | 120 | no | — | — | Deck title |
| `.status` | Added | string | 10 | no | `"draft"` | — | Review gate |
| `.slides` | Added | json | ≤ 65,536 bytes (validated) | no | — | — | Snapshot |
| `.reviewed_at`, `.reviewed_by_id` | Added | datetime, bigint | — | yes | — | FK users | Review |
| `.created_at` | Added | datetime | — | no | — | `(created_at)` | Retention |
| `jarvis_sessions.briefed_through` | Added | datetime | — | yes | — | — (read via `(user_id, created_at)`) | Heard marker |
| `jarvis_sessions.surface` | Added | string | 10 | no | `"inline"` | — | D74 |
| `jarvis_house_rules.briefing_kinds` | Added | json | — | no | `[]` | — | D64 |
| `jarvis_house_rules.briefing_large_amount` | Added | decimal(20,2) | — | no | 10,000,000 | — | D64 |
| `jarvis_house_rules.briefing_swept_at` | Added | datetime | — | yes | — | — | Cursor |
| `entity_settings.jarvis_stage_allowed` | Added | boolean | — | no | false | — | D70 |

- One migration `*_add_jarvis_wow.rb`; new tables are small; added columns on small tables (no online-DDL concerns). Follow the local schema drift rule (restore both schema files, hand-insert, `db:clean_schema`).

**Reviewer checks**
- [ ] `briefing_kinds` validated ⊆ `JarvisBriefingKinds::ALL`.
- [ ] No index on `capital_remittance_payments` or `documents` added (none needed).

---

## Method Contracts

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `JarvisBriefingSweep.call(entity, now: Time.current)` | Entity | `{inserted:, capped:}` | any (caller rescues) | `insert_all`, cursor update in one transaction | Yes (unique key) |
| `JarvisBriefingKinds.rows(kind, entity:, from:, now:, rule:)` | — | Array of row hashes (≤ 200 total per firm) | — | read only | Yes |
| `JarvisBriefingInbox.for(user, limit: 20)` | User | `{since:, items: [{kind, label, path, figures, spoken}], more:}` | — | read only | Yes |
| `JarvisBriefingInbox.since_for(user)` | User | Time, ≥ now − 7 d | — | — | Yes |
| `JarvisBriefingInbox.mark_heard(session, through)` | JarvisSession, Time | — | `ArgumentError` if through outside [marker, now] | updates `briefed_through` | Yes |
| `JarvisDeckBuilder.call(session:, slides:, caption: nil)` | ≤ 3 slide specs | `{deck:, notes: []}` or `{refusal:}` | — | 1 insert | No (new deck each call; idempotent per call_ref via runner) |
| `JarvisDeck#review!(user)` / `#retitle!(titles)` | — | self | `ActiveRecord::RecordInvalid` | status/titles, audit | Yes / Yes |
| `JarvisNavigation.resolve(session, type, id)` | strings | `{path:}` or `{refusal:}` | — | 1–2 queries | Yes |
| `JarvisHighlights.allowed?(page_type, key)` | strings | Boolean | — | — | Yes |

- Constants: `JarvisBriefingKinds::ALL = %w[call_overdue kyc_expired payment_large documents_added]`, `WINDOW = 7.days`, `BACKDATE_DAYS = 2`, `MAX_PER_RUN = 200`, `DOC_OWNERS = %w[Fund CapitalCall CapitalDistribution InvestorKyc]`, `DOC_SCAN_LIMIT = 2_000`; `JarvisBriefingInbox::LIST = 20`, `SPOKEN = 5`, `READ_LIMIT = 100`; `JarvisDeck::MAX_SLIDES = 3`, `TITLE_MAX = 80`, `ROWS_PER_SLIDE = 12`, `MAX_BYTES = 65_536`; `JarvisNavigation::TYPES = {fund:, capital_call:, capital_commitment:, capital_distribution:, investor:, investor_kyc:}` → `[Class, :route_helper]`; reveal `REVEAL_MS = 6000`, ring `RING_MS = 4000`, resume `RESUME_MS = 120_000` (JS).

**Tool argument shapes**

| Tool | Arguments |
|---|---|
| `read_briefing` | none |
| `build_deck` | `{slides: [{call_ref, show: "table"|"chart"|"tiles", args: <same as show_table/show_chart/show_kpis>}], caption?: string ≤ 80}` |
| `navigate_to` | `{record_type: enum TYPES, id: integer}` |
| `highlight` | `{key: string ≤ 40}` |
| `current_page` | none |

**Reviewer checks**
- [ ] `JarvisNavigation` never calls `constantize`; classes come from `TYPES`.
- [ ] Inbox does one `policy_scope` query per kind regardless of event count.

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `JarvisBriefingsController#show` | — | `JarvisSessionPolicy#new?` | 200 card HTML / 204 | 403 standard |
| `#dismiss` | `through` (ISO time), `session_id` | `new?` + session via `policy_scope(JarvisSession)` | 204 | 404 (not own session), 422 (through out of range) |
| `JarvisDecksController#show` | — | `JarvisDeckPolicy#show?` | HTML | 403 standard refusal |
| `#update` | `slide_titles: {"0".."2" => string}` | `update?` | turbo_stream | 422 + "Slide titles can be at most 80 characters" / "Slide titles can't be blank" |
| `#review` | — | `review?` | turbo_stream | 403 |
| `#destroy` | — | `destroy?` | redirect dashboard | 403 |
| `JarvisStageController#show` | — | `JarvisSessionPolicy#stage?` | HTML | refusal page "Stage mode is for firms CapHive has allowed on stage." |
| `JarvisSessionsController#create` | + `surface` ∈ `inline floating stage` | `new?`; `stage?` when stage | as Phase 0 | 403 with the stage message |
| `JarvisSessionsController#page` | `page_type`, `page_id`, `page_path`, `page_label` | `update?` (own open session) | 204 | 404/410 |
| `JarvisHouseRulesController#update` | + `briefing_kinds: []`, `briefing_large_amount` | Phase 1 | Phase 1 | 422 "Large payment must be more than 0" |
| `Admin::EntitiesController#update` | + `entity_setting: [:jarvis_stage_allowed]` (super admin block) | existing super-admin check | existing | existing |

**Reviewer checks**
- [ ] `JarvisDecksController` loads through `policy_scope(JarvisDeck).find(params[:id])` (404 for other users is acceptable; X407 expects the standard refusal — use `find` then `authorize` within scope = own firm, policy compares `user_id`).

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Sweep: firms | `JarvisHouseRule.where.not(briefing_kinds: [])` + entity permission check in Ruby | PK | < 50 | `includes(:entity)` |
| Sweep: overdue | `CapitalCall.where(entity_id:, due_date: (today-7)...today).where("collected_amount_cents < call_amount_cents").pluck(:id, :fund_id, :due_date)` | `entity_id` | ≤ 50 | — |
| Sweep: KYC | `InvestorKyc.where(entity_id:, expiry_date: (today-7)...today).pluck(:id, :expiry_date)` | `entity_id` | ≤ 200 | — |
| Sweep: payments | `CapitalRemittancePayment.where(payment_date: (cursor.to_date-2)..).where(entity_id:).where("created_at > ? AND amount_cents >= ? AND payment_date >= DATE(created_at) - INTERVAL 2 DAY", cursor, large*100).limit(201).pluck(:id, :fund_id, :created_at)` | `payment_date` | ≤ 201 | — |
| Sweep: documents | `Document.where(entity_id:, created_at: cursor.., owner_type: DOC_OWNERS, template: false, from_template_id: nil).limit(2000).pluck(:owner_type, :owner_id, :created_at)` | `(entity_id, created_at)` (console) | ≤ 2,000 | group in Ruby |
| Inbox: events | `JarvisBriefingEvent.where(entity_id:, kind: on).where("occurred_at > ?", since).order(occurred_at: :desc).limit(100)` | `(entity_id, occurred_at)` | ≤ 100 | — |
| Inbox: subjects | `policy_scope(Klass).where(id: ids).includes(:fund)` per kind; documents: `policy_scope(Document).where(owner…, created_at: hour range).group(:owner_type, :owner_id).count` | PK / owner | ≤ 100 | 1 query per kind |
| Inbox: marker | `user.jarvis_sessions.maximum(:briefed_through)` | `(user_id, created_at)` | user's sessions | — |
| Navigation | `policy_scope(Klass).find_by(id:)` + `show?` | PK | 1 | — |
| Retention | `JarvisBriefingEvent.where("occurred_at < ?", 7.days.ago).in_batches(of: 1000).delete_all`; decks by `created_at` | `(entity_id, occurred_at)` / `(created_at)` | — | batches |

**Reviewer checks**
- [ ] No `account_entries`; no `present?` on relations; `pluck` of needed columns only.
- [ ] Query-budget step asserts ≤ 8 (sweep, one firm) and ≤ 10 (card) with 25+ events.

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Sweep one firm | events insert + `briefing_swept_at` update | none (cron single instance; overlap harmless) | double events | unique `(entity_id, dedupe_key)` |
| Mark heard | single `update_column` on the session | none | — | monotonic: only increases |
| Deck review / retitle | single row update + audit | `with_lock` on the deck | title edit racing review leaves reviewed with new title | — |
| `build_deck` | one insert | — | double tool call | runner's call_ref idempotency (Phase 0) |

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `JarvisBriefingSweepJob` | `:low` | cron every 15 min (`config/schedule.rb`, primary role) | 0 (next run retries) | — | Sidekiq unique-until-executed if available, else harmless overlap | 5 min |
| `JarvisRetentionJob` (modified) | existing | existing nightly | existing | existing | existing | existing |

---

## External Integrations

N/A — no new external calls. Gemini Live usage unchanged; the resume path reuses the Phase 0 token endpoint (risk R33).

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Any `StandardError` in a firm's sweep | `JarvisBriefingSweep` | job rescue per firm | nothing | error report with `entity_id` |
| `ArgumentError` (through out of range) | `mark_heard` | controller → 422 | nothing (card stays) | info log |
| `ActiveRecord::RecordInvalid` (deck size/title) | `JarvisDeck` | controller / runner | validation message | — |
| `Pundit::NotAuthorizedError` | controllers | app default | "You are not authorized to perform this action." | standard |
| Missing cache entry | `JarvisDeckBuilder`, `JarvisNavigation` | refusal in `for_model` | Jarvis says it | info log with call_ref |

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Policies per action ([Controllers](#controllers-params-and-responses)); runner refusals for surface/type/provenance/`show?` |
| Tenant isolation | Events and decks carry `entity_id`; inbox and navigation via `policy_scope` as `session.user` |
| Secrets | None new; resume handle in `sessionStorage` only |
| Input / output sanitisation | ERB escaping; `textContent`; `CSS.escape` on highlight keys; path accepted only if `/` not `//` |
| Mass assignment | Deck: `slide_titles` only; settings flag only for super admins |

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | `enable_jarvis` (existing); per-firm `briefing_kinds`; `jarvis_stage_allowed` |
| Cron / schedules | `every 15.minutes { runner "JarvisBriefingSweepJob.perform_later" }` on the primary role |
| Deploy order | migration → code → cron (whenever deploy hook) |
| Rollback | Switch firms' kinds off / stage off; code rollback leaves inert tables |

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `jarvis_briefing_events.feature` | time travel; `perform_now` | existing call, KYC, payment, document | `When the briefing sweep runs at "<time>"`, `Then Demo Capital has <n> "<kind>" briefing events` |
| `jarvis_briefing_card.feature` | Phase 0 text harness | `jarvis_session` with `briefed_through` | `When Meera opens the Jarvis panel`, `When Jarvis calls read_briefing` |
| `jarvis_deck.feature` | cache entries via harness; @javascript for H410 (download intercept) | `jarvis_deck` | `When Jarvis builds a deck from "<refs>"` |
| `jarvis_stage.feature`, `jarvis_chart_reveal.feature` | fake Live client speaking chunks; `prefers-reduced-motion` emulation | — | `When the fake Jarvis speaks "<text>"`, `Then <n> chart points are visible` |
| `jarvis_ghost_navigation.feature` | fake client tool calls; `pagehide` / reload | — | `When Jarvis navigates to capital call "<name>"` |
| `features/security/jarvis_wow_isolation.feature` | direct requests | Northwind firm | reuse tenant isolation steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `JarvisBriefingSweepJob` | Job | ai/jarvis | `perform` | `JarvisRetentionJob` |
| `JarvisBriefingSweep`, `JarvisBriefingKinds` | Service | ai/jarvis | `.call`, `.rows` | console `JarvisBriefing` |
| `JarvisBriefingInbox` | Service | ai/jarvis | `.for`, `.since_for`, `.mark_heard` | console `JarvisBriefing` |
| `JarvisDeck` | Model | ai/jarvis | `review!`, `retitle!` | `JarvisHouseRule` (audited) |
| `JarvisDeckBuilder` | Service | ai/jarvis | `.call` | `JarvisKpiTiles` |
| `JarvisNavigation`, `JarvisHighlights` | Service | ai/jarvis | `.resolve`, `.allowed?` | `JarvisPageContext` |
| `JarvisDecksController`, `JarvisBriefingsController`, `JarvisStageController` | Controller | ai/jarvis | REST | `JarvisHouseRulesController` |
| `JarvisDeckPolicy` | Policy | ai/jarvis | `show? update? review? destroy?` + Scope | `JarvisHouseRulePolicy` |

---

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| Briefing card | `JarvisSessionPolicy#new?` | `current_user` | — | inbox `policy_scope` per kind | X404 |
| Dismiss | `#new?` | `policy_scope(JarvisSession).find` | `through`, `session_id` | own session; through clamped | X403 |
| Deck show/update/review/destroy | `JarvisDeckPolicy` | `policy_scope(JarvisDeck)` | `slide_titles` | `user_id`, `entity_id` | X407, X408 |
| Stage page / stage session | `#stage?` | `current_user.entity.entity_setting` | `surface` | own firm flag | X409, X410 |
| Stage flag | super-admin check (existing) | `Entity` | `jarvis_stage_allowed` | — | X412 |
| `navigate_to` | `policy(record).show?` | `policy_scope(TYPES[type]).find_by(id:)` | — | id provenance in session cache | X413, X414 |
| `highlight` | — (no data) | YAML list | — | page type from server-held page ref | X415 |
| Sweep job | — (system) | `entity_id` per query | — | references only | X401 |

- Item 20: `SecurityEvents.record("jarvis_stage_allowed", entity_id:, details: {entity:, allowed:})`; catalogue entry added.
- Item 21: `DevPiiScrubber` blanks `jarvis_decks.slides` (`{}`) and `title`.
- Item 15: route helpers `*_path` only (relative).

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`, `pluck`, `maximum` |
| Dedup in SQL, batch bulk operations | Applies | unique index + `insert_all`; retention `in_batches` |
| Large tables: needed columns only; no speculative `includes` | Applies | payments/documents `pluck` of ids and dates; no `account_entries` |
| Doc-generation contexts | N/A | No templates |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies (screen) | Card "since", deck reviewed time, slide headers via `l`; no emails |
| JS dates via `locale_date_format.js` | Applies | Panel shows server-rendered dates only; file name uses machine format |
| Every layout with importmap renders `_locale_date_meta` | Applies | Stage page uses the modernize layout (no new layout) |
| MCP surfaces from the ontology | N/A | No MCP tool added (Jarvis-only tools, console D15) |
| Every query entity-scoped; Pundit everywhere | Applies | Security Detail |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM`; Redis up | Applies | tasks.md |
| Rubocop incl. `IRM/RelationBlankPresent` | Applies | tasks.md |
| Prosopite clean | Applies | per phase |
| `.ios-toggle`, FormCard, reuse app styles, Immediate Actions modal in `<body>` | Applies | design Screen standards |

---

## Sign-off

| Reviewer | Date | Decision |
|---|---|---|
| | | |
