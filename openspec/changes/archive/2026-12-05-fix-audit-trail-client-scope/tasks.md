# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Running features:** use `pcuc -n 4 <feature>` (4 workers, never more), launched in the
> background and waited on by PID (`cmd & p=$!; wait $p`), never a `while pgrep` loop. Check first
> that no other pcuc run is going (they share worker DBs 1..4). Plain `bundle exec cucumber` needs a
> fresh `TEST_ENV_NUMBER=$RANDOM`. **Local Redis must be up on 6379.** Don't edit app code while a
> run is in progress.

> **Migrations locally:** `db:migrate` against the dev DB drifts `schema.rb`. After migrating,
> restore `db/schema.rb` and `db/schema_test.rb`, hand-insert the `audits.entity_id` column and
> index into both, run `db:clean_schema`, then `rm /dev/shm/test_[1-4].sqlite3*` so the pcuc
> templates rebuild. Never migrate the 33066 prod copy.

## 1. Reproduce

- [x] 1.1 Write `features/security/audit_trail_client_scope.feature` with one scenario per row of
      the report's Verification table: H1–H4, E1–E6, X1–X6. Each scenario carries an
      `# <ID> — <Happy path|Edge case|Error case>: …` comment, and every When-step drives the real
      screen in the browser (Audit Trail menu, one-record URL, Download button, Admin → Audits).
      Use `features/security/stored_and_reflected_xss.feature` (XSS-9) as the pattern for audit
      rows. Verify: `pcuc -n 4 features/security/audit_trail_client_scope.feature` runs, and the
      report's "Fails against current code" rows (H1, X1–X6, E2, E3) fail for the reason the
      report gives (wrong rows listed or missing, not a step error). Record the failure output in
      this task. E4/E6 may fail as "undefined" until phase 2 adds the backfill.

      **Result (2026-12-05, `pcuc -n 4`, before any fix): 16 scenarios, 12 failed, 4 passed (H2, H3,
      H4, E5).** Each failure is the bug, not a step error:
      - H1: `"Changed by the LP" (audits [40]) is not in the Audit Trail (listed: [38])`: only the
        colleague's change is listed; the LP's and the job's are missing.
      - E1: `"Child One Fund" … is not in the Audit Trail (listed: [])`: a Group Company admin's
        "employees" are the group's own users, so neither child firm's changes show. (Not predicted by
        the report; added to its "Fails against current code".)
      - E2: `"Golden Angels Capital" … (listed: [])`: support's change to the firm is missing.
      - E3: `expected [40] to include 39`: the import job's create row of the deleted investor is missing.
      - E4, E6: `uninitialized constant AuditEntityBackfill` (phase 2 adds it).
      - X1, X2: `"Blue Peak secret" is listed but must not be`.
      - X3: the one-record URL for Blue Peak's commitment lists Asha's change instead of "No audit
        records found.".
      - X4: `expected [38].empty?`: the emailed Excel carries Blue Peak's row.
      - X5: `expected not to find css "a[href='/admin/audited/audits/61']"`: support sees the
        unmapped client's audit.
      - X6: the unmapped client's audit page opens instead of "Access Denied".

      Setup notes: E2 is a change by CapHive support (an admin's own change is visible today) and E3's
      investor is created by an import job, so both fail today as the report intends. Each Given
      records the audit id it wrote: a fund rename also renames its folders from a callback with no
      user, and those side-effect rows must not stand in for the scenario's change.
- [x] 1.2 Grep the new steps against existing step definitions before adding them (dry-run hides
      ambiguous steps). Verify: `grep -rn "<step text>" features/step_definitions features/*/step_definitions`
      shows one match per new step. Done: no clashes ("I see {string}" doesn't exist, so H4/X6 reuse
      common.rb "I should see {string}").

## 2. Record the owner on every audit (report: Fix rows 1, 2, 7, 8; Backfill)

- [x] 2.1 Schema migration `add_entity_id_to_audits`: `entity_id` bigint, nullable, index
      `[entity_id, id]` (Fix row 1). Verify: after the local-migration steps above, `db/schema.rb`
      and `db/schema_test.rb` both show the column and index, and `git diff db/schema.rb` shows
      nothing else.
      **Done** without `db:migrate` on the shared dev DB (a side branch: your memory notes say to ask
      first): the column and index were hand-inserted into both schemas, the version bumped to
      `2026_12_05_100000`, `db:clean_schema` left `schema_test.rb` unchanged, and the
      `/dev/shm/test_[1-4]` templates were removed. The diff is only the column, the index and the version.
- [x] 2.2 Stamp new audits: a `before_create` on `Audited::Audit`, registered from
      `config/initializers/audited.rb` inside `to_prepare`. The owner is `auditable.id` for an
      `Entity`, otherwise `auditable.try(:entity_id)`. When none is found, log a warning naming the
      model, except for the known CapHive-wide `FaqEntry` (Fix row 2). Inline comments name H1/E2.
      Verify: in `bin/rails console` (development), edit a commitment and see
      `commitment.audits.last.entity_id == commitment.entity_id`; `Audit.create!(auditable: fund, …)`
      (the XSS-9 pattern) is stamped too.
      **Done** as `AuditOwnerStamp` (`app/packs/core/base/models/concerns/audit_owner_stamp.rb`), included
      from the initializer; the callback is registered once even after a dev reload. Falls back to the
      `associated_with:` record's entity. The CapHive-wide types are `FaqEntry` and `GuideSearchSynonym`
      (a schema check found no other audited table without `entity_id`). Verified through H1/E2/E3 in
      the 3.5 run, not the dev console: the dev DB has no column yet (see 2.1).
- [x] 2.3 `AuditEntityBackfill` service with the report's three passes (Fix row 7; report section
      "Backfill"):
      1. live record join per audited type, `Entity` → `auditable_id`;
      2. top-level `entity_id: N` from the row's own `audited_changes` YAML
         (`REGEXP_SUBSTR(audited_changes, '(^|\n)entity_id: [0-9]+')`);
      3. the same from a create/destroy row of the same record.

      All updates run `WHERE entity_id IS NULL`, sliced by `audits.id` ranges (never `in_batches`
      over the whole table, never `.each`), with bound/quoted table names taken from the model
      list (no strings from data). `dry_run: true` returns counts per type and pass and writes
      nothing. Inline comments name E3, E4, E6. Verify: E4 and E6 pass in the phase-2 run.
      **Done, one change from the report:** the passes are not MySQL `UPDATE … JOIN` /
      `REGEXP_SUBSTR`, which SQLite (the test DB) lacks. Each `audits.id` slice (20,000 ids) reads the
      ownerless rows' id/type/record id; pass 1 looks owners up through each type's model
      (`unscoped.where(id:).pluck(:id, :entity_id)`, so soft-deleted records count); passes 2–3 read the
      raw YAML text (`select_rows`, no deserializing) of only the rows still unresolved and match the
      top-level `^entity_id: N$` line. Writes are `UPDATE … WHERE id IN (…) AND entity_id IS NULL`,
      grouped by owner. The dry run is the same code without the writes, so its counts are exact.
- [x] 2.4 Data migration `backfill_audits_entity_id` calling `AuditEntityBackfill.run!`, with a
      `down` that sets the column back to NULL (Fix row 7). Rake `audits:backfill_entity_id`:
      dry run by default, `EXECUTE=1` runs it, prints "N left" per type (Fix row 8). Verify:
      `bundle exec rake audits:backfill_entity_id` locally prints counts and changes nothing;
      `EXECUTE=1` fills them; a second dry run prints only the expected left-overs.
      **Changed after 2.5 (user's decision): no data migration.** The backfill is a one-off rake run by hand
      after the deploy (`EXECUTE=1`, post-deploy step backfill-run); the 14-minute run would have held
      every deploy. The data migration was written, timed in 2.5, then removed.
      Rake added to the existing
      `lib/tasks/audits.rake` (prints `<Type>: N left` per type, then what each pass filled or would
      fill). E4/E6 run the rake both ways (`EXECUTE=1`, then the dry-run check) in the test DB.
- [x] 2.5 Time the backfill on a **scratch copy** of the 33066 `audits` table plus the joined
      tables (a separate scratch schema, never the shared `IRM_development` DB). Ask the user before
      creating it. Record the wall time and left-over counts here and compare them with the report
      (~14,100 left: Kpi 7,909, AccountEntry updates 5,681, Holding 500, FundFormula 2, plus
      FaqEntry). Verify: if the run takes more than a few minutes, tell the user and propose the
      two-deploy rollout from the report's Risks before going on.
      **Done on the 33066 prod copy itself** (the user's call: "Just do it on the prod 33066, dont need a
      copy … Its a backup copy anyway"). `mysql-restored` had exited at 08:22 and was started again.
      `IRM_development` was at `20261204100000`, so only these two migrations ran (`db:migrate:up VERSION=…`;
      `schema.rb`/`schema_test.rb` restored after the dump). Results (2026-12-05):
      - `AddEntityIdToAudits`: 6.7 s (ADD COLUMN 0.1 s instant, ADD INDEX 6.6 s online).
      - `BackfillAuditsEntityId`: **830 s (~14 min)**, 483 MB peak RSS, 2,336,840 rows.
      - Dry run afterwards (6 s): left exactly as the report predicted. Kpi 7,909, AccountEntry 5,681
        (494,806 filled: 10,138 live, 484,667 own data, 1 sibling), Holding 500, FundFormula 2, FaqEntry
        4,349; every other type 0 left.
      - **Over "a few minutes"**, so per this task the rollout needs your decision before release (see
        the report's Risks).
- [x] 2.6 Run `pcuc -n 4 features/security/audit_trail_client_scope.feature` and confirm E2, E3,
      E4 and E6 now pass before starting phase 3. H1 and the X rows may still fail: the scope
      changes in phase 3.
      **Gate as written can't hold:** E2, E3, E4 and E6 assert what the Audit Trail *lists*, and the
      list still used the by-actor scope until phase 3. The phase-2 run showed E4/E6 getting past
      the backfill step (no error) and failing only on the screen assertion (e.g. E6's "Untraceable
      change" listed because it is Gita's own). All four pass in 3.5.

## 3. Scope by owner (report: Fix rows 3–6, 9)

- [x] 3.1 `AuditPolicy::Scope#resolve`: company admin → `where(entity_id:)` the user's entity, or
      its child ids for a Group Company; anyone else → `where(user_id: user.id, entity_id:)` the
      same (Fix rows 3, 4). `AuditDownloadJob` needs no change (it uses the scope). Inline comments
      name X1–X4 and E1. Verify: H1–H4, E1, X1–X4 pass in 3.5.
- [x] 3.2 `Audited::AuditPolicy::Scope#resolve_admin`: super → all; support → audits whose
      `entity_id` is in the support user's enabled mappings on support-enabled entities (the same
      rule as `BaseScope#resolve_admin`); anyone else → none. Remove `Audited::AuditPolicy::Scope`
      from the unscoped list in `BaseScope#resolve_admin` and leave Report/QuickLink untouched
      (Fix row 5). Verify: X5 passes in 3.5; R7 (other admin lists) is unchanged.
- [x] 3.3 `Audited::AuditPolicy#show?`: super, or the audit's `entity_id` is in the support user's
      mapped set (Fix row 6). Verify: X6 passes in 3.5.
- [x] 3.4 Update the fixture comment in
      `features/security/step_definitions/stored_and_reflected_xss_steps.rb` ("audits by the firm's
      employees" → "audits of records the firm owns") (Fix row 9). Verify: XSS-9 passes in 4.2.
- [x] 3.5 Run `pcuc -n 4 features/security/audit_trail_client_scope.feature` and confirm all of
      H1–H4, E1–E6 and X1–X6 pass before starting phase 4.
      **Green: 16/16 (2026-12-05).** Two fixes on the way: X6 — Administrate's show looked the audit
      up through the (now scoped) list scope, so an unmapped audit was a 404 and `show?` never ran;
      `Admin::Audited::AuditsController#find_resource` now finds it unscoped and `show?` refuses with
      "Access Denied". H4 — the download holds the whole list (up to 1000 rows) while the screen shows
      20 a page; the step now reads every page before comparing.

## 3b. Real-data check on the 33066 copy (added 2026-12-05, user: "ensure nothing breaks wrt audit trails")

- [x] 3b.1 Read-only checks of the backfilled audits (report: Risks, "Checked on the 33066 copy"): coverage,
      owners pointing at missing entities (0), stamped owner vs live record (0 mismatches), pass-2 owners vs
      the YAML's fund (0 of 2,000), per-client rows lost/gained. Found: 1,884 rows of models removed from
      the code (Holding, FundingRound, OptionPool, AggregateInvestment) raise `NameError` in
      `audit.auditable` on the list and the Excel.
- [x] 3b.2 Fix row 10: `Audit#auditable` returns nil when the class is gone; scenario E7. Verify: the row
      partial renders 1,445 real rows (every type and action, busiest client's first page) and the Excel
      template one row per type (52) with no error; E7 green.

## 3c. Code review fixes (added 2026-12-05, `/code-review medium`)

- [x] 3c.1 Fix row 11: `AuditTrailFilter` shared by `AuditsController#index` and `AuditDownloadJob` (record,
      user, dates, 1000-row cap without both dates; `includes(:user)` in the job). Test H5.
- [x] 3c.2 Fix row 12: advisor users' old `User` rows skip passes 1 and 3 (`MOVING_OWNER_SCOPES`). Test E8.
      On 33066: the 8,098 advisor `User` rows were reset to NULL and re-run: 104 filled from their own create
      data, 7,994 left (post-deploy expectations updated).
- [x] 3c.3 Fix row 13: Group Company admins also see the group's own id. Test E1 extended.
- [x] 3c.4 `AuditOwnerStamp#loaded_record` no longer rescues `NameError`/`ActiveRecordError` (a missing class
      returns nil via `safe_constantize`; anything else raises instead of silently hiding the row).
- [x] 3c.5 Backfill report: rows with no type counted under "(no type)"; `Entity` rows without a record id are
      left, not counted as filled.
- [x] 3c.6 Not changed (review nit): LP firms no longer list their staff's edits of the GP's records. Matching
      on "our users" is the advisor leak itself (advisors switch into LP firms too); those changes belong to the
      GP's trail.
- [x] 3c.7 Run the feature (19/19) and the 4.2 regression set again.

## 4. Regression and cleanup

- [x] 4.1 Run the feature directory the fix touches: `pcuc -n 4 features/security` and confirm it
      is green.
      **Done** together with 4.2 in one run (1594 scenarios). One failure, in this directory:
      `security_surface_drift_guard.feature` SG-4, "No longer present: Audited::AuditPolicy#show?".
      `show?` is no longer always true, so its baseline entry was removed from
      `features/security/allowlists/always_true_policy_predicates.yml`; the rerun is green.
- [x] 4.2 Run the features of every Blast Radius caller and confirm they are green:
      `features/security/stored_and_reflected_xss.feature` (XSS-9),
      `features/fund/account_entry_audit.feature`, `features/documents/esign_audit_trail.feature`,
      `features/startup/kpi_hard_delete.feature`, `features/core/bank_detail_change_record.feature`,
      `features/fund/side_letter_obligation_e2e.feature`, `features/fund/fund_ratio.feature`,
      `features/fund/evergreen/nav.feature`, `features/fund/evergreen/late_fees.feature`,
      `features/core/nda_enhancements.feature`, `features/core/nda_acceptance.feature`,
      `features/core/fund_documents_panel.feature`, `features/core/workflow_auto_reminders.feature`,
      `features/core/bank_detail_payout_fields.feature`, plus the capital call / distribution / KYC
      journey features that read `.audits` (approval and KYC workflow checks) and the admin features
      (Report, QuickLink).
      **Green.** Ran: features/security, the 13 files above, features/funds/maker_checker,
      features/misc/aml_report.feature, the capital call journey (6), distribution journey (3) and
      KYC journey (5) features, and features/admin. 1594 scenarios, 1593 passed; the one failure
      was SG-4 (see 4.1), green on rerun.
- [x] 4.3 Run `bundle exec rubocop` on the changed files and confirm it is clean, including the
      `IRM/RelationBlankPresent` cop.
      **Clean** (12 files). `Rails/BulkChangeTable` is disabled inline on the schema migration: alone,
      `ADD COLUMN` is INSTANT; combined with `ADD INDEX` (bulk), MySQL rebuilds the table INPLACE.
- [x] 4.4 N+1 check (the fix touches the Audit Trail list, the download job and the admin list):
      truncate `log/prosopite.log`, run
      `PROSOPITE=1 pcuc -n 4 features/security/audit_trail_client_scope.feature`, read the log
      (never commit it) and fix any N+1 the fix introduced.
      **None introduced.** 19 findings, all existing per-row lookups: `audit.auditable` in
      `_audit_event_row.html.erb:20` (folders, funds), `audit.user` in the Excel view (the job
      renders without `includes(:user)`), and `has_role?` in `Admin::ApplicationController:21`.
      The fix lists more rows per firm (job, LP and support changes), still 20 a page. Not changed
      here: a polymorphic `includes(:auditable)` raises for removed models (`Holding`). Worth a
      separate small change if wanted.
- [x] 4.5 Query check on MySQL (SQLite hides MySQL issues): on the dev DB, `EXPLAIN` the new
      company-admin scope query (`entity_id IN (…) ORDER BY id DESC LIMIT 20`) and confirm it uses
      `[entity_id, id]` and doesn't sort the table.
      **Done** on the 33066 copy after the backfill, for the firm with the most audits (615,552 rows):
      - Company-admin list `entity_id IN (…) ORDER BY id DESC LIMIT 20`: `ref` on
        `index_audits_on_entity_id_and_id`, "Backward index scan", no filesort; 0.3 ms.
      - Its pagy count `COUNT(*) … entity_id IN (…)`: "Using index" (covering); 0.27 s.
      - Non-admin `user_id = ? AND entity_id IN (…)`: `user_index` (87 rows), filesort of those rows only.
- [x] 4.6 UI check: not applicable. No screen layout changes; only which rows are listed. Spot-check
      the Audit Trail screen still renders the same.
      **Done:** no view changed. The Audit Trail list, the one-record view and the admin list
      rendered in every scenario of the 3.5 run.
- [x] 4.7 Security: items 1, 2, 11 and 17 from the report's Security table are met and their tests
      (H1, E2, E3, X1–X6) are green; `bundle exec brakeman` reports nothing new for the changed files.
      Confirm `entity_id` is **not** in `Audit.ransackable_attributes`.
      **Done:** H1, E2, E3, X1–X6 green (3.5); `brakeman --only-files` on the changed policies,
      controllers, service and concern: "No warnings found"; `entity_id` is not in
      `Audit.ransackable_attributes`.
- [x] 4.8 Post-deploy steps: write `post_deploy_steps/fix-audit-trail-client-scope.md` from the
      report's Post-deploy steps (backfill-check, backfill-rerun, check-support-admin, for
      staging_in, production_in and production_us); run `bin/rails post_deploy:lint` and
      `pcuc -n 4 features/core/post_deploy_steps.feature` green.
      **Done:** `post_deploy_steps/fix-audit-trail-client-scope.md` (backfill-check and
      backfill-rerun under `all`, check-support-admin under `production`, qa-checklist under
      `staging_in`). `post_deploy:lint`: "all files well-formed";
      `features/core/post_deploy_steps.feature` green.
- [x] 4.9 Leave everything in the working tree; don't commit (the user commits).
