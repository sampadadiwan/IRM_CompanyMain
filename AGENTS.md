# IRM Agent Guidelines

This document provides essential information for AI agents working on the IRM (Investor Relationship Management) codebase.

## 1. Commands

### Build & Setup
- **Install Dependencies:** `bundle install && npm install`
- **Database Setup:** `bin/rails db:create db:migrate`
- **Development Server:** `bin/dev` (or `rails s -p 3001`)

### Linting & Formatting
- **RuboCop (Ruby):** `bundle exec rubocop`
- **Auto-correct:** `bundle exec rubocop -a`
- **Brakeman (Security):** `bundle exec brakeman`

### Testing

**Cucumber is the only test framework for this codebase.** Do not add RSpec specs; write
`.feature` files under `features/` instead.

- **Run all features:** `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber`
- **Run a single feature:** `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startups/deals/deal_investor.feature`
- **Run a single scenario:** `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/startups/deals/deal_investor.feature:10`
- **Run Playwright tests:** `npx playwright test`

Two prerequisites, both of which fail confusingly when missed:
- **Always prefix with a random `TEST_ENV_NUMBER`.** Unset, every run shares one SQLite
  database, so concurrent runs corrupt each other.
- **Redis must be up on 6379.** Fund-creating scenarios fail with a Redis connection error
  otherwise.

---

## 2. Code Style Guidelines

### Architecture: Modular Rails (Packs) & Business Logic
This project uses `packs-rails` for modularization and several design patterns for business logic. It follows a Domain-Driven Design (DDD) approach.
- **Packs:** Source code is located in `app/packs/[domain]/[sub_domain]/`.
  - **Controllers:** `app/packs/[domain]/[sub_domain]/controllers/`
  - **Models:** `app/packs/[domain]/[sub_domain]/models/`
  - **Views:** `app/packs/[domain]/[sub_domain]/views/`
  - **Policies:** `app/packs/[domain]/[sub_domain]/policies/` (using Pundit gem)
  - **Services:** `app/packs/[domain]/[sub_domain]/services/` (often using Trailblazer or simple service objects)
- **Core Infrastructure:** Essential models and logic reside in `app/packs/core`.
- **View Components:** UI components are located in `app/packs/core/components/` or within specific packs using the `view_component` gem.
- **Dataframes:** `Polars` is used for high-performance data manipulation, often within `ApplicationDataframe` subclasses.

### Ruby & Rails Best Practices
- **Respect the Layout:** Never place domain-specific controllers/models in standard `app/controllers/` or `app/models/` if a domain pack exists.
- **Authorization:** Use Pundit policies. Every controller action should call `authorize`. Ensure multi-tenancy by filtering scopes with `entity_id`.
- **Strong Parameters:** Always whitelist attributes using `params.require(:model).permit(...)`.
- **Search & Pagination:** Use **Ransack** for searching/sorting and **Pagy** for pagination.
- **Models:**
  - Use `has_rich_text` for Trix-enabled fields.
  - Implement `ransackable_attributes` and `ransackable_associations`.
  - Use `delegate` for cleaner access to associated attributes.
- **Service Objects:** Move complex business logic out of models/controllers into services.

### Frontend & Assets (Stimulus & Hotwire)
- **Stimulus JS:** Controllers are located in `app/javascript/controllers/`. Use for DOM manipulation and event handling.
- **Hotwire/Turbo:** Leverages Turbo Streams and Frames for reactivity. Use `@rails/request.js` for AJAX that returns Turbo Streams.
- **jQuery:** The project uses jQuery; it may be used within Stimulus controllers for specific interactions.
- **Assets:** Uses `importmap-rails` for most JS and `esbuild` for complex bundling. CSS uses Tailwind and custom SCSS.

### Database & Persistence
- **ActiveRecord:** Primary ORM. Use **Enumerize** for enums, **Audited** for tracking, and **Paranoia** for soft deletes.
- **Chewy:** Elasticsearch integration. Update indexes with `update_index('<index>') { self if index_record? }`.
- **ActiveStorage:** Used for file handling alongside **Shrine**.

### Testing & Quality
- **Cucumber:** The only test framework. Scenarios in `.feature` files under `features/`, steps in
  `step_definitions/`. Models, services and requests are all covered here — there is no unit-test tier.
  - Reuse existing steps; use `FactoryBot` for setup; use `Capybara` for automation.
  - Factories live in `spec/factories/` (the only surviving part of the old RSpec setup).
  - Refer to `features/features.md` for more info.
- **Playwright:** Used for end-to-end browser testing.
- **Linting:** RuboCop for Ruby, Brakeman for security.

### Commonly Used Gems
- **Draper:** Decorators/presenters.
- **Noticed:** Notifications.
- **Money-rails:** Currency handling in cents.
- **Sidekiq:** Background processing (jobs in `<pack>/jobs/`).

---

## 3. Cursor & Copilot Rules
(No specific `.cursorrules` or `.github/copilot-instructions.md` found in root. Follow the guidelines above.)

---

## 4. Workflows for Agents

### 1. Research & Exploration
- Use `grep` or `glob` to find the relevant pack and files.
- This codebase is large and modular; always check `app/packs/` first.
- Search for existing `Trailblazer::Operation` if you're adding business logic.

### 2. Implementation Patterns
- **Adding a new feature:** Create a new pack if it's a large, isolated feature, or add to an existing one.
- **Modifying models:** Check for existing Concerns in `models/concerns`.
- **UI Changes:** Check `app/components` for existing ViewComponents before creating new ones.
- **Background Tasks:** Use Sidekiq workers (located in `jobs/` directories within packs).

### 3. Verification
- **Test First:** Find or create a `.feature` scenario for your changes.
- **Run Tests:** `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber <feature>` is your friend.
- **Linting:** Always run `bundle exec rubocop <modified_files>` to ensure style consistency.
- **Security:** Run `bundle exec brakeman` if you make changes to controllers or data handling.

### 4. Search Indexing
- If you modify a model that is indexed (check for `update_index`), ensure you trigger an index update or verify it happens automatically.
- Use `Chewy.strategy(:atomic) { ... }` for bulk updates if necessary.


---

## 5. The Rust app (irm-rs)

`../irm-rs` (repo `ausangshukla/IRM-rs`, branch `master`) sits in front of Rails, draws the **list pages** and passes
everything else to Rails. **Staging runs with it, production runs without it, so every change must work both ways.**
Full note, including first-time setup: `docs/engineering/working_with_rust.md`.

### Pull and build
- Before work on a list page, a policy, the layout, or a column a list reads, update both repos. If `../irm-rs` has
  uncommitted work, do not stash or discard it: ask.
  ```bash
  git -C ../irm-rs status --short && git -C ../irm-rs pull --ff-only
  (cd ../irm-rs && cargo build)      # cargo not found? source ~/.cargo/env
  ```
- `../irm-rs` missing: follow section 2 of the note (clone, `mkdir -p tmp`, links to the Rails settings). Never commit or print those linked files.
- Read `../irm-rs/CLAUDE.md` before editing there.

### Test without and with Rust
```bash
TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/rust_lists/funds.feature              # without: as production
RUST=true TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/rust_lists/funds.feature    # with: as staging
```
- Run both when you touch a list page, a policy or scope behind one, the layout, or a column a list reads. Otherwise the run without Rust is enough.
- `RUST=true` builds and starts irm-rs itself. Do not start it by hand, and do not edit either repo during a run.
- A green `RUST=true` run proves nothing if Rails drew the page. Check that the "Answered by" table at the end says `rust` for
  your list. The reason for a hand-over is after `why:` in `../irm-rs/tmp/cucumber-rust-<n>.log`. Report which app answered.

### Rules
- **Rails is the master copy.** Change Rails first, then make irm-rs match. Never add a feature or rule in Rust only, and never
  remove a Rails list because Rust draws it: production needs it.
- **Same access in both.** A policy or scope change must be copied to irm-rs exactly, no looser and no tighter.
- irm-rs only reads the database. Saving stays in Rails.
- If you leave the Rust half undone, say so plainly in your summary.

### Deploy (only when the user asks)
- **Staging, always with Rust:**
  `git -C ../irm-rs fetch origin && DEPLOY_RUST=true RUST_REF=origin/master bundle exec cap staging_in deploy`.
  Then search the output for `RUST FAILED`: the deploy does not fail when only Rust does.
- **Production, never with Rust:** no `DEPLOY_RUST`, and never `export` it. Do not weaken the staging-only check in `lib/capistrano/tasks/rust.rake`.
