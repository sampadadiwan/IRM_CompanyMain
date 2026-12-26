# ① The Loan Setup agent: fills in a loan's terms from a description or a term sheet, on the "Describe in words" page.
# Its row under AI Agents is the firm's switch (enabled) and names the AI model used. The work itself is
# LoanTermsDrafter's and LoanTermsReviser's, one AI call at a time from LoanTermsDraftJob, so there are no steps here.
# Worked examples H41–H46, X30 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanSetupAgent < SupportAgentService
  DESCRIPTION = "Fills in the terms of a new loan from a description in your own words or a term sheet. A person checks and uses them.".freeze

  LONG_DESCRIPTION = <<~DESC.freeze
    Reads a description of a loan, or a term sheet, and fills in the loan's terms for a person to check.

    • Read — marks each sentence as used or not used
    • Fill in — shows every term with the sentence it came from
    • Ask — lists what the text doesn't say, and what it assumed
    • Correct — changes a term when told in words, or when given a real payment to match

    It works from Add loan, Describe in words. It never sends terms for approval and never approves them.
  DESC

  # The agents page shows this in place of Run Now
  def self.run_now_note = "This agent works from a loan. Open a fund's Loans, choose Add loan, then Describe in words."

  # The firm's row for this agent, if it was set up
  def self.record_for(entity) = SupportAgent.find_by(entity_id: entity.id, agent_type: name)

  # X30: debt funds, the agent's licence and its own switch must all be on
  def self.on?(entity)
    entity.permissions.enable_debt_funds? && entity.support_agents.set?(:loan_setup_agent) && SupportAgent.enabled.exists?(entity_id: entity.id, agent_type: name)
  end

  # Nothing to do when run from a schedule
  def targets(_entity_id) = []
end
