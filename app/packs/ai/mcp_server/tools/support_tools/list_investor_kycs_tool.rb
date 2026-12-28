# frozen_string_literal: true

# MCP tool: investor KYCs (add-support-assistant, new tool 2). Named fields only — never PAN, bank
# or address details (X40).
class ListInvestorKycsTool < ApplicationMcpTool
  extend McpListToolSupport

  # The shortcuts the ontology may name under `scopes:`, each a model scope of the same name
  class ScopeQuery
    include HasScope

    %i[due uncalled agreement_uncalled agreement_overcalled].each { |name| has_scope name, type: :boolean }
  end

  ontology "list_investor_kycs"

  def self.call(server_context:, fund_ids: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    # A KYC has no fund_id: it is in a fund when a commitment of that fund is on it (the model's `funds` association). A
    # sub-select, not a join, so a KYC with two commitments is one row and one count
    base = lambda do |user|
      kycs = Pundit.policy_scope(user, InvestorKyc)
      next kycs if fund_ids.blank?

      kycs.where(id: CapitalCommitment.where(fund_id: McpListToolSupport.funds_for(user, fund_ids)).select(:investor_kyc_id))
    end
    list_response(server_context:, model: InvestorKyc, base:, scope_name: scope, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |kyc|
      { id: kyc.id, full_name: kyc.full_name, investor_name: kyc.investor_name, kyc_type: kyc.kyc_type,
        verified: kyc.verified, expiry_date: kyc.expiry_date, submission_status: kyc.submission_status,
        # The words the KYC page shows; the stored value has underscores, which the chat's answer check removes
        submission_status_label: kyc.submission_status&.humanize,
        aml_status: kyc.aml_status, payout_account_verified: kyc.bank_verified ? true : false, tax_id_verified: kyc.pan_verified ? true : false, docs_completed: kyc.docs_completed, completed_by_investor: kyc.completed_by_investor,
        committed_amount: kyc.committed_amount&.format, call_amount: kyc.call_amount&.format,
        collected_amount: kyc.collected_amount&.format, created_at: kyc.created_at, view_link: "/investor_kycs/#{kyc.id}" }
    end
  end
end
