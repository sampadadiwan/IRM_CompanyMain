# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: when the phase adds or changes screens, screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check**: run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.

## 1. Schema, model and access rules

- [x] 1.1 Write the migration in the order in [lld Schema Detail](lld.md#schema-detail): drop the `[user_id, url]` index,
      `url` → text, add `entity_id` / `level` / `report_id` / `target_digest`, backfill, not-null + indexes, then
      `remove_column` the six unused columns each with `if_exists: true`; run it, then `bin/sync_schema_test.rb` and
      `RAILS_ENV=test bin/rails db:test:load_schema`; verify `db/schema.rb` and `db/schema_test.rb` show the new
      `favorites` shape and none of the six columns
- [x] 1.2 `Favorite`: `belongs_to :entity`, `belongs_to :report, optional: true`, enumerize `level`, validations,
      `digest_for`, `destination`, `attr_readonly :entity_id`, `touch_owner` ([lld Method Contracts](lld.md#method-contracts)),
      with ID comments; `Report has_many :favorites, dependent: :destroy` + `same_view?`; `Entity has_many :favorites, dependent: :destroy`;
      verify in `bin/rails runner` that a 1,500-char url saves and `same_view?` ignores `page`
- [x] 1.3 `FavoritePolicy`: scope, `open?`, `create?`, `update?`, `destroy?`, `pin?`, `permitted_attributes`
      ([design ⑤](design.md#-access-rules)); verify `features/security/allowlists/always_true_policy_predicates.yml`
      still matches (`index?` only)
- [x] 1.4 Write `features/security/favorites_access.feature` (header links design.md#worked-examples) with X2, X3, X4,
      X5, X6, each with its `# <ID> —` comment, steps in `features/step_definitions/favorites_steps.rb` (check the
      file name is new); controller actions they need are built in phase 2, so in this phase drive X5 through the
      model and X2/X3/X4/X6 through the policy steps
- [x] 1.5 UI review: no screens changed in this phase
- [x] 1.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/security/favorites_access.feature`
      (truncate `log/prosopite.log` first; never commit it)
- [x] 1.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/security/favorites_access.feature features/misc/favorite.feature`
      green before starting phase 2

## 2. Actions, heart, menu and list

- [x] 2.1 `FavoritesController`: load via `policy_scope`; `create` (user/entity/level server-side, report via
      `policy_scope(Report)` + `same_view?`, `RecordNotUnique` → "Already in favorites."), `edit`, `update`
      ("Favorite updated."), `destroy` (turbo_stream), `open` (relative-only redirect, "This report is no longer
      available."); route `get :open, on: :member`; verify with `bin/rails routes -g favorites`
- [x] 2.2 `favorites/_button` + `FavoritesHelper#favorite_report`, `#favorite_target_report`, `#favorite_state`;
      render from `layouts/_filter`'s header beside the collapse button and from `layouts/_breadcrumbs` when the
      Filter didn't (keeping `#add-to-favorites-button`); `create`/`destroy` turbo_streams replace `#favorite_button`; verify on a
      report page and a fund page in the browser
- [x] 2.3 `_favs` menu via `policy_scope`, grouped "Pinned for everyone" / "Mine", links to `open_favorite_path`;
      `favorites/index` adds "Shown to" and Edit (per-row policy), keeps the datatable; `favorites/edit` FormCard
      with title and the pin toggle (only when `pin?`); verify as Meera and Sam
- [x] 2.4 Write `features/misc/favorites.feature` with H1–H5, E1–E12, and add X1 to `features/security/favorites_access.feature`;
      switch X2/X3/X4/X6 to drive the real requests now the actions exist
- [x] 2.5 UI review: screenshot the Filter bar (♡, ♥, pinned ♥), the menu, View All and Edit favorite beside the
      Save Report button, the current menu and a FormCard form; fix differences
- [x] 2.6 N+1 check: run both new features with `PROSOPITE=1`; View All stays within the query budget with 50 favorites
- [x] 2.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/favorites.feature features/security/favorites_access.feature features/misc/favorite.feature`
      green

## 3. Whole-change checks

- [x] 3.1 Coverage: every H/E/X ID in design.md (H1–H5, E1–E12, X1–X6) has exactly one `# <ID> —` scenario in
      features/, and every such comment has an ID row
- [x] 3.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test
      is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` (the `open` redirect guarded or ignored
      with reason) and bundler-audit clean
- [x] 3.3 `bundle exec rubocop` on every modified Ruby file, clean
- [x] 3.4 Post-deploy steps: write `post_deploy_steps/entity-level-favorites.md` saying `None — the migration backfills
      entity_id and target_digest`; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green
- [x] 3.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off
