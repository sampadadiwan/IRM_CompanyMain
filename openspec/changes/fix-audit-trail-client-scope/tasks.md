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

- [ ] 1.1 Write `features/security/audit_trail_client_scope.feature` with one scenario per row of
      the report's Verification table: H1–H4, E1–E6, X1–X6. Each scenario carries an
      `# <ID> — <Happy path|Edge case|Error case>: …` comment, and every When-step drives the real
      screen in the browser (Audit Trail menu, one-record URL, Download button, Admin → Audits).
      Use `features/security/stored_and_reflected_xss.feature` (XSS-9) as the pattern for audit
      rows. Verify: `pcuc -n 4 features/security/audit_trail_client_scope.feature` runs, and the
      report's "Fails against current code" rows (H1, X1–X6, E2, E3) fail for the reason the
      report gives (wrong rows listed or missing, not a step error). Record the failure output in
      this task. E4/E6 may fail as "undefined" until phase 2 adds the backfill.
- [ ] 1.2 Grep the new steps against existing step definitions before adding them (dry-run hides
      ambiguous steps). Verify: `grep -rn "<step text>" features/step_definitions features/*/step_definitions`
      shows one match per new step.

## 2. Record the owner on every audit (report: Fix rows 1, 2, 7, 8; Backfill)

- [ ] 2.1 Schema migration `add_entity_id_to_audits`: `entity_id` bigint, nullable, index
      `[entity_id, id]` (Fix row 1). Verify: after the local-migration steps above, `db/schema.rb`
      and `db/schema_test.rb` both show the column and index, and `git diff db/schema.rb` shows
      nothing else.
- [ ] 2.2 Stamp new audits: a `before_create` on `Audited::Audit`, registered from
      `config/initializers/audited.rb` inside `to_prepare`. The owner is `auditable.id` for an
      `Entity`, otherwise `auditable.try(:entity_id)`. When none is found, log a warning naming the
      model, except for the known CapHive-wide `FaqEntry` (Fix row 2). Inline comments name H1/E2.
      Verify: in `bin/rails console` (development), edit a commitment and see
      `commitment.audits.last.entity_id == commitment.entity_id`; `Audit.create!(auditable: fund, …)`
      (the XSS-9 pattern) is stamped too.
- [ ] 2.3 `AuditEntityBackfill` service with the report's three passes (Fix row 7; report section
      "Backfill"):
      1. live record join per audited type, `Entity` → `auditable_id`;
      2. top-level `entity_id: N` from the row's own `audited_changes` YAML
         (`REGEXP_SUBSTR(audited_changes, '(^|\n)entity_id: [0-9]+')`);
      3. the same from a create/destroy row of the same record.

      All updates run `WHERE entity_id IS NULL`, sliced by `audits.id` ranges (never `in_batches`
      over the whole table, never `.each`), with bound/quoted table names taken from the model
      list (no strings from data). `dry_run: true` returns counts per type and pass and writes
      nothing. Inline comments name E3, E4, E6. Verify: E4 and E6 pass in the phase-2 run.
- [ ] 2.4 Data migration `backfill_audits_entity_id` calling `AuditEntityBackfill.run!`, with a
      `down` that sets the column back to NULL (Fix row 7). Rake `audits:backfill_entity_id`:
      dry run by default, `EXECUTE=1` runs it, prints "N left" per type (Fix row 8). Verify:
      `bundle exec rake audits:backfill_entity_id` locally prints counts and changes nothing;
      `EXECUTE=1` fills them; a second dry run prints only the expected left-overs.
- [ ] 2.5 Time the backfill on a **scratch copy** of the 33066 `audits` table plus the joined
      tables (a separate scratch schema, never the shared `IRM_development` DB). Ask the user before
      creating it. Record the wall time and left-over counts here and compare them with the report
      (~14,100 left: Kpi 7,909, AccountEntry updates 5,681, Holding 500, FundFormula 2, plus
      FaqEntry). Verify: if the run takes more than a few minutes, tell the user and propose the
      two-deploy rollout from the report's Risks before going on.
- [ ] 2.6 Run `pcuc -n 4 features/security/audit_trail_client_scope.feature` and confirm E2, E3,
      E4 and E6 now pass before starting phase 3. H1 and the X rows may still fail: the scope
      changes in phase 3.

## 3. Scope by owner (report: Fix rows 3–6, 9)

- [ ] 3.1 `AuditPolicy::Scope#resolve`: company admin → `where(entity_id:)` the user's entity, or
      its child ids for a Group Company; anyone else → `where(user_id: user.id, entity_id:)` the
      same (Fix rows 3, 4). `AuditDownloadJob` needs no change (it uses the scope). Inline comments
      name X1–X4 and E1. Verify: H1–H4, E1, X1–X4 pass in 3.5.
- [ ] 3.2 `Audited::AuditPolicy::Scope#resolve_admin`: super → all; support → audits whose
      `entity_id` is in the support user's enabled mappings on support-enabled entities (the same
      rule as `BaseScope#resolve_admin`); anyone else → none. Remove `Audited::AuditPolicy::Scope`
      from the unscoped list in `BaseScope#resolve_admin` and leave Report/QuickLink untouched
      (Fix row 5). Verify: X5 passes in 3.5; R7 (other admin lists) is unchanged.
- [ ] 3.3 `Audited::AuditPolicy#show?`: super, or the audit's `entity_id` is in the support user's
      mapped set (Fix row 6). Verify: X6 passes in 3.5.
- [ ] 3.4 Update the fixture comment in
      `features/security/step_definitions/stored_and_reflected_xss_steps.rb` ("audits by the firm's
      employees" → "audits of records the firm owns") (Fix row 9). Verify: XSS-9 passes in 4.2.
- [ ] 3.5 Run `pcuc -n 4 features/security/audit_trail_client_scope.feature` and confirm all of
      H1–H4, E1–E6 and X1–X6 pass before starting phase 4.

## 4. Regression and cleanup

- [ ] 4.1 Run the feature directory the fix touches: `pcuc -n 4 features/security` and confirm it
      is green.
- [ ] 4.2 Run the features of every Blast Radius caller and confirm they are green:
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
- [ ] 4.3 Run `bundle exec rubocop` on the changed files and confirm it is clean, including the
      `IRM/RelationBlankPresent` cop.
- [ ] 4.4 N+1 check (the fix touches the Audit Trail list, the download job and the admin list):
      truncate `log/prosopite.log`, run
      `PROSOPITE=1 pcuc -n 4 features/security/audit_trail_client_scope.feature`, read the log
      (never commit it) and fix any N+1 the fix introduced.
- [ ] 4.5 Query check on MySQL (SQLite hides MySQL issues): on the dev DB, `EXPLAIN` the new
      company-admin scope query (`entity_id IN (…) ORDER BY id DESC LIMIT 20`) and confirm it uses
      `[entity_id, id]` and doesn't sort the table.
- [ ] 4.6 UI check: not applicable. No screen layout changes; only which rows are listed. Spot-check
      the Audit Trail screen still renders the same.
- [ ] 4.7 Security: items 1, 2, 11 and 17 from the report's Security table are met and their tests
      (H1, E2, E3, X1–X6) are green; `bundle exec brakeman` reports nothing new for the changed files.
      Confirm `entity_id` is **not** in `Audit.ransackable_attributes`.
- [ ] 4.8 Post-deploy steps: write `post_deploy_steps/fix-audit-trail-client-scope.md` from the
      report's Post-deploy steps (backfill-check, backfill-rerun, check-support-admin, for
      staging_in, production_in and production_us); run `bin/rails post_deploy:lint` and
      `pcuc -n 4 features/core/post_deploy_steps.feature` green.
- [ ] 4.9 Leave everything in the working tree; don't commit (the user commits).
