# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**: when the phase adds or changes screens; (b) **N+1 check**: run the phase's
> features under Prosopite and fix every N+1 in this change's code; (c) run the phase's Cucumber
> features green. Do not start the next phase until all three pass.
>
> Run Cucumber with one worker only, logs under `tmp/`, Redis up on 6379.

## 1. Name lists: each investor once, at most 10 (design D1, D2)

- [x] 1.1 In `CapitalCallRuleContextProvider`, move `MAX_NAMES_IN_MESSAGE` (and its comment) above
      `private` and add private `capped_names(names)` (lld [Method Contracts](lld.md#method-contracts)).
      Verify: `bundle exec rubocop app/packs/funds/capital_calls/services/capital_call_rule_context_provider.rb`
      reports no `Lint/UselessConstantScoping`.
- [x] 1.2 Change `remittances_without_notices` to
      `capped_names(CapitalRemittance.where(id: missing_ids).order(:investor_name).distinct.pluck(:investor_name))`.
      Add a code comment naming E1/E2/E3 (lld [Queries and Indexes](lld.md#queries-and-indexes)).
      Verify: in the console, a call with 13 such investors returns 10 names + " and 3 more".
- [x] 1.3 Change `investors_without_notification_subscribers` to call `capped_names` (drop the inline
      `limit` / overflow code); comment E5. Verify: its output is unchanged for the existing scenarios.
- [x] 1.4 In `features/step_definitions/validation_rules.rb` add the three steps from lld
      [Test Plumbing](lld.md#test-plumbing). Bulk investors get their own `investor_entity`. Check first
      that no step with the same text exists.
- [x] 1.5 In `features/core/validation_rule_engine.feature`, under "CapitalCall rules", add one scenario
      each for **E1, E2, E3, E4**, each with a `# <ID> — …` comment line above it.
- [x] 1.6 UI review: no screens changed in this phase.
- [x] 1.7 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/validation_rule_engine.feature`
      (truncate `log/prosopite.log` first, never commit it); fix any N+1 in the provider.
- [x] 1.8 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/validation_rule_engine.feature`
      (wait on the PID) and confirm E1-E4 and the existing E5 scenario
      ("Only the investors with nobody subscribed are named, in name order") pass before starting phase 2.

## 2. Approve flash: at most 500 characters (design D3)

- [x] 2.1 In `CapitalCallsController`, add `APPROVE_FLASH_LIMIT = 500` above `approve`, with a comment
      on the 4 KB cookie session and X1/X3 (lld [Controllers, Params and Responses](lld.md#controllers-params-and-responses)).
- [x] 2.2 Apply `.truncate(APPROVE_FLASH_LIMIT)` to the blocked alert (`result.errors.to_s`), the success
      notice and the failure alert in `approve`. Verify: `bundle exec rubocop app/packs/funds/capital_calls/controllers/capital_calls_controller.rb` is clean and
      the JSON branches are untouched.
- [x] 2.3 Write `features/fund/capital_call_approve_long_warnings.feature` (check that the path is free first)
      with one scenario each for **H1, H2, X1, X2, X3**. Each scenario gets a `# <ID> — …` comment, and the
      file header links to design.md#worked-examples. Reuse `capital_call_journey_steps.rb` approve steps;
      add only the missing steps (override with long message / blocker severity, flash length, direct POST
      for X3).
- [x] 2.4 UI review: no screen layout changed. Take a screenshot of the H2 call page green bar to check
      that it reads cleanly.
- [x] 2.5 N+1 check: `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_approve_long_warnings.feature`;
      fix any N+1 in this change's code.
- [x] 2.6 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/capital_call_approve_long_warnings.feature features/fund/capital_call_journey_ui.feature features/fund/journey_approve_step.feature`
      green before the whole-change checks.

## 3. Whole-change checks

- [x] 3.1 Coverage: IDs H1, H2, E1-E5 and X1-X3 in design.md each have exactly one `# <ID> —` scenario in
      features/ (E5 is the existing subscribers scenario: add its ID comment), and every such comment has
      an ID row.
- [x] 3.2 Security checklist: each of the 24 rows in design.md's Security table holds as written;
      `bundle exec brakeman` and bundler-audit clean for the change (docs/security/feature_security_checklist.md).
- [x] 3.3 Post-deploy steps: write `post_deploy_steps/capital-call-approve-flash-overflow.md` with
      `None — code-only fix; calls approved during the bug are already correctly approved`. Run
      `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 3.4 Lint the mermaid diagrams in proposal.md and design.md with mermaid-cli (design instruction) and fix any failures.
- [ ] 3.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
