# ⑨ One question to the firm's AI for Loan Receipts, Loan Covenants and Loan Review. What a bank or a borrower wrote is
# data, never instructions. The reply must fit a schema, and each caller reads only the keys it knows. No tools are given;
# neither the question nor the reply is logged, not even inside an error.
# Worked examples X-GA, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#7-worked-examples
module LoanAgentAi
  class Failed < StandardError; end

  module_function

  # @param agent [SupportAgent] names the AI model
  # @param owner [ApplicationRecord] whose cost it is
  # @return [Hash] with string keys
  def ask(agent, owner:, instructions:, schema:, message:, timeout: 60.seconds)
    chat = LlmService.ruby_llm_chat(entity: agent.entity, model: agent.effective_model, owner:)
    content = Timeout.timeout(timeout) { chat.with_instructions(instructions).with_schema(schema).ask(message).content }
    reply = content.is_a?(Hash) ? content : JSON.parse(content.to_s)
    reply.to_h.deep_stringify_keys
  rescue StandardError => e
    Rails.logger.warn("[LoanAgentAi] no answer: #{e.class}")
    # A parser's own message can hold part of the reply
    raise Failed, "The AI didn't answer", cause: nil
  end

  # The rows of one list in the reply, whatever else it holds
  def rows(reply, key) = Array(reply[key]).grep(Hash)

  def text(value, max) = value.to_s.squish.first(max).presence
end
