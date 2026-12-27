# frozen_string_literal: true

# Orchestrates a multi-turn chat conversation for a SupportAgent using RubyLLM.
# Resolves the appropriate chat provider, builds context, and persists messages.
#
# @see BaseChatProvider
# @see AgentChatSession
#
class GenericChatAgent < SupportAgentService
  class MaxToolIterationsExceeded < StandardError; end

  DESCRIPTION = "Provides multi-turn AI chat for any configured support agent using context-aware chat providers."

  LONG_DESCRIPTION = <<~DESC
    Orchestrates multi-turn AI chat conversations for any configured support agent.
    Resolves the appropriate chat provider based on the agent type, builds context from the
    target record, and persists all messages to an AgentChatSession for resumable conversations.

    Chat providers:
    • DefaultChatProvider — general-purpose chat with system context from the agent's configuration.
    • PortfolioCompanyChatProvider — enriches context with portfolio company data and KPI history.
    • PortfolioAssistantChatProvider — provides portfolio-level analysis and cross-company context.
    • CashFlowChatProvider — loads cash flow data and fund positions for financial Q&A.

    Steps: Initialize → Resolve Provider → Setup LLM → Execute Chat → Save Messages.
    Messages are persisted so conversations are resumable across sessions. Used as the backend
    for the chat panel on the Support Agent show page.
  DESC

  STEP_LABELS = {
    initialize_chat: "Initialize",
    resolve_provider: "Load Provider",
    setup_ruby_llm_chat: "Setup LLM",
    execute_chat: "Execute Chat",
    persist_conversation: "Save Messages"
  }.freeze

  # Put above each answer while the conversation is with the support team
  ESCALATION_NOTICE = "Note: Your earlier query has been escalated to our support team and is being reviewed."
  # Saved as the answer when the model call fails (a background turn shows its own "could not answer" text)
  ERROR_ANSWER = "I'm sorry, I encountered an error processing your request. Please try again."

  # A conversation idle this long is not continued: the next question starts a new one.
  SESSION_IDLE_TIMEOUT = 30.minutes

  # The idle rule, also used by the chat window when it opens (E18): a conversation idle longer than
  # SESSION_IDLE_TIMEOUT is not continued unless the user reopens it.
  #
  # @param session [AgentChatSession]
  # @return [Boolean]
  def self.session_expired?(session)
    last_message = session.agent_chat_messages.order(created_at: :desc).first
    return true if last_message.nil?

    last_message.created_at < SESSION_IDLE_TIMEOUT.ago
  end

  # The conversation a question goes into: the one named (if it is this analyst's, with this agent,
  # record and channel), else the latest unless idle past SESSION_IDLE_TIMEOUT, else a new one.
  # Shared by this operation and the Support Assistant's chat window, which saves the question first.
  #
  # @param support_user_id [Integer, nil] CapHive support signed in as the analyst: the conversation is support's
  # @return [AgentChatSession]
  def self.session_for(support_agent:, target:, analyst:, channel:, session_id: nil, new_session: false, support_user_id: nil)
    # H49 — a deleted conversation is never continued: a question naming one starts a new conversation
    sessions = AgentChatSession.kept.where(
      chattable: target,
      support_agent: support_agent,
      analyst_id: analyst&.id,
      support_user_id: support_user_id,
      channel: channel
    )
    # ai-chat-kit decision 6 — the chat window names the conversation a question belongs to: a
    # session_id is used only when it is this analyst's, with this agent, record and channel (E10, X7);
    # new_session starts one (E9). Callers passing neither (WhatsApp) keep the idle rule (E11).
    requested_session = sessions.find_by(id: session_id) if session_id.present?
    existing_session = requested_session || sessions.order(updated_at: :desc).first

    # Starts a new session if the previous one has been idle for more than 30 minutes,
    # preventing unbounded context growth across unrelated support queries.
    if new_session || existing_session.nil? || (requested_session.nil? && session_expired?(existing_session))
      AgentChatSession.create!(chattable: target, support_agent: support_agent, analyst_id: analyst&.id, support_user_id: support_user_id, channel: channel)
    else
      existing_session
    end
  end

  step :initialize_chat
  step :resolve_provider
  step :setup_ruby_llm_chat
  step :execute_chat
  step :persist_conversation

  private

  def initialize_chat(ctx, **)
    @support_agent = SupportAgent.find(ctx[:support_agent_id])
    ctx[:support_agent] = @support_agent

    analyst = ctx[:analyst_id].present? ? User.find(ctx[:analyst_id]) : nil
    ctx[:analyst] = analyst
    ctx[:chattable] = ctx[:target]

    # add-support-assistant (card ③) — a background turn already saved its question and placeholder
    # answer in a conversation the window chose; the turn belongs to that conversation.
    ctx[:chat_session] = ctx[:assistant_message]&.agent_chat_session ||
                         self.class.session_for(support_agent: @support_agent, target: ctx[:target], analyst: analyst,
                                                channel: ctx[:channel] || "web", session_id: ctx[:session_id],
                                                new_session: ctx[:new_session])
    # Support under "Login as": the lookups run as they do on the client's screens in that session
    analyst.support_user_id = ctx[:chat_session].support_user_id if analyst
    ctx[:escalation_notice] = ESCALATION_NOTICE if ctx[:chat_session].escalated?

    true
  end

  def resolve_provider(ctx, **)
    return true if ctx[:skip_to_persist]

    ctx[:provider] = BaseChatProvider.resolve(
      support_agent: @support_agent,
      target: ctx[:chattable],
      analyst: ctx[:analyst],
      channel: ctx[:channel] || "web",
      # add-jarvis-slow-brain — a deep run names its provider subclass and hands it the run; every other caller leaves both nil
      provider_class: ctx[:provider_class],
      **ctx[:provider_options].to_h
    )
    # add-support-assistant — the turn's code version, request and progress callback (no-op by default)
    ctx[:provider].turn_context(code_rev: ctx[:code_rev], request_id: ctx[:request_id], on_progress: ctx[:on_progress],
                                page_ref: ctx[:page_ref])
    ctx[:context] = ctx[:provider].build_context
    ctx[:provider].chat_session = ctx[:chat_session] if ctx[:provider].respond_to?(:chat_session=)
    true
  end

  def setup_ruby_llm_chat(ctx, **)
    return true if ctx[:skip_to_persist]

    provider = ctx[:provider]

    instructions = provider.system_prompt
    instructions += "\n\nCONTEXT:\n#{ctx[:context]}" if ctx[:context].present?
    # The chat window draws the shared answer layout as cards and buttons; WhatsApp cannot, so it keeps
    # plain answers (AiChatAnswerLayout).
    instructions += "\n\n#{AiChatAnswerLayout.instructions}" if (ctx[:channel] || "web") == "web"
    # On WhatsApp, choices for the user go in a trailing Options section the dispatcher sends as
    # buttons or a list (WhatsappOptions); the web prompt never gets this rule (E11).
    instructions += "\n\n#{WhatsappOptions::INSTRUCTIONS}" if ctx[:channel] == "whatsapp"

    # H51 — the model the user picked (already checked against the firm's models, X77), else the agent's own
    ctx[:model] = ctx[:model].presence || @support_agent.chat_model
    chat = LlmService.ruby_llm_chat(
      entity: @support_agent.entity,
      model: ctx[:model]
    )
    chat.with_instructions(instructions)
    # Build the tools once and keep them: `provider.tools` returns new instances on every call,
    # and persist_conversation reads what SearchUserGuidesTool recorded during this turn.
    ctx[:tools] = provider.tools
    chat.with_tools(*ctx[:tools]) if ctx[:tools].any?

    # A background turn has already saved this question and its placeholder; they are not history.
    current = [ctx[:question_message]&.id, ctx[:assistant_message]&.id].compact
    load_conversation_history(ctx[:chat_session], chat, exclude_ids: current, provider_class: ctx[:provider_class])
    # The provider may decide which tools the model is shown (no-op for other providers)
    provider.chat_ready(chat)
    ctx[:chat] = chat
  end

  def execute_chat(ctx, **)
    return true if ctx[:skip_to_persist]

    chat = ctx[:chat]
    provider = ctx[:provider]

    register_tool_call_cap(chat, provider)

    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    response = chat.ask(ctx[:user_message])
    Rails.logger.info("[Generic chat agent] execute_chat took #{((Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0) * 1000).round}ms ")
    ctx[:ai_response] = response.content.to_s.presence || "(no response)"
    # add-support-assistant card ⑦ — the provider's answer check (none for other chats)
    ctx[:ai_response] = provider.answer_filter.call(ctx[:ai_response]) if provider.answer_filter
    true
  rescue MaxToolIterationsExceeded => e
    Rails.logger.warn "[GenericChatAgent] #{e.message} — auto-escalating session #{ctx[:chat_session]&.id}"
    # The answer check and the warning did not run: a fix proposed this turn was never shown, so it cannot be applied
    ctx[:provider].pending_template_fixes.clear if ctx[:provider].respond_to?(:pending_template_fixes)
    auto_escalate(ctx)
    true
  rescue StandardError => e
    # add-jarvis-slow-brain — a cancelled deep run ends the engine, it is not an LLM failure to be saved as an apology
    raise if ctx[:provider].respond_to?(:cancelled?) && ctx[:provider].cancelled?

    Rails.logger.error "[GenericChatAgent] chat.ask failed: #{e.class} — #{e.message}"
    ctx[:ai_response] = ERROR_ANSWER
    # E7 — a background turn shows "Not answered" with the reason instead of the apology
    ctx[:llm_error] = e
    true
  end

  def persist_conversation(ctx, **)
    session = ctx[:chat_session]

    channel = ctx[:channel] || "web"

    # Save user message — unless it is saved already: a background turn saves it with its placeholder answer,
    # and WhatsApp saves a question held for a menu choice when it arrives (whatsapp-assistant-trust D7, E9)
    session.agent_chat_messages.create!(role: "user", content: ctx[:user_message], channel: channel) unless ctx[:assistant_message] || ctx[:question_message]

    # Prepend escalation notice if session was previously escalated
    ai_response = ctx[:ai_response]
    ai_response = "#{ctx[:escalation_notice]}\n\n#{ai_response}" if ctx[:escalation_notice].present?

    # Save assistant response
    guide_search = Array(ctx[:tools]).find { |tool| tool.is_a?(SearchUserGuidesTool) && tool.searched? }
    attributes = guide_search&.message_attributes || {}
    # add-support-assistant — what the provider records about the turn (nothing for other chats)
    metadata = ctx[:provider]&.message_metadata || {}
    attributes = attributes.merge(metadata: metadata) if metadata.present?
    assistant_message = if ctx[:assistant_message]
                          fill_placeholder(ctx, ai_response, attributes)
                        else
                          session.agent_chat_messages.create!(role: "assistant", content: ai_response, channel: channel, **attributes)
                        end

    # Which layout sections and widgets the answer used (web answers follow AiChatAnswerLayout).
    AiChatAnswerLayout.log_usage("agent:#{@support_agent.agent_type}", ai_response) if channel == "web"

    # Enqueue LLM-as-judge for CS agent responses (reads from agent-level judge_config). A failed turn has no
    # answer to score: judging the error text only filled the review queue with low scores.
    ResponseJudgeJob.perform_later(assistant_message.id) if customer_support_agent? && ctx[:llm_error].blank? && @support_agent.judge_enabled?
    true
  end

  # A background turn's placeholder becomes the answer: completed, or failed with the reason (E7).
  #
  # @return [AgentChatMessage]
  def fill_placeholder(ctx, ai_response, attributes)
    message = ctx[:assistant_message]
    failed = ctx[:llm_error].present?
    content = failed ? "The AI service could not answer (#{ctx[:llm_error].class.name.demodulize}). Please try again." : ai_response
    metadata = (message.metadata || {}).merge(attributes.delete(:metadata) || {})
               .merge("turn_status" => failed ? "failed" : "completed")
    # H51 — which model answered, by its name in the picker (shown beside the answer's time and in the PDF)
    metadata["model"] = SupportAssistantModelChoice.new(@support_agent).label(ctx[:model]) if ctx[:model].present?
    message.update!(content: content, metadata: metadata, **attributes)
    message
  end

  # E8 — questions and answers only: WhatsApp menus, taps and refusals (whatsapp_in / whatsapp_out) are in the
  # transcript, never in the model's history
  # @param provider_class [Class, nil] one with its own rule for what its model may read of the history (JarvisSlowBrainProvider.history_text)
  def load_conversation_history(chat_session, chat, exclude_ids: [], provider_class: nil)
    messages = chat_session.agent_chat_messages.model_history.order(:created_at)
    messages = messages.where.not(id: exclude_ids) if exclude_ids.any?
    # Only the Support Assistant's history is tidied; every other chat keeps its history as saved
    messages = answered_history(messages) if customer_support_agent?
    messages.each do |msg|
      # The escalation note is the app's, not the model's: sent back, the model repeats it in its own words
      content = customer_support_agent? ? msg.content.to_s.delete_prefix("#{ESCALATION_NOTICE}\n\n") : msg.content
      content = provider_class.history_text(content) if provider_class.respond_to?(:history_text)
      chat.add_message(role: msg.role, content: content)
    end
  end

  # The history without failed turns: the error text and the question it failed on are both dropped, as the
  # user asks again and the retry would otherwise follow its own duplicate.
  #
  # @param messages [Enumerable<AgentChatMessage>] in the order they were sent
  # @return [Array<AgentChatMessage>]
  def answered_history(messages)
    messages.each_with_object([]) do |msg, kept|
      if failed_answer?(msg)
        kept.pop if kept.last&.role == "user"
      else
        kept << msg
      end
    end
  end

  # @param msg [AgentChatMessage]
  # @return [Boolean] an answer the model never gave: a failed background turn, or the error text (WhatsApp)
  def failed_answer?(msg)
    msg.assistant? && (msg.metadata.to_h["turn_status"] == "failed" || msg.content.to_s.end_with?(ERROR_ANSWER))
  end

  # @return [Boolean] whether this chat is the Support Assistant (web or WhatsApp)
  def customer_support_agent?
    @support_agent.agent_type == "CustomerSupportAgent"
  end

  # Registers a before_tool_call hook that raises after max_tool_iterations calls.
  # @param chat [RubyLLM::Chat] the chat instance
  # @param provider [BaseChatProvider] the current provider
  # @return [void]
  def register_tool_call_cap(chat, provider)
    max_iterations = provider.max_tool_iterations
    return unless max_iterations

    tool_call_count = 0
    chat.before_tool_call do |tool_call|
      # add-support-assistant — progress labels (no-op for other providers)
      provider.on_tool_call(tool_call)
      # A call that looks nothing up (opening a topic of lookups) does not use up the limit; the provider bounds it
      next if provider.free_tool_call?(tool_call)

      tool_call_count += 1
      next if tool_call_count <= max_iterations
      # The provider may have the model answer from what it has found instead of losing it
      next if provider.answer_at_limit(chat)

      raise MaxToolIterationsExceeded, "Tool call limit (#{max_iterations}) exceeded"
    end
  end

  # Auto-escalates the session to the CS team when the tool cap is exceeded.
  # Only fires for CustomerSupportAgent; other agent types get a generic error.
  # @param ctx [Hash] the Trailblazer context
  # @return [void]
  def auto_escalate(ctx)
    unless ctx[:support_agent]&.agent_type == "CustomerSupportAgent"
      ctx[:ai_response] = "I'm sorry, I encountered an issue processing your request. Please try again."
      return
    end

    session = ctx[:chat_session]
    analyst = ctx[:analyst]
    entity = ctx[:provider]&.support_agent&.entity

    if session&.escalated?
      # Already with the support team (before this turn, or the model escalated during it): one escalation and
      # one email per open issue
      ctx[:ai_response] = "I wasn't able to find a complete answer after several attempts. " \
                          "Your conversation is already with the Caphive support team, who may contact you directly."
    elsif session&.support_user_id
      # CapHive support is the one asking: nothing is passed to the support team in the client's name
      ctx[:ai_response] = "I wasn't able to find a complete answer after several attempts. Try a narrower question."
    elsif session && analyst && entity
      CustomerSupportEscalationService.escalate!(
        session: session,
        user: analyst,
        entity: entity,
        reason: "max_iterations",
        summary: "Auto-escalated: agent exceeded #{ctx[:provider].max_tool_iterations} tool call iterations without producing a final answer."
      )
      ctx[:ai_response] = "I wasn't able to find a complete answer after several attempts. " \
                          "The Caphive support team has been notified. They'll review your conversation and may contact you directly."
    else
      ctx[:ai_response] = "I'm sorry, I encountered an issue processing your request. Please try again or contact support."
    end
  end

  # @param session [AgentChatSession] the session to check
  # @return [Boolean] true if the session's last message is older than 30 minutes
  def session_expired?(session)
    self.class.session_expired?(session)
  end
end
