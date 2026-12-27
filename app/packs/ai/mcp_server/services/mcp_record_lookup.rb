# frozen_string_literal: true

# Finds one record a tool was asked about by record_type + record_id, for the record-based MCP tools
# (list_notifications, get_workflow_status, list_record_history). Two rules:
#
#   1. Only the types in TYPES may be named (X42): the type a model sends is never constantized.
#   2. The record must be in the user's Pundit scope for its class AND its policy's show? must
#      allow it (X41, X43–X45).
#
# A missing record and one the user may not see read the same (NOT_FOUND), so a tool never confirms
# that another firm's id exists.
#
# @see openspec/changes/add-support-assistant/design.md (card ④ Data tools)
module McpRecordLookup
  # record_type → the model and the CapHive area it belongs to. The records a GP asks "why" about; extend
  # deliberately. The area decides, before any query, whether the type is open to the user at all
  # (X23, add-support-assistant-coverage card ⑥): a closed area reads like a missing record.
  TYPES = {
    "Fund" => { model: "Fund", area: "funds" },
    "CapitalCommitment" => { model: "CapitalCommitment", area: "funds" },
    "CapitalCall" => { model: "CapitalCall", area: "funds" },
    "CapitalRemittance" => { model: "CapitalRemittance", area: "funds" },
    "CapitalRemittancePayment" => { model: "CapitalRemittancePayment", area: "funds" },
    "CapitalDistribution" => { model: "CapitalDistribution", area: "funds" },
    "CapitalDistributionPayment" => { model: "CapitalDistributionPayment", area: "funds" },
    "AllocationRun" => { model: "AllocationRun", area: "funds" },
    "FundFormula" => { model: "FundFormula", area: "funds" },
    "PortfolioInvestment" => { model: "PortfolioInvestment", area: "funds" },
    "Valuation" => { model: "Valuation", area: "funds" },
    "FundRatio" => { model: "FundRatio", area: "funds" },
    # Debt funds: LoanPolicy leaves out investors and advisors (X-MB, phase7-assistant.md)
    "Loan" => { model: "Loan", area: "loans" },
    # One breach on the compliance register; ComplianceRegisterItemPolicy leaves out investors and advisors (X19, X20)
    "ComplianceRegisterItem" => { model: "ComplianceRegisterItem", area: "compliance" },
    "Investor" => { model: "Investor", area: "investors" },
    "InvestorAccess" => { model: "InvestorAccess", area: "investors" },
    "InvestorKyc" => { model: "InvestorKyc", area: "kycs" },
    "Document" => { model: "Document", area: "documents" },
    "Approval" => { model: "Approval", area: "approvals" },
    "ImportUpload" => { model: "ImportUpload", area: "imports" },
    "Deal" => { model: "Deal", area: "deals" },
    "DealInvestor" => { model: "DealInvestor", area: "deals" },
    "DealingOrder" => { model: "DealingOrder", area: "evergreen" },
    "DealingDate" => { model: "DealingDate", area: "evergreen" },
    "SideLetterObligation" => { model: "SideLetterObligation", area: "side_letters" },
    "FundLedgerJournal" => { model: "FundLedgerJournal", area: "fund_ledger" },
    "FinancialStatement" => { model: "FinancialStatement", area: "statements" },
    "Task" => { model: "Task", area: "none" },
    "CustomNotification" => { model: "CustomNotification", area: "none" }
  }.freeze

  NOT_FOUND = "not found or no access"

  module_function

  # @param record_type [String]
  # @return [Class, nil] the model for an allow-listed type
  def model_for(record_type)
    TYPES[record_type.to_s]&.fetch(:model)&.constantize
  end

  # Allocation runs have no listing scope of their own (AllocationRunPolicy::Scope is FundBasePolicy's,
  # which calls for_company_admin/for_employee scopes AllocationRun does not have). They are shown on
  # the fund's allocate screen, which needs FundPolicy#update?, so that is the rule here too; an
  # investor persona never sees a GP's runs.
  # @return [ActiveRecord::Relation<AllocationRun>]
  def allocation_runs_for(user)
    return AllocationRun.none if user.curr_role_investor?

    # Funds are few per firm; update? is a per-record rule, so it is checked on each
    fund_ids = Pundit.policy_scope(user, Fund).select { |fund| Pundit.policy(user, fund).update? }.map(&:id)
    AllocationRun.where(fund_id: fund_ids)
  end

  # @param user [User]
  # @param record_type [String] one of TYPES' keys
  # @param record_id [Integer, String]
  # @return [Array(Object, String)] [record, nil] or [nil, error message]
  def find(user, record_type, record_id)
    # X42, X22 — a type outside the list is refused, naming the list; nothing is constantized
    type = TYPES[record_type.to_s]
    return [nil, "record_type must be one of: #{TYPES.keys.join(', ')}"] unless type

    # X23 — a type whose area is closed to this user reads like a missing record, before any query
    return [nil, "#{record_type} #{record_id} #{NOT_FOUND}"] unless McpAreas.open?(user, type[:area])

    model_name = type[:model]

    record = if model_name == "AllocationRun"
               # The fund's update? already decided it (allocation_runs_for)
               allocation_runs_for(user).find_by(id: record_id.to_i)
             else
               visible = Pundit.policy_scope(user, model_name.constantize).find_by(id: record_id.to_i)
               visible if visible && Pundit.policy(user, visible).show?
             end
    # X41, X43, X44, X45 — missing and not visible read the same
    return [nil, "#{record_type} #{record_id} #{NOT_FOUND}"] unless record

    [record, nil]
  end
end
