# frozen_string_literal: true

# MCP tool: investor KYCs (add-support-assistant, new tool 2). Named fields only — never PAN, bank
# or address details (X40).
class ListInvestorKycsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_investor_kycs"

  def self.call(server_context:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    list_response(server_context:, model: InvestorKyc, query:, sort:, limit:, aggregate:, aggregate_field:, group_by_field:) do |kyc|
      { id: kyc.id, full_name: kyc.full_name, investor_name: kyc.investor_name, kyc_type: kyc.kyc_type,
        verified: kyc.verified, expiry_date: kyc.expiry_date, submission_status: kyc.submission_status,
        # The words the KYC page shows; the stored value has underscores, which the chat's answer check removes
        submission_status_label: kyc.submission_status&.humanize,
        aml_status: kyc.aml_status, docs_completed: kyc.docs_completed, completed_by_investor: kyc.completed_by_investor,
        committed_amount: kyc.committed_amount&.format, created_at: kyc.created_at, view_link: "/investor_kycs/#{kyc.id}" }
    end
  end
end
