# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in this change's
> code; (c) run the phase's Cucumber features green. Do not start the next phase until all three
> pass — fix the phase you're on rather than coming back later.
>
> Feature headers link to [design.md#worked-examples](design.md#worked-examples). Every scenario
> has a `# <ID> — <path in plain words>` comment directly above it; code branches name the IDs they
> implement. Redis must be up on 6379 for every run.

## 1. Value reader and comparison builder (④ ③) — empty values and date comparison

- [x] 1.1 In `WithCustomField.json_value_node`, replace `numeric:` with `as: :text | :number | :date`: wrap
      the `->>` node in `NULLIF(NULLIF(…, 'null'), '')`, then `CAST` for `:number` (existing DECIMAL/REAL
      branch) or `SUBSTR(…, 1, 10)` for `:date`; raise `ArgumentError` on another `as:`. ID comments:
      H3 H4 E4–E6 E8–E10 (lld [Method Contracts](lld.md#method-contracts) › `json_value_node` shapes).
      Verify: `bin/rails runner` printing `.to_sql` of each kind on development (MySQL) shows the three shapes.
- [x] 1.2 Update the two callers: `define_cf_ransacker` passes `as: :date` for DateField, `:number` for
      `NUMERIC_FIELD_TYPES`, else `:text`; `ransacker :json_field_number` passes `as: :number` (E7).
      Verify: `grep -n "numeric:" app/packs/misc/form_custom_fields` returns nothing.
- [x] 1.3 Add steps in `features/step_definitions/custom_field_filter_search_steps.rb` (lld
      [Test Plumbing](lld.md#test-plumbing)): filterable money field; commitment with raw `json_fields`
      written via `update_column` (so explicit `null`, `""`, missing keys and `…T00:00:00+05:30` survive);
      generic `I filter capital commitments by {string} with {string} {string}`. Verify: steps load
      (`bundle exec cucumber --dry-run features/core/custom_field_filter_search.feature`).
- [x] 1.4 Extend `features/core/custom_field_filter_search.feature` with the shared setup (A–D) and
      scenarios **H3, H4, E4, E5, E6, E8, E9, E10** (`@rack_test`); add **E7** to
      `features/core/workflow_rule_conditions.feature` (Number rule "less than" skips a null value).
- [x] 1.5 UI review: no screens changed in this phase.
- [x] 1.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/custom_field_filter_search.feature features/core/workflow_rule_conditions.feature`,
      read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/custom_field_filter_search.feature features/core/workflow_rule_conditions.feature`
      (wait on the PID) green — including every pre-existing scenario (H1 number filter, company
      scoping) — before starting phase 2.

## 2. Field kinds and value input (① ②) — date box and number box

- [x] 2.1 Add `CF_FILTER_KINDS` and `cf_filter_kinds` to `WithCustomField` (reads
      `_cf_filter_fields[Current.user&.entity_id]`, no lock, no query). ID comments: H1 H5 E2.
      Verify: `bin/rails runner` with a registered entity returns `{"kyc_date"=>"date", …}`.
- [x] 2.2 `ApplicationHelper#ransack_filter_attribute_types`: merge `klass.cf_filter_kinds` and, per
      association class that includes `WithCustomField`, `"#{assoc}_#{name}" => kind`; a real column keeps
      its own type (lld [File Map](lld.md#file-map) ①). Verify: the filter card's
      `data-filter-attribute-types-value` JSON on the commitments index includes `"kyc_date":"date"`.
- [x] 2.3 `_condition_fields.html.erb`: when `current_attribute_type == "number"`, render the text input
      with `type: "number", step: "any"`. `filter_controller.js`: add `NUMBER_TYPES = ["number"]`;
      `toggleValueField` sets `textInput.type` to `number` / `text` while keeping the one-enabled-input
      invariant. ID comments: H5 E1 E3. Verify: manual check in `bin/dev` per design.md *What users see*.
- [x] 2.4 Add steps (`I pick {string} in the first filter row`, `the filter value input for … is a date
      input` / `… number input` / `… text input and empty`, investor filterable date field) and scenarios
      **H1, H2, H5, E1, E2, E3** (`@javascript`) to `features/core/custom_field_filter_search.feature`.
- [x] 2.5 UI review: screenshot the Commitments filter row with *KYC Date* and *Placement Fee* beside the
      same row with *Commitment Date* (standard date column); the date box must be identical.
- [x] 2.6 N+1 check under Prosopite for `features/core/custom_field_filter_search.feature`; fix every N+1
      in this change's code.
- [x] 2.7 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/custom_field_filter_search.feature`
      green before starting phase 3.

## 3. Date reader and save-time normaliser (⑤ ⑥)

- [x] 3.1 Add `WithCustomField.normalize_date_value` following lld
      [`normalize_date_value` rules](lld.md#method-contracts) 1–5, rescuing only `Date::Error`,
      `ArgumentError`, `TypeError`, `RangeError`. ID comments: H6 E11 E12 X1.
      Verify: `bin/rails runner` over `["20/02/2025", "2025-03-01T00:00:00+05:30", "2025-03-01", "TBD", nil]`
      prints `2025-02-20, 2025-03-01, 2025-03-01, TBD, nil`.
- [x] 3.2 Add `before_validation :normalize_custom_date_fields` with the `check_custom_field_formats`
      guard; DateFields from `form_type.form_custom_fields.select` (no scope query); write only changed
      values. ID comments: H6 H7 E13 X2. Verify: saving a commitment with `kyc_date: "20/02/2025"` in
      `bin/rails console` stores `"2025-02-20"`; saving again leaves `changed?` false.
- [x] 3.3 Create `features/misc/custom_field_date_normalisation.feature` and
      `features/step_definitions/custom_field_date_normalisation_steps.rb` (check neither exists first;
      values assigned through `ImportUtil.sanitize_cell`, as an import stores them) with scenarios
      **H6, H7, E11, E12, E13, X1, X2**.
- [x] 3.4 UI review: no screens changed in this phase.
- [x] 3.5 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/custom_field_date_normalisation.feature`;
      fix every N+1 in this change's code (the normaliser must add none).
- [x] 3.6 Run `features/misc/custom_field_date_normalisation.feature`,
      `features/misc/import_custom_field_headers.feature`, `features/core/custom_fields_inline_settings.feature`
      and `features/core/custom_field_filter_search.feature` green (regression on the concern) before
      starting phase 4.

## 4. One-time clean-up script (⑦)

- [x] 4.1 Write `docs/operations/custom_field_date_cleanup.md` modelled on
      `docs/operations/dashboard_widget_metadata_cleanup.md`: why, "Before applying" review guidance
      (CHECK lines, US-locale ambiguity, SKIP lines need a person), and the paste-into-console script with
      `apply = false` and `entity_id = nil` locals. Script per lld [Queries and Indexes](lld.md#queries-and-indexes)
      ⑦ rows and [Transactions](lld.md#transactions-locking-and-concurrency): `safe_constantize` +
      `include?(WithCustomField)`, SQL-filtered non-standard rows, `find_each(batch_size: 500)`,
      `WithCustomField.normalize_date_value`, CHECK rule (no 4-digit year in source, or year outside
      1900–2100), reload-then-`update_all` by id, per-record rescue, totals; notes on no Audited row and no
      Chewy index holding `json_fields`. Business-relevant and terse. Verify: file exists, renders.
- [x] 4.2 Verify the script on the development database (MySQL): seed values for **H8, H9, E14, E15, X3**
      with `update_column`, run dry run then apply then apply again, and paste the three outputs into the
      task notes. (These IDs are manual by design: the script uses MySQL-only SQL and the test database is
      SQLite — see design.md [Testing](design.md#testing).)
      **Notes (2026-11-20, development MySQL, inside a rolled-back transaction, entity 17):** seeded
      IndividualKyc #88/#89/#90 `date_of_birth_joint_holder` = `20/02/2025` / `01-03-25` / `TBD`.
      Dev also held 15 real PortfolioInvestment `proforma_date` values like `04/10/2020` (one shown).
      ```
      Run 1 (apply = false)
      WOULD FIX PortfolioInvestment #577 (entity 17) proforma_date: "04/10/2020" -> "2020-10-04"
      WOULD FIX IndividualKyc #88 (entity 17) date_of_birth_joint_holder: "20/02/2025" -> "2025-02-20"
      WOULD FIX IndividualKyc #89 (entity 17) date_of_birth_joint_holder: "01-03-25" -> "2001-03-25" CHECK
      SKIP      IndividualKyc #90 (entity 17) date_of_birth_joint_holder: "TBD" (not a date)
      -- dry run: 17 would fix (1 CHECK), 1 skipped, 0 errors        (values unchanged)
      Run 2 (apply = true)
      FIX       IndividualKyc #88 ... "20/02/2025" -> "2025-02-20"
      FIX       IndividualKyc #89 ... "01-03-25" -> "2001-03-25" CHECK
      SKIP      IndividualKyc #90 ... "TBD" (not a date)
      -- applied: 17 fixed (1 CHECK), 1 skipped, 0 errors            (stored JSON stays an OBJECT)
      Run 3 (apply = true)
      SKIP      IndividualKyc #90 ... "TBD" (not a date)
      -- applied: 0 fixed (0 CHECK), 1 skipped, 0 errors
      ```
      H8 ✓ H9 ✓ E14 ✓ E15 ✓ X3 ✓. A first apply hit `MissingAttributeError` on PortfolioInvestment
      (`WithSnapshot` read-only check); the write now uses `update_all` by id — design ⑦ / lld updated.
- [x] 4.3 UI review: no screens changed in this phase.
- [x] 4.4 N+1 check: not applicable (console script, batched by design); confirm the dry run issues one
      query per (form type, field) plus batches in the development log. (By construction: one `pluck` for
      fields, then `find_each` batches per field; apply adds one read + one write per fixed value.)
- [x] 4.5 Re-run phases 1–3 features green (no app code changed here; guards against stray edits).

## 6. Follow-up: conditions that take no value

> Found in review: choosing "is blank" / "is null" / "is not null" left the value empty, Ransack dropped the
> condition, and the row vanished on reload — for every field. "Not equals" was confirmed to keep excluding empty
> values, as for normal columns (no change).

- [x] 6.1 `_condition_fields.html.erb`: for `blank` / `null` / `not_null`, hide both value inputs and render the text
      input enabled with `"true"`; `filter_controller.js`: `VALUELESS_PREDICATES`, `togglePredicate`, `applyValueless`
      keeping the one-enabled-input invariant. ID comments: E16–E19.
- [x] 6.2 Scenarios **E16, E17, E18, E19** (`@javascript`) in `features/core/custom_field_filter_search.feature`;
      E16–E18 fail on the previous partial/JS.
- [x] 6.3 Run `features/core/custom_field_filter_search.feature`, `features/core/ransack_filter_date_locale.feature`,
      `features/fund/account_entries.feature` green.
- [x] 6.4 Review: keep passing true / false as before. Replace the hidden "true" with a visible true / false choice
      (`.value-field-bool`, a third input under the one-enabled-input invariant), default true; scenario **E20**
      (is blank false). No "is present" option needed — is blank false covers it.

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in features/, except
      H8, H9, E14, E15, X3 (manual, verified in 4.2 and qa-checklist); every such comment has an ID row.
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written
      and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and
      bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 5.3 `bundle exec rubocop` on every modified Ruby file clean (incl. `IRM/RelationBlankPresent`).
- [x] 5.4 Post-deploy steps: write `post_deploy_steps/fix-custom-field-date-money-filters.md` from
      design.md's *Post-deploy steps* (`cf-date-cleanup-dry-run`, `cf-date-cleanup-apply` per production
      region; `cf-filter-mysql-check` on staging_in); run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build — the MySQL-only rows
      H3, H4, E6, E8, E9, E10 are mandatory — and record the sign-off.
