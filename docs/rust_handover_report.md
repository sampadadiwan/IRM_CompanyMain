# Which list requests reached Rails in a full Rust run (25 Dec 2026)

Run: `RUST=true pcuc -n 4`, every feature folder except `features/ai`. 10,555 scenarios in 4 h 8 min. IRM `56aaa8879d`, irm-rs `3c83063`.

## Key terms
| Term | Meaning |
|---|---|
| Handover | Rust receives a request and passes it to Rails |
| Rust list path | A page that has a list route in irm-rs `config/routes.rs` |
| Format guard | Rust hands over because the request asks for something other than a normal page |

```mermaid
flowchart LR
  B[Browser] --> R{irm-rs}
  R -->|list it can draw: 2657| A[Rust answers]
  R -->|handover: 962| W[Rails answers]
```

`@rack_test` scenarios call Rails directly and are not counted.

## Totals on Rust list paths
| Why Rails answered | Requests |
|---|---|
| User types Rails handles (investor logins stay on Rails, decided) | 675 |
| Unsupported view, filter or list variant | 240 |
| Format guard, not yet checked | 47 |

The "user types" message also covers staff who have not accepted terms. The users behind it were only spot-checked.

## Unsupported views and filters
| Hits | List | Why Rails answered | Example scenario | Being ported |
|---|---|---|---|---|
| 36 | `/tasks` | The Tasks list does not support 'board' yet. | `features/core/task_board.feature:20` | Yes |
| 35 | `/investments` | The Investments list does not support 'portfolio_company_id' yet. | `features/startups/captable_sample_uploads.feature:13` |  |
| 28 | `/kpi_reports` | The KPI Reports list does not support 'grid_view' yet. | `features/startups/kpi_chart_settings.feature:19` |  |
| 17 | `/deals` | The Deals list does not support a list with no deals yet. | `features/startups/deals/deal_list_view_customizations.feature:6` |  |
| 16 | `/notes` | `touch_point_id` (no reason logged) | `features/core/lp_crm.feature:50` | Yes |
| 15 | `/incoming_emails` | The Incoming Emails list does not support anything but a record's own tab yet. | `features/integrations/email_filing/needs_filing.feature:28` |  |
| 9 | `/portfolio_investments` | The Portfolio Investments list does not support 'ag' yet. | `features/funds/ag_grid_date_locale.feature:23` |  |
| 6 | `/investment_instruments` | `portfolio_company_id` (no reason logged) | `features/core/regulatory_custom_fields.feature:59:34` | Yes |
| 6 | `/deals` | The Deals list does not support 'view' yet. | `features/startups/deals/deal_index_grid_view.feature:7` |  |
| 6 | `/kpi_reports` | The KPI Reports list does not support 'budget_view' yet. | `features/startups/kpi_budget_view_month.feature:20` |  |
| 6 | `/events` | The calendar for this user is not supported yet. | `features/rust_lists/events.feature:7` | Yes |
| 6 | `/events` | The calendar with that `owner_type` is not supported yet. | `features/core/events.feature:65` | Yes |
| 5 | `/investors` | `multi_portfolio_dashboard` (no reason logged) | `features/core/dashboard_widget_inline_settings_refresh.feature:53` |  |
| 5 | `/capital_commitments` | The Capital Commitments list does not support a user without the list's own permission yet. | `features/funds/lp_portfolio/lp_portfolio_view_setting.feature:24` |  |
| 5 | `/incoming_emails` | The Incoming Emails list does not support 'q' yet. | `features/integrations/email_filing/needs_filing.feature:39` |  |
| 4 | `/events` | The calendar with that `embedded` is not supported yet. | `features/core/quick_capture_live_refresh.feature:36` | Yes |
| 3 | `/capital_commitments` | The Capital Commitments list does not support 'ag' yet. | `features/core/grid_columns_inline_settings_panel.feature:166` |  |
| 3 | `/portfolio_investments` | The Portfolio Investments list does not support the column 'aggreg ... [21 chars cut] ... ent.investment_instrument_name' yet. | `features/core/custom_grid_view_portfolio.feature:17:5` | Yes |
| 2 | `/portfolio_investments` | The Portfolio Investments list does not support 'show_grouped' yet. | `features/core/multiple_portfolio_dashboard.feature:11` |  |
| 2 | `/documents/folder` | The folder documents frame does not support a record without a folder yet. | `features/core/quick_capture_documents.feature:82` |  |
| 2 | `/tasks` | The Tasks list does not support 'investor_id' yet. | `features/core/task_list_filters.feature:32` |  |
| 2 | `/fund_ratios` | The Fund Ratios list does not support 'scenarios' yet. | `features/funds/currency_dropdown_visibility.feature:10` |  |
| 2 | `/account_entries` | The Account Entries list does not support a blank fund yet. | `features/funds/ledger/account_entries_fund_required.feature:23` |  |
| 2 | `/capital_remittances` | The Capital Remittances list does not support the column 'tracking_committed_amount' yet. | `features/core/custom_grid_view_other_records.feature:18:6` | Yes |
| 2 | `/documents` | The Documents list does not support 'hint' yet. | `features/funds/capital_calls/capital_call_journey_ui.feature:98` |  |
| 2 | `/reports` | (no reason logged) | `features/rust_lists/reports.feature:30` |  |
| 2 | `/tasks` | the update? of the Entity a record is on | `features/security/list_scope_fixes.feature:25` |  |
| 1 | `/notes` | The Notes list does not support a user without the list's own permission yet. | `features/core/lp_crm.feature:34` |  |
| 1 | `/fund_ratios` | The Fund Ratios list does not support this sort yet. | `features/funds/ledger/fund_ratio.feature:226` |  |
| 1 | `/documents` | The Documents list does not support the Folders tree, a search or  ... [27 chars cut] ... e but a company admin of a firm yet. | `features/rust_lists/documents.feature:42` |  |
| 1 | `/portfolio_investments` | The Portfolio Investments list does not support the column 'instrument_name' yet. | `features/core/custom_grid_view_portfolio.feature:28:19` | Yes |
| 1 | `/documents` | The Documents list does not support 'template' yet. | `features/funds/xfund.feature:106:90` |  |
| 1 | `/valuations` | The Valuations list does not support 'timeseries' yet. | `features/funds/currency_dropdown_visibility.feature:48` |  |
| 1 | `/aml_reports` | The AML Reports list does not support anything but a KYC's own tab yet. | `features/kyc/aml_report.feature:83` |  |
| 1 | `/compliance/facts` | who may open a document, by its owner's rules | `features/rust_lists/compliance_facts.feature:56` |  |
| 1 | `/events` | The calendar with that `search` is not supported yet. | `features/rust_lists/events.feature:7` | Yes |
| 1 | `/capital_commitments` | The Capital Commitments list does not support an unknown fund yet. | `features/funds/ledger/fund_tracking_currency_lock.feature:26` |  |
| 1 | `/tasks` | The Tasks list does not support this record's tasks on a page of their own yet. | `features/funds/portfolio/portfolio_investment_tasks.feature:39` |  |

## Format guard
| Hits | List | Why Rails answered | Example scenario | Being ported |
|---|---|---|---|---|
| 21 | `/investor_kycs` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/commitments/capital_commitment_notification_subscription_check.feature:21` |  |
| 10 | `/investment_instruments` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/portfolio/portfolio_imports_and_reports.feature:63` |  |
| 5 | `/capital_remittances` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/fund_import_calls_and_remittances.feature:71:38` |  |
| 3 | `/fund_reports` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/portfolio/portfolio_imports_and_reports.feature:6` |  |
| 2 | `/users` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/core/access_right_form_popup.feature:17` |  |
| 2 | `/allocations` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/secondaries/secondary_sale_allocation.feature:28:6` |  |
| 1 | `/fund_ratios` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/ledger/fund_ratio.feature:226` |  |
| 1 | `/fund_ratio_run_templates` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/funds/ledger/fund_ratio_run_template.feature:98` |  |
| 1 | `/notifications` | the Accept header asks for turbo-stream / json / pdf / xlsx, which Rails draws (the format guard) | `features/rust_lists/notifications.feature:41` |  |
| 1 | `/account_entries` | the 'format' parameter asks for something else than a page (the format guard) | `features/funds/ledger/account_entries.feature:260:237` |  |

## Lists with no Rust route (left out by decision)
| Hits | Path | Example scenario |
|---|---|---|
| 59 | `/funds/:fund_id/evergreen/navs` | `features/funds/evergreen/nav.feature:11` |
| 45 | `/funds/:fund_id/onboarding_partners` | `features/funds/commitments/advisor_onboarding.feature:18` |
| 26 | `/capital_distributions/:capital_distribution_id/payout_batches` | `features/funds/payout_files/payout_bank_template.feature:176` |
| 16 | `/onboard_lps` | `features/funds/commitments/advisor_onboarding.feature:18` |
| 15 | `/form_types` | `features/core/regulatory_custom_fields.feature:91` |
| 15 | `/folders` | `features/documents/folders_list.feature:13` |
| 14 | `/doc_checks` | `features/documents/doc_check_import.feature:17` |
| 12 | `/workflow_templates` | `features/funds/capital_calls/capital_call_journey_rollout.feature:58` |
| 10 | `/portfolio_reports` | `features/funds/reports/bulk_portfolio_report.feature:40` |
| 9 | `/needs_filing` | `features/integrations/email_filing/receiving.feature:63` |
| 9 | `/dashboard_widgets` | `features/funds/lp_portfolio/lp_company_sharing.feature:24` |
| 9 | `/validation_rule_overrides` | `features/core/validation_rule_engine.feature:475` |
| 8 | `/integrations/granola/meetings` | `features/integrations/granola_review.feature:11` |
| 8 | `/support_agents/:support_agent_id/chats` | `features/security/support_assistant_isolation.feature:50` |
| 7 | `/financial_statement_mappings` | `features/funds/ledger/setup.feature:14` |
| 6 | `/funds/:fund_id/derivative_contracts` | `features/rust_lists/investors_and_advisors.feature:11` |
| 5 | `/financial_statements` | `features/funds/financial_statements/financial_statement_generation.feature:51` |
| 5 | `/side_letter_obligations` | `features/funds/side_letter_matrix.feature:30` |
| 5 | `/funds/:fund_id/evergreen/dealing` | `features/funds/evergreen/evergreen_fund_on_create.feature:11` |
| 3 | `/integration_connections` | `features/integrations/granola_review.feature:38` |
| 3 | `/portfolio_report_extracts` | `features/funds/reports/portfolio_report_extracts.feature:91` |
| 3 | `/doc_check_results` | `features/documents/doc_check_results.feature:109` |
| 3 | `/portfolio_scenarios` | `features/funds/portfolio/portfolio_scenarios.feature:6` |
| 2 | `/workflow_instances` | `features/core/workflow_journey_screens.feature:16` |
| 2 | `/investor_advisors` | `features/funds/employee_fund_access.feature:46` |
| 2 | `/funds/:fund_id/evergreen/orders` | `features/funds/evergreen/gate_working_screens.feature:36` |
| 2 | `/kyc_datas` | `features/kyc/ckyc_kra.feature:256` |
| 2 | `/email_bounce_events` | `features/core/email_bounce_tracking.feature:92` |
| 1 | `/import_uploads` | `features/funds/portfolio/investment_instrument_import.feature:18:6` |
| 1 | `/integration_connections/:integration_connection_id/matches` | `features/integrations/crm_matching.feature:26` |
| 1 | `/kpi_chart_settings` | `features/startups/kpi_chart_settings.feature:19` |
| 1 | `/financial_statement_definitions` | `features/funds/financial_statements/financial_statement_mapping.feature:114` |
| 1 | `/allocation_run_templates` | `features/funds/ledger/allocation_run_templates.feature:210` |
| 1 | `/admin/support_assistant_reads` | `features/security/support_assistant_isolation.feature:45` |
| 1 | `/shareholder_positions` | `features/startups/shareholder_position_list.feature:13` |
| 1 | `/funds/:fund_id/evergreen/investors` | `features/funds/evergreen/gp_screens.feature:228` |
| 1 | `/integration_simulators` | `features/integrations/plaid_connect.feature:94` |

## Rust list routes that no scenario opened
The run proves nothing about these: `/aml_reports`, `/document_page_reads`.

## Failures
| Result | Count |
|---|---|
| Failed in the Rust run | 28 |
| Passed when rerun without Rust | 26 |
| Failed in both | 2: `post_deploy_steps.feature:17`, `portfolio_stats_widget_settings.feature:134` |

Of the 26, only `account_entries_fund_required.feature:60` and `capital_call_exclusions_ui.feature:29` were served a page by Rust, so only these two point at Rust. The other 24 opened no Rust page. Their cause is not established (flaky, order dependent or caused by `RUST=true` settings). Rerun all 26 with `RUST=true` to tell.

## Not proven
- SQLite, not MySQL: the SQL is not proven on MySQL.
- Handover counts come from what the scenarios open, not from production traffic.

## Follow-up after porting (same day, uncommitted in irm-rs)
| Item | Result |
|---|---|
| Tasks board, contact-page Notes, company-page Instruments, record calendars | Drawn by Rust |
| Custom columns | Rust draws them only with no rows: Rails has no method behind these three columns, so a page with rows should error there too |
| Rerun of affected features with `RUST=true` | 268 of 272 passed |
| Review | No cross-firm or cross-user exposure found; three silent-ignore cases fixed, then 38 of 38 passed |

Still failing with `RUST=true` (they passed without it, except the last): `investor_show_stats.feature:7`, `account_entries_fund_required.feature:60`, `portfolio_stats_widget_settings.feature:124` and `:134`. Cause not established.

Still handed to Rails in the affected features: Investments by portfolio company, calendar search and week view, `investor_id` and `side_letter_id` on Tasks, empty Deals list.
