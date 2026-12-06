# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**. Load the schema first with the same number:
> `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema`, then
> `RAILS_ENV=test TEST_ENV_NUMBER=$N bundle exec cucumber …`. One worker only. Wait on each run's
> PID (`cmd & p=$!; wait $p`).

## 1. Reproduce

- [x] 1.1 Write `features/step_definitions/docx_formatting_preserver_steps.rb` (confirm the path is
      new first). It builds the report's shared-setup `.docx` at runtime: a style-linked list
      (`abstractNum 44` → `numStyleLink ImportedStyle26` → style → list 7 → `abstractNum 142`, level 0
      left 720 hanging 360), plus the ordinary-list, no-indent-level and missing-style variants. It
      also reads back paragraph and level indents. Reuse `tkv_template`/`tkv_run` and the
      "documents are generated from …" / "the generation reported …" steps from
      `template_kyc_verification_steps.rb` for H2 and X1. Verify: `ruby -c` on the steps file is OK.
- [x] 1.2 Write `features/documents/docx_formatting_preserver.feature` (confirm the path is new
      first) with one scenario per report Verification row: H1, H2, E1, E2, E3, E4, X1, X2. Each
      scenario carries a comment naming its ID. Verify: the feature parses (`--dry-run` lists 8
      scenarios).
- [x] 1.3 Run `features/documents/docx_formatting_preserver.feature` against current code and
      confirm the report's "Fails against current code" list: H1, H2, E1, E3, E4, X2 fail with
      `undefined method '[]' for nil`, X1 fails for want of an ERROR log line, and E2 passes. Record
      the failure output here.
      **Recorded (b4f2e7c080):** `8 scenarios (7 failed, 1 passed)`. H1, E1, E3, E4, X2:
      `NoMethodError: undefined method '[]' for nil` from `DocxFormattingPreserver#apply!`. H2: the
      job reported `Error generating Consent for Farah Ali - 31547626 undefined method '[]' for nil`,
      the production message word for word. X1: `No [DocGenJob] NoMethodError line`; only the toast
      text was logged. E2 passed.
      (The Background uses `there is a user … for an entity`, not the browser login: nothing here is
      UI, and the worktree has no node_modules for Playwright.)

## 2. Fix

- [x] 2.1 Make `DocxFormattingPreserver#wattr` return nil for a nil element (report: Fix row 1).
      Verify: E4 and X2 pass.
- [x] 2.2 Add one private level-lookup helper to `DocxFormattingPreserver` that finds
      `abstractNum[id]/w:lvl[ilvl]`. When the definition has no levels and a `numStyleLink`, it
      follows style → `w:numPr/w:numId` → `w:num` → the `styleLink` definition, one hop each, read
      only, and returns nil when any hop is missing. Use it for both lookups in
      `patch_numbering_levels!` (the paragraph hanging at the old lines 217-220 and the dominant
      hanging at 235-240). Do not use it in `build_level_tab_cache` or `enforce_list_ind!`'s
      fallback (report: Fix row 2, "Not chosen"). Comments name the H/E/X IDs.
      Verify: H1, E1, E3 pass; E2 still passes.
- [x] 2.3 In `DocGenJob#generate`'s rescue, replace `Rails.logger.debug e.backtrace` with an
      error-level log of the error class, message and the first backtrace lines. Leave the toast
      and email text unchanged (report: Fix row 3). Verify: X1 passes.
- [x] 2.4 Re-run the real template (`/home/shrikant/work/IRM/public/Consent (3).docx`, untracked
      in the main checkout; do not commit it) through Sablon and the preserver, and confirm the
      preserver completes. Convert it to PDF with soffice and check the conflicts of interest and
      lock-in lists by eye (qa-checklist H1).
- [x] 2.5 Run `features/documents/docx_formatting_preserver.feature` and confirm all of H1, H2,
      E1–E4, X1, X2 pass before starting phase 3.

## 3. Regression and cleanup

- [x] 3.1 Run the feature directory the fix touches, `features/documents/`, and confirm it is green.
      **Result:** 168/168. The first run had 7 viewer link-reader failures (`Secret should not be nil`)
      because the worktree lacked the gitignored `config/credentials/test.key`; with it linked, those
      52 viewer scenarios pass. Callers (3.2): 61/61.
- [x] 3.2 Run the Blast Radius callers' features and confirm they are green:
      `features/core/doc_gen.feature`, `features/core/generated_document_name.feature`,
      `features/ai/support_agents/template_fix_agent.feature`.
- [x] 3.3 Run `bundle exec rubocop` on the changed files and confirm it is clean (new offenses
      only; the preserver's existing Rails/Blank and Style/TernaryParentheses lines at 217 and
      234 are out of scope unless the lookup rewrite replaces them), including the
      `IRM/RelationBlankPresent` cop.
- [x] 3.4 N+1 check: not applicable. The fix touches no query, list page or job query path; the
      rescue change is logging only.
- [x] 3.5 UI check: not applicable. No screens touched.
- [x] 3.6 Security: report Security items 7 (X2 green) and 11 (X1 green, the log line carries no
      merge data). Brakeman clean for the changed files
      (`bundle exec brakeman --only-files app/packs/core/documents/`).
- [x] 3.7 Post-deploy steps: write `post_deploy_steps/fix-docx-preserver-list-style.md` from the
      report's *Post-deploy steps* (`staging_in` qa-checklist, `production_in`
      regenerate-consent). Run `bin/rails post_deploy:lint` and
      `features/core/post_deploy_steps.feature` green.
- [x] 3.8 If the build changed anything the report says, update report.md so it matches the code.
