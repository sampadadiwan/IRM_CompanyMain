# frozen_string_literal: true

# Abstract base class for chat providers. Each SupportAgent type maps to a
# domain-specific provider that supplies the system prompt, context data,
# and LangChain tools for the chat session.
#
# Subclasses must implement `system_prompt`. Optionally override
# `build_context` and `tools`.
#
# @see DefaultChatProvider
# @see CashFlowChatProvider

class BaseChatProvider
  attr_reader :support_agent, :target, :analyst, :channel

  # @param support_agent [SupportAgent]
  # @param target [Object] the entity/subject of this chat (e.g. a Fund, a User)
  # @param analyst [User] the user who is chatting
  # @param channel [String] delivery channel — "web" or "whatsapp"
  def initialize(support_agent:, target:, analyst:, channel: "web")
    @support_agent = support_agent
    @target = target
    @analyst = analyst
    @channel = channel || "web"
  end

  # @return [String] system prompt for the LLM. Must be overridden.
  # @raise [NotImplementedError]
  def system_prompt
    raise NotImplementedError
  end

  # @return [String] optional domain-specific context string injected into the chat.
  def build_context
    ""
  end

  # @return [Array<RubyLLM::Tool>] tools the LLM may call in this chat.
  def tools
    []
  end

  # @return [Integer, nil] maximum tool call iterations before auto-escalation, nil for no cap
  def max_tool_iterations
    nil
  end

  # ---- Opt-in hooks (openspec/changes/add-support-assistant, card ③) ------------------------------
  # Every default below is what every chat did before the Support Assistant; only FmCsChatProvider
  # overrides them, so the LP chat and the other agents' chats behave exactly as they did (H33, H34).

  # @return [Boolean] true when the web window answers in a background job (SupportAssistantTurnJob)
  #   instead of inline in the request
  def self.runs_in_background?
    false
  end

  # Per-turn facts the engine hands over before the tools are built: the code version the turn reads,
  # the request it answers, and a callback for progress labels.
  #
  # @param code_rev [String, nil]
  # @param request_id [String, nil]
  # @param on_progress [#call, nil] called with the progress labels so far
  # @return [self]
  def turn_context(code_rev: nil, request_id: nil, on_progress: nil, page_ref: nil)
    self
  end

  # @return [#call, nil] called with the final answer text, returns the text to save; nil: saved as is
  def answer_filter
    nil
  end

  # @return [Hash] merged into the saved assistant message's metadata; empty: nothing is added
  def message_metadata
    {}
  end

  # Called before each tool call, only for providers that cap tool calls (max_tool_iterations).
  #
  # @param _tool_call [RubyLLM::ToolCall]
  def on_tool_call(_tool_call); end

  # Called once the question's chat has its instructions, tools and history, before the model is asked.
  #
  # @param _chat [RubyLLM::Chat]
  def chat_ready(_chat); end

  # Called for each tool call past max_tool_iterations.
  #
  # @param _chat [RubyLLM::Chat]
  # @return [Boolean] true when the provider is ending the question with an answer itself; false escalates it
  def answer_at_limit(_chat)
    false
  end

  # @param _tool_call [RubyLLM::ToolCall]
  # @return [Boolean] true for a call that does not count towards max_tool_iterations
  def free_tool_call?(_tool_call)
    false
  end

  # Factory: resolves the right provider based on agent_type.
  # Each agent type maps to a domain-specific provider that supplies
  # the system prompt, context data, and tools for the chat.
  #
  # @param provider_class [Class<BaseChatProvider>, nil] add-jarvis-slow-brain: a deep run names its own provider (a subclass of the
  #   agent's); nil keeps the agent's, which is what every other caller gets
  # @param options [Hash] extra keyword arguments for that provider (a deep run passes its run)
  def self.resolve(support_agent:, target:, analyst:, channel: "web", provider_class: nil, **)
    (provider_class || provider_class_for(support_agent)).new(support_agent: support_agent, target: target, analyst: analyst, channel: channel, **)
  end

  # The provider class for an agent, without building one (the chat window asks runs_in_background?).
  #
  # @param support_agent [SupportAgent]
  # @return [Class<BaseChatProvider>]
  def self.provider_class_for(support_agent)
    case support_agent.agent_type
    when "CashFlowAssistantAgent" then defined?(CashFlowChatProvider) ? CashFlowChatProvider : DefaultChatProvider
    when "CallNoticeAgent" then defined?(CallNoticeChatProvider) ? CallNoticeChatProvider : DefaultChatProvider
    when "PortfolioReportAgent" then defined?(PortfolioChatProvider) ? PortfolioChatProvider : DefaultChatProvider
    when "PortfolioCompanyAgent" then defined?(PortfolioCompanyChatProvider) ? PortfolioCompanyChatProvider : DefaultChatProvider
    when "LpAssistantAgent" then defined?(LpChatProvider) ? LpChatProvider : DefaultChatProvider
    when "PortfolioAssistantAgent" then defined?(PortfolioAssistantChatProvider) ? PortfolioAssistantChatProvider : DefaultChatProvider
    when "CustomerSupportAgent" then defined?(FmCsChatProvider) ? FmCsChatProvider : DefaultChatProvider
    # PRD §12.3 — PresentationChatProvider loads SupportAgentReport.json_fields
    # as context so the GP can ask follow-ups without re-running the agent.
    when "PresentationAnalystAgent" then defined?(PresentationChatProvider) ? PresentationChatProvider : DefaultChatProvider

    else DefaultChatProvider
    end
  end

  private

  def strict_scope_prompt
    <<~PROMPT
      STRICT SCOPE:
      - You MUST ONLY answer questions related to the data provided to you.
      - If the user asks about anything unrelated to your domain, politely decline and redirect.
      - Example: "I can only help with questions related to the data I have. Could you ask me something about that instead?"
      - NEVER answer general knowledge questions, trivia, or anything outside the provided data.
    PROMPT
  end

  def chart_rendering_prompt
    <<~PROMPT
      CHART RENDERING:
      When the user asks for a chart, graph, or visualization, output this exact HTML:
      <div data-controller="chart-renderer" data-chart-renderer-spec-value='CHART_JSON_HERE' style="width:100%;height:320px;position:relative">
        <canvas data-chart-renderer-target="canvas" style="display:block;width:100%;height:100%"></canvas>
      </div>

      Where CHART_JSON_HERE is a valid Chart.js v4 config. Always include responsive options:
      {"type":"bar","data":{"labels":["A","B"],"datasets":[{"label":"Value","data":[100,200],"borderWidth":1}]},"options":{"responsive":true,"maintainAspectRatio":false,"plugins":{"legend":{"display":true}}}}

      Supported types: bar, line, pie, doughnut, scatter, radar, polarArea.
      Use REAL data from the context provided. Include a brief text summary before/after the chart.
      The JSON must use double quotes only (no single quotes inside the JSON value).
      Always include "responsive":true and "maintainAspectRatio":false in the options.
      STRICT JSON — NO JAVASCRIPT:
      - The chart spec MUST be strictly valid JSON, parseable by JSON.parse.
      - FORBIDDEN: `function(...)`, arrow functions `=>`, expressions, variables,
        tick callbacks, comments. Only strings, numbers, booleans, null, arrays, objects.
      - DO NOT add a y-axis tick callback to append "%" or any suffix. Instead include
        the unit in the dataset label, e.g. "label":"IRR (%)".
      - DO NOT embed computed values; pre-compute in SQL and pass literal numbers.

      Example of a valid line chart with percentage data:
      {"type":"line","data":{"labels":["Q1","Q2","Q3"],"datasets":[{"label":"IRR (%)","data":[12.3,13.1,14.5],"borderWidth":2,"fill":false}]},"options":{"responsive":true,"maintainAspectRatio":false,"plugins":{"legend":{"display":true}},"scales":{"y":{"beginAtZero":false}}}}

    PROMPT
  end

  def table_rendering_prompt
    <<~PROMPT
      TABLE AND COMPARISON RENDERING:
      When you receive scenario analysis results or data comparisons from a tool,
      always present the comparison as a styled HTML table — never as plain text or markdown tables.

      Use this style for comparison tables:
      - Table element: style="border-collapse:collapse;width:100%;margin:1em 0"
      - Header row: style="background:#1e3a5f;color:white;padding:8px 12px;text-align:left"
      - Data cells: style="padding:8px 12px;border-bottom:1px solid #e5e7eb"
      - Improved values (cash up, net position better, surplus, runway longer): style="color:#16a34a;font-weight:bold"
      - Worsened values (shortfall, net position worse, runway shorter): style="color:#dc2626;font-weight:bold"
      - Status SURPLUS: style="background:#dcfce7;color:#15803d;padding:2px 8px;border-radius:4px"
      - Status SHORTFALL: style="background:#fee2e2;color:#dc2626;padding:2px 8px;border-radius:4px"
      - Status WATCH: style="background:#fef9c3;color:#854d0e;padding:2px 8px;border-radius:4px"

      GENERAL HTML FORMATTING — apply to ALL responses:
      - Never use markdown bullet dashes (-) or ### headings. Always use HTML.
      - For any list of items, use: <ul style="margin:0.5em 0;padding-left:1.5em"><li style="margin:0.25em 0">...</li></ul>
      - For section headings, use: <strong style="display:block;margin:0.75em 0 0.25em">Heading</strong>
      - For introductory or summary text, use: <p style="margin:0.5em 0">...</p>
    PROMPT
  end
end
