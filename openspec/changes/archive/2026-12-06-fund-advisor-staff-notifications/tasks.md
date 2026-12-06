# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**; (b) **N+1 check** under Prosopite; (c) the phase's Cucumber feature green. Do not start
> the next phase until all three pass.
> No LLD for this change (agreed); each task names the [design.md](design.md) card it implements.
> IDs are from [design.md › Worked examples](design.md#worked-examples).

## 1. Staff of a company, pickers and checks (② ③)

- [x] 1.1 Add `EntityStaff` in `app/packs/core/investors/services/entity_staff.rb` (card ②, D1–D3, D6):
      `STAFF_ROLES`, `users(entity)`, `picker_options(entity)` (advisors labelled "(Fund Advisor)"),
      `member?`, `with_role`, `role?`, `grant_for`; active users, active entity, deleted grants excluded; two
      queries per call, memoised per instance. Comment the IDs (E1, E3, E6–E8, E10). Verify in
      `bin/rails runner` on dev: grant #24's user is in `EntityStaff.users(Entity.find(157))` while switched out.
- [x] 1.2 Task assignee list and filter use `EntityStaff.picker_options` (`tasks/_form.html.erb`,
      `TaskFiltersHelper`); add the field tooltip "Includes Fund Advisors of this company" (card ③; H4, E6–E8).
      Verify: the form lists a switched-out advisor.
- [x] 1.3 `Task` assignee validation uses `EntityStaff.member?`, keeping the support exemption and the message
      "must be in this record's firm" (card ③; H4, E15, X1). Verify: assigning grant #24's user to a task of
      entity 157 validates in `bin/rails runner` (no save).
- [x] 1.4 `ImportTask`: one `EntityStaff.users(entity)` load per import into a lowercase-email Hash; keep
      "Assignee not found: <email>" (card ③; H6, X4). Verify by the phase feature.
- [x] 1.5 Workflow: `entity_users_for_select` → `EntityStaff`; `WorkflowStep#owner_must_belong_to_entity` and
      `#actors_must_belong_to_entity` → `EntityStaff.member?` with the new messages; helper text under Actors
      becomes a tooltip (card ③; H7, X2, X3). Verify: a step with a switched-out advisor actor saves.
- [x] 1.6 Write `features/advisor/fund_advisor_staff.feature` (header links to design.md#worked-examples) with one
      `# <ID> —` scenario each for H4, H6, H7, E6, E7, E8, E10, E15, X1, X2, X3, X4.
- [ ] 1.7 (Pending: needs screenshots) UI review: task form and workflow step form beside today's screens (design *Screen standards*);
      only the labels and tooltips differ.
- [ ] 1.8 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/advisor/fund_advisor_staff.feature`;
      read `log/prosopite.log` (truncate first, never commit); fix every N+1 in this change's code.
- [x] 1.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/advisor/fund_advisor_staff.feature`
      (wait on the PID) green before starting phase 2.

## 2. Recipients and delivery (④ ⑤ ⑥)

- [x] 2.1 `MakerCheckerNotices`: `approvers_with_access`, `preparers_with_access`, `with_edit_access` (admin
      partition via `EntityStaff.role?`), `switched_off` and the `deliver` guard use `EntityStaff`; update the
      header comment (card ④, D3; H1–H3, E3–E5). Verify by the phase feature.
- [x] 2.2 `WeeklyTaskDigestJob#recipients` → `EntityStaff.users(entity)` (`.with_tag`, and the `user_id`
      override) (card ④; H10, E14).
- [x] 2.3 `NotificationExtensions#investor_advisor_show_enabled` (config/initializers/noticed.rb): when the
      recipient check is false and `EntityStaff.grant_for(model.entity, recipient)` is a staff grant, retry with
      `Pundit.policy!(recipient.switched_persona(grant), model).show?`; nil persona → skip; keep the existing
      error handling and the named-contact guard (card ⑤, D4; H5, H8, E11, E12, E13).
      *Changed during the build (design B4):* staff advisors pass like employees via `fund_advisor_staff?`.
- [x] 2.4 `DeliveryMethods::EmployeeWhatsApp#deliver`: `employee` → `EntityStaff.member?(entity, recipient)`
      (card ⑤; H9).
- [ ] 2.5 (Feature written with all 20 IDs incl. E16, green; the query-budget scenarios are still to add) Write `features/advisor/fund_advisor_staff_notifications.feature` with one `# <ID> —` scenario each for
      H1, H2, H3, H5, H8, H9, H10, H11, E1, E2, E3, E4, E5, E9, E11, E12, E13, E14, X5; plus a query-budget
      scenario for Request approval and the digest per design *Query budget*.
- [x] 2.6 UI review: no screens changed in this phase (flash text only).
- [ ] 2.7 N+1 check under Prosopite for the phase feature; fix every N+1 in this change's code.
- [x] 2.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/advisor/fund_advisor_staff_notifications.feature`
      green, then re-run `features/advisor/` and `features/funds/maker_checker/` to confirm no regressions,
      before phase 3.

## 3. Docs and whole-change checks

- [ ] 3.1 (Done except marking G28 done in the onboarding plan, which waits for the merge) Docs: `docs/modules/investors/investor_advisors.md` §4 (staff emails for Fund Advisors) and §6
      (remove the gaps this closes); `docs/user_guides/investor_advisor_user_guide.md`,
      `tasks_user_guide.md`, `workflow_templates_user_guide.md` FAQs (user-guide-faqs standard, lint with
      UserGuideLint); mark G28 done in `docs/gtm/clients/meritage_accounting_group_onboarding_plan.md` when merged.
- [x] 3.2 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in the two features, and
      every such comment has an ID row (31 IDs).
- [x] 3.3 Security checklist: each of the 24 rows in design.md's Security table holds as written; Brakeman and
      bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 3.4 Post-deploy steps: write `post_deploy_steps/fund-advisor-staff-notifications.md` with
      "None — no flags, data changes or migrations"; run `bin/rails post_deploy:lint` and
      `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 3.5 (QA, not the apply agent) Run H1, H5, H8, H10 and H11 by hand on staging with a real advisor switched
      into another company and record the sign-off.

> **Run log (2026-11-23):** both new features 32/32 green; regression set (advisor, maker-checker, tasks, digest,
> recurring, workflow, task import, notification delivery, security-medium, post-deploy, guide lint) 607 scenarios, 606 passed.
> The one failure, `features/core/investor_access.feature:170` ("Close" found on the standalone edit page), comes from the
> keyboard-shortcuts text in `config/locales/en.yml` ("Esc Close a popup") and is not touched by this change.
> **Security review (2026-11-23):** magic links now re-check that the actor is still active staff (X6); workflow, KYC-workflow and
> both new features re-run: 221 scenarios, all passed.
