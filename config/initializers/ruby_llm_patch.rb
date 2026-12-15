# config/initializers/ruby_llm_patch.rb
#
# Written against ruby_llm 2.2, where Chat#complete loops in #continue_turn and every
# model request goes through #generate (one call per tool round).

# Our addition to RubyLLM::Chat: a limit on tool rounds that ends with a readable answer.
#
# Prepended, never aliased: 2.2 already prepends its own wrapper (Chat::AgentRun) over #generate, so
# `alias original_generate generate` picks up that wrapper, which calls the patched method again without end.
module RubyLlmChatPatch
  attr_accessor :max_tool_iterations

  # Reset the tool iteration count once per completion loop. #complete runs its loop here, and a
  # saved chat also comes straight here to answer a question that arrived while it was running.
  def continue_turn(**, &)
    @tool_iteration_count = 0
    super
  end

  # Tool Loop Protection: count model requests within one completion loop and stop
  # once the limit is passed. Default raised from 15 → 25 to accommodate the KPI batching
  # flow in PortfolioAssistant (list_portfolio_companies → list_portfolio_kpis → plot_chart)
  # which legitimately requires more turns than a simple single-tool query.
  # Configurable via MAX_TOOL_ITERATIONS env var to allow per-environment tuning.
  def generate(&)
    @tool_iteration_count ||= 0
    @tool_iteration_count += 1

    limit = @max_tool_iterations || ENV.fetch('MAX_TOOL_ITERATIONS', '25').to_i
    return super if @tool_iteration_count <= limit

    error_msg = "Error: Maximum tool execution limit reached (#{limit} turns). " \
                "The assistant stopped to prevent an excessively long processing time or infinite loop. " \
                "Please try refining your request or asking for data in smaller batches."

    # A plain assistant reply (no tool calls) ends the #complete loop. Add it the way a
    # generated reply is added so the ActiveRecord callbacks persist and broadcast it.
    response = RubyLLM::Message.new(role: :assistant, content: error_msg)
    run_callbacks(:before_message)
    add_message(response)
    run_callbacks(:after_message, response)

    response
  end
end

RubyLLM::Chat.prepend(RubyLlmChatPatch)
