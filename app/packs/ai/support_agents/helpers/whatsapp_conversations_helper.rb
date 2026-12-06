# frozen_string_literal: true

# Labels for the WhatsApp conversations screen (whatsapp-assistant-trust card ⑥)
module WhatsappConversationsHelper
  # H6 — "+91 ••••••3210": the country code and the last 4 digits only
  def masked_whatsapp_number(user)
    return "—" if user.nil? || user.phone.blank?

    "+#{user.call_code} ••••••#{user.phone.to_s.last(4)}"
  end

  # Who a transcript row is from
  def whatsapp_message_sender(message, session)
    case message.role
    when "user" then session.analyst&.first_name || "Investor"
    when "whatsapp_in" then "#{session.analyst&.first_name || 'Investor'} (not sent to the assistant)"
    when "assistant" then "Assistant"
    else "WhatsApp bot"
    end
  end
end
