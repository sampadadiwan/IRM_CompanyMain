# Tasks

> **Reproduce first.** Phase 1 writes the Cucumber scenarios from the report's Verification
> table that fail against the CURRENT code, and runs them to watch them fail. A bug fix that
> was never seen failing might be fixing nothing.

> **Phase gate:** each numbered group below is a phase. A phase's last task is always to run its
> Cucumber feature and get it green. Do not start the next phase until that happens.

> **Every cucumber run needs a fresh `TEST_ENV_NUMBER`** (unset, runs share one sqlite DB and
> corrupt each other) and **local Redis up on 6379**. Wait on each run's PID
> (`cmd & p=$!; wait $p`), never a `while pgrep` loop.

## 1. Reproduce

- [x] 1.1 Set aside the earlier, uncommitted attempt so phase 1 runs against `d56e61d8aa` behaviour:
      `git stash push -m "topbar-dropdown-first-attempt" -- app/javascript/controllers/tooltip_controller.js app/packs/core/base/views/layouts/modernize/_profile_menus.html.erb app/packs/core/base/views/layouts/modernize/_company_menus.html.erb app/packs/core/base/views/layouts/modernize/_notifications.html.erb app/packs/core/documents/views/documents/show.html.erb app/packs/misc/approvals/views/approval_responses/show.html.erb`.
      Verify: `git diff --quiet d56e61d8aa -- <those six paths>` exits 0.
- [x] 1.2 Rewrite `features/misc/topbar_menus.feature` and `features/step_definitions/topbar_menus_steps.rb`
      (both exist, untracked, from the first attempt) to cover H1, H2, H3, E1, E2, E5 (report: Verification).
      Hover steps assert the tooltip text from `top_menus.*` in `config/locales/en.yml`.
      Verify: `bundle exec cucumber --dry-run features/misc/topbar_menus.feature` reports no undefined steps.
- [x] 1.3 Write `features/misc/dropdown_tooltips.feature` (check the name is new first) with steps in
      `features/step_definitions/dropdown_tooltips_steps.rb` covering E3 (Send Document), E4 (Preview
      Notifications), X1 (scan every `app/**/*.erb` for one tag carrying both `data-bs-toggle="dropdown"`
      and `data-bs-title`; the failure lists `file:line`) and X2 (inject a toggle + menu with `data-bs-title`,
      dispatch `tooltip:reinit` on `<body>`, assert `bootstrap.Tooltip.getInstance(toggle)` is null and the menu
      closes on an outside click).
      Verify: `bundle exec cucumber --dry-run features/misc/dropdown_tooltips.feature` reports no undefined steps.
- [x] 1.4 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/topbar_menus.feature features/misc/dropdown_tooltips.feature`
      and confirm H1, H2, E1, E3, E4, X1, X2 **fail** (X1 should list the six tags from report: Root Cause).
      Record the failure output in this task's notes. H3 and E5 are expected to pass.
      - Result on `d56e61d8aa` code: 10 scenarios, 8 failed, 2 passed (H3, E5).
      - H1: `expected to find css "#profile_menu[aria-expanded='false']"` · H2: `"#help_menu_toggle[aria-expanded='false']"` ·
        E1: `"#drop2[aria-expanded='false']"` · E3/E4: `"button.dropdown-toggle[aria-expanded='false']"` — the menus never close.
      - E2: `expected not to find ... "Profile menu", found 1 match` — fails every run, not intermittently.
      - X1 listed exactly the six tags: `_company_menus:6`, `_notifications:8`, `_notifications:70`, `_profile_menus:5`,
        `documents/show:70`, `approval_responses/show:25`.
      - X2: `getInstance(x2_toggle) === null` was false — the controller put a Tooltip on the toggle.

## 2. Fix

- [x] 2.1 Move each topbar tooltip onto an inner `<span>` that fills the round button
      (`position-absolute top-0 start-0 w-100 h-100`, inside the already `position: relative` `.nav-icon-hover`),
      keeping the `<i>` icon and the notification dot as they are (report: Fix, row 1) in `_profile_menus`,
      `_company_menus` and `_notifications` (Notifications + Help).
      Verify: hovering the outer edge of each round button shows its tooltip (H3).
- [x] 2.2 Move the "Send Document" and "Preview Notifications" tooltips onto an inner `<span>` wrapping
      the icon and label (report: Fix, row 2).
      Verify: X1 now passes.
- [x] 2.3 In `tooltip_controller.js#initTooltips`, skip `[data-bs-toggle='dropdown']` elements and
      `console.error` the skipped element with a pointer to the inner-span pattern (report: Fix, row 3).
      Verify: X2 passes.
- [x] 2.4 In `tooltip_controller.js#connect`, on `show.bs.dropdown` hide and `disable()` the tooltips inside
      the toggle being opened; on `hidden.bs.dropdown` `enable()` them; remove both listeners in
      `disconnect` (report: Fix, row 4).
      Verify: E2 passes.
- [x] 2.5 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/topbar_menus.feature features/misc/dropdown_tooltips.feature`
      and confirm H1, H2, H3, E1, E2, E3, E4, E5, X1, X2 all pass before starting phase 3. Then
      `git stash drop` the first-attempt stash from 1.1 once nothing in it is still needed.
- [x] 2.6 PR review (Copilot): a tooltip inside a toggle that the `shown.bs.dropdown` scan creates for the first time
      is enabled, so it can show over the open menu. Write E6 in `features/misc/dropdown_tooltips.feature`, see it fail,
      then disable the toggle's tooltips again after that scan in `onDropdownShown` (report: Fix, row 4).
      Verify: E6 failed first (`found 1 match: "Late tooltip"`), then both features green, 11/11.

## 3. Regression and cleanup

- [x] 3.1 Run the feature directory the fix touches:
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc` and confirm it is green.
      - Run as two halves with `bin/pcuc -n 4`: 459/463 passed, and all 10 scenarios of this change passed. The 4 failures are
        unrelated to this change:
        - `entity_db_dump.feature:28` — the step hard-codes `/home/thimmaiah/work/IRM/tmp/old_dump.sqlite3`
          (`SQLite3::CantOpenException` on any other machine); it also fails when run alone.
        - `turbo_frame_pagination.feature:15,26,39` — an untracked work-in-progress feature, not part of this change;
          `undefined method 'subunit_to_unit' for nil` in its money setup.
      - An 8-worker run lost a worker's browser (`Playwright::TargetClosedError` × 51); those scenarios passed on 4 workers.
- [x] 3.2 Run the Blast Radius features and confirm they are green: `features/fund/capital_remittance_verify.feature`,
      `features/compliance/compliance_guidance.feature`, `features/core/bank_detail_change_second_person.feature`,
      `features/login/` (logout clicks `#profile_menu`).
      - 257/257 scenarios passed.
- [x] 3.3 Run `bundle exec rubocop features/step_definitions/topbar_menus_steps.rb features/step_definitions/dropdown_tooltips_steps.rb`
      and confirm it is clean, including the `IRM/RelationBlankPresent` cop.
- [x] 3.4 N+1 check: not applicable — the fix touches no query, list page or job (markup and JS only).
- [x] 3.5 UI check: screenshot the topbar (idle, one menu open, tooltip on hover), the document page and the
      approval response page beside an unchanged screen; confirm the icons, round hover highlight and tooltips
      look as before.
      - Screenshots in `tmp/topbar_regression/*.png` (git-ignored). Icons, the round hover highlight and the tooltip style
        match the neighbouring screens; Company opened after Profile shows only the Company menu.
      - The pale square behind a hovered icon is the theme's own hover background on the `<a>`: computed
        `rgba(93, 135, 255, 0.1)` is the same with the inner span removed, so it was there before this change.
- [x] 3.6 Security: item 23 (report: Security) met — no new `innerHTML`, tooltip text stays plain text — with
      H3 and X2 green; `bundle exec brakeman` clean for the changed files.
- [x] 3.7 Post-deploy steps: write `post_deploy_steps/fix-topbar-dropdowns-stay-open.md` as
      `None — front-end markup and JS only; the topbar fragment cache key changes with the template digest`;
      run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
