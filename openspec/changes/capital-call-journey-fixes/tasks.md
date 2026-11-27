# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: when the phase adds or changes screens, screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist;
> (b) **N+1 check**: run the phase's features under Prosopite and fix every N+1 in this change's code;
> (c) run the phase's Cucumber features green. Do not start the next phase until all three pass.
>
> Worked-example IDs come from [business-rules.md](business-rules.md); files and contracts from [lld.md](lld.md).
> Run Cucumber one process at a time (no parallel workers), with output to `tmp/`, waiting on the run's PID.

## 1. Generate Remittances action

- [x] 1.1 Add `CapitalCall#missing_remittance_commitments` (LLD › Method Contracts › CapitalCall) with an ID comment (H7, E16, E18); verify in `bin/rails runner` on a dev call that its count equals expected minus created
- [x] 1.2 Add `CapitalCallPolicy#generate_remittances?` (`update? && call_basis != "Upload"`) with an ID comment (X6, X7, X13) (LLD › Method Contracts › CapitalCallPolicy); verify the policy returns false for an Upload call in `bin/rails runner`
- [x] 1.3 Add `patch 'generate_remittances', on: :member` to `config/routes/fund.rb`, and `CapitalCallsController#generate_remittances` (authorize, enqueue `CapitalCallJob.perform_later(id, "Generate", current_user.id)`, redirect with notice), plus `generate_remittances` in `set_capital_call`'s `only:` (LLD › Controllers, Params and Responses); verify `bin/rails routes -g generate_remittances` lists the route
- [x] 1.4 Add the Actions item `#capital_call_generate_remittances_btn` to `capital_calls/show.html.erb`: shown when `generate_remittances?`, `confirm#popup` text "This will create N missing remittance(s)" / "No remittances are missing" from `missing_remittance_commitments.count` (design card ⑦); verify by opening a dev call with one deleted remittance
- [x] 1.5 Write `features/fund/capital_call_generate_remittances.feature` (header links business-rules.md § 3) covering H7, H8, E16, E17, E18, X6, X7, X8, each with a `# <ID> — <path>` comment; new steps go in `features/step_definitions/capital_call_journey_fixes_steps.rb`
- [x] 1.6 UI review: screenshot the call page's Actions menu with the new item beside `capital_calls/show` today; the item matches its neighbours (icon, tooltip, confirm)
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_generate_remittances.feature`, read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code
      (done: none originate in this change; shared-code N+1s reached through it, listed not edited:
      `CapitalCallJob#generate_remittance_payments` → `CapitalRemittance#set_payment_date` / `#setup_form_type`;
      the call panel's readiness warnings → `Investor.capital_call_subscriber_ids` → `FundPolicy#show?`)
- [x] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_generate_remittances.feature` green, then `bundle exec rubocop` on the modified files, before starting phase 2

## 2. Reviewable failures, refresh action and the step 1 review

- [x] 2.1 Extend `WorkflowChecks::Result` with `reviewable`, `changed_at`, `approval_step` (defaults `false`/`nil`; `fail` takes the keywords), and `WorkflowChecks::Base` with `reviewable_failures` and `#refresh_action(record)` (LLD › Method Contracts); verify `bundle exec cucumber features/core/workflow_evaluated_steps.feature` still passes (stored results unchanged)
- [x] 2.2 Update `CreateRemittances`: reviewable fail only when `created > 0 && missing > 0` (via `missing_remittance_commitments`), `changed_at` = newest remittance `created_at`, failing action Generate Remittances (`GENERATE_REMITTANCES_BTN` in `support.rb`), `refresh_action` → Recompute Call, `reviewable_failures = true`, and corrected `how`/`effects`/header comment, with ID comments (H1, E4, E5, H4, H6) (design card ②); verify in `bin/rails runner` that `.call` on a dev call at 11 of 12 returns `reviewable: true`
- [x] 2.3 Update `WorkflowEvaluator#judge_system`: stale-first branch for `reviewable_failures` checks with `review_note`; refresh action on stale steps; a reviewed outcome when the review is after the last invalidation and after `changed_at` (strict `>`); `reviewed_failure` message "Reviewed by <name>: <message> — <reason>"; only non-nil new keys merged into results; ID comments (H1, H2, E1–E3, E9, E12, E13) (design card ④, LLD › Review Summary); verify the existing `features/fund/capital_call_journey*.feature` still pass
- [x] 2.4 Update `WorkflowAcknowledge`: a system-step path when the stored `step_result` has `reviewable`, reason 1–250 chars ("A reason is required (max 250 characters)."), archive the step's active responses then create the response (state "Passed", note) in one transaction with `instance.lock!`, evaluate after commit; and `WorkflowInstancesController#acknowledge` passes `params[:note]`; ID comments (H1, H2, X1–X3, X5) (design card ③, LLD › Transactions); verify an acknowledge-step Mark reviewed still works on a dev call (Review email)
- [x] 2.5 Add `workflow_instances/_journey_review_form.html.erb` (toggle, `textarea` `required` `maxlength: 250`, Save posting to `acknowledge` in the journey frame) and render it in `_journey_panel` when `current[:reviewable] && policy(record).update?`, plus the `review_note` muted line (design card ⑤, D9); verify in the browser on a dev call at 11 of 12
- [x] 2.6 Update `docs/user_guides/capital_calls_user_guide.md`: the step 1 row (Generate Remittances, Mark reviewed with a reason, lapse rules), the Actions list (Generate Remittances), and an FAQ on deliberately leaving an investor out; verify `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/user_guide_lint.feature` passes
      (done: every rule passes for the Capital Calls guide; the one failing scenario is `report_builder_user_guide.md`
      "73 entries, 72 rendered", already failing on main since #1960, untouched here)
- [x] 2.7 Write `features/fund/capital_call_journey_review.feature` (header links business-rules.md §§ 1–2) covering H1–H6, E1–E15, X1–X5, including a query-budget scenario for the call page at 11 of 12; and `features/security/capital_call_journey_fixes_security.feature` covering X12–X16; each scenario with a `# <ID> — <path>` comment
- [x] 2.8 UI review: screenshot the journey panel at 11 of 12 (form closed and open), reviewed, and stale (with the note) beside `workflow_instances/_journey_panel` today; the form uses existing button styles and the note is a tooltip-style muted line, not a coloured box
- [x] 2.9 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_journey_review.feature`; fix every N+1 in this change's code
- [x] 2.10 Run `features/fund/capital_call_journey_review.feature`, `features/security/capital_call_journey_fixes_security.feature`, then (one at a time) `features/fund/capital_call_journey.feature`, `features/fund/capital_call_journey_ui.feature`, `features/fund/capital_call_journey_undo.feature`, `features/core/workflow_evaluated_steps.feature`, `features/core/investor_kyc_journey.feature`, `features/startup/kpi_report_journey.feature` green, each with `TEST_ENV_NUMBER=$RANDOM`; `bundle exec rubocop` on the modified files, before starting phase 3

## 3. Approve step per viewer

- [x] 3.1 Add `MakerCheckerPolicyMethods#approve_needs_role?` with an ID comment (E21, E22) (LLD › Method Contracts); verify it is true in `bin/rails runner` for an editor without the Approver role when the setting is off
- [x] 3.2 Set `approval_step: true` on the failing results of `ApproveCall` and `ApproveDistribution`; verify their stored step result carries the key on a dev call
- [x] 3.3 Add `maker_checker/_journey_approve_actions.html.erb` (Approve via `journey-action` clicking the menu's approve button; greyed Approve with `maker_checker_approve_disabled_reason`; greyed "Needs the Approver role"; Request approval posting to `polymorphic_path(record, action: :request_approval)`), pass `approve_partial:` from `capital_calls/_journey` and `capital_distributions/_journey`, and render it in `_journey_panel` when `current[:approval_step]` (design card ⑥, LLD › Review Summary); verify on a dev call as an approver and as an editor
- [x] 3.4 Write `features/fund/journey_approve_step.feature` (header links business-rules.md § 4) covering H9, H10, H11, E19–E22, X9–X11, each with a `# <ID> — <path>` comment
- [x] 3.5 UI review: screenshot the approve step for each role in the Role sweep beside the call page's Actions approve block; the greyed button and tooltip match the menu's
- [x] 3.6 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/journey_approve_step.feature`; confirm the panel adds no queries beyond the Actions menu's
      (done: no N+1 in this change's code; the shared maker-checker request mailer's per-recipient N+1s are listed, not edited.
      `MakerCheckerNotices.checkers` is now memoised per request in `ApprovalMakerCache`, so the call page runs 48 queries
      with or without the panel's approve options)
- [x] 3.7 Run `features/fund/journey_approve_step.feature`, `features/security/maker_checker_approval.feature` and `features/fund/capital_distribution_journey_ui.feature` green (one at a time, `TEST_ENV_NUMBER=$RANDOM`); `bundle exec rubocop` on the modified files, before starting phase 4

## 4. Notification Sent column

- [x] 4.1 Add `"Notification Sent; text-col" => "notification_sent; text-col"` to `CapitalRemittance::ADDITIONAL_COLUMNS`, a `COLUMN_HELP` entry, and `CapitalRemittanceDecorator#notification_sent` (`display_boolean`) (design card ⑧); verify the column appears in the Remittances tab's column picker on a dev call
- [x] 4.2 Write `features/fund/capital_remittance_notification_sent_column.feature` (header links business-rules.md § 5) covering H12 and E23, each with a `# <ID> — <path>` comment
- [x] 4.3 UI review: screenshot the remittance grid with the column beside `capital_remittances/_index`; Yes/No matches the Verified column's style
- [x] 4.4 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_remittance_notification_sent_column.feature`; fix every N+1 in this change's code
- [x] 4.5 Run `features/fund/capital_remittance_notification_sent_column.feature` and `features/fund/capital_remittance_bulk_notification_sent.feature` green, before the whole-change checks

## 5. Whole-change checks

- [x] 5.1 Coverage: every H/E/X ID in business-rules.md (H1–H12, E1–E23, X1–X16) has exactly one `# <ID> —` scenario in features/, and every such comment has an ID row (E9 is automated only; the QA checklist marks it N/A)
- [x] 5.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec bundler-audit` clean for the change (docs/security/feature_security_checklist.md)
- [x] 5.3 Post-deploy steps: write `post_deploy_steps/capital-call-journey-fixes.md` with `None — no migrations, flags or data fixes; the change applies to existing journeys as soon as the code is deployed`; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green
- [x] 5.4 Reconcile design.md with the build: add a "Changed during the build" table for any decision that changed, so design.md never contradicts the code
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off
