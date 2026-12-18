# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**. **One worker only** (the machine runs out
> of memory otherwise): never `parallel_cucumber` without `-n 1`. While building, run only the
> scenarios you added, by `feature:LINE`; the whole file is run once, in phase 3.

> **Branch first.** The report is pinned to `625102b8c9` (main). Work on a new branch from main, in this
> checkout (no worktrees).

## 1. Reproduce

- [x] 1.1 Create the branch `fix-fund-units-nil-pagy` from `main` in this checkout. First look at
      `git status`: uncommitted work from another branch (WIP files, schema dumps) must not ride
      into this branch's commits. Stash it, or ask the user, before switching. Verify with
      `git branch --show-current` (prints `fix-fund-units-nil-pagy`) and
      `git merge-base --is-ancestor main HEAD && echo ok`. Only this change's files get staged.
- [x] 1.2 Add the steps to `features/step_definitions/funds/fund_unit.rb` by **editing** the file
      (never overwrite it), after checking none of these names already exists
      (`grep -rn "accepting\|bulk delete" features/step_definitions`) (report: Verification):
      `When I open the fund units list accepting {string}` (sets the `Accept` header on the
      rack_test driver, then visits `fund_units_url`), `When I request the fund units JSON list`
      and `Then the fund units JSON should hold {int} units`, and
      `When I bulk delete the filtered fund units accepting {string}` (+ a variant with `all=true`)
      posting to `bulk_actions_fund_units_path`. Verify:
      `grep -n "accepting" features/step_definitions/funds/fund_unit.rb` shows each new step once.
- [x] 1.3 Append scenarios **H9, H10, E10, E11, X2, X3** to `features/funds/fund_unit_pagination.feature`,
      one per report row, reusing existing steps (`I should see {int} fund unit rows`, the pager text
      steps) and tagging the header-driven ones `@rack_test`. Verify: the file parses, with
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/fund_unit_pagination.feature --dry-run`.
- [x] 1.4 Run only the new scenarios, by line, and confirm **H9, E10 and E11 fail** with
      `undefined method 'count' for nil` while **H10, X2 and X3 pass**:
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/funds/fund_unit_pagination.feature:<line>:<line>...`
      Record the failure output in the PR description. (If X3 fails here the test is wrong: today a
      wildcard bulk Delete without `all` is not paged.)

## 2. Fix

- [x] 2.1 In `app/packs/funds/funds/controllers/fund_units_controller.rb`, change `#paginate?`
      so `index` pages unless the request is JSON or xlsx (ignoring `all`), and every other action
      keeps `params[:all].blank? && request.format.html?` exactly (report: Fix, row 1). Verify:
      `grep -n "def paginate?" -A8` shows both branches, and `bulk_actions` still reaches the old rule.
- [x] 2.2 Replace the method's comment with the invariant and the reason `bulk_actions` has its own
      rule (report: Fix, row 2). Verify: the comment names both actions.
- [x] 2.3 Leave `fund_units/_index.html.erb` untouched (report: Fix, row 3). Verify:
      `git diff --stat` lists only the controller, the step file and the feature.
- [x] 2.4 Run the six new scenarios by line and confirm **H9, H10, E10, E11, X2 and X3** all pass before
      starting phase 3.

## 3. Regression and cleanup

- [x] 3.1 Run the whole `features/funds/fund_unit_pagination.feature` (H1-H8, E1-E9, X1 are the existing
      scenarios; H4 download, H5/E8/E9 embedded lists, E3/X1 page clamping). It is a long file with
      Chrome scenarios, so **tell the user the time estimate and ask before the full run**, then run it
      in one chunk with the output in `tmp/` and confirm it is green.
- [x] 3.2 Blast Radius callers (report): bulk actions (X2, X3 above, plus
      `features/security/bulk_actions_authorization.feature` — run only the scenarios for fund routes);
      the embedded frames and the import upload page are H5, E8 and E9 in 3.1. Confirm green.
      Done 2026-12-18: X2, X3, H5, E8, E9 green in the full feature run (24/24); the nine "Fund bulk actions"
      scenarios (H6-1 to H6-7, H6-H1, H6-H2, H6-X1) green (9/9, 130 steps).
- [x] 3.3 Run `bundle exec rubocop` on `fund_units_controller.rb` and `features/step_definitions/funds/fund_unit.rb`
      and confirm it is clean, including the `IRM/RelationBlankPresent` cop.
- [x] 3.4 N+1 check: not applicable — the fix changes which requests are paged, not any query; the
      queries that run for a page (`count`, `pagy`) are the ones HTML requests already ran.
- [x] 3.5 UI check: not applicable — no screens or markup change; the list and its pager are exactly
      what browser requests already got.
- [x] 3.6 Security: report item 16 is met (X2, X3 green; `bulk_actions?` gate, `policy_scope` and the
      job's per-unit check untouched) and `bundle exec brakeman` is clean for `fund_units_controller.rb`.
- [x] 3.7 Post-deploy steps: write `post_deploy_steps/fix-fund-units-nil-pagy.md` as
      `None — no flag, migration, backfill or notification; the fix takes effect on deploy.`
      (copy the shape of `post_deploy_steps/capital-call-approve-flash-overflow.md`), run
      `bin/rails post_deploy:lint`, and run
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` until green.
- [x] 3.8 Run `openspec validate fix-fund-units-nil-pagy` and confirm it passes with `skip_specs: true`.
