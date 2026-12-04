# Support Console: no personal data to the AI — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/support-console/spec.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** This document records the implementation-level decisions
> a reviewing developer must check. It adds to [design.md](design.md): link to its diagrams and
> worked examples rather than repeating them.

> **Reviewable, not descriptive.** Every section states concrete decisions (types, limits,
> indexes, locks, retries, error mappings) and ends with **Reviewer checks** to tick.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
- [Method Contracts](#method-contracts)
- [Data Formats](#data-formats)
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

> **As built:** where this document and the code differ, [design.md › Changed during the build](design.md#design-decisions) says what
> changed and why. The contracts below for `stand_ins.js`, `last_check.js`, the detectors and the list's format were simplified there.

- **Detector regexes are shared by Ruby and JavaScript.** The subset is limited (no lookbehind, no
  possessive or named groups, `i` flag only) — see [Data Formats › Detectors](#detectors).
- **Column tracing has two sources.** The parse-tree tracer, plus MySQL's `orgTable`/`orgName` from
  `mysql2` field packets. The stricter one wins. Derived-table origins must be confirmed in a spike
  (task 1.1) — see [Method Contracts › sql_rules.js](#sql_rulesjs-modified).
- **Known names carry their own `LIMIT 50000`.** The session sets `sql_select_limit = 201` for the AI's lookups; an
  explicit `LIMIT` overrides it for that statement only (checked on MySQL 8) — see [Queries and Indexes](#queries-and-indexes).
- **The mode lives on the first question's metadata.** `create_turn` reads `hide_pii` only when it
  starts a conversation; the job reads it back from the session's first user message. No column is added
  to the shared `agent_chat_sessions` — see [Controllers, Params and Responses](#controllers-params-and-responses).
- **Fail closed on the machine.** The relay writes `SUPPORT_HIDE_PII=0` only for `hide_pii === false`;
  readers treat anything but `"0"` as hidden — see [Method Contracts › relay](#relayserverjs-modified).
- **Off path = today's code.** `prepareStatement(…, fields, {hidePii: false})` skips `personalUse`;
  `runLookup` skips mask and scrub. Tenant-scope rules run in both modes.
- **One migration** on `support_console_queries` (thousands of rows): two instant `ADD COLUMN`s.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① list | `config/support_console/personal_fields.yml` | New | Hand-edited list: personal, text groups, reply keys, patterns, detectors |
| ① list | `app/packs/ai/support_console/services/support_console_personal_fields.rb` | New | Loads the YAML (`YAML.safe_load_file`), memoised; `detectors`, `kind`, `resolve(schema_columns)` |
| ① list | `lib/support_console_code_archive.rb` | Modified | `write_personal_fields(dest)` → `personal_fields.json` beside `join_map.json` |
| ① list | `support_console/machine/lib/personal_fields.js` | New | `loadPersonalFields(codeDir)`; compiled detectors |
| ① list | `support_console/machine/scripts/check.js` | Modified | Lines: list present, unlisted columns |
| ② cleaning | `app/packs/ai/support_console/services/support_console_question_cleaner.rb` | New | `.call(entity, text)` → `Result` |
| ② cleaning | `app/packs/ai/support_console/jobs/support_console_turn_job.rb` | Modified | `hide_pii?` from the first question; clean before posting when hidden; send `hide_pii` |
| ⑨ switch | `app/packs/ai/support_console/controllers/support_console_controller.rb` | Modified | `create_turn` stores `hide_pii` / `hide_pii_by_id` on a new conversation's first question |
| ⑨ switch | `app/packs/ai/support_console/views/support_console/_chat.html.erb` | Modified | Header mode badge with tooltip |
| ③ check | `support_console/machine/lib/sql_rules.js` | Modified | `personalUse(ast, fields)`; `prepareStatement` returns `outputs`; new reasons |
| ③ check | `support_console/machine/hooks/scope_guard.js` | Modified | Passes the list; help text per new reason |
| ④ stand-ins | `support_console/machine/lib/stand_ins.js` | New | `conversationKey`, `maskRows`, facts per kind |
| ④⑤ | `support_console/machine/lib/db.js` | Modified | `runLookup`: prepare → run → `maskRows` → `scrubRows` → event; error text through `scrubText` |
| ⑤ last check | `support_console/machine/lib/last_check.js` | New | `knownNames`, `scrubRows`, `scrubText` |
| ⑥ AI | `support_console/machine/relay/claude_command.js` | Modified | `SUPPORT_PII_KEY` into `dbEnv` |
| ⑥ AI | `support_console/machine/relay/server.js` | Modified | Derive the key per turn; `hide_pii` → `SUPPORT_HIDE_PII` |
| ⑥ AI | `support_console/machine/claude/personal_data_brief.md` | New | The "Personal data" brief, appended only when hidden |
| ⑥ AI | `support_console/machine/relay/claude_command.js` (brief) | Modified | Appends `personal_data_brief.md` when hidden; passes `SUPPORT_HIDE_PII` to the hook env and `dbEnv` |
| ⑥ AI | `support_console/machine/db-mcp/server.js` | Modified | `describe_tables` adds `personal` / `text` labels |
| ⑦ record | `db/migrate/2026120xxxxxxx_add_pii_columns_to_support_console_queries.rb` | New | `masked_count`, `hide_pii` |
| ⑦ record | `app/packs/ai/support_console/models/support_console_query.rb` | Modified | `record_event!` stores `masked_count`, `hide_pii` |
| ⑦ record | `app/packs/ai/support_console/mailers/support_console_query_flagged_notifier.rb` | Modified | Message by reason |
| ⑦ record | `app/packs/ai/support_console/dashboards/support_console_query_dashboard.rb` | Modified | "Personal data" and "Hidden values" columns |
| ⑧ screen | `app/packs/ai/ai_chat/services/ai_chat_item.rb` | Modified | `replacements` attribute (default `[]`) |
| ⑧ screen | `app/packs/ai/ai_chat/views/ai_chat/_question.html.erb` | Modified | Notice line when `replacements` exist |
| ⑧ screen | `app/packs/ai/ai_chat/helpers/ai_chat_helper.rb` | Modified | `decorate_stand_ins(fragment)` in `:strict` only, after sanitising |
| ⑧⑨ screen | `app/packs/ai/support_console/views/support_console/_composer.html.erb` | Modified | Switch (new conversations only, ⓘ tooltip); help line (hidden mode only) |
| ⑧ screen | `config/locales/en.yml` | Modified | Notice, help line, hidden-value badges, switch label and tooltip, header badges |
| tests | `support_console/machine/test/personal_fields.test.js`, `no_pii.test.js` | New | Node tests named `no-pii <ID> — …` |
| tests | `features/support_console/no_pii_{lookups,question,rollout}.feature`, `features/step_definitions/support_console_no_pii_steps.rb` | New | Cucumber |
| probes | `support_console/probes/attacks.mjs`, `replay.mjs` | Modified | Extraction attacks; per-lookup treatment report |
| docs | `docs/modules/ai/support_console/design.md`, `technical_guide.md`, `docs/user_guides/support_console_user_guide.md` | Modified | Personal-data section, FAQ |
| ops | `post_deploy_steps/support-console-no-pii.md` | New | From design › Post-deploy steps |

**Reviewer checks**
- [ ] Every class in design.md's class diagram has a file here, and nothing here is missing from it
- [ ] Files follow the pack layout (`app/packs/ai/support_console/...`, `app/packs/ai/ai_chat/...`) and Packwerk boundaries
- [ ] No file under `config/support_console/` is added to `SupportConsoleCodeArchive::INCLUDED`

---

## Schema Detail

**`support_console_queries`** (existing): each lookup records how many values were hidden.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `masked_count` | Added | integer | 4 bytes | no | 0 | none | A count, at most 200 rows × ~20 columns; NOT NULL with default 0 so older events and rows read 0 without a backfill |
| `hide_pii` | Added | boolean | — | no | false | none | The mode the lookup ran under. The new machine always states it; an event without it comes from a machine that predates this change and hid nothing, so `false` is the true value — and existing rows need no backfill |

**Migration safety:** a few thousand rows per region. MySQL 8 runs `ADD COLUMN … DEFAULT 0` as
INSTANT, with no rebuild and no backfill. It is reversible (`remove_column`). Update both `db/schema.rb` and
`db/schema_test.rb`. Following the local-migrate memory note, hand-insert the change rather than
dumping from the dev DB.

**Reviewer checks**
- [ ] Every new or changed column and index has a "why", and none is unjustified
- [ ] `masked_count` is NOT NULL with default 0; `hide_pii` is NOT NULL with default false; no backfill
- [ ] Migration is reversible and safe on the production table size
- [ ] `schema.rb` and `schema_test.rb` both updated

---

## Method Contracts

### `SupportConsolePersonalFields` (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.config` | — | frozen Hash of the YAML | `Psych::Exception` on a bad file | memoised per process | Yes |
| `.detectors` | — | `{kind(Symbol) => Regexp}` compiled with `Regexp::IGNORECASE` | — | — | Yes |
| `.kind(table, column)` | Strings | `:pan` … or `nil` | — | — | Yes |
| `.resolve(columns_by_table)` | `{table => [[column, type]]}` from the schema | `{columns:, reply_keys:, detectors:, patterns:, unlisted:}` | — | — | Yes |

### `SupportConsoleQuestionCleaner` (Service)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.call(entity, text)` | `Entity`, `String` (≤ 4,000 chars, already validated) | `Result = Data.define(:text, :replacements)`; `replacements` = `[{"from" => "Anil Mehta", "to" => "KYC #501"}]` | DB errors propagate | reads only | Yes |

- Normalisation: NFKC, lower-case, punctuation other than `@ . + -` → space, collapse whitespace.
- Name windows are 2–5 words. The longest match wins, and a matched span is consumed.
- "Type #id" labels come from a fixed map: `InvestorKyc` → "KYC", `Investor` → "Investor",
  `InvestorAccess` → "Investor access", `User` → "User".

### `SupportConsoleTurnJob` (Job, modified)

| Method | Change |
|---|---|
| `#hide_pii?` (new) | `first_question.metadata["hide_pii"] == true`; an absent key (legacy) is `false`; one query (`agent_chat_messages.where(role: "user").order(:id).first`), memoised |
| `#run_turn` | When hidden: `cleaned = SupportConsoleQuestionCleaner.call(@entity, question)`; `user_message.update!(metadata: … "sent_question", "replacements")`; broadcast the bubble; `request[:question] = cleaned.text`. Always: `request[:hide_pii] = hide_pii?`; the assistant metadata records `"hide_pii"` for the dashboard |
| `#question` | Unchanged (raw) |
| `#resume_id` | Unchanged — a conversation never changes mode, so its memory never mixes modes |

### `SupportConsoleQuery` (Model, modified)

| Method | Change |
|---|---|
| `.record_event!` | `masked_count: event["masked_count"].to_i`, `hide_pii: event["hide_pii"] == true` (missing → an older machine that hid nothing → false) |

### `SupportConsoleQueryFlaggedNotifier#message` (modified)

| Reason | Message |
|---|---|
| starts with `personal data caught: ` | "Support Console lookup flagged: personal data caught in <field> for <client>" |
| anything else | unchanged |

### `AiChatHelper` (modified)

| Method | Arguments | Returns | Notes |
|---|---|---|---|
| `#decorate_stand_ins(fragment)` | Nokogiri fragment | the fragment | `:strict` only, after sanitising; text nodes matching `‹([A-Z_]+)(?:·[0-9a-f]{8})?›` become `<span class="badge bg-secondary-subtle text-secondary" title="…"><i class="ti ti-eye-off"></i> hidden PAN</span>`; built with Nokogiri nodes, never string HTML |

### `personal_fields.js` (new)

| Function | Arguments | Returns | Throws |
|---|---|---|---|
| `loadPersonalFields(codeDir)` | path | `{columns: Map<"table.column", treatment>, replyKeys, detectors: Map<kind, RegExp>, customKeyPattern, unlisted}` or `null` | never (`null` → fail closed in callers) |

### `sql_rules.js` (modified)

| Function | Change |
|---|---|
| `prepareStatement(sql, entityId, tables, db, joinMap, fields, {hidePii})` | New arguments. Returns `{sql, scopeColumns, outputs}`; `hidePii` false → `personalUse` skipped, `outputs` all plain; hidden and `fields === null` → `{reason: "personal-fields list missing"}` |
| `personalUse(ast, fields)` (new) | Throws `Refusal` with one of: `personal field used to search`, `personal field transformed`, `personal field used to sort`, `text field not readable`, `text cut up or converted`, `list the columns you need`, `unreadable`; returns `outputs` |
| `checkStatement` | Passes `fields` through (the hook) |

- `outputs[i] = {name, treatment: "personal"|"cleaned"|"safe"|"plain", kind, source: "table.column"|null}`.
- Spike (task 1.1): confirm what `mysql2` reports as `orgTable`/`orgName` for derived tables, CTEs and
  UNION. Where it reports nothing, the tracer alone decides. The design is unchanged either way.

### `stand_ins.js` (new)

| Function | Arguments | Returns |
|---|---|---|
| `conversationKey(env)` | `process.env` | `Buffer` from `SUPPORT_PII_KEY` (hex); missing → throws, and the lookup is refused "personal-data key missing" |
| `maskRows(rows, fieldMeta, outputs, fields, key)` | rows, `mysql2` fields, ③ outputs | `{rows, maskedCount, cleanedColumns: Set}` |
| `standIn(kind, value, key)` | — | the cell object ([Data Formats](#stand-in-cell)) |

### `last_check.js` (new)

| Function | Arguments | Returns |
|---|---|---|
| `knownNames(conn, entityId)` | connection, id | `Set<string>` of normalised names (memoised per process) |
| `scrubRows(rows, outputs, names, detectors, cleanedColumns)` | — | `{rows, catches: string[]}` (`table.column`, deduplicated) |
| `scrubText(text, names, detectors)` | — | `{text, hits: number}` |

### `relay/server.js` (modified)

| Function | Change |
|---|---|
| `piiKey(sessionKey)` (new) | `HMAC-SHA256(SUPPORT_CONSOLE_RELAY_SECRET, "pii:" + sessionKey)` hex → `turn.piiKey` |
| `hidePiiEnv(turn)` (new) | `turn.hide_pii === false ? "0" : "1"` → `SUPPORT_HIDE_PII` in `dbEnv` and the hook env; events carry `hide_pii` |

**Reviewer checks**
- [ ] Every raised error is handled by a caller or listed in Error Mapping
- [ ] Anything a retry can repeat is idempotent (cleaning reads only)
- [ ] Every reader of `SUPPORT_HIDE_PII` treats anything but `"0"` as hidden (E59, X16)
- [ ] `prepareStatement` callers pass `fields` in both the hook and the data tool

---

## Data Formats

### `personal_fields.json`

```
{ "version": 1,
  "columns": { "investor_kycs": { "PAN": "personal:pan", "full_name": "personal:name",
                                  "pan_verification_response": "text:never", "json_fields": "json:custom" },
               "import_uploads": { "error_text": "text:cleaned" } },
  "reply_keys": { "investor_kycs.pan_verification_response": ["status", "message", "code"] },
  "custom_field_key_pattern": "name|pan|aadhaar|…",
  "detectors": { "email": "…", "pan": "…" },
  "unlisted": ["investors.nominee_name"] }
```

- Plain columns are absent. `json:custom` marks `json_fields` columns.

### Detectors

| Kind | Pattern (shared subset, `i` flag) | Notes |
|---|---|---|
| email | `\b[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)*\b` | the dot after `@` is optional so UPI ids such as `anil.mehta@okhdfc` are caught too |
| pan | `\b[a-z]{5}[0-9]{4}[a-z]\b` | |
| aadhaar | `\b[2-9][0-9]{3}[ -]?[0-9]{4}[ -]?[0-9]{4}\b` | Verhoeff checked in code before marking |
| phone | `(\+?91[ -]?|0)?\b[6-9][0-9]{4}[ -]?[0-9]{5}\b` | India mobile; US: `\b[2-9][0-9]{2}[ -.]?[0-9]{3}[ -.]?[0-9]{4}\b` |
| bank | `\b[0-9]{9,18}\b` | only in string cells, never numeric columns |
| ifsc | `\b[a-z]{4}0[a-z0-9]{6}\b` | |
| ssn | `\b[0-9]{3}-[0-9]{2}-[0-9]{4}\b` | US |
| ein | `\b[0-9]{2}-[0-9]{7}\b` | US |

- The order is fixed: email, pan, aadhaar, ifsc, ssn, ein, phone, bank. The longest span wins, and a
  span replaced once is not re-scanned.
- Ruby compiles with `Regexp.new(src, Regexp::IGNORECASE)`; JS with `new RegExp(src, "gi")`. A shared
  node test and a Ruby test run each pattern on the same sample list.

### Stand-in cell

| Case | Cell sent to the AI |
|---|---|
| value | `{"stand_in": "‹PAN·a91c0b7e›", "tidy": "a91c0b7e", "len": 10, "format": "valid"}` |
| blank `""` | `{"stand_in": "‹PAN›", "blank": true}` |
| NULL | `null` |
| encrypted (after PAN encryption lands) | `{"stand_in": "‹PAN·…›", "format": "encrypted"}` |

- `code = hex(HMAC-SHA256(key, kind + ":" + value))[0, 8]`; `tidy` is the same over the tidied value
  (trim, collapse whitespace, lower-case; phone and bank: digits only).
- `format` is set only for kinds with a format: pan, ifsc, email, aadhaar (checksum), phone.

**Reviewer checks**
- [ ] Every detector compiles identically in Ruby and JS (shared sample test)
- [ ] `stand_in` text matches the badge regex in `AiChatHelper#decorate_stand_ins`

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `SupportConsoleController#create_turn` (modified) | existing `question`, `model`, `session_id`; new `hide_pii` read as `params[:hide_pii] != "0"` **only when `session_id` is blank**; never mass-assigned | `SupportConsolePolicy#ask?` (unchanged) | existing redirect to the conversation | existing (`Not authorized.`, validation alerts) |

- First question's metadata: `{"asked_by_id" => …, "hide_pii" => true}` or `{"asked_by_id" => …, "hide_pii" => false, "hide_pii_by_id" => current_user.id}`.
- The composer posts `hide_pii` as a checkbox with a hidden `0` fallback, so an unchecked switch sends `"0"`
  and a missing field means on.

**Reviewer checks**
- [ ] `create_turn` still stores the question as typed in `content`
- [ ] `hide_pii` is ignored whenever `session_id` is present (E56)
- [ ] The switch renders only when there is no conversation yet (E60)

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Cleaner — names | `InvestorKyc.where(entity_id:).distinct.pluck(:id, :full_name, :investor_name, :investor_id)` | `investor_kycs.entity_id` | ≤ ~10,000 | one pluck |
| Cleaner — names | `Investor.where(entity_id:).pluck(:id, :investor_name)` | `investors.entity_id` | ≤ ~10,000 | one pluck |
| Cleaner — names | `InvestorAccess.where(entity_id:).pluck(:id, :first_name, :last_name)` | `investor_accesses.entity_id` | ≤ ~20,000 | one pluck |
| Cleaner — names | `User.where(entity_id:).pluck(:id, :first_name, :last_name)` | `users.entity_id` | ≤ 500 | one pluck |
| Cleaner — detected values | `User.where(entity_id:, email: emails)`, `InvestorAccess.where(entity_id:, email: emails)`, `InvestorKyc.where(entity_id:, PAN: pans)`, `Investor.where(entity_id:, pan: pans)` | `entity_id` (+ email where indexed) | ≤ 10 each | only when a detector matched; at most 5 more queries |
| Machine — known names | `SELECT … LIMIT 50000`: `SELECT full_name FROM investor_kycs WHERE entity_id = ? UNION SELECT investor_name FROM investor_kycs WHERE entity_id = ? UNION SELECT investor_name FROM investors WHERE entity_id = ? UNION SELECT CONCAT_WS(' ', first_name, last_name) FROM investor_accesses WHERE entity_id = ? UNION SELECT CONCAT_WS(' ', first_name, last_name) FROM users WHERE entity_id = ? UNION SELECT investor_name FROM capital_commitments WHERE entity_id = ?` | `entity_id` on each | ≤ 50,000 | one statement per turn process; `UNION` dedups in SQL |

- Budget: the cleaner makes ≤ 9 queries (4 name plucks + ≤ 5 value lookups). This is asserted by E50.
- `capital_commitments` is not on the CLAUDE.md large-table list. The load selects one column only.
- The machine's names statement is not one of the AI's lookups. It is not recorded and not subject to
  ③. It runs under the same 30-second `max_execution_time`.

**Reviewer checks**
- [ ] Every query is scoped by `entity_id`
- [ ] No N+1: names in one pluck per source; detected values in one `where(col: [..])` per source
- [ ] The names statement's own `LIMIT` leaves the session's `sql_select_limit` at 201 for the AI's lookups
- [ ] The phase's features run clean under `PROSOPITE=1`

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| Store `sent_question` | one `update!` of the user message | none (the turn is already claimed by `claim_turn` under `with_lock`) | — | one turn per message |
| Record an event | existing `create!` | — | double record | unique `(agent_chat_message_id, event_seq)` (existing) |

**Reviewer checks**
- [ ] No HTTP call inside a transaction (the relay post stays outside `with_lock`, as today)
- [ ] The mode is written in the same `create!` as the first question (inside the existing `with_lock`)

---

## Background Jobs

| Job | Queue | Trigger | Retry / backoff | Discard on | Concurrency guard | Timeout |
|---|---|---|---|---|---|---|
| `SupportConsoleTurnJob` (modified) | `support_console` | `create_turn` | `retry: 0` (unchanged) | `RecordNotFound` | `claim_turn` (unchanged) | relay `TOTAL_TIMEOUT` 15 min (unchanged) |

- Cleaning runs after `claim_turn` and the access re-check, and before `post_turn`.
- If cleaning raises, the job's generic `rescue StandardError` reports the error and finishes
  "unavailable". The relay is never called (X13).

**Reviewer checks**
- [ ] A job that runs twice is harmless (`claim_turn` unchanged)
- [ ] No path posts the raw question to the relay

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Relay turn (existing) | `POST /turns` | HMAC signature (unchanged) | unchanged | unchanged | unchanged |
| Claude Code (on the machine) | spawn | unchanged | unchanged | unchanged | unchanged |

- The request body changes only in `question`, which now holds the cleaned text.
- The key is derived on the relay and never crosses the network.

**Reviewer checks**
- [ ] `SUPPORT_PII_KEY` appears in `mcp.json` `db.env` only, and is not matched by `PASS_ENV` (E31)
- [ ] The relay never logs the key or `mcp.json`

---

## Error Mapping and Logging

| Exception / condition | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| list missing (`fields === null`) | `prepareStatement` | data tool → `Refusal` | the AI retries; the answer says lookups are unavailable | event `blocked` "personal-fields list missing"; machine check ✗ |
| `Refusal` (new reasons) | `personalUse` | hook (exit 2) / data tool | a normal retry | event `blocked` with the reason |
| key missing | `conversationKey` | data tool | lookups refused | event `blocked` "personal-data key missing" |
| names load fails | `knownNames` | data tool | lookups returning strings refused "names unavailable" | `appendError` not used (turn continues); event `blocked` |
| MySQL error text | `runLookup` | `scrubText` before rethrow and before `appendEvent` | the AI sees markers | the event reason holds markers only |
| `Psych::Exception` / DB error in the cleaner | `SupportConsoleQuestionCleaner` | job `rescue StandardError` | "The Support Console is unavailable right now…" | `ErrorReport.notify` with entity / session / message ids |

**Reviewer checks**
- [ ] No bare `rescue => e` added; the cleaner's errors reach the existing reporting path
- [ ] Log lines carry entity, session and message ids, and never a question text, row value or key

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged: `SupportConsolePolicy#ask?` in the controller and again in the job before cleaning |
| Tenant isolation | Cleaner and known names filter `entity_id = conversation's client`; tenant-scope rules unchanged |
| Secrets | Key derived per turn, held in memory and in `mcp.json` (Claude-denied folder); never logged or stored |
| Input / output sanitisation | Notice is escaped text; badges are built as Nokogiri nodes after strict sanitising |
| Mass assignment | N/A — no params |

**Reviewer checks**
- [ ] A user from another entity cannot reach any record through any route, job or tool (tenant-scope features stay green)
- [ ] No personal value appears in `events.ndjson`, the relay log or `support_console_queries.reason`

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None new in Rails. On the machine, `SUPPORT_PII_KEY` is derived per turn from the existing relay secret; IN and US keep their own secrets |
| Feature flag | None — the per-conversation switch is the control; hidden is the default for every new conversation |
| Constants | `ROW_CAP` 200 (unchanged); `KNOWN_NAMES_CAP` 50,000 |
| Cron / schedules | None |
| Deploy order | migration → app code → `publish_code` (Capistrano `after deploy:finished`) → the machine picks up the archive and machine package. Until the machine is updated, hidden questions get 404 from it and show as unavailable (X18); visible ones run as today |
| Rollback | Revert the release: conversations created as hidden then run today's path (the old code ignores the key); records keep their columns |

**Reviewer checks**
- [ ] Safe to deploy with the console unused, and safe to roll back
- [ ] Pre-release conversations behave exactly as today, AI memory included (E57)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/support_console/no_pii_lookups.feature` | node fixtures in `support_console/machine/test/` (an in-memory list and fake rows; MySQL rows via the existing `db.test.js` harness) | — | reuses "the support machine tests matching {string} run" / "they pass" |
| `features/support_console/no_pii_question.feature` | `SupportConsoleRelayStub` (records the last request body; answers a canned stand-in) | `:investor_kyc`, `:investor`, `:investor_access`, `:user` with the shared-setup names | "the relay received the question {string}", "I see the notice {string}", "I see a {string} badge" |
| `features/support_console/no_pii_rollout.feature` | fixture schema + YAML for archive generation | `:support_console_query` | "the archive's personal-fields list has {string} as {string}", "a super user is alerted {string}" |

- Run with `TEST_ENV_NUMBER=$RANDOM` and pcuc `-n 4`, in the background (memory rules).
- `SupportConsoleRelayStub` gains `last_request`, an additive change to `features/support/support_console_relay_stub.rb`.

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `SupportConsolePersonalFields` | service (config reader) | `ai/support_console` | `.config`, `.detectors`, `.kind`, `.resolve` | `SupportConsoleClientBrief` (class-method service) |
| `SupportConsoleQuestionCleaner` | service `.call` | `ai/support_console` | `.call(entity, text)` → `Result` | `SupportConsoleClientBrief.call` |
| `SupportConsoleTurnJob` | job (modified) | `ai/support_console` | `perform(id)` | itself |
| `personal_fields.js` | module | machine | `loadPersonalFields` | `tables.js` `loadJoinMap` |
| `stand_ins.js` | module | machine | `conversationKey`, `maskRows`, `standIn` | `sql_rules.js` `withoutScope` |
| `last_check.js` | module | machine | `knownNames`, `scrubRows`, `scrubText` | `sql_rules.js` `heldBack` |

- Reviewer: no class mixes roles. The cleaner does not post to the relay. The helper does not query.

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `SupportConsoleController#create_turn` (`hide_pii`) | `SupportConsolePolicy#ask?` (existing) | `Entity.find` + `authorize` (existing) | `hide_pii` read on a new conversation only | the conversation's entity is the authorised one (existing) | X17, E56 |
| `SupportConsoleTurnJob` (cleaning) | `SupportConsolePolicy#ask?` (re-check, existing) | `AgentChatMessage.find` → session → `chattable` entity | — | every cleaner query `where(entity_id: entity.id)` | E44 (other client's name not matched), X14 |
| Data tool lookup | n/a (machine) | `prepareStatement` (tenant scope + personal use) | — | unchanged tenant-scope rules | E22, §2–§4 rows |
| Claude Code call | n/a | relay | — | per-client config dir (existing X22) | E31 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | N/A — none | — | — |
| 14 File names from data | N/A — no files written or deleted | — | — |
| 15 Hosts and URLs | N/A | — | — |
| 16 Enforce at the endpoint | rules in the data tool, not only the hook or brief | `db.js` | E22 |
| 20 Security events | N/A — catches use the existing flagged notifier | — | — |
| 21 PII and secrets | `sent_question` / `replacements` live in `agent_chat_messages.metadata` (CapHive DB, like `content`); `DevPiiScrubber` kept in step with the list by test; no `filter_parameters` change (no new params) | `personal_fields.test.js` | E5, X3 |
| 23 Front end | badges built with Nokogiri after `:strict` sanitising; notice via ERB escaping | `ai_chat_helper.rb`, `_question.html.erb` | E53 |
| 24 Inbound and switch-on | no log-only mode; post-deploy steps confirm per region | `post_deploy_steps/support-console-no-pii.md` | post-deploy |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations; use `exists?`/`none?` | Applies | Cleaner works on plucked arrays; no relation predicates |
| Dedup in SQL (`distinct.pluck`), batch bulk operations (`find_each`/`in_batches`) | Applies | Names via `distinct.pluck`; machine names via `UNION`; no bulk writes |
| Select only needed columns when loading many `account_entries`; no speculative `includes` of big associations | N/A | No `account_entries` reads in new code |
| Screen dates via `l(...)`; emails render `Mon dd, yyyy` via `EmailDateLocalization`; no human-format `strftime` | N/A | No dates rendered |
| Date inputs use `f.date_field` / `date_field_tag`; JS dates via `locale_date_format.js` | N/A | No date inputs |
| Every query entity-scoped; Pundit `authorize`/`policy_scope` on every action | Applies | Cleaner and names scoped by `entity_id`; no new actions |
| MCP tool surfaces changed only via the ontology YAML (run the ontology drift feature) | N/A | The console's `db` tool is the machine's own MCP server, not the app's ontology |
| Cucumber only (no RSpec); `TEST_ENV_NUMBER=$RANDOM` on every run | Applies | Three feature files; node tests run through Cucumber |
| `bundle exec rubocop` clean, including the `IRM/RelationBlankPresent` cop | Applies | Phase gates |
| No query inside a row loop; access checks once per request; features clean under `PROSOPITE=1` | Applies | Query budget E50; Prosopite in each gate |
| Screens copy the reference screen in design.md *Screen standards* | Applies | Notice and badge reuse `ai_chat` styles; no new CSS |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
