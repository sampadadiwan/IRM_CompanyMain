# Favorites: report pages, editing, and favorites for everyone — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/) · [Tasks](tasks.md)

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

- Migration order on MySQL: drop the unique `[user_id, url]` index **before** `url` becomes text. See
  [Schema Detail](#schema-detail).
- `target_digest` rule shared by the model and the heart helper. If they drift, the heart shows the wrong state.
  See [Method Contracts](#method-contracts).
- `set_favorite` moves to `policy_scope` (today it's a bare `Favorite.find`). See [Security Detail](#security-detail).
- `level` is permitted only when `pin?`. See [Controllers](#controllers-params-and-responses).

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ④ | `db/migrate/<ts>_add_entity_level_to_favorites.rb` | New | schema + backfill |
| ④ | `db/schema.rb`, `db/schema_test.rb` | Modified | via `bin/sync_schema_test.rb` |
| ④ | `app/packs/core/base/models/favorite.rb` | Modified | associations, enumerize, validations, digest, touch |
| ③ | `app/packs/core/base/models/report.rb` | Modified | `has_many :favorites, dependent: :destroy`, `same_view?` |
| ④ | `app/packs/core/entities/models/entity.rb` | Modified | `has_many :favorites, dependent: :destroy` |
| ⑤ | `app/packs/core/base/policies/favorite_policy.rb` | Modified | scope, predicates, `permitted_attributes` |
| ②⑦ | `app/packs/core/base/controllers/favorites_controller.rb` | Modified | edit, update, open; policy_scope load |
| ②⑦ | `config/routes/core.rb` | Modified | `get :open, on: :member` |
| ① | `app/packs/core/base/views/favorites/_button.html.erb` | New | heart partial |
| ① | `app/packs/core/base/views/favorites/create.turbo_stream.erb`, `destroy.turbo_stream.erb` | Modified / New | replace `#favorite_button` + flash |
| ① | `app/packs/core/base/helpers/favorites_helper.rb` | Modified | `favorite_target`, `favorite_report` |
| ① | `app/packs/core/base/views/layouts/_breadcrumbs.html.erb` | Modified | render partial unless the Filter did |
| ① | `app/packs/core/base/views/layouts/_filter.html.erb` | Modified | render partial in the header; set `@favorite_heart_in_filter` |
| ⑥ | `app/packs/core/base/views/layouts/modernize/_favs.html.erb` | Modified | scope, grouping, open links |
| ⑥ | `app/packs/core/base/views/favorites/index.html.erb` | Modified | Shown to, Edit, open links |
| ⑥ | `app/packs/core/base/views/favorites/edit.html.erb`, `_form.html.erb` | New | FormCard |
| tests | `features/misc/favorites.feature` | New | H1–H5, E1–E12 |
| tests | `features/security/favorites_access.feature` | New | X1–X6 |
| tests | `features/step_definitions/favorites_steps.rb` | New | steps (name checked new) |
| deploy | `post_deploy_steps/entity-level-favorites.md` | New | `None — …` |

**Reviewer checks**
- [ ] Every class in the class diagram has a file here
- [ ] `features/misc/favorite.feature` untouched and green

---

## Schema Detail

**`favorites`** (existing): firm, level, report, long links; unused columns removed.

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no (after backfill) | — | FK entities; `[entity_id, level]` | tenant scope |
| `level` | Added | string | 10 | no | "user" | in `[entity_id, level]` | Enumerize `user` / `entity`; 10 fits both |
| `report_id` | Added | bigint | — | yes | — | FK reports; `[report_id]` | follow + cascade |
| `url` | Changed from string(255) | text | — | no | — | none | links > 255 chars |
| `target_digest` | Added | string | 64 | no (after backfill) | — | unique `[user_id, entity_id, level, target_digest]` | SHA-256 hex |
| `favoritable_type/id`, `favoritor_type/id`, `scope`, `blocked` | Removed | — | — | — | — | — | unused |

**Migration safety:** one migration, steps in this order:
1. `remove_index :favorites, [:user_id, :url], if_exists: true`.
2. `change_column :favorites, :url, :text, null: false`.
3. `add_reference :favorites, :entity, foreign_key: true` (nullable), `add_column :level`, `add_reference :report,
   foreign_key: true`, `add_column :target_digest, :string, limit: 64`.
4. Backfill `entity_id`: `UPDATE favorites SET entity_id = (SELECT entity_id FROM users WHERE users.id = favorites.user_id)`
   (works on MySQL and SQLite).
5. Backfill `target_digest`: `find_each` over a migration-local model, `update_column(:target_digest,
   Digest::SHA256.hexdigest(url))`. The table is small, so this runs in seconds.
6. `change_column_null` on `entity_id` and `target_digest`; add both new indexes.
7. `remove_column` × 6 with `if_exists: true`.

- The migration is irreversible for the removed columns (no data in them); `down` raises `ActiveRecord::IrreversibleMigration`.
- `schema_test.rb` via `bin/sync_schema_test.rb` + `db:test:load_schema`, never `db:migrate` auto-sync.

**Reviewer checks**
- [ ] Every FK has an index; the uniqueness rule has a unique index (personal) plus a validation (pins)
- [ ] `level` limit 10 matches the enumerize values
- [ ] Step 1 precedes step 2 (MySQL refuses a text column in a unique index)
- [ ] A favorite whose user row is gone would fail step 6. Check prod has none:
      `SELECT COUNT(*) FROM favorites f LEFT JOIN users u ON u.id = f.user_id WHERE u.id IS NULL` = 0 (the FK makes this 0)

---

## Method Contracts

**`Favorite`** (Model)

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `.digest_for(url:, report:)` | String, Report or nil | 64-char hex of `"report:#{report.id}"` or `url` | — | none | Yes |
| `#destination` | — | `report ? report.url : url` | — | none | Yes |
| `before_validation :set_target_digest` | — | — | — | sets digest | Yes |
| `after_commit :touch_owner` | — | — | — | `entity.touch` if `level.entity?` or `saved_change_to_level?` or destroyed while entity; else `user.touch` | Yes |

Validations: `title, url presence`; `url format: { with: %r{\A/(?!/)} }`; `target_digest uniqueness: { scope:
%i[user_id entity_id level] }`; `target_digest uniqueness: { scope: %i[entity_id level] }, if: -> { level.entity? }`;
`validate :report_in_firm`; `validate :no_ai_draft_pin`. `attr_readonly :entity_id`.

**`Report`**

| Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|
| `#same_view?(path)` | String | bool | — (rescues `URI::InvalidURIError` → false) | none | Yes |

```ruby
IGNORED_VIEW_PARAMS = %w[page items report_id custom_xls_report].freeze # plus q[s]
```

**`FavoritesHelper`**

| Method | Arguments | Returns |
|---|---|---|
| `#favorite_report` | — | `policy_scope(Report).find_by(id: params[:report_id])` if param present, memoised; else nil |
| `#favorite_target_report(url)` | String | `favorite_report` if `favorite_report&.same_view?(url)` |
| `#favorite_state(url)` | String | `:mine` (with record) / `:pinned` / `:none`, via one query on `policy_scope(Favorite).where(target_digest:)` |

**Reviewer checks**
- [ ] Model and helper both call `Favorite.digest_for`; no second digest implementation
- [ ] `same_view?` compares path too (a report on `/capital_commitments` never matches `/capital_remittances`)

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `create` | `favorite: [:title, :url]` + top-level `report_id` (resolved via `policy_scope(Report)`) | `create?` | turbo_stream: replace `#favorite_button`, flash "Favorited!" / redirect back | "Already in favorites." / error list |
| `edit` | — | `edit?` | HTML (FormCard) | refused |
| `update` | `permitted_attributes(@favorite)` → `[:title]` or `[:title, :level]` | `update?` | redirect `favorites_path`, "Favorite updated." | 422 form |
| `destroy` | — | `destroy?` | turbo_stream / redirect, "Removed from favorites." | refused |
| `open` | — | `open?` | redirect `destination` | redirect `favorites_path`, "This report is no longer available." |
| `index` | — | `index?` + `policy_scope` | HTML | — |

**Reviewer checks**
- [ ] `create` sets `user`, `entity`, `level: "user"` server-side; none are params
- [ ] `report_id` that resolves to nil (other firm, other role) silently makes a saved link
- [ ] Breadcrumbs set on index and edit

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| `Scope#resolve` | `where(entity_id:, level: "user", user_id:).or(where(entity_id:, level: "entity"))` (second arm only for employees) | `[entity_id, level]` | ≤ 200 | — |
| heart state | `policy_scope(Favorite).where(target_digest:).order(level: :desc).first` | `[entity_id, level]` + filter | ≤ 2 | — |
| menu | scope `.order(level: :asc, id: :desc).limit(10)` | `[entity_id, level]` | 10 | — |
| index | scope `.includes(:user)` | same | ≤ 200 | `includes(:user)` |
| report delete | `favorites.where(report_id:)` destroy | `[report_id]` | few | `dependent: :destroy` |

**Reviewer checks**
- [ ] Policy predicates used per row in index read loaded columns and a memoised `company_admin?`
- [ ] Prosopite clean

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| create (double click) | single insert | — | duplicate personal favorite | unique `[user_id, entity_id, level, target_digest]` → `RecordNotUnique` mapped to "Already in favorites." |
| two admins pin same target | single update | — | duplicate pin | validation only (accepted, D4) |

**Reviewer checks**
- [ ] `ActiveRecord::RecordNotUnique` on create is rescued and mapped to "Already in favorites."
- [ ] `touch` runs after commit

---

## Background Jobs

N/A — no jobs.

---

## External Integrations

N/A.

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ActiveRecord::RecordNotUnique` | create | `create` rescue | "Already in favorites." | no |
| `Pundit::NotAuthorizedError` | any | app default | access refused | default |
| `ActiveRecord::RecordNotFound` | `policy_scope.find` | app default | 404 | default |
| `URI::InvalidURIError` | `same_view?` | rescued → false | saved link | no |

**Reviewer checks**
- [ ] No bare `rescue => e`

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `FavoritePolicy` per action; load via `policy_scope` |
| Tenant isolation | `entity_id` from `current_user`, `attr_readonly`; report same-firm validation |
| Secrets | N/A |
| Input / output sanitisation | relative-path format on url; titles escaped by ERB |
| Mass assignment | `permitted_attributes` |

**Reviewer checks**
- [ ] A user from another entity cannot reach any favorite through any route

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | none |
| Feature flag | none |
| Cron / schedules | none |
| Deploy order | migration → code (old code reading `url` text still works; old code writing would miss `entity_id`, so deploy together) |
| Rollback | code rollback needs the migration rolled back too; removed columns had no data |

**Reviewer checks**
- [ ] Safe to deploy with the feature unused

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `features/misc/favorites.feature` | — | `:report`, `:favorite` (add to `spec/factories` if missing) | `Given a report {string} on commitments where …`, `When I click the favorites heart`, `Then my favorites menu lists {string} under {string}` |
| `features/security/favorites_access.feature` | — | same | `When {string} sends a delete request for the favorite {string}` (style of `tenant_isolation_batch1.feature`) |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `Favorite` | model | core/base | `digest_for`, `destination` | — |
| `FavoritePolicy` | policy | core/base | scope + predicates + `permitted_attributes` | `InvestorKycPolicy#permitted_attributes` |
| `FavoritesController` | controller | core/base | REST + `open` | `ReportsController` |
| `favorites/_button` | partial | core/base | locals: title, url | breadcrumb heart |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| `create` | `create?` | new record | title, url (+ report_id via scope) | entity from user; report via `policy_scope(Report)` | X5 |
| `edit` / `update` | `edit?` / `update?` | `policy_scope(Favorite).find` | `permitted_attributes` | scope | X2, X3, X6 |
| `destroy` | `destroy?` | same | — | scope | X2 |
| `open` | `open?` + `ReportPolicy#show?` | same | — | scope | X1, X4, X6 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 15 Hosts and URLs | `%r{\A/(?!/)}` on save and on open | `favorite.rb`, `favorites_controller.rb` | X5 |
| 16 Enforce at the endpoint | `update?`/`destroy?` behind hidden buttons | `favorite_policy.rb` | X2 |
| 19 Verification flags | `:level` in `permitted_attributes` only when `pin?` | `favorite_policy.rb` | X3 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?` / `.first` in helper |
| Dedup in SQL, batch bulk operations | Applies | migration backfill `find_each` |
| Select only needed columns on `account_entries` | N/A | — |
| Screen dates via `l(...)` | Applies | index "Created" keeps `l(favorite.created_at)` |
| Date inputs | N/A | — |
| Every query entity-scoped; Pundit on every action | Applies | scope + authorize |
| MCP tool surfaces via ontology YAML | N/A | — |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM` | Applies | two features |
| Rubocop clean | Applies | modified files |
| No query inside a row loop; Prosopite clean | Applies | `includes(:user)`, memoised role |
| Screens copy the reference screen | Applies | FormCard; Save Report button style |

---

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
