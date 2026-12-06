# frozen_string_literal: true

# Every MCP tool class, in one list shared by the /mcp endpoint (McpController) and the Support
# Assistant's chat (McpToolBridge) — so the chat offers exactly the tools an external AI client
# gets, filtered the same way by each tool's accessible_by?.
#
# @see openspec/changes/add-support-assistant/design.md (card ④ Data tools)
module McpToolRegistry
  # The class names, in the order clients see them (the last twelve: add-support-assistant phases 5–7). Strings, resolved on use, so a reload in
  # development picks up edited tool classes.
  TOOL_CLASS_NAMES = %w[
    ListFundsTool
    GetFundDetailsTool
    ListFundRatiosTool
    ListFundEventsTool
    ListFundDeadlinesTool
    ListCapitalCallsTool
    ListCapitalCommitmentsTool
    ListCapitalDistributionsTool
    ListCapitalRemittancesTool
    ListCapitalRemittancePaymentsTool
    ListCapitalDistributionPaymentsTool
    ListPortfolioCompaniesTool
    GetPortfolioCompanyDetailsTool
    GetPortfolioCompanySnapshotTool
    ListPortfolioInvestmentsTool
    ListPortfolioKpisTool
    ListValuationsTool
    GetCapTableTool
    GetInvestmentsInCapTableTool
    ListDocumentsTool
    GetDocumentTool
    GetCommitmentDetailsTool
    ListFundUnitsTool
    ListAccountEntriesTool
    ListInvestorsTool
    ListInvestorKycsTool
    ListNotificationsTool
    ListEmailBouncesTool
    ListAllocationRunsTool
    ListFundFormulasTool
    ExplainFundFormulaTool
    ExplainAccountEntryTool
    ListApprovalsTool
    GetWorkflowStatusTool
    ListImportUploadsTool
    ListRecordHistoryTool
  ].freeze

  module_function

  # @return [Array<Class>] every tool class
  def all
    TOOL_CLASS_NAMES.map(&:constantize)
  end

  # @param user [User]
  # @return [Array<Class>] the tool classes this user may call (E14: a tool not for the role is absent)
  def for(user)
    all.select { |tool| tool.accessible_by?(user) }
  end

  # X16 — a name the LLM or a client made up is looked up in the list, never constantized.
  #
  # @param name [String] a tool name as clients see it (e.g. "list_capital_calls")
  # @return [Class, nil]
  def find(name)
    all.find { |tool| tool.tool_name == name.to_s }
  end
end
