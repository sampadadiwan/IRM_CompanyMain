# frozen_string_literal: true

# Orchestrates inbound WhatsApp conversations.
#
# Responsibilities:
#   1. Identify the user and entity from the incoming message.
#   2. Find or create a WhatsApp-channel AgentChatSession.
#   3. Drive a state machine through:
#        nil / awaiting_agent_selection → handle_agent_selection
#        awaiting_fund_selection        → handle_fund_selection
#        active                         → handle_message (or feedback)
#   4. Call GenericChatAgent for active sessions and return the response via WATI.
#
# The dispatcher only owns channel-specific concerns (menus, fund selection,
# feedback prompts, response formatting). The agent layer remains channel-agnostic.
#
# @see WhatsappAgentJob
# @see GenericChatAgent
# @see WhatsappResponseFormatter
class WhatsappChatDispatcher
  SESSION_TIMEOUT = 30.minutes

  MENU_KEYWORD_REGEX = /\A\s*(menu)\s*\z/i
  GOODBYE_KEYWORD_REGEX = /\b(thanks|bye|done)\b/i

  # List / button texts (WhatsApp allows 20 characters)
  AGENT_BUTTON_TEXT = "Choose"
  FUND_BUTTON_TEXT = "Choose fund"
  # WhatsApp's limit on the body of a button or list message
  INTERACTIVE_BODY_LIMIT = 1024

  # Agent menu: the button title (fits 20 characters) and the explanation shown above the buttons
  AGENT_MENU_LABELS = {
    "LpAssistantAgent" => ["Investment queries", "view fund data, SOA, performance"],
    "CustomerSupportAgent" => ["Platform support", "how-to questions, troubleshooting"]
  }.freeze

  # @param user_id [Integer]
  # @param message_text [String]
  # @param conversation_id [String] WATI conversation ID from the inbound webhook
  def self.call(user_id:, message_text:, conversation_id: nil)
    new(user_id: user_id, message_text: message_text, conversation_id: conversation_id).call
  end

  def initialize(user_id:, message_text:, conversation_id: nil)
    @user_id = user_id
    @user            = User.find_by(id: user_id)
    @message         = message_text.to_s.strip
    @conversation_id = conversation_id.presence
  end

  def call
    unless @user
      send_unrecognised_user_message
      return
    end

    session = find_or_create_wa_session

    unless session
      # message is already sent in find_or_create_wa_session (no eligible agents)
      return
    end

    case session.wa_state
    when nil
      handle_new_session(session)
    when "awaiting_agent_selection"
      handle_agent_selection(session)
    when "awaiting_fund_selection"
      handle_fund_selection(session)
    when "active"
      handle_active_session(session)
    end
  rescue StandardError => e
    Rails.logger.error "[WhatsappChatDispatcher] error for user=#{@user_id}: #{e.class} — #{e.message}\n#{e.backtrace.first(5).join("\n")}"
  end

  private

  # ─── Session management ────────────────────────────────────────────────────

  def find_or_create_wa_session
    session = AgentChatSession
              .joins(:support_agent)
              .where(analyst_id: @user.id, channel: "whatsapp", status: "active")
              .where("agent_chat_sessions.updated_at > ?", SESSION_TIMEOUT.ago)
              .order(updated_at: :desc)
              .first

    return session if session

    # Create a skeleton session without a support_agent; we'll assign it after
    # agent selection. Use the first enabled chat agent as a placeholder because
    # the association is NOT NULL. We'll overwrite it when selection is made.
    placeholder_agent = eligible_agents.first
    @agent = placeholder_agent
    return send_no_assistant_available_message if placeholder_agent.nil?

    AgentChatSession.create!(
      analyst: @user,
      support_agent: placeholder_agent,
      channel: "whatsapp",
      status: "active",
      wa_state: nil,
      wa_metadata: {}
    )
  end

  # ─── State handlers ────────────────────────────────────────────────────────

  # Called when a session is brand-new (wa_state = nil).
  def handle_new_session(session)
    agents = eligible_agents
    if agents.empty?
      send_message("Sorry, no AI assistants are available for your account at this time.")
      return
    end

    if agents.size == 1
      auto_select_agent(session, agents.first)
    else
      present_agent_menu(session, agents)
    end
  end

  # Called when wa_state = "awaiting_agent_selection".
  def handle_agent_selection(session)
    if MENU_KEYWORD_REGEX.match?(@message)
      reset_session(session)
      return handle_new_session(session)
    end

    options = WhatsappOptions.from_metadata((session.wa_metadata || {})["agent_options"])
    return handle_new_session(session) unless options

    # H5 tapped, or typed number / name
    choice = options.match(@message)
    unless choice
      offer("Please choose one of these.", options, button_text: AGENT_BUTTON_TEXT)
      return
    end

    @agent = SupportAgent.find_by(id: choice.dig("value", "support_agent_id"))
    unless @agent
      Rails.logger.error "[WhatsappChatDispatcher] Invalid agent selection for user=#{@user_id}; message - #{@message}"
      send_message("Sorry, we couldn't find that agent. Please try again.")
      return
    end

    session.update!(support_agent: @agent)

    if @agent.agent_type == "LpAssistantAgent"
      transition_to_fund_selection(session)
    else
      session.update!(wa_state: "active")

      # Transform the selection message to something meaningful before processing
      # This prevents the AI from saying "I don't understand '2'"
      @message = "I'd like assistance with the platform."
      handle_message(session)
    end
  end

  # Called when wa_state = "awaiting_fund_selection".
  def handle_fund_selection(session)
    if MENU_KEYWORD_REGEX.match?(@message)
      reset_session(session)
      return handle_new_session(session)
    end

    metadata = session.wa_metadata || {}
    fund_options = metadata["fund_options"]

    unless fund_options
      # First pass — present fund menu
      present_fund_menu(session)
      return
    end

    # H1 tapped, E1 typed number, E2 typed name. The fund id comes from the saved set, which was
    # built from Fund.for_investor(@user) — never from the reply itself.
    options = WhatsappOptions.from_metadata(fund_options)
    choice = options&.match(@message)

    unless choice
      options ? offer("Please choose a fund.", options, button_text: FUND_BUTTON_TEXT) : present_fund_menu(session)
      return
    end

    metadata["selected_fund_id"] = choice.dig("value", "fund_id")
    session.update!(wa_state: "active", wa_metadata: metadata)

    send_message("Great! I'll answer your questions about *#{choice['text']}*. What would you like to know?")
  end

  # Called when wa_state = "active".
  def handle_active_session(session)
    if MENU_KEYWORD_REGEX.match?(@message)
      reset_session(session)
      return handle_new_session(session)
    end

    metadata = session.wa_metadata || {}

    # D7 — choices the assistant offered last only until the next message, matched or not
    pending = WhatsappOptions.from_metadata(metadata["pending_options"])
    if pending
      metadata = metadata.except("pending_options")
      session.update!(wa_metadata: metadata)
    end

    if metadata["awaiting_feedback_notes"]
      record_negative_feedback_notes(session, metadata)
      reset_session(session)
      return
    end

    if metadata["awaiting_feedback"] && handle_feedback_reply(session, metadata)
      return
      # Non-feedback reply — fall through to process as a new message
    end

    if GOODBYE_KEYWORD_REGEX.match?(@message)
      send_message("Thanks for chatting! If you have more questions, just send another message.")
      support_agent = session.support_agent
      send_feedback_prompt(session) if support_agent.agent_type == "CustomerSupportAgent"
      return
    end

    # H4, E7, E9 — a tapped or typed offered choice reaches the assistant as its full text;
    # E8, X3 — anything else is a new question and goes as typed
    chosen = pending&.match(@message)
    @message = chosen["text"] if chosen

    handle_message(session)
  end

  # ─── Core message processing ────────────────────────────────────────────────

  def handle_message(session)
    support_agent = session.support_agent
    chattable = resolve_chattable(session, support_agent)

    if support_agent.agent_type == "LpAssistantAgent" && chattable.nil?
      session.update!(wa_state: "awaiting_fund_selection")
      present_fund_menu(session)
      return
    end

    # F4 — X69, E55, E56: the Support Assistant's gate and limits, on every question (the LP Assistant is untouched)
    return if support_assistant_refused?(session, support_agent)

    result = GenericChatAgent.call(
      support_agent_id: support_agent.id,
      analyst_id: @user.id,
      target: chattable,
      user_message: @message,
      channel: "whatsapp"
    )

    # H3 — a trailing Options section becomes choices; E6, X2 — any other answer is sent whole
    text, choices = WhatsappOptions.split_answer(result[:ai_response].to_s)
    formatted = WhatsappResponseFormatter.format(text)
    return send_message(formatted) if choices.empty?

    offer_assistant_choices(session, formatted, WhatsappOptions.new(choices.map { |choice| { text: choice } }))
  end

  # F4 — the Support Assistant on WhatsApp passes what the web window passes, before every question: the gate
  # (SupportAgentPolicy#support_assistant?) and the shared limits (SupportAssistantLimits). Before this, the gate
  # was asked only when the agent was picked, so a 30-minute session outlived a switch turned off, and WhatsApp had
  # no length or daily limit at all. A refusal is sent as the web says it; nothing reaches the model.
  #
  # @return [Boolean] true when the question was refused (the reply is already sent)
  def support_assistant_refused?(session, support_agent)
    return false unless support_agent.agent_type == "CustomerSupportAgent"

    # X69 — a switch turned off mid-session: the job's words, and the session starts over
    unless SupportAgentPolicy.new(@user, support_agent).support_assistant?
      send_message(SupportAssistantTurnJob::NO_LONGER_AVAILABLE)
      reset_session(session)
      return true
    end

    # E56 — over 2,000 characters
    if SupportAssistantLimits.too_long?(@message)
      send_message(SupportAssistantLimits::TOO_LONG)
      return true
    end

    # E55 — the day's cap, checked and counted under the user's row lock as on the web (X70)
    limit_reached = false
    @user.with_lock do
      limit_reached = SupportAssistantLimits.daily_limit_reached?(@user, support_agent)
      SupportAssistantLimits.count_question(@user, support_agent) unless limit_reached
    end
    send_message(SupportAssistantLimits::DAILY_LIMIT_REACHED) if limit_reached
    limit_reached
  end

  # H2 — the answer carries the buttons or list when it fits WhatsApp's 1,024-character message
  # body; a longer answer goes first as text, then the choices on their own
  def offer_assistant_choices(session, formatted, options)
    session.update!(wa_metadata: (session.wa_metadata || {}).merge("pending_options" => options.to_metadata))

    if formatted.present? && formatted.length <= INTERACTIVE_BODY_LIMIT
      offer(formatted, options, button_text: AGENT_BUTTON_TEXT)
    else
      send_message(formatted) if formatted.present?
      offer("Choose one:", options, button_text: AGENT_BUTTON_TEXT)
    end
  end

  def resolve_chattable(session, support_agent)
    if support_agent.agent_type == "LpAssistantAgent"
      fund_id = (session.wa_metadata || {})["selected_fund_id"]
      Fund.find_by(id: fund_id)
    else
      support_agent
    end
  end

  # ─── Agent selection helpers ─────────────────────────────────────────────

  def eligible_agents
    @eligible_agents ||= begin
      all_agents = SupportAgent.for_user(@user).enabled.select(&:chat_enabled?)
      all_agents.select { |agent| agent_accessible_by_user?(agent) }
    end
  end

  def agent_accessible_by_user?(agent)
    case agent.agent_type
    when "LpAssistantAgent"
      InvestorAccess.exists?(entity_id: agent.entity_id, user_id: @user.id, approved: true)
    when "CustomerSupportAgent"
      # X11 — the Support Assistant's switches decide, as on the web (add-support-assistant, card ②)
      SupportAgentPolicy.new(@user, agent).support_assistant?
    else
      false
    end
  end

  def auto_select_agent(session, agent)
    @agent = agent
    session.update!(support_agent: agent)

    if agent.agent_type == "LpAssistantAgent"
      transition_to_fund_selection(session)
    else
      session.update!(wa_state: "active")
      handle_message(session)
    end
  end

  # One choice per agent type, short enough for a reply button; the longer explanation goes in the
  # message body (H5).
  def present_agent_menu(session, agents)
    choices = agents.uniq(&:agent_type).map do |agent|
      { text: AGENT_MENU_LABELS.fetch(agent.agent_type, AGENT_MENU_LABELS["CustomerSupportAgent"]).first,
        value: { "agent_type" => agent.agent_type, "support_agent_id" => agent.id } }
    end
    options = WhatsappOptions.new(choices)

    metadata = (session.wa_metadata || {}).merge("agent_options" => options.to_metadata)
    session.update!(wa_state: "awaiting_agent_selection", wa_metadata: metadata)

    explained = agents.uniq(&:agent_type).map do |agent|
      label, about = AGENT_MENU_LABELS.fetch(agent.agent_type, AGENT_MENU_LABELS["CustomerSupportAgent"])
      "• *#{label}* — #{about}"
    end
    offer("Hi #{@user.first_name}! How can I help you today?\n\n#{explained.join("\n")}\n\n" \
          "You can type *menu* at any time to see this menu again.", options, button_text: AGENT_BUTTON_TEXT)
  end

  # ─── Fund selection helpers ───────────────────────────────────────────────

  def transition_to_fund_selection(session)
    funds = accessible_funds
    if funds.empty?
      send_message("You don't appear to have access to any funds. Please contact your fund administrator.")
      return
    end

    if funds.size == 1
      fund = funds.first
      metadata = (session.wa_metadata || {}).merge("selected_fund_id" => fund.id)
      session.update!(wa_state: "active", wa_metadata: metadata)
      send_message("I'll answer your questions about *#{fund.name}*. What would you like to know?")
    else
      present_fund_menu(session, funds)
    end
  end

  def present_fund_menu(session, funds = nil)
    funds ||= accessible_funds
    options = WhatsappOptions.new(funds.map { |fund| { text: fund.name, value: { "fund_id" => fund.id } } })

    metadata = (session.wa_metadata || {}).merge("fund_options" => options.to_metadata)
    session.update!(wa_state: "awaiting_fund_selection", wa_metadata: metadata)

    offer("Which fund would you like to query?", options, button_text: FUND_BUTTON_TEXT)
  end

  def accessible_funds
    @funds ||= Fund.for_investor(@user)
                   .distinct
                   .to_a
    @funds
  end

  # ─── Feedback helpers ─────────────────────────────────────────────────────

  def send_feedback_prompt(session)
    metadata = (session.wa_metadata || {}).merge("awaiting_feedback" => true)
    session.update!(wa_metadata: metadata)
    send_message("Was this helpful? Reply *YES* or *NO*")
  end

  # @return [Boolean] true if message was handled as feedback, false if it should fall through
  def handle_feedback_reply(session, metadata)
    positive = /\A\s*(yes|👍|y)\s*\z/i.match?(@message)
    negative = /\A\s*(no|👎|n)\s*\z/i.match?(@message)

    if positive
      record_feedback(session, "positive", nil)
      clear_feedback_flags(session, metadata)
      send_message("Thank you for your feedback!")
      reset_session(session)
      return true
    end

    if negative
      new_metadata = metadata.merge("awaiting_feedback" => false, "awaiting_feedback_notes" => true)
      session.update!(wa_metadata: new_metadata)
      send_message("What could be improved?")
      return true
    end

    # Not a feedback reply — clear the flag so message is processed normally
    clear_feedback_flags(session, metadata)
    false
  end

  def record_negative_feedback_notes(session, metadata)
    record_feedback(session, "negative", @message)
    clear_feedback_flags(session, metadata)
    send_message("Thank you for your feedback!")
  end

  def record_feedback(session, rating, notes)
    last_assistant_msg = session.agent_chat_messages
                                .where(role: "assistant", channel: "whatsapp")
                                .order(created_at: :desc)
                                .first
    return unless last_assistant_msg

    feedback = last_assistant_msg.feedback || last_assistant_msg.build_feedback(
      entity_id: session.support_agent.entity_id,
      user: @user
    )
    feedback.update!(rating: rating, notes: notes, channel: "whatsapp")
  end

  def clear_feedback_flags(session, metadata)
    new_metadata = metadata.except("awaiting_feedback", "awaiting_feedback_notes")
    session.update!(wa_metadata: new_metadata)
  end

  # ─── Session reset ────────────────────────────────────────────────────────

  def reset_session(session)
    session.update!(
      wa_state: nil,
      wa_metadata: {},
      support_agent: eligible_agents.first || session.support_agent
    )
  end

  # ─── WATI delivery ────────────────────────────────────────────────────────

  def send_message(text)
    WhatsappGeneralNotification.send_session_message(
      { conversation_id: @conversation_id, whatsapp_number: @user.phone_with_call_code, message: text },
      **wati_credentials
    )
  end

  # Sends a choice set the way its size calls for — reply buttons (2–3) or a list (4–10) — and
  # falls back to numbered text for any other size, or when WATI refuses the interactive message
  # (X1, E3). Typed numbers match the same set either way.
  def offer(body, options, button_text:)
    params = { whatsapp_number: @user.phone_with_call_code, body: body }
    sent = case options.form
           when :buttons
             WhatsappGeneralNotification.send_interactive_buttons(params.merge(buttons: options.buttons), **wati_credentials)
           when :list
             WhatsappGeneralNotification.send_interactive_list(params.merge(button_text:, rows: options.rows), **wati_credentials)
           end
    return if sent

    Rails.logger.warn "[WhatsappChatDispatcher] interactive send failed user=#{@user_id} form=#{options.form}" unless options.form == :text
    send_message("#{body}\n\n#{options.numbered_text}\n\nReply with the number.")
  end

  # The WATI account to reply from: the chosen agent's entity once there is one, else the user's own
  def wati_credentials
    @entity_setting ||= @agent.present? ? @agent.entity&.entity_setting : @user.entity.entity_setting
    { endpoint: @entity_setting.fetch_whatsapp_endpoint, token: @entity_setting.fetch_whatsapp_token }
  end

  def send_unrecognised_user_message
    # We don't know which WATI endpoint to use for truly unknown users, so we log and drop.
    Rails.logger.warn "[WhatsappChatDispatcher] Unrecognized user=#{@user_id} entity=#{@user&.entity_id}"
    send_message("Sorry, we couldn't recognize your account. Please contact support for assistance.") if @user.present?
    nil
  end

  def send_no_assistant_available_message
    Rails.logger.warn "[WhatsappChatDispatcher] No eligible agents for user=#{@user_id} entity=#{@user&.entity_id}"
    send_message("Sorry, no AI assistants are available for your account at this time.")
    nil
  end
end
