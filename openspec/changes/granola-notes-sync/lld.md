# Granola Meeting Notes Sync — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Built.** This document was brought in line with the code after phase 5.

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
- [Security Detail](#security-detail)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **Shared policy widened** for `User` owners. See [Security Detail](#security-detail).
- **Take-over** deletes rows on one connection and creates them on another. See [Transactions](#transactions-locking-and-concurrency).
- **`IntegrationPassJob`** keeps a refusal's plain reason, only for connectors that answer `explains_refusals?`. Existing features assert the generic text for the others.
- **Group Company question from the first version is settled:** the framework matches the exact firm.
- **"First `encrypts` in the app" risk is gone:** connections already encrypt credentials in every environment.

---

## File Map

`G` = `app/packs/integrations/granola`, `C` = `app/packs/integrations/connections`.

| Phase | File | New / Modified | Responsibility |
|---|---|---|---|
| 1 | `G/services/granola_provider.rb` | New | Identity, connect, reconnect, `sync_pass` |
| 1 | `G/services/granola_client.rb` | New | Two GET calls, errors, spacing |
| 1 | `G/controllers/granola_connections_controller.rb`, `G/views/granola_connections/{new,edit,_form}.html.erb` | New | Key form; edit / update reconnect |
| 1 | `G/simulator/granola_mock_api.rb`, `schema.yml`, `seed.yml`, `contracts.yml` | New | Simulated Granola |
| 1 | `C/services/integration_provider.rb` | Modified | `connect_by_key?` = false |
| 1 | `C/services/integration_providers.rb`, `integration_mock_apis.rb`, `integration_contract_checks.rb`, `integration_about.rb`, `integration_live_check.rb` | Modified | Register `granola` |
| 1 | `C/services/integration_simulation.rb` | Modified | `connect_by_key?` uses the form path |
| 1 | `C/views/integration_connections/_catalogue_card.html.erb` | Modified | Link to the key form |
| 1 | `C/helpers/integration_connections_helper.rb`, `_header`, `_actions` | Modified | Reconnect opens the key form (a GET link) |
| 1 | `app/packs/core/entities/models/concerns/entity_enabled.rb` | Modified | Append `granola` last |
| 1 | `config/routes/integrations.rb` | Modified | Routes, before `integrations/:provider/connect` |
| 2 | `G/services/granola_sync.rb`, `granola_meeting_store.rb`, `granola_meeting_match.rb`, `granola_note_filer.rb`, `granola_meeting_import.rb`, `granola_note_content.rb` | New | Read, recognise, match, file; one meeting to its place (sync and Re-match share it); the note's HTML |
| 2 | `C/models/integration_review_item.rb` | Modified | `ignored` in `STATUSES` |
| 3 | `G/services/granola_meeting_review.rb`, `G/helpers/granola_meetings_helper.rb`, `C/views/integration_connections/show.html.erb` | New / Modified | File, discard, re-match; labels; the Meetings tab |
| 3 | `G/controllers/granola_meetings_controller.rb`, `G/policies/granola_meeting_policy.rb`, `G/jobs/granola_rematch_job.rb`, `G/views/granola_meetings/*` | New | Review page |
| 3 | `layouts/sidebars/_sidebar_fund.html.erb`, sidebar locale keys | Modified | Menu link under Needs Filing |
| 4 | `C/jobs/integration_pass_job.rb`, `C/services/integration_provider.rb`, `_header` | Modified | `explains_refusals?`; the reason in Activity and the banner |
| 5 | `C/models/integration_connection.rb` | Modified | `User` owner, alert recipients |
| 5 | `C/policies/integration_connection_policy.rb` | Modified | Owner rule and scope |
| 5 | `C/controllers/integration_connections_controller.rb` | Modified | Breadcrumbs for a non-admin owner |
| 5 | `C/controllers/integration_oauth_controller.rb` | Modified | A reconnect only finds a connection of the system asked for |
| 5 | `G/views/granola/_profile_card.html.erb`, `users/show.html.erb` | New / Modified | My profile card |

**Reviewer checks**
- [ ] Nothing under `core/notes` changes
- [ ] The CRM Review tab doesn't list `ignored` for CRM connections in a new way

---

## Schema Detail

N/A — no migration. `enabled_integrations` is a bigint flag column; a new flag appended last is 0 for every firm.

**Reviewer checks**
- [ ] `granola` is the last flag, so no existing bit moves
- [ ] `fields` stays under 4 KB with 20 long attendee emails and a 200-character title

---

## Method Contracts

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `GranolaProvider#connect!` | `owner:, api_key:, user:, simulated:` | connection | `Refused`, `Transient`, `AlreadyConnected` | Row, security event, queued pass | No, refused twice |
| `GranolaProvider#reconnect_with!` | `connection, api_key:, user:` | connection | `Refused`, `Transient` | `reconnect!`, queued pass | Yes |
| `GranolaClient#list_notes` | `created_after:, updated_after: nil, cursor: nil, page_size: 30` | notes, more, cursor | the three provider errors | GET | Yes |
| `GranolaClient#get_note` | `id` | Hash, or nil on 404 | same | GET | Yes |
| `GranolaSync#call` | connection, client | counts | provider errors; `Rejected` with counts when a meeting failed; `Skip` when paused meanwhile | Rows, notes, read point | Yes |
| `GranolaMeetingImport#call` | payload | `Outcome(status, written, skipped)` | `RecordInvalid` | Row, notes | Yes |
| `GranolaMeetingReview#file`, `#discard`, `#rematch` | investor ids | `Result(ok, message)` | — | Row, notes | Refused twice |
| `GranolaMeetingStore#known` | ids | `{ id => row }` across the firm | — | — | Yes |
| `GranolaMeetingMatch.call` | connection, payload | `Result(decision, reason, investors, contacts, author)` | — | None | Yes |
| `GranolaNoteFiler#file!` | row, payload, investors, author, contacts, reviewer | written, skipped | `RecordInvalid` | Notes, links, row, last interaction | Yes, by link |
| `GranolaNoteFiler#refresh!` | row, payload | written, skipped | — | Unedited notes | Yes |

- The fingerprint is `IntegrationCaptureKinds.plain_text_fingerprint` of the **reloaded** note.
- The read point is written with `update_columns` on freshly loaded settings, so it leaves no audit row.
- Reconnect must not reset `cursor_at`: the new grant's settings hold only `key_last4`.

**Reviewer checks**
- [ ] `GranolaClient` has no method other than the two GETs
- [ ] `refresh!` never creates a note

---

## Controllers, Params and Responses

| Action | Permitted params | Policy | Success | Failure |
|---|---|---|---|---|
| `GranolaConnectionsController#new` | `personal`, `connection_id`, `simulated` | as create | form | redirect with the reason |
| `#create` | `api_key`, `personal`, `simulated` | `connect?` / `connect_personal?`; simulator policy when simulated | redirect to the connection | 422 with form error |
| `#edit`, `#update` | `api_key` | `reconnect?`; simulator policy for a simulated workspace | redirect | 422 |
| `GranolaMeetingsController#index` | `status`, `page`, `q` | `index?` + scope | HTML or frame | — |
| `#file` | `investor_ids: []` | `file?` | stream | 422 + message |
| `#discard`, `#rematch` | — | `discard?`, `rematch?` | stream | 422 + message |
| `#rematch_all` | — | `index?` | redirect with flash | — |

- `personal=1` means owner = `current_user`. No user id is ever read.

**Reviewer checks**
- [ ] `reconnect?` for a `User` owner requires `owner_id == user.id`, even for an admin
- [ ] `investor_ids` are loaded through `policy_scope(Investor)` and the firm; a missing one refuses the whole request

---

## Queries and Indexes

| Where | Query shape | Index used | Rows |
|---|---|---|---|
| Known rows | connection ids IN, type, external ids IN | `idx_integration_review_items_on_external` | ≤ 30 |
| Links of a meeting | connection ids IN, type, `external_id LIKE 'not_…/%'` | `idx_integration_links_on_external` | ≤ 10 |
| Page | connection ids IN, provider `granola`, status, newest first | `idx_integration_review_items_on_status` | 25 |
| Staff | users of the firm, emails IN | `users.email` | ≤ attendees |
| Contacts | approved, firm, emails IN | `investor_accesses` email / entity | ≤ attendees |
| Domains | firm, domains IN | `idx_investors_on_email_domain_entity` | ≤ 5 |

**Reviewer checks**
- [ ] The page sorts by row id, as `newest_first` does, not by a JSON value
- [ ] No query inside the row loop of the page

---

## Transactions, Locking and Concurrency

| Operation | Scope | Lock | Race it prevents |
|---|---|---|---|
| File, refresh, take over | Notes, links, row, investor date | The firm's `granola` connection rows, `order(:id).lock` | Two connections, or a pass and a reviewer, filing one meeting |
| Connect | Check + create | `Entity` row | Two live connections for one owner |
| Refresh | Notes and their text | `lock` on both, in id order | An edit being saved while a sync compares |
| Pass | — | `claim_pass!` | Two passes on one connection |

- After taking the lock, the row is read again before anything is written.
- **Take over:** create the row and links on the new connection, then delete the old ones. Notes are not touched except by the refresh that follows.

**Reviewer checks**
- [ ] No HTTP call while a lock is held
- [ ] Links whose note was deleted are carried over too, or a deleted note would come back

---

## Background Jobs

| Job | Queue | Trigger | Retry | Guard |
|---|---|---|---|---|
| `IntegrationPassJob` (existing) | `:low` | Sweep, Sync now, connect | 1, 2, 5, 10, 15 min | `claim_pass!` |
| `GranolaRematchJob(connection_ids, user_id)` | `:low` | Re-match all | None; each row on its own | ≤ 500 newest ignored rows |

- `pass_interval` is 15 minutes; the sweep runs every 5, so a pass starts 15–20 minutes after the last.

**Reviewer checks**
- [ ] `GranolaRematchJob` checks again that the user may see each connection

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit |
|---|---|---|---|---|
| List | `GET /v1/notes` | Bearer | 5 s / 10 s (framework) | 0.2 s spacing; 429 → `Transient` |
| Get | `GET /v1/notes/{id}`, never `include=transcript` | same | same | same |

- Host `https://public-api.granola.ai`. Limit: 25 in a burst, 5 a second sustained.
- HTTP comes from `provider.http_for(connection)`, so simulated connections never reach the network.
- Granola has no sandbox. Live checks need a test account.
- API facts used here: [introduction](https://docs.granola.ai/introduction), [list notes](https://docs.granola.ai/api-reference/list-notes.md), [get note](https://docs.granola.ai/api-reference/get-note.md).

**Reviewer checks**
- [ ] The key check before saving uses the real network, or the mock for a simulated connection

---

## Error Mapping and Logging

| Granola code | Plain reason |
|---|---|
| `INVALID_API_KEY`, `MISSING_API_KEY` | "Granola rejected the API key" |
| `SUBSCRIPTION_INACTIVE` | "Granola says the workspace's subscription is not active" |
| `ACCOUNT_SUSPENDED` | "Granola says the key owner's account is suspended" |
| `IP_ALLOWLIST_DENIED` | "Granola's IP allowlist blocks CapHive" |
| `FORBIDDEN`, other 403 | "Granola doesn't allow this key to read notes" |

- Logs carry connection id and Granola note id. Never titles, attendees or summaries.

**Reviewer checks**
- [ ] A failed meeting is reported to `ExceptionNotifier` without its payload

---

## Security Detail

| Action | Policy method | Loaded through | Tenant checks | Scenario |
|---|---|---|---|---|
| Connect workspace | `connect?` | — | Owner = the user's firm | X2, X8 |
| Connect personal | `connect_personal?`: employee role, Integrations on, no support session | — | Owner = the user | H1, X8 |
| See, sync, pause, resume, disconnect | `show?` / `manage?`: `own_record? && (admin or owner is self)` | `policy_scope` | `entity_id` match | H1, X14 |
| Matches, mappings, events, review items | `update?`: company admin only | `policy_scope` | `entity_id` match | X14 |
| Reconnect | `reconnect?`: the owner only for a person's connection, even simulated | `policy_scope` | `entity_id` match | X13 |
| Meetings | `GranolaMeetingPolicy`: may see the connection | Connections in scope | through the connection | E10, X6 |

- `Scope#resolve`: admins as today; others only rows with `owner_type` "User" and their own id, when Integrations is on.
- `index?` (the Integrations page) stays admin only.
- Someone who has left the firm (`entity_id` changed or inactive) matches nothing.

**Reviewer checks**
- [ ] Every predicate built on `show?` and `update?` was read for what a non-admin owner now gains
- [ ] A connection owned by a user is unreachable for other non-admins

---

## Configuration and Rollout

| Item | Value |
|---|---|
| Credentials | None in any region |
| Feature flag | `granola` in Enabled integrations, off |
| Cron | None new |
| Rollback | Untick the flag; notes stay |

**Reviewer checks**
- [ ] With the flag off everywhere, deploying changes nothing a user can see except a catalogue card

---

## Test Plumbing

| Feature | Setup | New steps |
|---|---|---|
| `granola_connect`, `_sync`, `_review`, `_updates`, `_personal` | Simulated connection; meetings written as `IntegrationSimulatedRecord` rows | `features/step_definitions/integrations/integrations_granola_steps.rb` |
| `granola_security` | Two firms | same |

- Faults come from `IntegrationSimulatorFault`. The fetch limit is lowered with a stubbed constant (E16).
- Run with `pcuc -n 4`; Redis on 6379.

---

## Pattern Conformance

| Class | Pattern | Modelled on |
|---|---|---|
| `GranolaProvider` | Provider | `PlaidProvider` |
| `GranolaClient` | Client | `PlaidClient` |
| `GranolaSync` | Service | `PlaidFeedSync` |
| `GranolaMeetingMatch` | Read-only service | `FirmEmailMatch` |
| `GranolaNoteFiler` | Writer service | `IntegrationCaptureFiler` |
| `GranolaConnectionsController` | Thin controller | `TallyConnectionsController` |

---

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`, `none?` |
| Dedup in SQL, batch bulk work | Applies | `distinct.pluck`; pages of 30 |
| `account_entries` columns | N/A | Not touched |
| Screen dates `l(...)`; emails unchanged | Applies | Source line uses the email format, as Slack capture does |
| Date inputs | N/A | None |
| Entity-scoped, Pundit everywhere | Applies | Security Detail |
| MCP ontology | N/A | No tools |
| Cucumber only | Applies | Six features |
| Rubocop on own files | Applies | — |
| No query in a row loop; Prosopite clean | Applies | Query budget |
| Screens copy a named screen | Applies | Screen standards |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
