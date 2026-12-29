# frozen_string_literal: true

# Pundit policy for SupportAgent records.
#
# Authorizes two distinct audiences:
#   1. Fund-manager staff — read/write access to their own entity's agents
#      (gated by `belongs_to_entity?` + `:company_admin` role for writes).
#   2. Limited Partners — read-only access to an enabled LpAssistantAgent
#      belonging to any fund whose entity has granted the LP an approved
#      InvestorAccess. LPs never get write/run/destroy.
#
# @see ApplicationPolicy
# @see SupportAgent
# @see InvestorAccess
class SupportAgentPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      if user.has_cached_role?(:company_admin)
        # The Support Console's record lives on the CapHive entity but is driven only from
        # /support_console, so it is kept out of that entity's AI Agents list.
        scope.where(entity_id: user.entity_id).where("support_agents.agent_type IS NULL OR support_agents.agent_type <> ?", "SupportConsoleAgent")
      else
        scope.none
      end
    end
  end

  def index?
    true
  end

  def show?
    # X30, X31 — the Support Console's agent sits on the CapHive entity, so every CapHive user would
    # pass belongs_to_entity?. It is driven only from /support_console under SupportConsolePolicy;
    # the generic chat routes (and everything else gated on show?) must not reach it.
    return false if record.agent_type == SupportConsoleAgent::AGENT_TYPE
    # X-GD — loans are the firm's own staff's business: not an advisor's who is switched into it
    return false if loan_agent? && LoanPolicy.outsider?(user)

    belongs_to_entity?(user, record) || lp_assistant_access?
  end

  def create?
    belongs_to_entity?(user, record) && user.has_cached_role?(:company_admin)
  end

  def new?
    create?
  end

  def update?
    create?
  end

  def edit?
    update?
  end

  # whatsapp-assistant-trust D10 — reading investors' WhatsApp conversations with an LP Assistant: the people who
  # may configure it (a company admin of its entity). Not show?: investors pass show? for the LP Assistant (X3).
  def whatsapp_conversations?
    update? && record.agent_type == "LpAssistantAgent"
  end

  def destroy?
    update?
  end

  def setup?
    user.has_cached_role?(:company_admin) || support?
  end

  def llm_keys?
    setup?
  end

  def update_llm_keys?
    setup?
  end

  def run?
    return loan_run? if loan_agent?

    # The agent itself: own firm, company admin
    return false unless update?
    # An agent that works from its own page has nothing to run here (debt-fund-management, LoanSetupAgent)
    return false if record.run_now_note

    # N8-1 — the record the request names (SupportAgent#run_target, set by support_agents#run /
    # #run_with_steps) must be in one of the user's firms. No target: the agent runs over its own
    # firm's targets (batch, scheduled), nothing more to check (N8-H).
    target = record.run_target
    return true if target.nil?

    # The target must be in the agent's own firm - the same rule SupportAgentJob enforces - so a
    # group-company admin can't create a pending report on a child firm's record that the job refuses
    target_firm = SupportAgent.firm_id_of(target)
    target_firm == record.entity_id && users_firm?(user, target_firm) && interest_run?(target)
  end

  def run_with_steps?
    # Same target check as run? (N8-1)
    run?
  end

  def run_batch?
    run?
  end

  def cancel?
    # Whoever may use what the run finds may stop it (support_agents#cancel names the report's record)
    return record.run_target.present? && LoanPolicy.new(user, loan_of(record.run_target)).record? if loan_agent?

    run?
  end

  # The run of an expression of interest is shown only to whoever may open that interest
  def status?
    show? && (!record.run_target.is_a?(ExpressionOfInterest) || ExpressionOfInterestPolicy.new(user, record.run_target).show?)
  end

  def step_details?
    show?
  end

  def update_score?
    show?
  end

  def update_note_summary?
    show?
  end

  def executions?
    show?
  end

  def execution?
    show?
  end

  # Whether the Support Assistant is switched on for this user in this firm. Also asked by the page helper before it
  # looks for the agent, so a firm without it costs no query.
  #
  # @return [Boolean]
  def self.support_assistant_on?(user, entity)
    return false if entity.nil?
    # H41, X7 — CapHive support, on its own login or using "Login as", has it whatever the firm's switches say
    return true if user.support?
    # X1 — CapHive's switch for this firm (Admin › Entities › Permissions)
    return false unless entity.permissions.enable_support_assistant?

    # X3, X4, X5 — the AI integration switches and role list, shared with /mcp (E1: company admin allowed)
    McpGovernance.allowed?(user: user, entity: entity)
  end

  # The Support Assistant (the upgraded Customer Support chat): every switch must be on. Checked when
  # the dashboard draws the window, on each question, again when its job starts, and on WhatsApp.
  # Refusals are silent — the window simply isn't offered (no half-on mode).
  #
  # @see openspec/changes/add-support-assistant/design.md (card ② Gate); business-rules § 1
  def support_assistant?
    # H1 — only this firm's Customer Support agent, enabled, with its chat on (X6)
    return false unless record.agent_type == "CustomerSupportAgent" && record.enabled && record.chat_enabled?
    # X8 — the agent's firm is the user's own firm (no group-company reach-through for a chat)
    return false unless record.entity_id == user.entity_id
    # X64 — the GP team's assistant only: no investor persona, no RM. "Login as" is allowed (X7): support's
    # conversations are its own (AgentChatSession.owned_by). Not AiSelfGpUser, which still refuses it for Jarvis
    # and the outbox.
    return false if user.curr_role_investor? || user.has_cached_role?(:rm)

    self.class.support_assistant_on?(user, record.entity)
  end

  private

  # An expression of interest became a run target only because notes can hang off it, so only the Note Summariser runs
  # on one. Any other agent would file its documents there, where the investor reads them
  def interest_run?(target)
    !target.is_a?(ExpressionOfInterest) || record.agent_type == "NoteSummarizerAgent"
  end

  def loan_agent? = LoanAgentService::TYPES.include?(record.agent_type)

  # Loan agents (phase9-agents.md X-GC). Receipts and Covenants need a file or a document, so they start only from their
  # own pages. The review can be run by a company admin, for one fund or for all of them.
  def loan_run?
    return false unless record.agent_type == "LoanReviewAgent" && update? && !LoanPolicy.outsider?(user)
    return false unless record.enabled && record.entity_flag_enabled? && record.entity.permissions.enable_debt_funds?

    target = record.run_target
    return true if target.nil?
    return target.id == record.entity_id if target.is_a?(Entity)

    target.is_a?(Fund) && target.entity_id == record.entity_id && LoanPolicy.new(user, loan_of(target)).record?
  end

  # The loan, or a blank one of the fund, which answers for the fund's loans
  def loan_of(target) = target.is_a?(Loan) ? target : Loan.new(fund: target, entity_id: target.entity_id)

  # @return [Boolean] true when record is an enabled LpAssistantAgent and
  #   the current user has an approved InvestorAccess to its entity.

  def lp_assistant_access?
    return false unless record.agent_type == "LpAssistantAgent"
    return false unless record.enabled

    InvestorAccess.exists?(
      entity_id: record.entity_id,
      user_id: user.id,
      approved: true
    )
  end
end
