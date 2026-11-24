# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review** — when the phase adds or changes screens: screenshot each one next to the
> reference screen named in design.md's *Screen standards* and apply the UI self-review checklist
> (breadcrumbs, lazy tabs, Turbo streams, stats cards, filters, Actions dropdown, tooltips/help,
> full width); (b) **N+1 check** — run the phase's features under Prosopite and fix every N+1 in
> this change's code; (c) run the phase's Cucumber features green. Do not start the next phase
> until all three pass — fix the phase you're on rather than coming back later.

## 1. Offer, show and sort Portfolio Income on the holdings table

- [x] 1.1 In `AggregatePortfolioInvestment::ADDITIONAL_COLUMNS` add `"Portfolio Income; num-col" => "portfolio_income; num-col"` as the last entry, with an ID comment (`# H1 H3 offered as an optional column; E3 E5 not standard, so defaults and the transactions grid's related group are unchanged`) (lld.md [Method Contracts](lld.md#method-contracts), design [D1](design.md#d1-optional-column-not-standard)). Verify: `bin/rails runner 'p GridColumnOptions.new(AggregatePortfolioInvestment, Entity.first.id).flat.key?("Portfolio Income")'` prints `true`, and the same check for `PortfolioInvestment` on `"Aggregate portfolio investment.Portfolio Income"` prints `false`
- [x] 1.2 Add `"portfolio_income" => "Cash received from this holding (dividends, interest…): Actual cashflows only"` to `COLUMN_HELP` (design [D5](design.md#d5-add-a-heading-tooltip)). Verify: the heading tooltip shows in the holdings table in dev
- [x] 1.3 Add `portfolio_income` to the **second** `RansackerAmounts.new(fields: ...)` list and to `ransackable_attributes` (alphabetical), with an ID comment (`# H2 E2 sort by Portfolio Income`) (lld.md [Method Contracts](lld.md#method-contracts), design [D3](design.md#d3-sort-via-the-existing-money-ransacker)). Verify: `bin/rails runner 'p AggregatePortfolioInvestment.ransack(s: "portfolio_income desc").result.to_sql'` contains `portfolio_income_cents / 100.0 DESC`
- [x] 1.4 Run `bundle exec rubocop app/packs/funds/portfolios/models/aggregate_portfolio_investment.rb` and confirm no offences
- [x] 1.5 Confirm `features/step_definitions/portfolio_income_column_steps.rb` does not exist yet, then write it with the new steps listed in lld.md [Test Plumbing](lld.md#test-plumbing), reusing `grid_columns_inline_settings_steps.rb` and the portfolio setup steps; no comments in the step file. Verify: `bundle exec rubocop features/step_definitions/portfolio_income_column_steps.rb` is clean
- [x] 1.6 Confirm `features/fund/portfolio_income_column.feature` does not exist yet, then write it with one scenario per worked example **H1, H2, H3, E1, E2, E3, E4, E5, E6, X1** from [design.md › Worked examples](design.md#worked-examples), each preceded by a `# <ID> — <path>: …` comment line, and a header linking to design.md#worked-examples; shared setup Growth Fund I with Acme Robotics (Actual 12,50,000 + 2,50,000, Projected 5,00,000), Beta Foods (Actual 4,20,000), Gamma Health (none)
- [x] 1.7 UI review: screenshot the holdings table with Portfolio Income beside the unchanged `aggregate_portfolio_investments/_index` table (heading right-aligned, money formatted like FMV, tooltip present); no other screens changed
- [x] 1.8 N+1 check: truncate `log/prosopite.log`, run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/portfolio_income_column.feature`, read the log and fix every N+1 whose stack is in this change's code (list shared-code ones with call sites; never commit the log)
- [x] 1.9 Run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/fund/portfolio_income_column.feature` (Redis up on 6379; wait on the run's PID) until green, then regression-run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/grid_columns_inline_settings.feature features/security/grid_columns_inline_settings_isolation.feature features/fund/aggregate_portfolio_investments.feature features/fund/portfolio_investments_ag_grid.feature` green before the whole-change checks

## 2. Whole-change checks

- [x] 2.1 Coverage: the IDs in design.md's Worked examples (H1–H3, E1–E6, X1) equal the `# <ID> —` comments in `features/fund/portfolio_income_column.feature` — no ID without a scenario, no scenario without an ID
- [x] 2.2 Security checklist: each of the 24 rows in design.md's [Security](design.md#security) table is implemented as written and its test is green (or its `N/A — <reason>` still holds); `bundle exec brakeman` and `bundle exec bundler-audit` clean for the change (docs/security/feature_security_checklist.md)
- [ ] 2.3 Post-deploy steps: write `post_deploy_steps/portfolio-income-grid-column.md` from design.md's [Post-deploy steps](design.md#post-deploy-steps) (`None — firms opt in by adding the column; no flags, data fixes or messages`); run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green
- [ ] 2.4 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off
