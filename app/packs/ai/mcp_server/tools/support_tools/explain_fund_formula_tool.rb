# frozen_string_literal: true

# MCP tool: one fund formula's rule (add-support-assistant, new tool 7). Returns the stored facts —
# expression, the same in words, description, saved explanation — and leaves the explaining to the asking model, so no
# second LLM call is made on anyone's key. The formula itself is shown here on purpose (owner, December 27, 2026): someone who
# asks how an amount is worked out may see both. The other lookups about rules answer in words only.
class ExplainFundFormulaTool < ApplicationMcpTool
  ontology "explain_fund_formula"

  # Formulas shown under one answer: "go through all of them" is a list with links, not pages of formulas
  MAX_SHOWN = 3

  def self.call(server_context:, id:)
    # X43 — another firm's formula reads as not found
    formula, message = McpRecordLookup.find(server_context[:user], "FundFormula", id)
    return error(message) unless formula

    shown = show_under_answer(formula, server_context[:notices])
    json(id: formula.id, name: formula.name, fund: formula.fund&.name, rule_type: formula.rule_type,
         entry_type: formula.entry_type, sequence: formula.sequence, enabled: formula.enabled,
         rule_in_words: in_words(formula), formula: formula.formula.to_s.truncate(2_000), description: formula.description.to_s.truncate(1_000),
         # `explain` is a switch, not words: it came back as the explanation "true"
         explanation: formula.ai_description.to_s.truncate(2_000).presence, **shown)
  end

  # The words trace_allocation_figure uses, read from the newest entry the formula made: the breakdown needs an entry
  # @return [String, nil] nil when it has made none, or makes no entries (a check, the statement lines)
  def self.in_words(formula)
    entry = AccountEntry.where(fund_id: formula.fund_id, fund_formula_id: formula.id, generated: true, cumulative: false, deleted_at: nil)
                        .select(AllocationReview::EntryTree::COLUMNS).order(reporting_date: :desc, id: :desc).first
    # Only the words are asked for, and they need no facts of a run
    entry && AllocationReview::EntryTree.new(nil, entry).rule_in_words
  end

  # In the web chat the app itself shows the formula under the answer, word for word from the record: the model never types it, and the
  # answer check, which removes code, is not loosened for it (SupportAssistantAnswerFilter's `append`)
  # @param notices [Array<String>, nil] the chat's app-written text; nil outside that chat
  # @return [Hash] what the model is told
  def self.show_under_answer(formula, notices)
    return {} if notices.nil? || formula.formula.blank?

    # A fence inside the text would end the block early
    block = "**Formula: #{formula.name.to_s.delete('*`')}**\n\n```\n#{formula.formula.gsub(/`{3,}/, "'''").strip}\n```"
    return { shown_under_your_answer: true } if notices.include?(block)
    return { shown_under_your_answer: false } if notices.count { |text| text.start_with?("**Formula: ") } >= MAX_SHOWN

    notices << block
    { shown_under_your_answer: true }
  end
  private_class_method :in_words, :show_under_answer
end
