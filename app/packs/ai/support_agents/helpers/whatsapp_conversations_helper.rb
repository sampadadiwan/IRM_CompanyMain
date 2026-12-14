# frozen_string_literal: true

# Labels for the WhatsApp conversations screen (whatsapp-assistant-trust card ⑥)
module WhatsappConversationsHelper
  # H6 — "+91 ••••••3210": the country code and the last 4 digits only
  def masked_whatsapp_number(user)
    return "—" if user.nil? || user.phone.blank?

    "+#{user.call_code} ••••••#{user.phone.to_s.last(4)}"
  end

  # E21 — an answer's document links point to the document's page here instead: the presigned S3 URL in the saved
  # answer stopped working 15 minutes after it was made (opening the page checks DocumentPolicy as usual).
  # "See [SOA 2025](https://s3…/Documents/11440/…)" → "See [📎 SOA 2025](/documents/11440)"
  def whatsapp_transcript_text(content)
    content.to_s.gsub(WhatsappDocumentLinks::MARKDOWN_LINK) do |link|
      name, url = Regexp.last_match.captures
      document_id = WhatsappDocumentLinks.document_id_in(url)
      document_id ? "[📎 #{name}](#{document_path(document_id)})" : link
    end
  end

  # A WhatsApp answer as the chat kit shows it: its text — WhatsApp's *bold* as Markdown **bold**, document links
  # named only — and the Options it ended with, which went to the phone as buttons.
  # "You owe *₹5,000*.\n\n## Options\n- Pay now" → ["You owe **₹5,000**.", ["Pay now"]]
  # @return [Array(String, Array<String>)]
  def whatsapp_answer_parts(content)
    text, buttons = WhatsappOptions.split_answer(whatsapp_transcript_text(content))
    [text.gsub(/(?<![*\w])\*(?=\S)([^*\n]+?)(?<=\S)\*(?![*\w])/, '**\1**'), buttons]
  end
end
