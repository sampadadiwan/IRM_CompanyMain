# Support agents: 14 fixes worth doing, with implementation briefs

Written 2026-12-07 from a code-reading review. Nothing here has been run; each brief names what to confirm first.

## How to use this file

- Each brief is one independent change. Do them in the order shown; do not combine them.
- Paths are relative to the repo root. `SA` means `app/packs/ai/support_agents`.
- Line numbers are approximate. Find the code by the quoted text, not the number.

## Rules for every brief

- Change only the files a brief names. If a fix seems to need another file, stop and report.
- Add inline comments on the steps inside each method you touch.
- Tests are Cucumber only, driven through the real screen. No RSpec, no `@rack_test`.
- Write the scenario, but do not run Cucumber unless told to. Never edit app code while a run is live.
- Do not commit. Leave the work in the working tree.
- Do not change `AccountEntry` or any other existing model's columns. None of these briefs needs a migration.
- On relations use `exists?` / `none?`, never `present?` / `blank?`.

## Order

```mermaid
flowchart TD
  subgraph S1[1. Safety: wrong data written or shown]
    B1[1 Portfolio report shared folder]
    B2[2 Remittance double apply]
    B3[3 KYC extractor blank overwrite]
    B4[4 Cancel: scope and stop]
  end
  subgraph S2[2. Truthful run results]
    B5[5 Blocked runs logged as success]
    B6[6 Readiness agents skip scheduled runs]
    B7[7 Stuck run blocks a schedule]
  end
  subgraph S3[3. Wrong answers]
    B8[8 Cash flow double buffer]
    B9[9 Deals report email crash]
    B10[10 Data quality report empty]
    B11[11 Blank KPI shell counts as submitted]
    B12[12 Presentation score without evidence]
    B13[13 Wrong agent's report on record pages]
    B14[14 KYC agent re-runs paid AML every time]
  end
  S1 --> S2 --> S3
  B5 --> B6
```

---

## 1. Portfolio report: stop using one shared folder for every firm

**Problem.** Every report generation downloads documents into `/tmp/test_documents` and every reader globs that folder.

**Worked example.**
- Fund A generates a report; Company X's board pack is downloaded to `/tmp/test_documents`.
- A Fund B user clicks Refine on one of their sections.
- The controller passes `document_folder_path: "/tmp/test_documents"`, so Company X's text goes into Fund B's prompt.
- After the fix each call reads only its own report's folder, in its own temp directory.

**Where the path is used (all five must change).**
- `app/packs/ai/ai_portfolio_reports/jobs/generate_section_content_job.rb` — `DOCUMENT_FOLDER_PATH`, used in `perform`, `download_folder_documents` and the download loop.
- `app/packs/ai/ai_portfolio_reports/controllers/ai_report_sections_controller.rb` — `document_folder_path: "/tmp/test_documents"`.
- `app/packs/ai/ai_portfolio_reports/services/section_content_generator.rb` — `Pathname.new('/tmp/test_documents')` in `find_documents`.
- `app/packs/ai/ai_portfolio_reports/services/chart_section_generator.rb` — `Pathname.new('/tmp/test_documents')`.
- `SA/services/portfolio_report_agent.rb` — reads `ctx[:document_folder_path]`; no change needed if callers pass the new path.

**Change.**
1. Add `app/packs/ai/ai_portfolio_reports/services/ai_report_documents.rb` with one class method:
   - `AiReportDocuments.with_local_copy(report) { |dir| ... }`.
   - It creates `Dir.mktmpdir("ai_report_#{report.id}_")`, downloads `report.folder.documents` into it, yields the path, and removes the directory in `ensure`.
   - Move the download loop from the job into it unchanged (same extension list, same filename sanitising).
   - When `report.folder` is nil, yield an empty directory.
2. In the job's `perform`, wrap the body in `AiReportDocuments.with_local_copy(report) do |dir|` and pass `dir` wherever `DOCUMENT_FOLDER_PATH` was used. Delete the constant.
3. Give `SectionContentGenerator` and `ChartSectionGenerator` a `documents_dir:` argument and use it in place of the literal. Update every caller (`grep -rn "SectionContentGenerator\|ChartSectionGenerator" app`).
4. In the controller, wrap the `PortfolioReportAgent.call` in `AiReportDocuments.with_local_copy(@report)` and pass `document_folder_path: dir`.
5. Finish with `grep -rn "test_documents" app lib` returning nothing.

**Do not.** Change prompts, section logic, or the 5,000-character cut.

**Test.** `features/ai/ai_portfolio_reports/`: two firms each with a report and a folder holding a document with a unique phrase. Generate firm A's report, then refine a section of firm B's report through the screen. Stub the LLM to echo its prompt; assert B's section does not contain A's phrase.

---

## 2. Remittance reconciliation: do not auto-apply two deposits against one due amount

**Problem.** `score_deposits` classifies every deposit against `candidate.due_amount` as loaded at the start. Two deposits for the same remittance are both "within tolerance".

**Worked example.**
- LP owes 1,00,00,000. The statement has two credits of 1,00,00,000 from the LP's KYC account, with different bank references.
- Today: both rows are Exact; with `auto_apply_exact` on, two payments are created (2 Cr against 1 Cr due).
- After: row 1 is Exact. Row 2 is scored against a remaining due of 0, becomes an overpayment, and lands in Needs review.

**Files.** `app/packs/funds/capital_remittances/services/remittance_reconciliation_agent.rb`.

**Change.**
1. In `score_deposits`, before the loop: `remaining_due = {}` (keyed by remittance id).
2. Pass it to `apply_resolved_identity(deposit, identity, remaining_due)`.
3. In `apply_resolved_identity`, replace `due_amount = candidate.due_amount.to_f` with `due_amount = remaining_due.fetch(candidate.id) { candidate.due_amount.to_f }`.
4. After `classify_amount`, when `deposit["amount"]` is present: `remaining_due[candidate.id] = [due_amount - deposit["amount"].to_f, 0].max`.
5. Confirm (read the code below `deposit["amount_status"] = ...`) that `:overpaid` puts the row in the `needs_review` tier. If it does not, stop and report.
6. In `apply_exact_matches`, before calling `RemittanceDepositPaymentApplier` for a deposit whose `reference_no` starts with `SYN-`: if a `CapitalRemittancePayment` already exists on the same remittance with the same `amount_cents` and `payment_date`, do not apply. Set `payment_status` to `"needs_review"` and add the reasoning line "a payment of the same amount and date is already recorded — confirm this is a second payment".

**Do not.**
- Change `reference_no_for`. Existing payments carry the current `SYN-` values; changing the formula would make old statements re-apply.
- Add the amount check inside `RemittanceDepositPaymentApplier`. A reviewer's manual Confirm of an overpayment must keep working.
- Edit the "never creates a duplicate" wording in the run modal.

**Test.** `features/ai/capital_remittance_reconciliation_agent.feature`: upload a statement with two equal credits for one investor, auto-apply on. Assert one payment exists and the second row shows under Needs review with the overpayment reason. Second scenario: a statement without a Tran Id column uploaded twice with one extra row inserted above the deposit; assert still one payment.

---

## 3. KYC doc extractor: never write a blank or "not found" answer over real data

**Problem.** `extract_and_populate` writes `extracted[target_field].to_s.strip` whatever it is. With `overwrite_mode: "always"` that replaces a good value.

**Worked example.**
- Investor's `bank_account_number` is `50100123456789`. The uploaded statement is blurred.
- The model returns `{"bank_account_number": "Not visible"}`.
- Today: the field becomes "Not visible", saved with `validate: false`, and the flash says "Extracted 1 field(s)".
- After: the field is untouched and the result says "Could not read Bank account number from 'Bank Statement'".

**Files.**
- `SA/services/kyc_doc_extractor_agent.rb` (the loop `extractable_rules.each do |rule|`).
- `app/packs/core/investor_kycs/controllers/investor_kycs_controller.rb` (the flash built from `ctx[:results]`, near "check server logs").

**Change.**
1. Add a private method `usable_value?(value)`: false when blank or when it matches `/\A(n\/?a|null|nil|none|unknown|not\s+(visible|found|available|provided|applicable)|-+)\z/i`.
2. In the loop, when the value is not usable: do not call `write_field`; append `{ status: :not_found, field: target_field, message: "Could not read this from '#{doc_label}'." }`.
3. Leave the `:extracted` branch as it is for usable values.
4. In the controller, count `:not_found` separately and replace the "check server logs" text with "N field(s) could not be read — please enter them manually".

**Do not.** Add format validators per field, or move the call to a job, in this change.

**Test.** `features/ai/support_agents/`: KYC with an existing account number, agent in "always" mode, LLM stubbed to return "Not visible". Click the extract button; assert the screen still shows the old number and the new message.

---

## 4. Cancel: scope it to the agent, and make it stop the run

**Problem (two parts).**
- `support_agents#cancel` loads `SupportAgentReport.find(params[:report_id])`. Any company admin can cancel any firm's report by id.
- `SupportAgentService#cancelled?` exists but nothing calls it. The badge says Cancelled while the job keeps running.

**Worked example.** A user starts a 40-company scoring run by mistake and clicks Cancel. Today all 40 are scored and emails go out. After: the run stops before the next step and history shows "Cancelled by <user>".

**Files.**
- `SA/controllers/support_agents_controller.rb` (`def cancel`).
- `SA/services/support_agent_service.rb` (`mark_step_running`).
- `SA/jobs/support_agent_job.rb`, `SA/jobs/agent_scheduler/agent_runner_job.rb`.

**Change.**
1. Controller: `report = SupportAgentReport.find_by!(id: params[:report_id], support_agent_id: @support_agent.id)`.
2. Base service: add `class Cancelled < StandardError; end`.
3. `mark_step_running(report, step_id)`: first line `raise Cancelled, "Cancelled by user" if cancelled?(report)`. `cancelled?` reloads the report, which is safe here because every earlier step already saved.
4. `SupportAgentJob`: inside the per-target `begin`, add `rescue SupportAgentService::Cancelled` **above** `rescue StandardError`. In it: no error toast, no error entry; `execution_log.mark_failed!("Cancelled by user")` and `return`.
5. `AgentRunnerJob#process_single_target`: same rescue above `rescue StandardError`, re-raise; in `perform` rescue `Cancelled` before `StandardError`, call `@execution_log.mark_failed!("Cancelled by user")` and do **not** call `handle_failure` (no retry, no failure email).

**Known limit to leave alone.** A step with its own `rescue StandardError` swallows the first raise; the next step's `mark_step_running` raises again.

**Test.** `features/ai/support_agents/`: (a) start a run, click Cancel, assert a later step never shows as succeeded and history shows "Cancelled by user"; (b) logged in as firm B's admin, post cancel for firm A's report id through firm B's agent and assert firm A's report is still running.

---

## 5. A run that stopped at a failed check must not be logged as success

**Problem.** Both jobs call the agent and ignore the returned result. Only `run_batch` checks `result.failure?`.

**Worked example.**
- Call Notice run on "Call 3"; 6 LPs have unverified KYC, so step 2 returns `false`.
- Today: toast "CallNoticeAgent processed CapitalCall 'Call 3' successfully"; history "1 processed".
- After: toast "Call Notice Agent: Call 3 needs attention — View"; history "0 processed · 1 need attention".

**Important design point.** A stopped pipeline is a finding, not a crash. It must not go into `errors`, because for scheduled runs "all errors" triggers retries and the "our technical team has been notified" email. Use a third bucket.

**Files.**
- `SA/jobs/support_agent_job.rb` (the lines `support_agent.agent.call(...)` / `.wtf?(...)`, and the toast text below them).
- `SA/jobs/agent_scheduler/agent_runner_job.rb` (`process_single_target`, `execute_agent`, `build_execution_result`).
- `SA/models/agent_execution_log.rb` (`build_summary`).
- `SA/helpers/support_agents_helper.rb` (`normalized_result_summary`) and `SA/views/support_agents/_execution_history_tab.html.erb`.
- `SA/views/agent_scheduler_mailer/agent_success.html.erb`.

**Change.**
1. `build_summary(total:, processed:, errors: [], blocked: 0)`: add `summary[:blocked] = blocked` when positive.
2. `SupportAgentJob`: capture `result = ...call/wtf?`. If `result.failure?`, add the target to a new `blocked` array (not `successes`, not `errors`) and send a `"warning"` toast: `"#{support_agent.name}: #{target_name} needs attention"` plus a link to `support_agent_path(support_agent)`. Pass `blocked: blocked.size` to `build_summary`.
3. Fix the two existing toasts on the same lines so they stop printing class names:
   - success: `"#{support_agent.name} finished for #{target_name}"`;
   - error: `"#{support_agent.name} could not finish for #{target_name}: #{e.message.truncate(150)}"`.
4. `AgentRunnerJob#process_single_target`: capture the result; return `{ success: true, blocked: result.failure?, ... }`. In `build_execution_result` count `blocked` and pass it to `build_summary`. Status stays `:completed` (no retry).
5. `normalized_result_summary`: return `:blocked` too (default 0). In the history tab, after "processed", show `· N need attention` in `text-warning` when positive.
6. Success email: replace `<%= @execution_log.result_summary %>` (it prints a Ruby hash) with "N processed, N need attention, N failed" from `normalized_result_summary`. Add `helper SupportAgentsHelper` to the mailer if the helper is not available there.

**Do not.** Change what makes a step return `false` in any agent.

**Test.** `features/ai/support_agents/`: run Call Notice from a capital call page with one unverified KYC. Assert the warning toast text and the "need attention" line in Execution History.

---

## 6. Call Notice and Distribution Readiness must actually check on scheduled and batch runs

**Do brief 5 first.**

**Problem.** Every step begins `report = ctx[:support_agent_report]` then `return true unless report`. Only the step-UI run passes a report, so scheduled and batch runs skip every check.

**Worked example.** A daily schedule over 40 calls logs "40 processed" having checked nothing. After: each call gets a report, and history shows "34 processed · 6 need attention".

**Files.** `SA/services/call_notice_agent.rb`, `SA/services/distribution_readiness_agent.rb` (`initialize_agent` in each).

**Change.** In each `initialize_agent`, straight after `super`:

```ruby
# Scheduled and batch runs arrive without a report; create one so the checks below run
ctx[:support_agent_report] ||= initialize_report_with_steps(
  ctx, model: ctx[:target], support_agent: @support_agent, user_id: ctx[:user_id]
)
```

Leave every `return true unless report` guard in place; they are now always satisfied.

**Also narrow `targets` (decided 2026-12-07).** Today `targets` returns every call or distribution the firm ever made. A fund has one call in flight at a time, so a scheduled or "Run Now" run covers only the latest one per fund, and only while it is still open.

- `CallNoticeAgent#targets(entity_id)`:
  1. `latest_ids = CapitalCall.where(entity_id: entity_id).group(:fund_id).maximum(:id).values`
  2. return `CapitalCall.where(id: latest_ids).where(due_date: Time.zone.today..)`
- `DistributionReadinessAgent#targets(entity_id)`:
  1. `latest_ids = CapitalDistribution.joins(:fund).where(funds: { entity_id: entity_id }).group(:fund_id).maximum(:id).values`
  2. return `CapitalDistribution.where(id: latest_ids, completed: false)`
- Both must return a relation, not an array (callers use `.where`, `.many?` and `.count` on it).
- A fund whose latest call is past its due date, or whose latest distribution is completed, contributes nothing. Do not fall back to an older one.
- Running the agent from a specific call's or distribution's page is unaffected; that path passes the record itself and never calls `targets`.

**Worked example for the scope.** Fund I has Call 4 (due last March) and Call 5 (due next week); Fund II's only call was due last year. A scheduled run checks Call 5 only.

**Test.** `features/ai/agent_scheduler/`: a fund with an old call past its due date and a new call due next week, one unverified KYC on each. Schedule the Call Notice agent and trigger the run. Assert the new call's page shows a blocked report with the KYC step failed, and the old call's page shows no report.

---

## 7. A run that died must not block its schedule for good

**Problem.** `SchedulerPollingJob#process_schedule` returns early while any log for the schedule is `queued` or `running`. If a deploy kills the worker, the log stays `running` and the agent never runs again, with no message.

**Files.** `SA/jobs/agent_scheduler/scheduler_polling_job.rb`.

**Change.**
1. Add `STALE_AFTER = 6.hours`.
2. At the top of `perform`, before the `AgentSchedule.due` loop:
   - `AgentExecutionLog.active.where(created_at: ...STALE_AFTER.ago).find_each do |log|`
   - `log.mark_failed!("Run did not finish within 6 hours (the worker stopped). It will run again at the next scheduled time.")`
   - `AgentFailureNotifier.new(log).notify_failure`, wrapped in `rescue StandardError` that only logs.
3. Do not enqueue a retry from here.

**Test.** `features/ai/agent_scheduler/`: given a schedule whose last log is `running` and 7 hours old, when the polling job runs, then Execution History shows that run as Failed with the message and a new run is queued.

---

## 8. Cash flow: the recommended call adds the buffer twice

**Problem.** `net_position` already subtracts the buffer, then the call adds it again.

**Worked example.** Cash 100, investments 150, expenses 20, buffer 30.
- Net = 100 − 150 − 20 − 30 = **−100**. Calling 100 leaves exactly the 30 buffer.
- Today the report says call **130**. After: **100**.

**Files.**
- `SA/services/cash_flow_assistant_agent.rb`: `recommended_call: net_position.negative? ? (net_position.abs + buffer) : 0`.
- `SA/tools/cash_flow_stress_scenario_tool.rb`: `adj_call = adj_net.negative? ? (adj_net.abs + buffer) : 0`, and the matching baseline call if it is computed the same way.

**Change.** Use `net_position.abs` / `adj_net.abs`. Update the comment above each line to state the formula.

**Test.** `features/ai/cash_flow/`: a fund with the numbers above; run the agent; assert the Fund Reports tab shows a recommended call of 100.

---

## 9. Deals report email fails whenever a deal has a task due

**Problem.** `SA/views/deals_report_mailer/send_report.html.erb` calls `t.title` on `Task` in two places. `Task` has no `title`; its text is `display_details`. The mail job raises after the agent step has already reported "Queued for N recipient(s)".

**Change (that one view only).**
- Both `"#{h t.title} — ..."` become `"#{h t.display_details.truncate(80)} — ..."`.
- Both `Date.today` become `Time.zone.today`.

**Test.** `features/ai/support_agents/`: a deal with one task due in 3 days and one overdue. Run the Deals Report agent from its page; assert the email is delivered and its body contains both task texts.

---

## 10. Data Quality: the saved report is always empty

**Problem.**
- Issues are built as `{ "name" => ..., "reason" => ... }` with no `message`.
- The base `generate_progress_reports` deletes any issue whose `issue[:message]` is blank, so all of them go.
- The health score and check results are never written to the report.
- The method's last line is `finalize_report(...) if report`, which returns `nil` on scheduled runs and ends the pipeline on the failure track.

**Worked example.** Fund A has 12 over-collected commitments. The email says 33%. The saved report holds empty arrays and "completed". After: the report lists 12 rows and stores `health_score: 33`.

**Files.**
- `SA/services/data_quality_agent.rb` (every place that builds an issue hash, and `generate_progress_reports`).
- `SA/views/support_agent_reports/_support_agent_report.html.erb` (`issue_keys`).

**Change.**
1. In each issue hash keep `"name"` and `"reason"` (the mailer reads them) and add `message: "<name>: <reason>"`, `severity: :warning`, `type: :<check_name>`.
2. Replace the body of `generate_progress_reports` so it:
   - calls `super`, then takes `saved = ctx[:support_agent_report]`;
   - sets `saved.json_fields["health_score"]` and `saved.json_fields["check_results"]`, calls `json_fields_will_change!` and `save!`;
   - marks the step and finalises only `if report`;
   - returns `true` on the last line.
3. In the partial, add the Data Quality issue keys to `issue_keys`. Read `ctx[:issues]` in the agent for the exact names (`commitment_issues`, `fx_issues`, and the valuation key).

**Do not.** Change the checks, the score formula, or the email.

**Test.** `features/ai/support_agents/`: a fund with one commitment collected above committed. Run the agent; open the report on screen; assert the row and its Warning badge are shown.

---

## 11. Portfolio Company agent: a blank KPI request is not "KPIs submitted"

**Problem.** `check_kpi_submission` takes any `KpiReport` whose `as_of` falls in the period. The empty shell created to ask the company for data (status `shell_created` or `link_sent`) counts.

**Worked example.** A shell dated 30 Sep is created to request Q3 data. Today: "Q3 2026 KPIs submitted", KPI ✓, no reminder. After: "Q3 2026 KPIs requested, not yet submitted" as a blocking issue, and the reminder goes out.

**Files.** `SA/services/portfolio_company_agent.rb` (the query `portfolio_company.portfolio_kpi_reports.where(as_of: ...)`).

**Confirm first.** `KpiReport.status` values are `shell_created, link_sent, draft_saved, submitted, reviewed`. Check `db/schema.rb` for the column default; reports entered by the fund itself may have `NULL` status and must still count.

**Change.**
1. Split the query:
   - `in_period = portfolio_company.portfolio_kpi_reports.where(as_of: period_start..period_end)`;
   - `kpi_report = in_period.where("status IS NULL OR status IN (?)", %w[submitted reviewed]).order(as_of: :desc).first`;
   - `requested = kpi_report.nil? && in_period.where(status: %w[shell_created link_sent draft_saved]).exists?`.
2. When `kpi_report` is nil and `requested` is true, use the message "#{period_label} KPIs requested, not yet submitted". Severity stays `:blocking`.
3. In the three messages, replace raw `#{kpi_report.as_of}` / `#{period_start}` with `I18n.l(date)`, and drop the "(as_of: …)" wording.

**Test.** `features/ai/support_agents/`: a portfolio company with only a `link_sent` report in the period. Run from the investor page; assert the KPI step fails and the new message shows.

---

## 12. Presentation Analyst: no score without evidence

**Problem.** `compute_scores` runs even with one deck, or after the comparison failed. An empty tracker scores 50 and the other three dimensions start at 100, giving **83 / B+**.

**Worked example.** A company with one deck shows "83 · B+" and is counted under High Accountability. After: no score, and a note "Not enough history to score — needs at least 2 periods".

**Files.** `SA/services/presentation_analyst_agent.rb` (`compute_scores`).

**Change.** Directly after the existing `unless scoring_enabled?` block, add a second guard that mirrors it:
- condition: `records.to_a.size < 2 || !flags.is_a?(Hash) || flags.empty?` (move the `flags` / `records` assignments above it);
- `ctx[:score] = nil`;
- `mark_step_skipped(report, :compute_scores, message: "Not enough history to score") if report`;
- append an `analysis_issues` entry `type: :info, severity: :success` with message "Not enough history to score — needs at least 2 periods" (or "Comparison did not complete, so no score was given" when there are 2+ records);
- `return true`.

**Why this is safe.** The scoring-disabled path already stores `ctx[:score] = nil`, so the views handle a missing score.

**Confirm.** Open `SA/views/support_agents/_presentation_report_row.html.erb` and check a nil score renders a dash, not "0". If it prints a number, stop and report.

**Test.** `features/ai/support_agents/`: a company with one presentation; run the agent; assert no grade is shown and the note appears.

---

## 13. Record pages must show their own agent's report

**Problem.** `WithSupportAgent` declares `has_one :support_agent_report, as: :owner`, with no agent filter. An investor can have reports from four agents; the page shows whichever the database returns.

**Worked example.** The Note Summarizer ran on a company before its first compliance run. The investor page shows "0 Missing KPIs / 0 Missing Valuations" from the note report while the dashboard shows three blocking issues.

**Files.**
- `app/packs/core/investors/models/investor.rb`, `app/packs/core/investor_kycs/models/investor_kyc.rb`.
- `app/packs/core/investors/views/investors/_portfolio_company_agent.html.erb` (line 2).
- `app/packs/core/investor_kycs/views/investor_kycs/_kyc_onboarding_agent.html.erb` (line 3).
- `app/packs/core/investors/controllers/investors_controller.rb` (`report_detail`).

**Change.**
1. On `Investor` add:
   ```ruby
   # Latest compliance report only; other agents also store reports against an investor
   has_one :portfolio_company_agent_report,
           -> { latest_only.joins(:support_agent).where(support_agents: { agent_type: "PortfolioCompanyAgent" }) },
           as: :owner, class_name: "SupportAgentReport"
   ```
2. On `InvestorKyc` add `kyc_onboarding_agent_report` the same way with `"KycOnboardingAgent"`.
3. In the two partials, read the new association in place of `support_agent_report`.
4. In `report_detail`, use `@investor.portfolio_company_agent_report`.
5. `grep -rn "support_agent_report" app --include='*.rb' --include='*.erb'`. Where a list preloads `:support_agent_report` for one of these two partials, preload the new association instead. Leave every other use unchanged.

**Do not.** Remove or alter the existing `has_one :support_agent_report`.

**Test.** `features/ai/support_agents/`: an investor with a Note Summarizer report and a blocked Portfolio Company report. Open the investor page; assert the cards show the blocked counts.

---

## 14. KYC agent: run the paid AML check once, not on every clean run

**Problem.** `trigger_aml_if_complete` enqueues `GenerateAmlReportJob` whenever the KYC has no blocking issue. The job calls the AML provider every time. Nothing remembers an earlier run.

**Worked example.**
- 200 completed, clean, not-yet-verified KYCs on a daily schedule.
- Today: 200 paid AML calls every day, and one arbitrary employee gets 200 "Generating AML Report(s)" alerts.
- After: each KYC is screened once. Day 2 shows the step as skipped: "AML already run on Aug 19, 2026 — status: No Match".
- If the investor's name is then corrected from "Rajesh Kumar" to "Rajesh K Kumar", the next run screens again, because the old result covered a different name.

**Rules (decided 2026-12-07).**
1. No AML report yet: run it.
2. Already run and nothing relevant changed: skip.
3. Screened identity changed (name, PAN, or the additional AML names): run again.
4. `investor_kyc.aml_manual_override` is true: never run automatically. A person has decided.
5. Optional age limit: agent setting `aml_recheck_days`. Blank (the default) means no periodic re-run.

**Files.** `SA/services/kyc_onboarding_agent.rb` (`trigger_aml_if_complete`) only.

**How to tell what was screened.** `AmlApiResponseService#get_response` appends each request to `aml_report.request_data`, keyed by a timestamp string. The body holds `data.search_term` (the name) and, when the PAN is valid, `data.filters.pan_number`. After a database round trip all keys are strings.

**Change.**
1. Add a private method `aml_skip_reason(investor_kyc)` that returns a String when AML must be skipped, or `nil` when it must run:
   - return `"AML status was set manually"` if `investor_kyc.aml_manual_override`;
   - `main = investor_kyc.aml_reports.where(custom_name: [nil, ""]).order(:id).last`;
   - return `nil` if `main.nil?` or `main.request_data.blank?` (never screened);
   - `last_body = main.request_data.max_by { |time, _| Time.zone.parse(time) }.last`;
   - return `nil` if `last_body.dig("data", "search_term").to_s.strip.casecmp?(investor_kyc.full_name.to_s.strip) == false`;
   - compare PAN the same way the service does: take `investor_kyc.PAN`, treat it as blank unless it matches `/\A[A-Z]{5}\d{4}[A-Z]\z/` when upcased; return `nil` if it differs from `last_body.dig("data", "filters", "pan_number").to_s`;
   - additional names: parse `investor_kyc.custom_fields["additional_aml_report_attributes"]` (comma-separated; the name is the first part of each entry — copy the parsing from `GenerateAmlReportJob#parse_attributes`); return `nil` if any name has no `aml_reports` row with that `custom_name`;
   - age: `days = @support_agent.json_fields["aml_recheck_days"].to_s`; if it matches `/\A\d+\z/` and is positive and `main.updated_at < days.to_i.days.ago`, return `nil`;
   - otherwise return `"AML already run on #{I18n.l(main.updated_at.to_date)} — status: #{investor_kyc.aml_status.presence || 'pending'}"`.
2. In `trigger_aml_if_complete`, inside the existing "no blocking issues" branch and before `GenerateAmlReportJob.perform_later`:
   - `reason = aml_skip_reason(investor_kyc)`;
   - when present: append `{ message: reason, type: "skipped" }` to `report.json_fields["aml_report"]`, save, `mark_step_skipped(report, :trigger_aml_if_complete, message: reason) if report`, and `return true`.
3. Requestor: replace `employee = investor_kyc.entity&.employees&.active&.first` with the user who started the run when there is one (`User.find_by(id: ctx[:user_id])`), falling back to the first active employee only for scheduled runs. Keep the existing "no active employee" guard for that fallback.
4. Add `aml_recheck_days` to the agent's toggle documentation in `LONG_DESCRIPTION`, one line.

**Do not.**
- Change `GenerateAmlReportJob`, `AmlApiResponseService` or `AmlReport`.
- Add a column or a migration.
- Change the manual "Generate AML" button on the KYC page; a person may always re-run on purpose.

**Test.** `features/ai/support_agents/` (AML provider stubbed, counting calls):
- Clean KYC, run the agent twice from the KYC page. Assert one provider call and that the second run's AML step shows "AML already run on …".
- Change the KYC's full name through the edit screen, run again. Assert a second provider call.
- Set a manual AML status through the override screen, run again. Assert no further call and the "set manually" message.

---

## Left out on purpose

These are real, but each needs a design decision first, so they are not small-model tasks.

- **One report row per run.** It fixes "previous run" logic in five agents, but changes how every tab queries reports.
- **Shared LLM helper** (schema, fresh chat per document, evidence quote, cost log). Twenty-two call sites.
- **One status vocabulary and one issue shape** across tabs, emails and toasts.
- **RTA "as of statement date" units, email digests per entity, score arithmetic in Ruby.** Each changes numbers users already see.
