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
    ListPortfolioHoldingsTool
    ComparePortfolioHoldingsTool
    CheckFundLimitsTool
    ListFundScenariosTool
    ListExchangeRatesTool
    ListPortfolioCashflowsTool
    ListStockConversionsTool
    ListPortfolioKpisTool
    ComparePortfolioKpisTool
    CompareKpiAgainstKpiTool
    ListKpiReportsTool
    CompanySubmissionsTool
    CheckPapersAgainstKpisTool
    PromisesAndResultsTool
    ExplainMarginChangeTool
    PrepareBoardMeetingTool
    CompaniesNeedingAttentionTool
    CompareValueWithTradingTool
    ValueByKpiResultTool
    BoardRequestsTool
    ListValuationsTool
    GetCapTableTool
    GetInvestmentsInCapTableTool
    ListDocumentsTool
    GetDocumentTool
    GetCommitmentDetailsTool
    ExplainCommitmentBalanceTool
    ListFundUnitsTool
    ListAccountEntriesTool
    ListInvestorsTool
    ListInvestorKycsTool
    InvestorsWithoutLoginTool
    InvestorPeopleTool
    AdvisorOnboardingTool
    InvestorPositionsTool
    ListNotificationsTool
    ListEmailBouncesTool
    ListAllocationRunsTool
    ListFundFormulasTool
    CheckFundFormulasTool
    ExplainFundFormulaTool
    ExplainAccountEntryTool
    RecomputeAccountEntryTool
    DiagnoseAllocationRunTool
    TraceAllocationFigureTool
    CompareAllocationRunsTool
    WhyNoAllocationEntryTool
    CompareFeederWithMasterTool
    ListApprovalsTool
    GetWorkflowStatusTool
    ListImportUploadsTool
    ListRecordHistoryTool
    ListDeletedDocumentsTool
    ListDealsTool
    ListDealPipelineTool
    ListDealStepsTool
    ListTasksTool
    ListNotesTool
    ListNoticeTemplatesTool
    ExplainNoticeTemplateTool
    ExplainNoticeStatusTool
    ListRecordDocumentsTool
    FindDocumentsTool
    AboutRecordTool
    ListFundNavsTool
    ListDealingOrdersTool
    ListDealingDaysTool
    GetEvergreenTermsTool
    ListSideLettersTool
    ListSideLetterObligationsTool
    ListFeeRatesTool
    FundFeesTool
    ListCallFeesTool
    ExplainRemittanceFeesTool
    FundLedgerTool
    ListLedgerJournalsTool
    ListFinancialStatementsTool
    GetStatementChecksTool
    CheckDocumentTemplateTool
    DiagnoseCapitalCallTool
    ExplainRemittanceAmountTool
    WhyNoRemittanceTool
    WhyNoUnitsTool
    PreviewCapitalCallTool
    PreviewCapitalDistributionTool
    DiagnoseCapitalDistributionTool
    ListDistributionWorkTool
    PlanCapitalDistributionActionsTool
    ListDistributionPaymentGapsTool
    ListCallAndDistributionWorkTool
    CheckCallPaymentsTool
    FundCashPlanTool
    CheckBeforePayingTool
    WhoApprovedTool
    ExplainDistributionPaymentTool
    WhyNoDistributionPaymentTool
    WhyNoUnitsRedeemedTool
    ExplainFundRatioTool
    ListRatioInputsTool
    ExplainRatioChangeTool
    CompareFolioWithFundTool
    WhyNoFundRatioTool
    FundPerformanceTool
    FindInCompanyDocumentsTool
    ListLoansTool
    GetLoanTool
    ListLoanPaymentsTool
    ExplainLoanPaymentTool
    ListLoanReceiptsTool
    GetLoanIncomeTool
    ListLoanAttentionTool
    GetLoanPeriodCloseTool
    GetFundBorrowingTool
    WhyNoLoanActionTool
    LoanBookTool
    LoanPaymentRecordTool
    LoanCovenantsAndDecisionsTool
    LoanCashPlanTool
    ListComplianceItemsTool
    GetComplianceItemTool
    ListComplianceLimitsTool
    ListComplianceDutiesTool
    ListComplianceRequestsTool
    ListComplianceRulesTool
    CheckCompanyRoomTool
    CompareComplianceResultsTool
    GetComplianceSetupTool
  ].freeze

  module_function

  # @return [Array<Class>] every tool class
  def all
    TOOL_CLASS_NAMES.map(&:constantize)
  end

  # The single gate for both callers (add-support-assistant-coverage, card ③): a lookup is offered only
  # when its area is open to this user — the same firm and module switches that show that area's screens.
  # A lookup left out here is absent from the /mcp server and from the chat, so calling it by name is an
  # unknown tool (X4, X6), not a refusal that confirms it exists.
  #
  # @param user [User]
  # @return [Array<Class>] the tool classes this user may call (E14: a tool not for the role is absent)
  def for(user)
    # H2–H5, E1–E6 — area switches decide; per call, so a switch change applies to the next question (E7)
    all.select { |tool| tool.accessible_by?(user) && McpAreas.open?(user, tool.area) }
  end

  # X16 — a name the LLM or a client made up is looked up in the list, never constantized.
  #
  # @param name [String] a tool name as clients see it (e.g. "list_capital_calls")
  # @return [Class, nil]
  def find(name)
    all.find { |tool| tool.tool_name == name.to_s }
  end
end
