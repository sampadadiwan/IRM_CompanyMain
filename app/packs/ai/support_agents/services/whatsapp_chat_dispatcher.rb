# frozen_string_literal: true

# Orchestrates inbound WhatsApp conversations.
#
# Responsibilities:
#   1. Identify who is writing: every login on the sender's number with WhatsApp switched on
#      (WhatsappLogins; openspec/changes/whatsapp-assistant-trust, design D1, D2). The session decides which
#      of them is acting; a fresh conversation starts as the first.
#   2. Find or create the number's WhatsApp AgentChatSession — the ONE session the whole conversation
#      lives in: menu state (wa_state / wa_metadata) and the assistant's messages alike (W3).
#   3. Drive a small state machine:
#        nil                       → handle_new_session (pick the assistant, or offer a menu)
#        awaiting_agent_selection  → handle_agent_selection
#        active                    → handle_active_session (questions, offered options, feedback)
#      "awaiting_fund_selection" is a state older releases left behind; such a session starts over (W14).
#   4. Call GenericChatAgent for questions and send the reply via WATI.
#   5. Save the whole conversation (whatsapp-assistant-trust, design D6, D7): every inbound message is saved on
#      arrival as "whatsapp_in" and relabelled "user" if it reaches the assistant; every bot message is saved as
#      "whatsapp_out". The assistant's answers are saved by GenericChatAgent, as on the web. Only user and
#      assistant rows are the model's history (E8).
#
# A session is one assistant and one login (design D4): picking a different one after questions were answered
# moves on to a new session, so each fund manager's conversations hold only what was asked of them (E11, X4).
#
# The LP Assistant has no fund picker: like the web chat (chattable: the user), it answers across every
# fund the investor holds with that fund manager (W5). A question sent before the assistant is chosen is
# held and answered once it is (W2).
#
# Worked examples (W1…W17): features/ai/whatsapp_assistant_flow.feature
#
# @see WhatsappAgentJob
# @see WhatsappInbox
# @see GenericChatAgent
# @see WhatsappResponseFormatter
class WhatsappChatDispatcher
  SESSION_TIMEOUT = 30.minutes

  # E18 — back to the menu: the whole message is "menu", "main menu" or "back" (a sentence holding them is a question)
  MENU_KEYWORD_REGEX = /\A\s*(?:main\s+menu|menu|back)[\s.!]*\z/i
  # W10 — a goodbye only when it is the whole message: "Is my payment done?" is a question
  GOODBYE_KEYWORD_REGEX = /\A\s*(?:ok(?:ay)?[\s,]+)?(?:thanks?(?:\s+you)?|thank\s*you|thx|ty|bye|good\s*bye|done)[\s.!🙏👍]*\z/i
  # W2 / W6 — a greeting is not a question to hold: "hi" gets the welcome, not an answer
  GREETING_REGEX = /\A\s*(?:hi+|hello|hey+|hii+|namaste|good\s+(?:morning|afternoon|evening)|start)[\s.!👋]*\z/i

  # List / button texts (WhatsApp allows 20 characters)
  AGENT_BUTTON_TEXT = "Choose"
  # WhatsApp's limit on the body of a button or list message
  INTERACTIVE_BODY_LIMIT = 1024

  # What each assistant is for, under its name in the menu
  LP_MENU_ABOUT = "your investments with them"
  SUPPORT_MENU_ABOUT = "how-to questions and troubleshooting"

  # W4 — the LP Assistant's welcome offers three questions to tap: the button title (20 characters) and
  # the question it asks in full
  # E20 — how many of the session's latest answers an older suggestion tap is looked up in
  EARLIER_SUGGESTIONS_LOOKBACK = 10
  LP_STARTER_QUESTIONS = [
    { "title" => "My commitments", "text" => "What are my commitments and unfunded amounts?" },
    { "title" => "Payments due", "text" => "Do I have any capital call payments due?" },
    { "title" => "Latest statement", "text" => "Send me my latest statement of account." }
  ].freeze

  # The bot's own messages. WhatsApp formatting: *bold*, _italic_, "• " bullets, short lines.
  SUPPORT_START_MESSAGE = "I'd like assistance with the platform."
  ERROR_MESSAGE = "Sorry, something went wrong while answering that. Please try again in a minute."
  TEXT_ONLY_MESSAGE = "I can only read text messages for now. Please type your question."
  GOODBYE_MESSAGE = "Glad I could help 🙏\nMessage me any time you have another question."
  NO_ASSISTANT_MESSAGE = "Sorry, no assistant is available for your account on WhatsApp yet.\n" \
                         "Please contact your fund manager."
  MENU_HINT = "Type *menu* at any time to come back here."
  # metadata["kind"] of a saved fund-manager menu (whatsapp_out)
  AGENT_MENU_KIND = "agent_menu"
  # E21 — the transcript row of a document sent with an answer (metadata: document_id, attached)
  DOCUMENT_KIND = "document"
  # E22 — a file over this goes as a CapHive link instead (WATI and WhatsApp limits are higher; this keeps the
  # bytes the job holds in memory small)
  MAX_ATTACHMENT_BYTES = 15.megabytes
  # E23 — an answer listing more documents than this ("List all my statements") sends none as files: each gets a
  # CapHive link instead, so 20 quarterly statements are not 20 files in the chat
  MAX_ATTACHMENTS_PER_ANSWER = 3
  # E21 — a short line about a link's life ("The link is valid for ~15 minutes."), wrong once the file is sent
  LINK_VALIDITY_LINE = /^[^\S\n]*[^\n]{0,40}\b(?:links?|urls?)\b[^\n]{0,40}\b(?:valid\s+(?:for|until)|expires?|expiring)\b[^\n]{0,40}$\n?/i

  # @param wa_id [String] the sender's number (country code + phone), as WATI sends it
  # @param message_text [String]
  # @param conversation_id [String] WATI conversation ID from the inbound webhook
  def self.call(wa_id:, message_text:, conversation_id: nil)
    new(wa_id:, message_text:, conversation_id:).call
  end

  def initialize(wa_id:, message_text:, conversation_id: nil)
    @wa_id           = wa_id.to_s
    # D1, D2 — the logins on this number whose own WhatsApp switch is on
    @logins          = WhatsappLogins.on_number(@wa_id).enabled
    # The acting login: the first until the session says otherwise (find_or_create_wa_session)
    @user            = @logins.first
    @message         = message_text.to_s.strip
    @conversation_id = conversation_id.presence
  end

  def call
    # The job checked the switch before queueing; a login switched off since then gets no answer
    unless @user
      Rails.logger.warn "[WhatsappChatDispatcher] no login with WhatsApp on for ...#{@wa_id.last(4)}"
      return
    end

    # W11 — a voice note, image or sticker arrives with no text: say so rather than ask the assistant ""
    return send_message(TEXT_ONLY_MESSAGE) if @message.empty?

    session = find_or_create_wa_session

    unless session
      # message is already sent in find_or_create_wa_session (no eligible agents)
      return
    end

    # H4, E9 — saved on arrival, so it sits before the replies it gets; relabelled if it is asked
    @session = session
    @inbound = record("whatsapp_in", @message)

    case session.wa_state
    when nil
      handle_new_session(session)
    when "awaiting_agent_selection"
      handle_agent_selection(session)
    when "active"
      # X5 — the LP access (or the assistant) went away mid-conversation: start over, which offers what is left.
      # The Support Assistant is left to its own gate in limits_refused?, which says it is no longer available (X69).
      if session.support_agent.agent_type == "LpAssistantAgent" && current_choice(session).nil?
        reset_session(session)
        return handle_new_session(session)
      end
      handle_active_session(session)
    else
      # W14 — a session an older release left waiting for a fund starts over
      reset_session(session)
      handle_new_session(session)
    end
  rescue StandardError => e
    Rails.logger.error "[WhatsappChatDispatcher] error for user=#{@user&.id}: #{e.class} — #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}"
    # W15 — never leave the investor waiting in silence
    send_error_message
  end

  private

  # ─── Session management ────────────────────────────────────────────────────

  def find_or_create_wa_session
    session = AgentChatSession
              .joins(:support_agent)
              .where(analyst_id: @logins.map(&:id), channel: "whatsapp", status: "active")
              .where("agent_chat_sessions.updated_at > ?", SESSION_TIMEOUT.ago)
              # A split updates both sessions at once: the newer (higher id) one is the live conversation
              .order(updated_at: :desc, id: :desc)
              .first

    if session
      # The login this conversation is with acts for the number (E13: any login's message continues it)
      @user = session.analyst
      return session
    end

    # Create a skeleton session; the association is NOT NULL, so the first choice stands in
    # until one is picked.
    placeholder = choices.first
    return send_no_assistant_available_message if placeholder.nil?

    @user = placeholder.user
    AgentChatSession.create!(
      analyst: @user,
      support_agent: placeholder.agent,
      channel: "whatsapp",
      status: "active",
      wa_state: nil,
      wa_metadata: {}
    )
  end

  # ─── State handlers ────────────────────────────────────────────────────────

  # Called when a session is brand-new (wa_state = nil).
  def handle_new_session(session)
    return send_message(NO_ASSISTANT_MESSAGE) if choices.empty?

    # E24 — the message is a fund manager's name (a button on a menu still in the chat, or typed): that is the
    # choice, made at once — not a question to hold and send to the assistant once the menu is answered
    menu_choice = old_menu_choice_for(@message)
    return select_choice(session, menu_choice) if menu_choice

    # E25 — a cut suggestion title tapped on an answer from an earlier conversation (this one is new: the last
    # went quiet): asked in full, of the fund manager whose answer offered it
    offered = earlier_conversation_suggestion(session, @message)
    return ask_offered_suggestion(session, *offered) if offered

    # W2 — a question sent before the assistant is chosen is answered once it is; a greeting is not held (W6)
    hold_question(session) unless greeting? || MENU_KEYWORD_REGEX.match?(@message)

    if choices.size == 1
      # W1, H1, E2 — one choice across every login: no menu
      select_choice(session, choices.first)
    else
      present_agent_menu(session)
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

    # W2 tapped, or typed number / name
    choice = options.match(@message)
    unless choice
      # W7 — something else typed at the menu: hold the newest question and ask for the choice again
      hold_question(session) unless greeting?
      offer(choose_again_text(session), options, button_text: AGENT_BUTTON_TEXT, kind: AGENT_MENU_KIND)
      return
    end

    # D3 — the tapped choice names the assistant and the login it answers as
    picked = choices.find { |offered| offered.matches?(choice["value"]) }
    unless picked
      Rails.logger.error "[WhatsappChatDispatcher] Invalid agent selection for user=#{@user.id}; message - #{@message}"
      reset_session(session)
      return handle_new_session(session)
    end

    select_choice(session, picked)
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

    # W10 — only a message that is nothing but a goodbye ends the chat
    if GOODBYE_KEYWORD_REGEX.match?(@message)
      send_message(GOODBYE_MESSAGE)
      send_feedback_prompt(session) if session.support_agent.agent_type == "CustomerSupportAgent"
      return
    end

    # H4, E7, E9, W4 — a tapped or typed offered choice reaches the assistant as its full text;
    # E8, X3 — anything else is a new question and goes as typed
    chosen = pending&.match(@message)
    @message = chosen["text"] if chosen

    # E17 — a button tapped on an earlier fund-manager menu (still in the chat history) switches to that fund
    # manager, as "menu" then the tap would; it is not a question for the current one
    old_menu_choice = old_menu_choice_for(@message) unless chosen
    return select_choice(session, old_menu_choice) if old_menu_choice

    # E20 — a suggestion button tapped on an earlier answer or the welcome sends its cut title
    # ("Show my capital com…"): the assistant gets the full question, as it is shown in that message's list
    @message = earlier_suggestion_for(session, @message) || @message unless chosen

    handle_message(session)
  end

  # E20 — the full text of a suggestion whose button title is exactly the message, from the welcome's starter
  # questions (LP Assistant) or the Options of the session's recent answers, newest first. Titles are matched
  # exactly and never by number: suggestions offered earlier do not take a bare "2" (only the latest do, D7).
  # @return [String, nil]
  def earlier_suggestion_for(session, message)
    reply = message.to_s.strip
    return nil if reply.empty?

    suggestion_sets(session).each do |options|
      hit = options.to_metadata.find { |option| option["title"].casecmp?(reply) }
      return hit["text"] if hit
    end
    nil
  end

  # The suggestion sets this conversation showed: each recent answer's trailing Options (titles worked out
  # from their texts, as when they were sent), then the welcome's starter questions, whose titles are fixed
  def suggestion_sets(session)
    answers = session.agent_chat_messages.where(role: "assistant").order(id: :desc)
                     .limit(EARLIER_SUGGESTIONS_LOOKBACK).pluck(:content)
    sets = answers.filter_map { |content| answer_options(content) }
    sets << WhatsappOptions.new(LP_STARTER_QUESTIONS) if session.support_agent.agent_type == "LpAssistantAgent"
    sets
  end

  # The suggestions an answer ended with, titled as they were when sent (nil when it offered none)
  # @return [WhatsappOptions, nil]
  def answer_options(content)
    texts = WhatsappOptions.split_answer(content.to_s).last
    WhatsappOptions.new(texts.map { |text| { text: } }) if texts.any?
  end

  # E25 — the choice and full question behind a suggestion button tapped on an answer from one of the number's
  # earlier WhatsApp conversations, newest answer first. Example: Demo Fund's answer offered "Show my latest
  # Statement of Account"; WhatsApp sends back its cut title "Show my latest Statemen…" after that conversation
  # timed out → [Demo Fund's choice, "Show my latest Statement of Account"].
  #   - Only a title cut from its suggestion (title ≠ text) counts: a title that is the whole suggestion
  #     ("Show portfolio companies") may just be typed, so it is held and the menu asks, as before (W2).
  #   - X5 — the fund manager must still be offered to this number; if not, nothing is found.
  #   - X4 — the question goes to the fund manager whose answer offered it, never to another one.
  # @return [Array(WhatsappAssistants::Choice, String), nil]
  def earlier_conversation_suggestion(session, message)
    reply = message.to_s.strip
    return nil if reply.empty?

    # The number's other WhatsApp conversations, as a subquery; their latest answers in one query
    earlier = AgentChatSession.where(analyst_id: @logins.map(&:id), channel: "whatsapp").where.not(id: session.id).select(:id)
    answers = AgentChatMessage.where(agent_chat_session_id: earlier, role: "assistant").order(id: :desc)
                              .limit(EARLIER_SUGGESTIONS_LOOKBACK).includes(:agent_chat_session)
    answers.each do |answer|
      # A cut title that is exactly the message, among this answer's suggestions
      hit = answer_options(answer.content)&.to_metadata&.find do |option|
        option["title"] != option["text"] && option["title"].casecmp?(reply)
      end
      next unless hit

      # The newest answer offering it decides; its fund manager must still be a choice (X5)
      choice = current_choice(answer.agent_chat_session)
      return choice && [choice, hit["text"]]
    end
    nil
  end

  # E25 — answers the full suggestion as the fund manager that offered it. The tapped title's row stays a tap
  # (whatsapp_in, as E20 leaves it): no row is held, so the assistant saves the full question itself.
  def ask_offered_suggestion(session, choice, text)
    @message = text
    hold_question(session, row: nil)
    select_choice(session, choice)
  end

  # E17 — the choice whose menu button or full label is exactly the message, when the number has a menu at all
  # (two or more choices). Matched by title or label only, never by number: a bare "2" in a conversation is an
  # answer, not a menu pick.
  def old_menu_choice_for(message)
    return nil if choices.size < 2

    reply = message.to_s.strip
    entry = WhatsappOptions.new(menu_entries).to_metadata
                           .find { |option| option["title"].casecmp?(reply) || option["text"].casecmp?(reply) }
    entry && choices.find { |choice| choice.matches?(entry["value"]) }
  end

  # ─── Core message processing ────────────────────────────────────────────────

  def handle_message(session)
    support_agent = session.support_agent
    target = chattable_for(support_agent)

    # F4 — X69, E55, E56: the Support Assistant's gate; E3, E4 — the limits, for both assistants (design D9)
    return if limits_refused?(session, support_agent)

    # W3 — the assistant answers in THIS session. GenericChatAgent only uses a named session that is the
    # analyst's, with this agent, record and channel — so the session carries the record first. Before
    # this, the agent made its own session, the dispatcher found that one (with no menu state) on the
    # next message, and every second question went back to the menu.
    session.update!(chattable: target) unless session.chattable == target

    # D7, E9 — the saved row of what is asked (the held question, or this message as typed) becomes the
    # question; GenericChatAgent then neither saves it again nor gives it to the model twice. A tapped starter
    # stays a tap, and the assistant saves the full question it stands for.
    question_row = @question_row || (@inbound if @inbound&.content == @message)
    question_row&.update!(role: "user")

    result = GenericChatAgent.call(
      support_agent_id: support_agent.id,
      analyst_id: @user.id,
      target: target,
      user_message: @message,
      channel: "whatsapp",
      session_id: session.id,
      **(question_row ? { question_message: question_row } : {})
    )
    raise "GenericChatAgent failed for session #{session.id}" if result.respond_to?(:failure?) && result.failure?

    # H3 — a trailing Options section becomes choices; E6, X2 — any other answer is sent whole
    text, choices = WhatsappOptions.split_answer(result[:ai_response].to_s)
    # E21 — documents the answer links arrive as attachments first; the answer names them, with no S3 URL
    text = attach_documents(support_agent, target, text)
    # OB-8 — the Support Assistant's outside links are not tappable on WhatsApp, as on the web
    formatted = WhatsappResponseFormatter.format(text, unwrap_outside_links: support_agent.agent_type == "CustomerSupportAgent")
    # The answer is saved by GenericChatAgent; it is only sent here
    return send_long_message(formatted) if choices.empty?

    offer_assistant_choices(session, formatted, WhatsappOptions.new(choices.map { |choice| { text: choice } }))
  end

  # ─── Documents in answers (E21, E22, X6) ────────────────────────────────────

  # E21 — each document the LP Assistant's answer links is sent as a WhatsApp attachment, and its link in the
  # answer becomes "📎 *name* (attached above)". The presigned S3 URL never reaches the phone: it is ~800
  # characters and dies after 15 minutes.
  # Example: "[SOA 2025](https://s3…/Documents/11440/…pdf?X-Amz-…)" → SOA 2025.pdf, then "📎 *SOA 2025* (attached above)"
  # @return [String] the answer text to send
  def attach_documents(support_agent, target, text)
    return text unless support_agent.agent_type == "LpAssistantAgent"

    tool = nil
    links = WhatsappDocumentLinks.find(text) do |document_id|
      # X6 — the same check DocumentUrlTool makes, for this login: the id comes from the answer text
      tool ||= document_url_tool(support_agent, target)
      tool&.accessible_document(document_id)
    end
    attach = links.count(&:document) <= MAX_ATTACHMENTS_PER_ANSWER
    answer = links.reduce(text) { |reply, link| reply.sub(link.markdown) { document_line(link, attach:) } }
    # E21 — the assistant is told not to, but a line saying how long "the link" lasts is dropped all the same:
    # the investor has the file (or a CapHive link that does not expire)
    links.any?(&:document) ? answer.gsub(LINK_VALIDITY_LINE, "").gsub(/\n{3,}/, "\n\n").strip : answer
  end

  # The answer's line for one document link (sending the attachment on the way)
  def document_line(link, attach:)
    # X6 — not this investor's to open: named only, never attached or linked
    return "*#{link.name}*" unless link.document

    # E23 — too many documents in one answer: links only
    attached = attach && send_attachment(link.document, link.name)
    record("whatsapp_out", "📎 #{link.name}", { "kind" => DOCUMENT_KIND, "document_id" => link.document.id, "attached" => attached })
    return "📎 *#{link.name}* (attached above)" if attached

    # E22, E23 — WATI refused the file, it is too big, or the answer lists too many: a short CapHive link to the document's page (login needed,
    # never expires) instead of the S3 URL
    page = document_page_url(link.document)
    page ? "📎 *#{link.name}*: #{page}" : "📎 *#{link.name}*"
  end

  # @return [Boolean] true when WATI accepted the file
  def send_attachment(document, caption)
    file = document.file
    return false if file.nil? || file.size.to_i > MAX_ATTACHMENT_BYTES

    WhatsappGeneralNotification.send_session_file(
      { whatsapp_number: @wa_id, caption:, filename: attachment_filename(document, file),
        mime_type: file.mime_type.presence || "application/pdf", data: file.open(&:read) },
      **wati_credentials
    )
  rescue StandardError => e
    Rails.logger.error "[WhatsappChatDispatcher] could not attach document=#{document.id}: #{e.class} — #{e.message}"
    false
  end

  # E21 — the name the investor sees on the file: the document's own name, not the stored upload's
  # ("SOA … FX-001.pdf", not "CapitalCommitment-394.pdf"); "/" would read as a folder
  def attachment_filename(document, file)
    extension = File.extname(file.original_filename.to_s).presence ||
                ".#{Rack::Mime::MIME_TYPES.invert.fetch(file.mime_type.to_s, '.pdf').delete_prefix('.')}"
    name = document.name.to_s.tr("/\\", "-").strip.presence || "Document"
    name.downcase.end_with?(extension.downcase) ? name : "#{name}#{extension}"
  end

  # The LP Assistant's own document tool, for this login and fund manager (what the answer was made with)
  def document_url_tool(support_agent, target)
    provider = BaseChatProvider.provider_class_for(support_agent).new(support_agent:, target:, analyst: @user, channel: "whatsapp")
    provider.tools.find { |tool| tool.is_a?(DocumentUrlTool) }
  end

  # E22 — "https://app.caphive.com/documents/11440", or nil where no app host is set
  def document_page_url(document)
    return nil if Rails.application.routes.default_url_options[:host].blank?

    Rails.application.routes.url_helpers.document_url(document, protocol: Rails.env.local? ? "http" : "https")
  end

  # F4 — the Support Assistant on WhatsApp passes what the web window passes, before every question: the gate
  # (SupportAgentPolicy#support_assistant?). Before this, the gate was asked only when the agent was picked, so a
  # 30-minute session outlived a switch turned off.
  # D9 — both assistants get the shared limits (SupportAssistantLimits), counted per login and assistant: before
  # whatsapp-assistant-trust the LP Assistant had none. Only messages that reach the assistant get here, so menu
  # taps, STOP and goodbyes are never counted (E5). A refusal is sent as the web says it; nothing reaches the model.
  #
  # @return [Boolean] true when the question was refused (the reply is already sent)
  def limits_refused?(session, support_agent)
    # X69 — a switch turned off mid-session: the job's words, and the session starts over
    if support_agent.agent_type == "CustomerSupportAgent" && !SupportAgentPolicy.new(@user, support_agent).support_assistant?
      send_message(SupportAssistantTurnJob::NO_LONGER_AVAILABLE)
      reset_session(session)
      return true
    end

    # E56, E4 — over 2,000 characters
    if SupportAssistantLimits.too_long?(@message)
      send_message(SupportAssistantLimits::TOO_LONG)
      return true
    end

    # E55, E3 — the day's cap, checked and counted under the acting login's row lock as on the web (X70); per
    # assistant, so 50 at Alpha leaves Beta open (E10)
    limit_reached = false
    @user.with_lock do
      limit_reached = SupportAssistantLimits.daily_limit_reached?(@user, support_agent)
      SupportAssistantLimits.count_question(@user, support_agent) unless limit_reached
    end
    send_message(SupportAssistantLimits.daily_limit_message(support_agent.entity)) if limit_reached
    limit_reached
  end

  # H2 — the answer carries the buttons or list when it fits WhatsApp's 1,024-character message
  # body; a longer answer goes first as text, then the choices on their own
  def offer_assistant_choices(session, formatted, options)
    session.update!(wa_metadata: (session.wa_metadata || {}).merge("pending_options" => options.to_metadata))

    if formatted.present? && formatted.length <= INTERACTIVE_BODY_LIMIT
      offer(formatted, options, button_text: AGENT_BUTTON_TEXT, save: false)
    else
      send_long_message(formatted) if formatted.present?
      offer("Choose one:", options, button_text: AGENT_BUTTON_TEXT, save: false)
    end
  end

  # The record the assistant answers about. The LP Assistant answers for the investor across the fund
  # manager's funds, as the web chat does (chat panel: chattable current_user) — W5; the Support
  # Assistant is about the agent itself.
  def chattable_for(support_agent)
    support_agent.agent_type == "LpAssistantAgent" ? @user : support_agent
  end

  # ─── Agent selection helpers ─────────────────────────────────────────────

  # Everything the number's logins may use on WhatsApp, each with the login it answers as (design D1–D3)
  def choices
    @choices ||= WhatsappAssistants.choices_for(@logins)
  end

  # The choice this session already is, if it is still offered (X5: gone when the access is revoked)
  def current_choice(session)
    choices.find { |choice| choice.session?(session) }
  end

  # D4 — picking a choice: the session becomes it, unless the session already holds questions and answers for
  # another assistant or login — then the conversation moves on to a new session (E11). Either way the held
  # question, if any, is answered as the picked login.
  def select_choice(session, choice)
    session = split_session(session) if switching?(session, choice)
    @user = choice.user
    select_agent(session, choice.agent)
  end

  # E11, E15, E16 — the session is another assistant or login AND holds something of its own: anything outside the
  # open menu round (a question and answer, or just that assistant's welcome). Only a session holding nothing but
  # the round — a new one waiting for its first choice — is pointed at the choice instead.
  # @return [Boolean]
  def switching?(session, choice)
    return false if choice.session?(session)

    session.agent_chat_messages.where.not(id: menu_round_ids(session)).exists?
  end

  # The rows that lead to the choice being made, and so belong to the conversation it starts: the menu round
  # ("menu", the menu, the tap), the held question, and the message being handled
  def menu_round_ids(session)
    metadata = session.wa_metadata || {}
    (Array(metadata["menu_message_ids"]) + [metadata["held_question_id"], @inbound&.id]).compact.uniq
  end

  # E11, X4 — a new session for the newly picked choice, taking over the menu state (held question, options);
  # the old session keeps its own rows and stops waiting for a menu. select_agent points the new one at the choice.
  def split_session(session)
    metadata = session.wa_metadata || {}
    round_ids = menu_round_ids(session)
    fresh = AgentChatSession.transaction do
      created = AgentChatSession.create!(analyst: session.analyst, support_agent: session.support_agent, channel: "whatsapp",
                                         status: "active", wa_state: session.wa_state, wa_metadata: metadata)
      # E11 — the menu round belongs to the conversation it led to
      AgentChatMessage.where(id: round_ids, agent_chat_session_id: session.id)
                      .update_all(agent_chat_session_id: created.id)
      session.update!(wa_state: nil, wa_metadata: {})
      created
    end
    @session = fresh
  end

  # Makes the agent the session's assistant, then answers the held question (W2), or — with none —
  # welcomes the investor (W4) or opens the Support Assistant chat.
  def select_agent(session, agent)
    @agent = agent
    metadata = (session.wa_metadata || {}).except("agent_options", "menu_message_ids")
    held = metadata.delete("held_question")
    # D7 — the held question's own row, saved when it arrived; it becomes the question when asked
    held_id = metadata.delete("held_question_id")
    session.update!(support_agent: agent, analyst: @user, chattable: chattable_for(agent), wa_state: "active", wa_metadata: metadata)

    if held.present?
      @message = held
      @question_row = session.agent_chat_messages.find_by(id: held_id) if held_id
      handle_message(session)
    elsif agent.agent_type == "LpAssistantAgent"
      send_lp_welcome(session, agent)
    else
      # Transform the selection message to something meaningful before processing
      # This prevents the AI from saying "I don't understand '2'"
      @message = SUPPORT_START_MESSAGE
      handle_message(session)
    end
  end

  # W2 / W8 — one choice per assistant, named by its fund manager, so two fund managers are two
  # buttons (before, the menu was one choice per agent TYPE, and two LP Assistants became one button).
  # H3 — an assistant two logins can use is two choices, "<fund manager> · <investor>"; each value carries
  # the login it answers as (D3).
  def present_agent_menu(session)
    options = WhatsappOptions.new(menu_entries)

    metadata = (session.wa_metadata || {}).merge("agent_options" => options.to_metadata)
    # E11 — the menu round starts with the message that led to it (and the held question); record adds the rest
    metadata["menu_message_ids"] = [metadata["held_question_id"], @inbound&.id].compact.uniq
    session.update!(wa_state: "awaiting_agent_selection", wa_metadata: metadata)

    offer(agent_menu_text(held: metadata["held_question"].present?), options, button_text: AGENT_BUTTON_TEXT, kind: AGENT_MENU_KIND)
  end

  # H3 — a choice with a short title (the investor's name) shows it on its button; the message lists the full
  # label. Used only while those titles stay distinct once cut to the button limit, else every title is worked
  # out from the label as before.
  def menu_entries
    limit = WhatsappOptions::BUTTON_TITLE_LIMIT
    titles = choices.map { |choice| choice.title && (choice.title.length <= limit ? choice.title : "#{choice.title[0, limit - 1].rstrip}…") }
    given = titles.compact.map(&:downcase)
    use_titles = given.uniq.size == given.size
    choices.each_with_index.map do |choice, i|
      entry = { text: choice.label, value: choice.value }
      entry[:title] = titles[i] if use_titles && titles[i]
      entry
    end
  end

  # "Hi Priya 👋 Which fund manager is your question about?" + one "• *Name*: what for" line per choice
  def agent_menu_text(held:)
    question = if !held then "How can I help you today?"
               elsif choices.all?(&:lp?) then "Which fund manager is your question about?"
               else "Which would you like help with?"
               end
    lines = choices.map { |choice| "• *#{choice.label}*: #{menu_about(choice.agent)}" }
    "Hi #{@user.first_name} 👋\n#{question}\n\n#{lines.join("\n")}\n\n#{MENU_HINT}"
  end

  # W7 — the menu again, after a reply that was not a choice
  def choose_again_text(session)
    held = (session.wa_metadata || {})["held_question"].present?
    held ? "Please pick one first, then I'll answer your question." : "Please pick one of these."
  end

  def menu_about(agent)
    agent.agent_type == "LpAssistantAgent" ? LP_MENU_ABOUT : SUPPORT_MENU_ABOUT
  end

  # W4 — what the LP Assistant can do, with three questions to tap; H7 — it ends by saying the fund manager can
  # read the conversation (their WhatsApp conversations screen). A tap reaches the assistant as the
  # full question, the same way an offered option does (H4).
  def send_lp_welcome(session, agent)
    options = WhatsappOptions.new(LP_STARTER_QUESTIONS)
    session.update!(wa_metadata: (session.wa_metadata || {}).merge("pending_options" => options.to_metadata))
    offer(lp_welcome_text(agent), options, button_text: AGENT_BUTTON_TEXT)
  end

  def lp_welcome_text(agent)
    <<~TEXT.strip
      Hi #{@user.first_name} 👋
      I'm the investor assistant for *#{agent.entity&.name}*.

      Ask me about your:
      • Commitments and unfunded amounts
      • Capital calls and payments due
      • Distributions received
      • Statements and documents

      Tap a question below, or type your own.

      #{agent.entity&.name} can see this conversation.
    TEXT
  end

  # W2 / W7 — keeps the investor's question until the assistant is chosen. row: the saved row that becomes the
  # question when it is asked (the message as typed); nil when the question is not that row's text (E25)
  def hold_question(session, row: @inbound)
    metadata = (session.wa_metadata || {}).merge("held_question" => @message, "held_question_id" => row&.id)
    session.update!(wa_metadata: metadata)
  end

  def greeting?
    GREETING_REGEX.match?(@message)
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

  # Back to "no assistant chosen". The session stays the assistant and login it was (E15, X4): pointing it at
  # another one would hand that assistant this conversation. The next choice splits off a new session instead.
  def reset_session(session)
    session.update!(wa_state: nil, wa_metadata: {})
  end

  # ─── WATI delivery ────────────────────────────────────────────────────────

  # A bot message: saved in the transcript (whatsapp_out), then sent
  def send_message(text)
    record("whatsapp_out", text)
    deliver_text(text)
  end

  def deliver_text(text)
    WhatsappGeneralNotification.send_session_message(
      { conversation_id: @conversation_id, whatsapp_number: @wa_id, message: text },
      **wati_credentials
    )
  end

  # W16 — an answer over WhatsApp's 4,096-character limit goes as several messages, split between
  # paragraphs, instead of being cut off. Answers are saved by GenericChatAgent, so this only sends.
  def send_long_message(text)
    WhatsappResponseFormatter.split(text).each { |part| deliver_text(part) }
  end

  # H4, D6 — one row of the WhatsApp transcript, in the current session. Inside an open menu round its id is
  # kept, so the round moves with the conversation it leads to (E11). Never raises: a transcript row is not
  # worth losing the reply over.
  #
  # @return [AgentChatMessage, nil]
  def record(role, content, metadata = {})
    return if @session.nil? || content.blank?

    message = @session.agent_chat_messages.create!(role:, content:, channel: "whatsapp", metadata:)
    if @session.wa_state == "awaiting_agent_selection"
      wa_metadata = @session.wa_metadata || {}
      @session.update!(wa_metadata: wa_metadata.merge("menu_message_ids" => Array(wa_metadata["menu_message_ids"]) + [message.id]))
    end
    message
  rescue StandardError => e
    Rails.logger.error "[WhatsappChatDispatcher] could not save a #{role} row in session=#{@session&.id}: #{e.class} — #{e.message}"
    nil
  end

  # Sends a choice set the way its size calls for — reply buttons (2–3) or a list (4–10) — and
  # falls back to numbered text for any other size, or when WATI refuses the interactive message
  # (X1, E3). Typed numbers match the same set either way.
  #
  # A bot menu is saved with its choices (kind "agent_menu" for the fund-manager menu, which the conversations
  # screen shows only as a summary — X4); choices an answer offers are part of the saved answer (save: false).
  def offer(body, options, button_text:, kind: nil, save: true)
    record("whatsapp_out", body, { "kind" => kind, "choices" => options.choices.pluck("text") }.compact) if save
    params = { whatsapp_number: @wa_id, body: body }
    sent = case options.form
           when :buttons
             WhatsappGeneralNotification.send_interactive_buttons(params.merge(buttons: options.buttons), **wati_credentials)
           when :list
             WhatsappGeneralNotification.send_interactive_list(params.merge(button_text:, rows: options.rows), **wati_credentials)
           end
    return if sent

    Rails.logger.warn "[WhatsappChatDispatcher] interactive send failed user=#{@user.id} form=#{options.form}" unless options.form == :text
    deliver_text("#{body}\n\n#{options.numbered_text}\n\nReply with the number.")
  end

  # The WATI account to reply from: the chosen agent's entity once there is one, else the user's own
  def wati_credentials
    @entity_setting ||= @agent.present? ? @agent.entity&.entity_setting : @user.entity.entity_setting
    { endpoint: @entity_setting.fetch_whatsapp_endpoint, token: @entity_setting.fetch_whatsapp_token }
  end

  # W15 — the apology itself must not raise out of the rescue that sends it
  def send_error_message
    send_message(ERROR_MESSAGE) if @user.present?
  rescue StandardError => e
    Rails.logger.error "[WhatsappChatDispatcher] could not send the error reply to user=#{@user&.id}: #{e.class} — #{e.message}"
  end

  def send_no_assistant_available_message
    Rails.logger.warn "[WhatsappChatDispatcher] No eligible agents for user=#{@user.id} entity=#{@user&.entity_id}"
    send_message(NO_ASSISTANT_MESSAGE)
    nil
  end
end
