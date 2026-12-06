# frozen_string_literal: true

# Background job for processing inbound WhatsApp messages via the AI agent framework.
#
# The webhook must return 200 immediately; the LLM call can take 5–30 seconds.
# This job filters and de-duplicates the webhook, finds every login on the sender's number
# (WhatsappLogins), answers STOP and a switched-off profile itself, and otherwise hands the message to
# WhatsappInbox, which answers one message per number at a time through WhatsappChatDispatcher
# (openspec/changes/whatsapp-assistant-trust, card ①).
#
# @see WhatsappChatDispatcher
# @see UsersController#whatsapp_webhook
class WhatsappAgentJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 0

  # Webhook fields that carry a tapped list row or reply button (see #message_text_from)
  REPLY_FIELDS = %i[listReply interactiveButtonReply buttonReply].freeze

  # W18 — what a number nobody has on their profile is told, at most once a day
  UNREGISTERED_MESSAGE = "Hi 👋 This WhatsApp number isn't linked to an account yet.\n" \
                         "Please ask your fund manager to add it to your investor profile."
  # E6 (design D8) — "STOP" on its own is answered with where to stop messages; nothing is stored, because
  # the profile's WhatsApp switch already does that. "stop the reminder for call 3" is a question (E7).
  STOP_REGEX = /\A\s*stop[\s.!]*\z/i
  STOP_MESSAGE = "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile."
  # E1 (design D1) — every login on the number has its own WhatsApp switch off
  WHATSAPP_OFF_MESSAGE = "WhatsApp is turned off in your CapHive profile.\n" \
                         "Turn it on under My profile to chat with the assistant here."
  SEEN_TTL = 1.day.to_i
  UNREGISTERED_REPLY_TTL = 1.day.to_i

  # sample message received webhook from whatsapp api
  # { id: "message.Id", created: "2026-06-26T10:44:26.7174781Z", whatsappMessageId: "message.WhatsappMessageId", conversationId: "message.ConversationId", ticketId: "message.TicketId", text: "text", type: "type", data: null, sourceId: null, sourceUrl: null, timestamp: "message.Time", owner: false, eventType: "message", statusString: "statusString", avatarUrl: "message.AvatarUrl", assignedId: "message.AssignedId", operatorName: "message.OperatorName", operatorEmail: "operatorEmail", waId: "senderPhone", messageContact: null, senderName: "senderName", listReply: null, interactiveButtonReply: null, buttonReply: null, replyContextId: null, sourceType: 0, frequentlyForwarded: false, forwarded: false, controller: "users", action: "whatsapp_webhook", user: { id: "message.Id" } }

  # sample new contact message
  # { id: "message.Id", created: "2026-06-26T10:44:26.7174781Z", whatsappMessageId: "message.WhatsappMessageId", conversationId: "message.ConversationId", ticketId: "message.TicketId", text: "text", type: "type", data: null, sourceId: null, sourceUrl: null, timestamp: "message.Time", owner: false, eventType: "message", statusString: "statusString", avatarUrl: "message.AvatarUrl", assignedId: "message.AssignedId", operatorName: "message.OperatorName", operatorEmail: "operatorEmail", waId: "senderPhone", messageContact: null, senderName: "senderName", listReply: null, interactiveButtonReply: null, buttonReply: null, replyContextId: null, sourceType: 0, frequentlyForwarded: false, forwarded: false, controller: "users", action: "whatsapp_webhook", user: { id: "message.Id" } }
  def perform(params_json)
    params = JSON.parse(params_json).with_indifferent_access

    # Only handle inbound user messages; ignore sent messages and other event types
    return unless params[:eventType].to_s == "message" && params[:owner] == false

    wa_id = params[:waId].to_s
    if wa_id.length < 10
      Rails.logger.error "[WhatsApp Webhook] Invalid waId: #{wa_id}"
      return
    end

    # W17 — WATI can post the same message twice; it is answered once
    return if already_seen?(params)

    # D2 — every login on the number, not the first match
    logins = WhatsappLogins.on_number(wa_id)
    if logins.all.empty?
      Rails.logger.error "[WhatsApp Webhook] Unknown phone: ...#{wa_id.last(4)}"
      reply_to_unregistered(wa_id)
      return
    end

    text = message_text_from(params)
    # E6 — answered before the switch check: it must always say how to stop, and it changes nothing
    return reply_from_platform(wa_id, STOP_MESSAGE) if STOP_REGEX.match?(text)

    # E1 — no login on the number has WhatsApp switched on
    return reply_from_platform(wa_id, WHATSAPP_OFF_MESSAGE) if logins.enabled.empty?

    # As before Phase 2: nothing is sent unless a fund manager of one of these logins (or their own entity)
    # has WhatsApp switched on
    return unless whatsapp_on_for_any?(logins.enabled)

    # W13, E13 — one message at a time per number (several logins share the phone), in the order they arrived
    WhatsappInbox.deliver(wa_id:, message_text: text, conversation_id: params[:conversationId].to_s)
  end

  private

  # @param users [Array<User>] the logins with WhatsApp on
  # @return [Boolean] an entity these logins invest with, or belong to, has the enable_whatsapp permission
  def whatsapp_on_for_any?(users)
    entity_ids = users.map(&:entity_id)
    fund_manager_ids = Investor.where(investor_entity_id: entity_ids).distinct.pluck(:entity_id)
    Entity.where(id: fund_manager_ids + entity_ids).where_permissions(:enable_whatsapp).exists?
  end

  # W17 — true when this message id was already taken by an earlier delivery
  def already_seen?(params)
    message_id = params[:whatsappMessageId].presence || params[:id].presence
    return false unless message_id

    key = "whatsapp_seen:#{ENV.fetch('TEST_ENV_NUMBER', '')}:#{message_id}"
    Sidekiq.redis { |r| r.call("SET", key, "1", "NX", "EX", SEEN_TTL) } != "OK"
  end

  # W18 — a number not on any profile gets one short reply a day from the platform's own WhatsApp
  # account (the fund manager's is not known without a user), instead of silence
  def reply_to_unregistered(wa_id)
    key = "whatsapp_unregistered:#{ENV.fetch('TEST_ENV_NUMBER', '')}:#{wa_id}"
    return unless Sidekiq.redis { |r| r.call("SET", key, "1", "NX", "EX", UNREGISTERED_REPLY_TTL) } == "OK"

    reply_from_platform(wa_id, UNREGISTERED_MESSAGE)
  end

  # W18, E1, E6 — replies sent before any assistant is chosen come from the platform's own WhatsApp account
  # (default credentials): no fund manager is known yet. A failed send is logged, never raised.
  def reply_from_platform(wa_id, message)
    WhatsappGeneralNotification.send_session_message({ whatsapp_number: wa_id, message: })
  rescue StandardError => e
    Rails.logger.error "[WhatsApp Webhook] could not reply to ...#{wa_id.last(4)}: #{e.class} — #{e.message}"
  end

  # A tap on a list row or reply button (WhatsappOptions) arrives as one of REPLY_FIELDS; its title
  # is what the investor chose, whether or not the message also has text (E10, H4). WATI does not
  # document the reply's shape, so the title is read from "title", then "text", then "payload", and
  # the raw reply is logged (without the phone number) to confirm it.
  def message_text_from(params)
    field = REPLY_FIELDS.find { |name| params[name].present? }
    return params[:text].to_s unless field

    reply = params[field]
    if reply.is_a?(String)
      reply = begin
        JSON.parse(reply)
      rescue JSON::ParserError
        { "title" => reply }
      end
    end
    Rails.logger.info "[WhatsApp Webhook] interactive reply id=#{params[:id]} #{field}=#{reply.to_json}"

    title = reply.is_a?(Hash) ? reply.with_indifferent_access.values_at(:title, :text, :payload).find(&:present?) : nil
    title.to_s.presence || params[:text].to_s
  end
end
