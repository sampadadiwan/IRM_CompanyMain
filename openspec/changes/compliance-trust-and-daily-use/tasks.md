# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with: feature file, UI review, N+1 check, green run.
> Do not start the next phase until all pass. Runs use `TEST_ENV_NUMBER=$RANDOM`, or `pcuc -n 4`, one at a time.
> `C` below means `features/funds/compliance`. LLD sections are named in brackets.

## 1. Trust

- [x] 1.1 Add the migration and edit `db/schema.rb` and `db/schema_test.rb` by hand [Schema Detail]; verify a fresh test database has the three columns and `idx_creg_review`.
- [x] 1.2 Store `failures` for limit, per-group, document and content checks [File Map ①]; verify existing `C/compliance_runs.feature` is green.
- [x] 1.3 `ComplianceFailures` with `changes_since` [Method Contracts]; verify with E1–E5, E11.
- [x] 1.4 `needs_action`, `reopen!`, and every open/overdue reader switched, including `FundDeadlines` [File Map ④]; verify with H4, E6, E16.
- [x] 1.5 Updater reopen rules, review-date job, record-time sweep, `current_for` [Background Jobs]; verify with H1, H3, E8, E9, E13–E15.
- [x] 1.6 Review date and classification rules, `drop!`, stale / seen / reason checks in decide [Transactions]; verify with X1–X6, E19, E20, E22, E54.
- [x] 1.7 Requests scope, `index`, `show`, `ComplianceRequestEffect`, Approvals pill, review popup, decided stream [Controllers]; verify with H5–H9.
- [x] 1.8 Digest per reader with links; reopened, stopped and rejected-with-reason lines; notices open their record; two mail views [File Map ⑦]; verify with H10–H12, X10.
- [x] 1.9 Register: Explained tab, reopen reason, review date column and filter, names on the item [File Map ④]; verify with H4, E10.
- [x] 1.10 `compliance:fill_accepted_results` with a dry run; verify that a second run finds nothing.
- [x] 1.11 Write `C/accepted_breaches.feature` (H1–H4, E1–E16, X1, X2), `C/approvals.feature` (H5–H9, E17–E23, E54, X3–X6), add H10–H12, E24–E26, X10 to `C/notifications_digest.feature` and X7–X9 to `features/security/compliance_tenant_isolation.feature`.
- [x] 1.12 UI review of Approvals, review popup, register, item, emails against design *Screen standards*.
- [x] 1.13 N+1 check under `PROSOPITE=1`; fix every N+1 in this change's code.
- [x] 1.14 Run the phase's features and the existing compliance features green; run the register list with `RUST=true` and report who drew it.

## 2. Daily use

- [x] 2.1 `ComplianceRoom` [Method Contracts]; verify with H13, H14, E28–E36, X11.
- [x] 2.2 Fund tab: urgent first, Room left column, Close to limit card; home grid counts [File Map ③]; verify on screen.
- [x] 2.3 `ComplianceFixLinks` and the failing names table on the item [File Map ②]; verify with H15, H16, E37–E40, X12.
- [x] 2.4 `ComplianceNeedsYou` and its card on Home [File Map ⑥]; verify with H17, H18, E41–E45.
- [x] 2.5 Close-to-limit digest line; verify with E27.
- [x] 2.6 Write `C/room_left.feature`, `C/failing_names.feature`, `C/needs_you.feature`; add E27 to `C/notifications_digest.feature` and X13, X14 to the security feature.
- [x] 2.7 UI review of Home, fund tab and item.
- [x] 2.8 N+1 check; query budget in design *Performance*.
- [x] 2.9 Run the phase's features green.

## 3. Help everywhere

- [x] 3.1 `ComplianceHelp`, help route, `_page_guide`, `_meanings`, `compliance_help.en.yml` from `mocks/help.html` [File Map ⑧]; verify each guide opens.
- [x] 3.2 "How this page works" on every page, hub pane and the fund tab; verify with H19, E46, E47.
- [x] 3.3 Missing tooltips on every screen in design card ⑧; verify with H20.
- [x] 3.4 Before-you-click popups for the nine actions; verify with H22.
- [x] 3.5 Write `C/on_screen_help.feature` (H19–H22, E46–E50, X15); add X16 to the security feature.
- [x] 3.6 Update `docs/user_guides/compliance_monitoring_user_guide.md` and its FAQ; verify with the user guide lint.
- [x] 3.7 UI review of every compliance screen at 1440 and 390 px.
- [x] 3.8 N+1 check.
- [x] 3.9 Run the phase's features green.

## 4. Assistants

- [x] 4.1 Four ontology files, `fund_deadline.yml` update, `compliance` area [File Map ⑨]; verify with E53.
- [x] 4.2 Five lookups, registered for MCP, record links and Jarvis [Security Detail]; verify with H23–H26.
- [x] 4.3 Five gold questions using demo data; verify the gold item lint.
- [x] 4.4 Write `features/ai/mcp_server/mcp_compliance_tools.feature` (H23–H26, E51, E52, X17), add E53 to `mcp_ontology.feature` and X18–X20 to the security feature.
- [x] 4.5 UI review: no screens changed in this phase.
- [x] 4.6 N+1 check.
- [x] 4.7 Run the phase's features green.

## 5. Whole-change checks

- [ ] 5.1 Match irm-rs: Explained tab, cards, overdue rule, counts, deadlines, new columns, header button; verify with `RUST=true` on `features/rust_lists/compliance_*.feature` and that "Answered by" says `rust`.
- [x] 5.2 Coverage: every H/E/X ID in business-rules.md has exactly one `# <ID> —` scenario in the new features, and the reverse.
- [x] 5.3 Security checklist: each of the 24 rows in design *Security* is met; Brakeman and bundler-audit clean for this change.
- [ ] 5.4 Write `post_deploy_steps/compliance-trust-and-daily-use.md`; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green.
- [ ] 5.5 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
