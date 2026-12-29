# frozen_string_literal: true

# The floating agent chat window (support_agents/_chat_panel) on the chat kit: the window's thread and
# conversation list as HTML, and a question answered with a Turbo Stream. Delegates to
# GenericChatAgent and persists conversations in AgentChatSession.
#
# @see GenericChatAgent
# @see AgentChatSession
# @see openspec/changes/ai-chat-kit/design.md (card ⑦ Screen back ends)

class SupportAgentChatsController < ApplicationController
  LLM_CONNECTIVITY_ERROR_PATTERN = /
    failed\ to\ open\ tcp\ connection|
    getaddrinfo|
    temporary\ failure\ in\ name\ resolution|
    name\ or\ service\ not\ known|
    connection\ refused|
    connection\ reset|
    network\ is\ unreachable|
    timed\ out|
    execution\ expired
  /ix

  # X1 — what a failed answer says when the AI service cannot be reached.
  UNREACHABLE = "AI service is temporarily unreachable (network/DNS). Please try again shortly."

  # Support Assistant limits — shared with WhatsApp in SupportAssistantLimits (security fixes F4, F5)
  TOO_LONG = SupportAssistantLimits::TOO_LONG
  DAILY_LIMIT_REACHED = SupportAssistantLimits::DAILY_LIMIT_REACHED
  # The placeholder answer's first progress label, shown at once (H3)
  INVESTIGATING = "Investigating…"
  TURN_RUNNING = "The last question is still being answered. Please wait for it, then ask again."

  skip_after_action :verify_authorized
  skip_after_action :verify_policy_scoped

  # POST /support_agents/:support_agent_id/chats — a question in the window. On success the window is
  # re-rendered for the conversation it went into (its list included); on failure the pending answer
  # reads "Not answered" with the reason and the question goes back in the box (X1, X2).
  def create
    # Outside the rescue below: a missing agent or a refusal is handled like anywhere else (404 / Pundit).
    load_window
    message = params[:message].to_s.strip
    # E4 — a blank question is never sent (the box blocks it too).
    return head(:unprocessable_entity) if message.blank?
    # add-support-assistant — the Customer Support chat answers in a background job (card ①)
    return ask_in_background(message) if background?

    ask_agent(message)
  end

  # GET /support_agents/:support_agent_id/chats — the window's inside: a conversation (the one asked
  # for, else the latest; none with new_session) and the record's conversation list.
  def index
    load_window
    @session = if params[:new_session].present? then nil
               elsif params[:session_id].present? then window_sessions.find_by(id: params[:session_id])
               else current_window_session
               end
    render partial: "support_agents/chat_window", locals: window_locals
  end

  # DELETE /support_agents/:support_agent_id/chats/:id — H49: the user's own conversation, marked deleted
  # (soft delete), never removed. From the window's trash button (inside its frame) the window opens on a
  # new conversation; any other request gets 204.
  def destroy
    @support_agent = SupportAgent.find(params[:support_agent_id])
    authorize @support_agent, :show?
    # Only the user's own conversation with this agent, and not one already deleted
    session = own_sessions.find_by!(id: params[:id], support_agent: @support_agent)
    session.soft_delete!
    return head(:no_content) if request.headers["Turbo-Frame"].blank?

    load_window
    @session = nil
    render partial: "support_agents/chat_window", locals: window_locals
  end

  private

  # @return [Boolean] whether this agent's window answers in a job (the Support Assistant)
  def background?
    BaseChatProvider.provider_class_for(@support_agent).runs_in_background?
  end

  # The Support Assistant's question: saved with a placeholder answer, answered by SupportAssistantTurnJob,
  # which fills the placeholder and broadcasts the window (as the Support Console does). The window is
  # re-rendered from the database now, so the placeholder shows "Investigating…" (H3).
  #
  # @param message [String]
  def ask_in_background(message)
    # E9 — the length limit, said in the answer, with the question back in the box
    return render_failed_answer(TOO_LONG, message, status: :unprocessable_entity) if SupportAssistantLimits.too_long?(message)

    placeholder = nil
    busy = false
    limit_reached = false
    # Under "Login as" the questions count against the support user, never the client
    asker = current_user.support_user || current_user
    # The asker's row is locked while checking and saving, so two posts at once (a fast double press,
    # a retry, a second tab) cannot both pass the checks and start two paid turns
    asker.with_lock do
      if (asked = already_asked)
        # E2 — a second press of Ask with the same request id adds nothing and is not counted again: the
        # window shows the first
        @session = asked.agent_chat_session
      elsif SupportAssistantLimits.daily_limit_reached?(asker, @support_agent)
        # E40, X70 — 50 questions per user per day, this chat only (the LP chat has no such cap). Checked under
        # the lock (parallel posts at 49 cannot all pass) and from a counter deleting conversations cannot lower
        limit_reached = true
      else
        @session = GenericChatAgent.session_for(support_agent: @support_agent, target: @target, analyst: current_user, channel: "web",
                                                session_id: params[:session_id].presence, support_user_id: current_user.support_user_id,
                                                new_session: ActiveModel::Type::Boolean.new.cast(params[:new_session]))
        # One turn at a time per conversation: the box is disabled while one runs, so only another
        # tab or a direct post gets here
        busy = turn_running?(@session)
        unless busy
          placeholder = save_turn(message)
          # X70 — counted with the save, inside the same lock
          SupportAssistantLimits.count_question(asker, @support_agent)
        end
      end
    end
    return render_failed_answer(SupportAssistantLimits.daily_limit_message(@support_agent.entity), message, status: :too_many_requests) if limit_reached
    return render_failed_answer(TURN_RUNNING, message, status: :conflict) if busy

    # Queued after the lock is released and the rows are committed
    SupportAssistantTurnJob.perform_later(placeholder.id) if placeholder
    render_window_stream
  end

  # Saves the question and its placeholder answer.
  # @return [AgentChatMessage] the placeholder the turn fills
  def save_turn(message)
    request_id = request_id_param
    placeholder = AgentChatMessage.transaction do
      # H35, E46 — the page the question was asked from, and whether the user left its chip on; H51, X77 — the
      # model picked in the window, kept only when the firm is set up for it (else the agent's own answers)
      model = SupportAssistantModelChoice.new(@support_agent).allowed(params[:llm_model])
      @session.agent_chat_messages.create!(role: "user", content: message, channel: "web",
                                           metadata: { "request_id" => request_id, "page_ref" => page_ref&.to_h(included: include_page?),
                                                       "model" => model }.compact)
      @session.agent_chat_messages.create!(role: "assistant", content: AiChatItem::PLACEHOLDERS.first, channel: "web",
                                           metadata: { "turn_status" => "queued", "request_id" => request_id,
                                                       "progress" => [INVESTIGATING] }.compact)
    end
    @session.touch
    placeholder
  end

  # @return [Boolean] the conversation's last answer is still queued or running
  def turn_running?(session)
    last_answer = session.agent_chat_messages.where(role: "assistant").order(:id).last
    %w[queued running].include?(last_answer&.metadata.to_h["turn_status"])
  end

  # The composer's request id (a UUID per box render); anything else is ignored.
  def request_id_param
    id = params[:request_id].to_s
    id if id.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/i)
  end

  # E2 — the question already saved under this request id, in any of the user's conversations here
  # (a double press on a new conversation sends new_session twice). Recent questions only.
  #
  # @return [AgentChatMessage, nil]
  def already_asked
    request_id = request_id_param
    return nil if request_id.blank?

    AgentChatMessage.where(agent_chat_session: window_sessions, role: "user", created_at: 10.minutes.ago..)
                    .includes(:agent_chat_session).find { |m| m.metadata.to_h["request_id"] == request_id }
  end

  # Asks GenericChatAgent and renders the window, or the failed answer (X1, X2).
  #
  # @param message [String]
  def ask_agent(message)
    result = GenericChatAgent.call(
      support_agent_id: @support_agent.id,
      target: @target,
      user_message: message,
      analyst_id: current_user.id,
      # E9, E10 — the conversation the window shows (decision 6); GenericChatAgent checks it is ours.
      session_id: params[:session_id].presence,
      new_session: ActiveModel::Type::Boolean.new.cast(params[:new_session])
    )

    if result.success?
      @session = result[:chat_session]
      render_window_stream
    else
      render_failed_answer("Chat agent execution failed", message, status: :unprocessable_entity)
    end
  rescue StandardError => e
    if llm_connectivity_error?(e)
      Rails.logger.warn "[SupportAgentChatsController] LLM connectivity error: #{e.message}"
      render_failed_answer(UNREACHABLE, message, status: :service_unavailable)
    else
      Rails.logger.error "[SupportAgentChatsController] #{e.message}\n#{Array(e.backtrace).first(5).join("\n")}"
      render_failed_answer("Chat error: #{e.message}", message, status: :internal_server_error)
    end
  end

  # The agent (authorized), the record the window is about (authorized), and the user's sessions on it.
  def load_window
    @support_agent = SupportAgent.find(params[:support_agent_id])
    authorize @support_agent, :show?
    # X2, X5, X8 — the Support Assistant's window obeys every switch, even when asked for directly
    authorize @support_agent, :support_assistant? if background?
    chattable = find_chattable
    # H3-3 - no (or no usable) record named: the window is about the agent, as before
    @target = chattable || @support_agent
    # H3-1, H3-2 - a named record must be one the user may see
    authorize_target if chattable
  end

  # H3-1, H3-2, H3-X - each record's own policy decides (show?). A class with no policy counts as
  # refused, not as a server error. Raises Pundit::NotAuthorizedError, handled by deny_access.
  def authorize_target
    authorize @target, :show?
  rescue Pundit::NotDefinedError
    # No policy for this record type: refuse it like any other unauthorized record
    raise Pundit::NotAuthorizedError, "not allowed to chat about #{@target.class.name}"
  end

  # The conversation the window opens on: the latest, unless it has been idle past GenericChatAgent's
  # limit — then a new one, as asking would start one anyway (E18). Reopening it from the list continues it.
  def current_window_session
    latest = window_sessions.order(updated_at: :desc).first
    latest unless latest.nil? || GenericChatAgent.session_expired?(latest)
  end

  # X7, E13 — only the current user's conversations with this agent about this record; H49 — none deleted.
  def window_sessions
    own_sessions.where(chattable: @target, support_agent: @support_agent)
  end

  # Under "Login as" the Support Assistant's conversations are the support user's (AgentChatSession.owned_by); the
  # other agents' chats keep their one list per user.
  def own_sessions
    background? ? AgentChatSession.kept.owned_by(current_user) : AgentChatSession.kept.where(analyst_id: current_user.id)
  end

  def window_locals
    { support_agent: @support_agent, chattable: @target, session: @session, sessions: window_sessions,
      page_ref:, include_page: include_page? }
  end

  # H36 — the page the window was opened on (the Support Assistant only), checked again as this user:
  # a record they may not see drops it silently (X56). Nil for every other chat.
  #
  # @return [SupportAssistantPageRef, nil]
  def page_ref
    return @page_ref if defined?(@page_ref)

    @page_ref = background? ? SupportAssistantPageRef.from_params(current_user, params) : nil
  end

  # E46 — the chip is on when the window opens; the box posts include_page only while it is on
  def include_page?
    return true if action_name == "index"

    params[:include_page] == "1"
  end

  # Replaces the whole window frame: the thread now holds the answer, and the list the conversation.
  def render_window_stream
    render turbo_stream: turbo_stream.replace(helpers.agent_chat_frame_id(@support_agent),
                                              partial: "support_agents/chat_window", locals: window_locals)
  end

  # The pending question and answer become this attempt's question and failed answer, under ids of
  # their own — so a retry's pending pair (the composer's fixed ids) is found again, however many times
  # it fails (X1) — and the question goes back in the box.
  def render_failed_answer(reason, message, status:)
    frame_id = helpers.agent_chat_frame_id(@support_agent)
    @session = window_sessions.find_by(id: params[:session_id]) if params[:session_id].present?
    attempt = SecureRandom.hex(6)
    question = AiChatItem.transient(dom_id: "#{frame_id}-question-#{attempt}", role: "user", content: message)
    item = AiChatItem.transient(dom_id: "#{frame_id}-answer-#{attempt}", role: "assistant", content: reason, status: :failed)
    render status: status, turbo_stream: [
      turbo_stream.replace("#{frame_id}-pending-question", partial: "ai_chat/question", locals: { item: question }),
      turbo_stream.replace("#{frame_id}-pending-answer", partial: "ai_chat/answer", locals: { item: item, mode: :rich }),
      turbo_stream.replace("#{frame_id}-composer", partial: "support_agents/chat_composer",
                                                   locals: window_locals.merge(value: message,
                                                                               new_session: params[:new_session].present?))
    ]
  end

  # The record named by chattable_type / chattable_id, or nil (the window is then about the agent).
  #
  # @return [ApplicationRecord, nil]
  def find_chattable
    return nil unless params[:chattable_type].present? && params[:chattable_id].present?

    # H3-3 - resolve the name without constantize: an unknown name is nil, never an arbitrary constant
    klass = params[:chattable_type].to_s.safe_constantize
    # H3-3 - only concrete models (Kernel, ActiveRecord::Base, ApplicationRecord are not)
    return nil unless klass.is_a?(Class) && klass < ApplicationRecord && !klass.abstract_class?

    # An unknown id is nil too: the window falls back to the agent, as before
    klass.find_by(id: params[:chattable_id])
  end

  def llm_connectivity_error?(error)
    each_error_cause(error).any? do |ex|
      ex.is_a?(SocketError) ||
        ex.is_a?(Timeout::Error) ||
        ex.is_a?(Errno::ECONNREFUSED) ||
        ex.is_a?(Errno::ECONNRESET) ||
        ex.is_a?(Errno::EHOSTUNREACH) ||
        ex.is_a?(Errno::ENETUNREACH) ||
        ex.message.to_s.match?(LLM_CONNECTIVITY_ERROR_PATTERN)
    end
  end

  def each_error_cause(error)
    causes = []
    current = error

    while current && causes.exclude?(current)
      causes << current
      current = current.cause
    end

    causes
  end
end
