# ① What the Loan Setup agent asks the AI with: the terms it may name, and this firm's own loans as examples. The call
# itself is LoanAgentAi's, which gives no tools and logs neither question nor reply. Runs only inside LoanTermsDraftJob.
# Worked examples X28, X31, X33 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanTermsAi
  TIMEOUT = 45.seconds
  EXAMPLES = 3
  ROW = { type: "object", properties: { from: { type: "string" }, rate_pct: { type: "string" }, pik_rate_pct: { type: "string" }, on: { type: "string" }, amount: { type: "string" } } }.freeze
  # A term as the AI names it, in a draft and in a change alike
  TERM = { path: { type: "string", enum: LoanTermPaths::FIELDS.keys }, value: { type: "string", description: "Empty for a term that takes rows" },
           rows: { type: "array", items: ROW } }.freeze

  module_function

  # @return [Hash] the reply, with string keys; raises when the AI fails or takes too long
  def ask(draft, instructions:, schema:, message:)
    agent = LoanSetupAgent.record_for(draft.entity) or raise ArgumentError, "Loan Setup isn't set up"
    LoanAgentAi.ask(agent, owner: draft.loan, instructions:, schema:, message:, timeout: TIMEOUT)
  end

  # What each term may be, for the AI to choose from
  def catalogue
    LoanTermPaths::FIELDS.map do |path, (label, kind, spec)|
      { "path" => path, "name" => label, "kind" => kind.to_s, "choices" => (spec if kind.in?(%i[choice keys])), "row" => (spec.keys if kind == :rows) }.compact
    end
  end

  # X33: how this firm's own approved loans were set up, among the loans this person can see. No amounts, dates or names
  def examples(draft)
    versions = LoanTermsVersionPolicy::Scope.new(draft.user, LoanTermsVersion).resolve
    versions = versions.where(entity_id: draft.entity_id, status: "active", schedule_source: "built").order(id: :desc).limit(EXAMPLES)
    versions.map do |version|
      terms = version.terms.to_h
      interest = terms["interest"].to_h.slice("type", "rate_pct", "benchmark", "spread_pct", "pik_rate_pct", "frequency", "method", "charged_on")
      { "id" => version.id, "interest" => interest, "repayment" => terms.dig("repayment", "type"), "pause" => terms.dig("moratorium", "treatment") }.compact
    end
  end
end
