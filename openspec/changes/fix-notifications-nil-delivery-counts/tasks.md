# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**. Run **one worker only** (no `pcuc`), and run
> only the affected scenarios (`feature:LINE`) while building; the full feature once, at the end of a phase.

> **Branch:** cut the fix on its own branch from `main` in the main checkout (no worktree). The working
> tree has an unrelated scratch paste after the final `end` of `notifications_controller.rb`: move it out of
> the way first (ask before touching it) and never commit it.

## 1. Reproduce

- [x] 1.1 Check the new file names are free (`ls features/core/notifications_list_formats.feature
      features/step_definitions/core/notifications_list_steps.rb`), then write
      `features/core/notifications_list_formats.feature` with **H1, H2, H3, E1, E2, E3, X1, X2** from the
      report's Verification table. Reuse existing login and mobile-request steps where they exist; set
      requests' `Accept` the way `When I open the fund units list accepting {string}` does
      (`features/step_definitions/funds/fund_unit.rb:668`). Verify: the file parses (`bundle exec cucumber
      --dry-run features/core/notifications_list_formats.feature`).
- [x] 1.2 Write `features/step_definitions/core/notifications_list_steps.rb`: create received notifications
      for a user (`Noticed::Event.create!` + `Noticed::Notification.create!`, the pattern in
      `features/step_definitions/kyc/investor_kyc_notification_delivery_steps.rb`), with chosen unread /
      email-sent flags and an optional event record; open the list accepting `{string}`; assert each card's
      number. Receivers only, no `entity_id` (the Sent view's `JSON_UNQUOTE` SQL is MySQL-only, report:
      Verification). Verify: `--dry-run` shows no undefined steps.
- [x] 1.3 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/notifications_list_formats.feature`
      against the CURRENT code and confirm **H2, E1, E2, E3 and X1 fail** with
      `undefined method '[]' for nil` while **H1, H3 and X2 pass**. Record the failure output in the PR.

## 2. Fix

- [x] 2.1 `app/packs/core/notifications/controllers/notifications_controller.rb:31` — change
      `if request.format.html?` to `unless request.format.json?` (report: Fix, row 1). Verify: `git diff`
      shows that one condition changed and nothing else in the file.
- [x] 2.2 Same file, `:29-30` — replace the "HTML only" comment with the invariant: the totals exist
      whenever the HTML template can render, which includes a wildcard Accept; only JSON skips them
      (report: Fix, row 2). Verify: the comment names the wildcard case and JSON.
- [x] 2.3 Leave `notifications/index.html.erb` unguarded (report: Fix, row 3). Verify:
      `git diff --stat` does not list it.
- [x] 2.4 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/notifications_list_formats.feature`
      and confirm **H1, H2, H3, E1, E2, E3, X1 and X2** all pass before starting phase 3.
- [x] 2.5 Mutation check (report: Verification): temporarily replace the fix with a view-only guard
      (`if @delivery_counts` around the card block, controller unchanged), run the feature, confirm **H2
      fails**, then restore the fix and re-run to green. Verify: the log is in `tmp/` and `git diff` shows
      only the intended change afterwards.

## 3. Regression and cleanup

- [x] 3.1 Run the feature directory the fix touches:
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core` in chunks (one worker; logs in `tmp/`)
      and confirm it is green. Offer the full-directory run to the user with a time estimate before starting it.
- [x] 3.2 Run the Blast Radius callers marked as needing checking:
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/mobile/mobile_data.feature` and
      `features/mobile/mobile_multi_site.feature` (the `/notifications.json` requests, H3 / R1). Confirm green.
- [x] 3.3 Run `bundle exec rubocop app/packs/core/notifications/controllers/notifications_controller.rb
      features/step_definitions/core/notifications_list_steps.rb` and confirm it is clean, including the
      `IRM/RelationBlankPresent` cop. (The scratch paste must be out of the file first, or rubocop reports a
      syntax error.)
- [x] 3.4 N+1 check: not applicable — the fix only changes when the existing single aggregate query
      (`delivery_counts`) runs; it adds no association load and no per-row query.
- [x] 3.5 UI check: not applicable — no markup, style or screen changes; the wildcard request now renders the
      same page a browser already gets. The manual run of `qa-checklist.md` (B2, R2-R4, C3) covers the screen.
- [x] 3.6 Security: report Security rows 1 (X2) and 2 (X1) are met and green; run
      `bundle exec brakeman` and confirm no new warning for `notifications_controller.rb`
      (docs/security/feature_security_checklist.md).
- [x] 3.7 Post-deploy steps: write `post_deploy_steps/fix-notifications-nil-delivery-counts.md` from the
      report's *Post-deploy steps*: `None — <reason>`, in the style of
      `post_deploy_steps/fix-fund-units-nil-pagy.md`, and point to this change's `qa-checklist.md`. Run
      `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` and confirm green.
- [ ] 3.8 Hand over: ask the user to run `qa-checklist.md` on staging (rows B1, B2, R2 need the MySQL Sent
      view), and confirm the scratch paste is still out of the commit (`git diff --stat` lists only the
      controller, the new feature, the new steps, the post-deploy file and this change's folder).
