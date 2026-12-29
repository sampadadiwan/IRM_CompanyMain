# Steps to migrate
# Deploy and run migration AddPermissionsToEntity
# Once the above step is completed
# Include this module in Entity
# Add the migration DropEnableFieldsForEntity under migration folder
# Deploy and run migration DropEnableFieldsForEntity

module EntityEnabled
  extend ActiveSupport::Concern

  included do
    # List of features enabled for this entity, stored as a bitflag integer.
    # Managed by CapHive admins at /admin/entities. Add new flags to the end only —
    # inserting in the middle shifts bit positions and corrupts existing data.
    # @see EntityDashboard for Administrate field rendering
    # @note enable_mcp gates AI client integration (MCP server access) as a chargeable feature
    # @note enable_evergreen_funds sits at the same bit as on the open-ended-funds branch so the two
    #   branches never give one bit to two flags. enable_market_rates / enable_market_prices /
    #   enable_derivatives gate fund-market-data (openspec/changes/fund-market-data, design card ①).
    # @note enable_embedded_esign lets logged-in signers sign Digio requests inside the platform; off by default
    #   (openspec/changes/embedded-esign-digio).
    # @note enable_fund_ledger offers the optional derived fund ledger on Financial Statements (Ledger tab, manual
    #   journals, cash check); off by default, switched on by CapHive support (openspec/changes/fund-ledger-derived, ①).
    #   Appended last so no existing flag's bit moves.
    # @note enable_integrations shows Settings › Integrations (connections to Slack, CRMs, accounting) for
    #   the firm's company admins; off by default (openspec/changes/integration-connections, D3).
    #   Appended last so no existing flag's bit moves.
    # @note enable_support_assistant turns the dashboard Customer Support chat into the code-aware Support
    #   Assistant (it also needs enable_mcp and the firm's AI integration); off by default, switched on by
    #   CapHive support (openspec/changes/add-support-assistant, card ②). Appended last: the 43rd flag, value 2**42 (no firm has it set — checked on the prod dump, 2026-12-06).
    # @note enable_jarvis offers Jarvis (voice questions on the GP dashboard, spike phase 0); it also needs enable_mcp, the
    #   firm's AI integration and a Gemini key. Off by default, switched on by CapHive support, which records a
    #   security event (openspec/changes/add-jarvis-voice-spike, H1 / E17). Appended last: the 44th flag, no bit moves.
    # @note enable_agent_outbox lets Jarvis and other AI agents DRAFT investor reminders into the Outbox, which a person
    #   approves (openspec/changes/add-jarvis-outbox, D37). Off by default, switched on by CapHive support. Appended last:
    #   the 45th flag, no bit moves.
    # @note enable_debt_funds offers Loans on closed-ended funds, which each fund then switches on (enable_loans);
    #   enable_loan_ai lets AI draft a loan's terms from a description. Both off by default, switched on by CapHive
    #   support (openspec/changes/debt-fund-management). Appended last: the 47th and 48th flags, no bit moves.
    # @note enable_spv offers SPVs, SPV templates and "IO to SPV"; off by default, switched on by CapHive support
    #   (openspec/changes/us-spv-vehicle-and-conversion). Appended last: the 49th flag, no bit moves.
    flag :permissions, %i[enable_documents enable_deals enable_investments enable_unused enable_secondary_sale enable_funds enable_inv_opportunities enable_options enable_captable enable_investors enable_account_entries enable_units enable_fund_portfolios enable_kpis enable_kycs enable_support enable_approvals enable_reports enable_whatsapp enable_kanban enable_import_uploads enable_investor_advisors enable_form_types enable_user_llm_chat enable_doc_llm_validation enable_compliance enable_sebi_fields enable_ai_chat enable_snapshots enable_data_rooms enable_ckyc enable_kra enable_tracking_currency enable_mcp enable_workflow_templates enable_evergreen_funds enable_market_rates enable_market_prices enable_derivatives enable_embedded_esign enable_fund_ledger enable_integrations enable_support_assistant enable_jarvis enable_agent_outbox enable_passkey_sudo enable_debt_funds enable_loan_ai enable_spv]

    # Which integrations the firm may connect, one bit per connector key, separate from :permissions
    # (openspec/changes/integration-entitlements). Switched by CapHive support at /admin/entities; Integrations
    # itself still needs permissions.enable_integrations. A connector that is off is still listed on the
    # Integrations page, with "Ask to enable". Add new connectors to the end only.
    # plaid-bank-feed D11 — plaid appended last (bit 15); off for every firm until CS switches it on
    # granola-notes-sync — granola appended last (bit 16); off for every firm until CS switches it on
    flag :enabled_integrations, %i[slack teams webhook salesforce hubspot dynamics xero xero_ledger quickbooks zoho_books tally
                                   sharepoint google_drive box plaid granola]

    flag :customization_flags, %i[investor_kyc_custom_cols capital_commitment_custom_cols capital_remittance_custom_cols capital_distribution_payment_custom_cols investor_custom_cols enable_exchange_rate_commitment_adjustment]

    # List of agents enabled for this entity. Add new support agent flags to the end of this list
    flag :support_agents, %i[kyc_onboarding_agent portfolio_company_agent fund_stats_agent folio_assistant portfolio_assistant fund_assistant report_analysis_agent portfolio_scoring_agent note_summarization_agent kyc_doc_extractor_agent deal_management_agent presentation_analyst_agent distribution_readiness_agent call_notice_agent cash_flow_assistant_agent data_quality_agent deals_report_agent esign_monitor_agent generic_chat_agent portfolio_report_agent rta_reconciliation_agent side_letter_obligation_agent template_fix_agent capital_remittance_reconciliation_agent cp_cs_extraction_agent loan_setup_agent loan_receipts_agent loan_covenants_agent loan_review_agent kpi_report_analyst_agent]

    validate :validate_critical_flags
    validate :validate_ckyc_connection
    after_commit :record_ckyc_enabled, on: :update
    after_commit :record_jarvis_enabled, on: :update
  end

  # Only CKYC needs the FI code (in its search, OTP and download calls). KRA needs nothing to be switched on: without
  # a usable KRA connection a lookup makes no call.
  def validate_critical_flags
    errors.add(:permissions, "FI code is required to enable CKYC") if permissions.enable_ckyc? && entity_setting&.fi_code.blank?
  end

  # Enable CKYC can be switched ON only in the India region and with a Live connection whose last test passed
  # (ckyc-2-0-digio D10). Both versions call the fund's own service through that connection (restore-ckyc-1-0
  # D17, E24). Checked only when the flag is being switched on, so an entity that already has it (or whose
  # connection later fails) still saves; CKYC actions check CkycConnection#usable? themselves.
  def validate_ckyc_connection
    return unless permissions.enable_ckyc? && !ckyc_enabled_in_database?

    if !CkycConnection.india_region?
      errors.add(:permissions, "CKYC is only available in the India region")
    elsif !ckyc_connection&.usable?
      errors.add(:permissions, "CKYC needs a tested Live connection first")
    end
  end

  def ckyc_enabled_in_database?
    return false if new_record?

    saved = attribute_in_database(:permissions)
    saved.respond_to?(:enable_ckyc?) ? saved.enable_ckyc? : self.class.permissions.to_array(saved.to_i).include?(:enable_ckyc)
  end

  # A CKYC 2.0 connection event: only with CKYC_VERSION=2
  def record_ckyc_enabled
    change = saved_change_to_permissions
    return unless Ckyc.v2? && change

    before, after = change.map { |v| v.respond_to?(:enable_ckyc?) ? v.enable_ckyc? : self.class.permissions.to_array(v.to_i).include?(:enable_ckyc) }
    return if before == after

    SecurityEvents.record("ckyc_connection.changed", entity_id: id,
                                                     details: { change: after ? "ckyc_enabled" : "ckyc_disabled", environment: ckyc_connection&.environment, entity: name })
  end

  # E17 — switching Jarvis ON is a security event: the firm's admins are alerted (voice lookups run as their users, and
  # their questions leave CapHive for Google), so it can't be switched on quietly. Switching off, or saving unchanged,
  # records nothing.
  def record_jarvis_enabled
    change = saved_change_to_permissions
    return unless change

    before, after = change.map { |v| v.respond_to?(:enable_jarvis?) ? v.enable_jarvis? : self.class.permissions.to_array(v.to_i).include?(:enable_jarvis) }
    return unless after && !before

    SecurityEvents.record("jarvis_enabled", entity_id: id, details: { entity: name })
  end

  # This is for legacy code only, use entity.permissions.enable_xyz? going forward
  # Creates enable_xyz methods on Entity, to get or set the underlying permissions bitflag
  def method_missing(method_name, *args, &)
    if method_name.to_s.starts_with?("enable_")
      Rails.logger.debug { "EntityEnabled.method_missing method_name: #{method_name} #{args}" }
      if method_name.to_s.ends_with?("=")
        flag_name = method_name.to_s.delete("=").to_sym
        if [true, "true", 1, "1"].include?(args[0])
          # puts "setting '#{flag_name}'"
          permissions.set(flag_name)
        else
          # puts "unsetting '#{flag_name}'"
          permissions.unset(flag_name)
        end
      else
        permissions.send(:"#{method_name}?")
      end
    end
  end

  def respond_to_missing?(method_name, _include_private = false)
    method_name.to_s.starts_with?("enable_")
  end

  # Counts the investors for a given entity_id, which have the input permission enabled
  # E.x investors_enabled(:enable_deals) => 5
  def investors_enabled_count(enable_permission)
    Entity.joins(:investees).where("investors.entity_id=?", id).where_permissions(enable_permission.to_s).count
  end

  # Find the investors whose entity permissions do not have the input enable_permission
  # and set the enable_permission on them
  # E.x investors_enable(:enable_deals) => 5
  def investors_enable(enable_permission)
    entities = Entity.joins(:investees).where("investors.entity_id=?", id).where_not_permissions(enable_permission.to_s)
    before_count = entities.count
    entities.each do |e|
      e.permissions.set(enable_permission.to_sym)
      e.save
    end
    after_count = entities.count
    [before_count, after_count]
  end

  def investors_disable(disable_permission)
    entities = Entity.joins(:investees).where("investors.entity_id=?", id).where_permissions(disable_permission.to_s)
    before_count = entities.count

    entities.each do |e|
      e.permissions.unset(disable_permission.to_sym)
      e.save
    end

    after_count = entities.count
    [before_count, after_count]
  end
end
