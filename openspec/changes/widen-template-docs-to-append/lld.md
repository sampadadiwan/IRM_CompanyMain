# Longer "Docs to append" lists on templates — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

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

- `varchar(2000)` over `text`, to keep the ALTER `INPLACE` on a large table — [Schema Detail](#schema-detail), [design D1](design.md#d1-varchar2000-not-text).
- The ALTER relies on Rails 8.1 `change_column` restating the current collation/null/default; a mismatch would turn it into `COPY` — [Schema Detail](#schema-detail).
- One limit, 2000, in three places (column, validation, `maxlength`) — kept in step by a model constant — [Method Contracts](#method-contracts).
- SQLite (test) ignores varchar limits; the validation is the only automated guard — [Test Plumbing](#test-plumbing).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ④ Column | `db/migrate/<ts>_widen_documents_template_docs_to_append.rb` | New | `up`: limit 2000; `down`: limit 255 |
| ④ Column | `db/schema.rb`, `db/schema_test.rb` | Modified | `t.string "template_docs_to_append", limit: 2000` |
| ③ Length check | `app/packs/core/documents/models/document.rb` | Modified | `TEMPLATE_DOCS_TO_APPEND_MAX = 2000`; length validation |
| ① Form input | `app/packs/core/documents/views/documents/_form.html.erb` | Modified | `maxlength: Document::TEMPLATE_DOCS_TO_APPEND_MAX` |
| Tests | `features/documents/template_docs_to_append.feature` | New | H1, E1–E3, X1 |
| Tests | `features/step_definitions/documents/template_docs_to_append_steps.rb` | New | Steps for long lists and maxlength |

**Reviewer checks**
- [ ] `Document` is the only class changed, and it matches the design's class diagram
- [ ] Files follow the pack layout; the migration is under `db/migrate/` (not `archive/`)
- [ ] The new feature/step file names don't exist yet

---

## Schema Detail

**`documents`** (existing): the Docs to append list needs more than 255 characters.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `template_docs_to_append` | Changed from `varchar(255)` | string | 2000 | yes (unchanged) | NULL (unchanged) | none | 2000 chars ≈ 60–80 names; stays a 2-byte-prefix VARCHAR, so in-place |

Byte arithmetic (utf8mb4, 4 bytes/char max):

```
varchar(255)  = 255  x 4 = 1020 bytes  -> 2-byte length prefix
varchar(2000) = 2000 x 4 = 8000 bytes  -> 2-byte length prefix (same)
=> MySQL "extend VARCHAR" = INPLACE, metadata only, concurrent DML allowed
```

Row-size check (65,535-byte limit on non-LOB columns):

```
8 x varchar(255) unlimited strings  8 x 1020 = 8160
owner_tag(40) 160 + tag_list(120) 480 + display_on_page(6) 24  = 664
template_docs_to_append grows by 8000 - 1020                   = +6980
fixed-width columns (ints, dates, booleans)                    ~ 200
total                                                          ~ 16,000  < 65,535
```

**Migration safety:**
- Generated SQL: `ALTER TABLE documents CHANGE template_docs_to_append template_docs_to_append varchar(2000) COLLATE <current> DEFAULT NULL` — `build_change_column_definition` (activerecord 8.1.4.1) copies `default`, `null`, `comment`, and `collation` for string types.
- In place only if charset/collation match what's restated — confirm with a read-only `SHOW FULL COLUMNS FROM documents LIKE 'template_docs_to_append'` on dev, and ask the user to run the same on prod.
- No backfill. Explicit `up`/`down` (`change_column` isn't reversible). `down` fails if any value is > 255.
- Test schema is loaded from `db/schema_test.rb` (sqlite) — update it by hand to match `schema.rb`; don't let Cucumber build the DB.

**Reviewer checks**
- [ ] Column limit (2000) = validation limit = `maxlength`
- [ ] Migration has `up` and `down`, no `change`
- [ ] `schema.rb` and `schema_test.rb` both show `limit: 2000`
- [ ] Prod column collation confirmed equal to dev before deploy

---

## Method Contracts

**`Document`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `TEMPLATE_DOCS_TO_APPEND_MAX` | — | `2000` | — | — | Yes |
| `valid?` / `save` (new rule) | — | `false` when > 2000 | — | `errors[:template_docs_to_append]` "is too long (maximum is 2000 characters)" | Yes |

- `validates :template_docs_to_append, length: { maximum: TEMPLATE_DOCS_TO_APPEND_MAX }` — `nil` passes by default; blank passes.
- `client_side_validations` (form has `validate: true`) also emits the length rule to the browser — no extra code.

**Reviewer checks**
- [ ] No `allow_blank`/`if:` needed — nil passes length validation
- [ ] The error message is Rails' default (spec text matches it)

---

## Controllers, Params and Responses

N/A — no new action or param. `DocumentsController#create/#update` already permit `:template_docs_to_append` and re-render the form with errors on failure.

**Reviewer checks**
- [ ] `document_params` unchanged

---

## Queries and Indexes

N/A — no new reads. Generators' `where(name: doc_names)` unchanged.

**Reviewer checks**
- [ ] No query added

---

## Transactions, Locking and Concurrency

N/A — single-row update as today. The DDL lock is covered in [Schema Detail](#schema-detail).

**Reviewer checks**
- [ ] None beyond Schema Detail

---

## Background Jobs

N/A — no jobs.

**Reviewer checks**
- [ ] None

---

## External Integrations

N/A — none.

**Reviewer checks**
- [ ] None

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| Validation failure (> 2000) | `Document#valid?` | Existing form re-render | "Template docs to append is too long (maximum is 2000 characters)" | Not logged |
| `ActiveRecord::ValueTooLong` | MySQL | Prevented by the validation | — | Would reach error mail if it ever happened |

**Reviewer checks**
- [ ] No new `rescue`

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | Unchanged `authorize` in create/update |
| Tenant isolation | Unchanged |
| Secrets | None |
| Input / output sanitisation | ERB escapes on show page; names bound in `where(name:)` |
| Mass assignment | No new permitted param |

**Reviewer checks**
- [ ] No new route, action or param

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None |
| Feature flag | None |
| Cron / schedules | None |
| Deploy order | Migration then code (validation is harmless on either width) |
| Rollback | Code rollback is safe; schema rollback only while no value > 255 |

**Reviewer checks**
- [ ] Old code works on the widened column (it does: no length assumption)

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/documents/template_docs_to_append.feature` | none | `:document` (template: true) via existing steps | `Given the template's Docs to append list is {int} characters long`, `When I save the template with a Docs to append list of {int} characters`, `Then the Docs to append input should allow at most {int} characters`, `Then the template should not be saved with {string}` |

- Build lists from repeated names (`"Document Name NN, "...`) trimmed to the exact length.
- Reuse `I edit the document` and `I open the show page of the document` from `document_screens_steps.rb`.
- Run only the new feature (single worker, `TEST_ENV_NUMBER=$RANDOM`).

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `Document` (changed) | Model validation | `core/documents` | constant + validation | `validates :tag_list, length: { maximum: 120 }` |

## Security Detail

N/A — no new controller action, job, AI call, upload or token. Design items 13–24 don't apply (see [design Security](design.md#security)).

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 16 Enforce at the endpoint | Model validation, not only `maxlength` | `document.rb` | X1 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | N/A | No relation code |
| Dedup in SQL, batch bulk ops | N/A | No bulk work |
| Select only needed columns on `account_entries` | N/A | — |
| Screen dates via `l(...)` | N/A | No dates |
| Date inputs | N/A | — |
| Entity-scoped queries; Pundit | Applies | Unchanged controller |
| MCP ontology | N/A | No MCP surface |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | One new feature |
| RuboCop clean incl. `IRM/RelationBlankPresent` | Applies | Run on changed Ruby files |
| No query in row loops; Prosopite | N/A | No new page/job |
| Screens copy reference screens | Applies | Attribute only on existing FormCard form |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
