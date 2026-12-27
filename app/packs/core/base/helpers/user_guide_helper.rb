module UserGuideHelper
  USER_GUIDE_MAPPING = {
    # Loans (openspec/changes/debt-fund-management)
    'loans' => 'managing_loans_user_guide.md',
    'loan_overviews' => 'managing_loans_user_guide.md',
    'loan_dues' => 'managing_loans_user_guide.md',
    'loan_receipts' => 'managing_loans_user_guide.md',
    'loan_receipt_uploads' => 'managing_loans_user_guide.md',
    'loan_incomes' => 'managing_loans_user_guide.md',
    'loan_credits' => 'managing_loans_user_guide.md',
    'loan_credit_decisions' => 'managing_loans_user_guide.md',
    'loan_covenants' => 'managing_loans_user_guide.md',
    'loan_period_closes' => 'managing_loans_user_guide.md',
    'loan_agent_reports' => 'managing_loans_user_guide.md',
    'loan_statement_readings' => 'managing_loans_user_guide.md',
    'loan_document_readings' => 'managing_loans_user_guide.md',
    'loan_settings' => 'managing_loans_user_guide.md',
    'loan_terms_versions' => 'managing_loans_user_guide.md',
    'loan_terms_drafts' => 'managing_loans_user_guide.md',
    'fund_borrowings' => 'managing_loans_user_guide.md',
    'fund_facilities' => 'managing_loans_user_guide.md',
    'benchmark_rates' => 'managing_loans_user_guide.md',

    # Fundraising & Opportunities
    'investment_opportunities' => 'investment_opportunity_user_guide.md',
    'expression_of_interests' => 'investment_opportunity_user_guide.md',

    # Fund ledger (openspec/changes/fund-ledger-derived)
    'fund_ledger_settings' => 'fund_ledger_user_guide.md',
    'fund_ledger_system_accounts' => 'fund_ledger_user_guide.md',
    'fund_ledger_journals' => 'fund_ledger_user_guide.md',
    'fund_ledger_setups' => 'fund_ledger_user_guide.md',
    # fund-ledger-simplify: All transactions (Day book) and adjustments (splits) are ledger pages too
    'fund_ledger_transactions' => 'fund_ledger_user_guide.md',
    'fund_ledger_splits' => 'fund_ledger_user_guide.md',

    'deals' => 'deals_management_user_guide.md',
    'deal_activities' => 'deals_management_user_guide.md',
    'deal_investors' => 'deals_management_user_guide.md',

    # Operations & Workflow
    'approvals' => 'approvals_user_guide.md',
    'tasks' => 'tasks_user_guide.md',
    'task_templates' => 'tasks_user_guide.md',
    'workflow_templates' => 'workflow_templates_user_guide.md',
    'workflow_instances' => 'workflow_templates_user_guide.md',
    'e_signatures' => 'esigning_user_guide.md',
    'report_builder' => 'report_builder_user_guide.md',
    'reports' => 'report_builder_user_guide.md',

    # Investor Management
    'investors' => 'investors_user_guide.md',
    'rm_mappings' => 'investors_user_guide.md',
    'investor_accesses' => 'investor_access_tutorial.md',
    'investor_advisors' => 'investor_advisor_user_guide.md',
    'mobile_devices' => 'lp_mobile_app_user_guide.md',
    'investor_kycs' => 'investor_kyc_user_guide.md',
    'kyc_datas' => 'investor_kyc_user_guide.md',
    'aml_reports' => 'investor_kyc_user_guide.md',

    # Entity Management
    'entities' => 'entities_user_guide.md',
    'entity_settings' => 'entities_user_guide.md',

    # User & Role Management
    'users' => 'user_role_management_user_guide.md',
    'roles' => 'user_role_management_user_guide.md',
    'two_factor' => 'two_factor_authentication_user_guide.md',

    # Portfolio Report Generation
    'portfolio_reports' => 'portfolio_report_drafts_user_guide.md',
    'portfolio_report_templates' => 'portfolio_report_drafts_user_guide.md',
    'portfolio_report_drafts' => 'portfolio_report_drafts_user_guide.md',
    # Explicit key (not a controller) for the legacy extract/report generation flow — linked
    # via user_guide_icon_for on the legacy bulk-generate screens.
    'portfolio_report_legacy' => 'portfolio_report_legacy_user_guide.md',

    # Portfolio & Valuations
    'portfolio_investments' => 'portfolio_investments_user_guide.md',
    'aggregate_portfolio_investments' => 'portfolio_investments_user_guide.md',
    'portfolio_cashflows' => 'portfolio_investments_user_guide.md',
    'portfolio_scenarios' => 'portfolio_investments_user_guide.md',
    # Scenario Studio: the newer what-if tool, separate from the portfolio scenarios above
    'fund_scenarios' => 'scenario_studio_user_guide.md',
    'fund_scenario_assumptions' => 'scenario_studio_user_guide.md',
    'stock_conversions' => 'portfolio_investments_user_guide.md',
    'stock_adjustments' => 'portfolio_investments_user_guide.md',
    'investment_instruments' => 'portfolio_investments_user_guide.md',
    'valuations' => 'valuations_user_guide.md',

    # Fund Management
    'capital_calls' => 'capital_calls_user_guide.md',
    # Evergreen (open-ended) funds: keyed explicitly — evergreen controller names (orders, investors…) collide
    'evergreen_funds' => 'evergreen_funds_user_guide.md',
    'capital_remittances' => 'capital_calls_user_guide.md',
    'capital_remittance_payments' => 'capital_calls_user_guide.md',
    'capital_distributions' => 'capital_distributions_user_guide.md',
    'capital_distribution_payments' => 'capital_distributions_user_guide.md',
    # distribution-payout-files — the fund's payout file format and a distribution's payout batches
    'payout_file_formats' => 'payout_files_user_guide.md',
    'payout_batches' => 'payout_files_user_guide.md',
    'capital_commitments' => 'capital_commitments_user_guide.md',
    'commitment_adjustments' => 'capital_commitments_user_guide.md',
    'account_entries' => 'capital_commitments_user_guide.md',
    'carry_computations' => 'carry_computations_user_guide.md',
    'fund_ratios' => 'fund_ratios_user_guide.md',
    'fund_ratio_run_templates' => 'fund_ratio_run_templates_user_guide.md',
    'allocation_run_templates' => 'allocation_run_templates_user_guide.md',
    'allocation_run_template_groups' => 'allocation_run_templates_user_guide.md',
    'allocation_group_runs' => 'allocation_run_templates_user_guide.md',
    'fund_units' => 'fund_units_user_guide.md',
    'fund_unit_settings' => 'fund_units_user_guide.md',
    'ratio_formulas' => 'ratio_formulas_user_guide.md',

    # Secondary Sales
    'secondary_sales' => 'secondary_sales_user_guide.md',
    'offers' => 'secondary_sales_user_guide.md',
    'interests' => 'secondary_sales_user_guide.md',
    'allocations' => 'secondary_sales_user_guide.md',

    # Document Management
    'documents' => 'document_management_user_guide.md',
    'folders' => 'document_management_user_guide.md',
    'doc_shares' => 'document_management_user_guide.md',
    'doc_checks' => 'document_checks_user_guide.md',
    'doc_check_results' => 'document_checks_user_guide.md',

    # Custom Fields
    'form_custom_fields' => 'custom_fields_user_guide.md',
    'form_types' => 'custom_fields_user_guide.md',

    # Analytics & Dashboards
    'dashboard_widgets' => 'dashboard_widgets_user_guide.md',
    'dashboards' => 'dashboard_widgets_user_guide.md',
    'kpis' => 'kpi_flexible_charts_user_guide.md',
    'kpi_chart_settings' => 'kpi_flexible_charts_user_guide.md',
    'investor_kpi_mappings' => 'kpi_flexible_charts_user_guide.md',
    'kpi_reports' => 'kpi_upload_user_guide.md',

    # AI & Support
    'ai_rules' => 'ai_features_user_guide.md',
    'ai_checks' => 'ai_features_user_guide.md',
    'ai_portfolio_reports' => 'ai_features_user_guide.md',
    'ai_report_sections' => 'ai_features_user_guide.md',
    'investment_criteria_templates' => 'ai_features_user_guide.md',
    'chats' => 'ai_features_user_guide.md',
    'faq_threads' => 'ai_features_user_guide.md',
    'report_insights' => 'ai_features_user_guide.md',
    'support_agents' => 'support_agents_user_guide.md',
    'whatsapp_conversations' => 'support_agents_user_guide.md',
    'agent_schedules' => 'ai_features_user_guide.md',
    'support_agent_chats' => 'ai_features_user_guide.md',
    'agent_charts' => 'ai_features_user_guide.md',

    # Validation Rules
    'validation_rule_overrides' => 'validation_rule_engine_user_guide.md',
    'validation_rules' => 'validation_rule_engine_user_guide.md',

    # Audit Trail
    'audits' => 'audit_trail_user_guide.md',
    # Security event trail (Company menu → Security Events)
    'security_events' => 'security_events_user_guide.md',

    # Settings & Utilities
    # What works the same on every screen: favorites, imports, tables, shortcuts
    'favorites' => 'getting_around_caphive_user_guide.md',
    'import_uploads' => 'getting_around_caphive_user_guide.md',
    'exchange_rates' => 'tracking_currency_guide.md',
    'db_dumps' => 'db_dumps_user_guide.md',
    'outlook_addin' => 'outlook_setup_user_guide.md',
    # Smart email filing (openspec/changes/smart-email-filing)
    'needs_filing' => 'email_filing_user_guide.md',
    'granola_meetings' => 'integrations/granola_user_guide.md',
    'incoming_emails' => 'email_filing_user_guide.md',
    'record_email_addresses' => 'email_filing_user_guide.md',

    # Support Agents — keyed by SupportAgent#agent_type so each agent's show page can
    # link straight to its own dedicated guide instead of the generic overview guide.
    'KycOnboardingAgent' => 'agents/kyc_onboarding_agent_user_guide.md',
    'KycDocExtractorAgent' => 'agents/kyc_doc_extractor_agent_user_guide.md',
    'PortfolioCompanyAgent' => 'agents/portfolio_company_agent_user_guide.md',
    'DistributionReadinessAgent' => 'agents/distribution_readiness_agent_user_guide.md',
    'EsignMonitorAgent' => 'agents/esign_monitor_agent_user_guide.md',
    'DataQualityAgent' => 'agents/data_quality_agent_user_guide.md',
    'PortfolioScoringAgent' => 'agents/portfolio_scoring_agent_user_guide.md',
    'NoteSummarizerAgent' => 'agents/note_summarizer_agent_user_guide.md',
    'DealManagementAgent' => 'agents/deal_management_agent_user_guide.md',
    'DealsReportAgent' => 'agents/deals_report_agent_user_guide.md',
    'PresentationAnalystAgent' => 'agents/presentation_analyst_agent_user_guide.md',
    'KpiReportAnalystAgent' => 'agents/kpi_report_analyst_agent_user_guide.md',
    'RtaReconciliationAgent' => 'agents/rta_reconciliation_agent_user_guide.md',
    'CallNoticeAgent' => 'agents/call_notice_agent_user_guide.md',
    'CashFlowAssistantAgent' => 'agents/cash_flow_assistant_agent_user_guide.md',
    'PortfolioReportAgent' => 'agents/portfolio_report_agent_user_guide.md',
    'CustomerSupportAgent' => 'customer_support_agent_user_guide.md',
    'SideLetterObligationAgent' => 'agents/side_letter_obligation_agent_user_guide.md',
    'CpCsExtractionAgent' => 'agents/cp_cs_extraction_agent_user_guide.md',
    'RemittanceReconciliationAgent' => 'agents/remittance_reconciliation_agent_user_guide.md',
    'TemplateFixAgent' => 'agents/template_fix_agent_user_guide.md',
    # The four loan agents are explained in the loans guide
    'LoanSetupAgent' => 'managing_loans_user_guide.md',
    'LoanReceiptsAgent' => 'managing_loans_user_guide.md',
    'LoanCovenantsAgent' => 'managing_loans_user_guide.md',
    'LoanReviewAgent' => 'managing_loans_user_guide.md',
    # Side letter obligation pages share the agent's guide (extraction, review
    # gate, tasks, alerts are all explained there)
    'side_letters' => 'agents/side_letter_obligation_agent_user_guide.md',
    'side_letter_obligations' => 'agents/side_letter_obligation_agent_user_guide.md',
    # No dedicated guide yet — fall back to the general overview guide.
    'FundStatsAgent' => 'support_agents_user_guide.md',
    'LpAssistantAgent' => 'support_agents_user_guide.md',
    'PortfolioAssistantAgent' => 'support_agents_user_guide.md',
    # Fund compliance monitoring — every compliance screen opens the same guide
    'compliance_home' => 'compliance_monitoring_user_guide.md',
    'compliance_register_items' => 'compliance_monitoring_user_guide.md',
    'compliance_duties' => 'compliance_monitoring_user_guide.md',
    'document_facts' => 'compliance_monitoring_user_guide.md',
    'fund_compliance_packs' => 'compliance_monitoring_user_guide.md',
    'compliance_packs' => 'compliance_monitoring_user_guide.md',
    'compliance_pack_versions' => 'compliance_monitoring_user_guide.md',
    'compliance_check_drafts' => 'compliance_monitoring_user_guide.md',
    'compliance_entity_setups' => 'compliance_monitoring_user_guide.md',
    'compliance_results' => 'compliance_monitoring_user_guide.md',
    # Events calendar and the calendar subscription popup
    'events' => 'events_calendar_user_guide.md',
    'event_feeds' => 'events_calendar_user_guide.md'
  }.freeze

  # Single pages whose controller serves other pages too (checked before USER_GUIDE_MAPPING), fund-ledger-simplify:
  # ⚙ Setup serves every fund (layouts and statement settings first; its ledger rows link on to the Fund Ledger guide),
  # so it opens the Financial Statements guide; the account page (Ledger · How it's filled · Settings) the Fund Ledger guide
  USER_GUIDE_ACTION_MAPPING = {
    'financial_statements#setup_home' => 'financial_statements_user_guide.md',
    'financial_statement_accounts#show' => 'fund_ledger_user_guide.md'
  }.freeze

  # The section of a long guide a page's icon opens at: "controller#action" first, then the controller. A page not listed
  # opens the guide at the top. The anchor is the heading's id on the guide page
  USER_GUIDE_ANCHORS = {
    'loan_overviews' => 'the-screens',
    'loans' => 'the-screens',
    'loans#new' => 'adding-a-loan-and-getting-its-terms-approved',
    'loans#create' => 'adding-a-loan-and-getting-its-terms-approved',
    'loan_terms_versions' => 'adding-a-loan-and-getting-its-terms-approved',
    'loan_terms_drafts' => 'describing-a-loan-in-words',
    'loan_dues' => 'receiving-money-receipts',
    'loan_receipts' => 'receiving-money-receipts',
    'loan_receipt_uploads' => 'receiving-money-receipts',
    'loan_incomes' => 'the-income-tab',
    'loan_credits' => 'when-a-loan-is-in-trouble',
    'loan_credit_decisions' => 'when-a-loan-is-in-trouble',
    'loan_settings' => 'when-a-loan-is-in-trouble',
    'loan_covenants' => 'covenants-and-waivers',
    'loan_period_closes' => 'period-close',
    'fund_facilities' => 'the-funds-own-borrowing',
    'fund_borrowings' => 'the-funds-own-borrowing',
    'benchmark_rates' => 'floating-rates',
    'loan_agent_reports' => 'loan-agents',
    'loan_statement_readings' => 'loan-agents',
    'loan_document_readings' => 'loan-agents'
  }.freeze

  def current_user_guide_path
    anchor = USER_GUIDE_ANCHORS["#{controller_name}##{action_name}"] || USER_GUIDE_ANCHORS[controller_name]
    guide_file = if action_name == 'show_deleted'
                   # Another guide, so the page's own section isn't in it
                   anchor = nil
                   "data_recovery_user_guide"
                 else
                   (USER_GUIDE_ACTION_MAPPING["#{controller_name}##{action_name}"] || USER_GUIDE_MAPPING[controller_name])&.gsub('.md', '')
                 end

    return nil unless guide_file

    # Use the internal route instead of direct file link
    Rails.application.routes.url_helpers.user_guide_path(guide_file, anchor:)
  end

  # A link to one section of the loans guide, in a new tab, as fl_guide_link is for the fund ledger's. Investors never open
  # a loan screen, so they get no link to its guide
  def loan_guide_link(anchor, label = "Read more in the user guide", **)
    return nil if current_user&.curr_role == "investor"

    link_to(Rails.application.routes.url_helpers.user_guide_path("managing_loans_user_guide", anchor:), target: "_blank", rel: "noopener", **) do
      safe_join([tag.i(class: "ti ti-book-2"), " ", label, " ", tag.i(class: "ti ti-external-link small")])
    end
  end

  def user_guide_info_icon
    return nil if current_user&.curr_role == "investor"

    guide_path = current_user_guide_path
    return nil unless guide_path

    link_to guide_path, target: "_blank", 'data-bs-toggle': 'tooltip', title: 'User Guide',
                        class: 'btn btn-info p-0 rounded-circle d-inline-flex align-items-center justify-content-center',
                        style: 'width: 35px; height: 35px;', rel: 'noopener' do
      content_tag(:i, '', class: 'ti ti-info-circle fs-5', style: 'margin: 0 !important;')
    end
  end

  # Renders a guide icon for an explicit controller key regardless of the current controller.
  # Use when a view needs to link to a guide that differs from (or supplements) its own.
  def user_guide_icon_for(controller_key, tooltip: 'User Guide')
    return nil if current_user&.curr_role == "investor"

    guide_file = USER_GUIDE_MAPPING[controller_key.to_s]&.gsub('.md', '')
    return nil unless guide_file

    guide_path = Rails.application.routes.url_helpers.user_guide_path(guide_file)
    link_to guide_path, target: "_blank", 'data-bs-toggle': 'tooltip', title: tooltip,
                        class: 'btn btn-info p-0 rounded-circle d-inline-flex align-items-center justify-content-center',
                        style: 'width: 35px; height: 35px;', rel: 'noopener' do
      content_tag(:i, '', class: 'ti ti-info-circle fs-5', style: 'margin: 0 !important;')
    end
  end
end
