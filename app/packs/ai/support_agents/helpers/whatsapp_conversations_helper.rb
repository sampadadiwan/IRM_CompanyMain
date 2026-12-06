# frozen_string_literal: true

# Labels for the WhatsApp conversations screen (whatsapp-assistant-trust card ⑥)
module WhatsappConversationsHelper
  # H6 — "+91 ••••••3210": the country code and the last 4 digits only
  def masked_whatsapp_number(user)
    return "—" if user.nil? || user.phone.blank?

    "+#{user.call_code} ••••••#{user.phone.to_s.last(4)}"
  end

  # E21 — an answer's document links show as the document's name only: the presigned S3 URL in the saved answer
  # stopped working 15 minutes after it was made. The document itself is linked on the "📎" row sent with it.
  # "See [SOA 2025](https://s3…/Documents/11440/…)" → "See 📎 SOA 2025"
  def whatsapp_transcript_text(content)
    content.to_s.gsub(WhatsappDocumentLinks::MARKDOWN_LINK) do |link|
      name, url = Regexp.last_match.captures
      WhatsappDocumentLinks.document_id_in(url) ? "📎 #{name}" : link
    end
  end

  # E21, E22 — the "📎" row of a document sent with an answer: its name, linked to the document's page here
  def whatsapp_document_row(message)
    metadata = message.metadata.to_h
    name = message.content.to_s.delete_prefix("📎").strip
    note = metadata["attached"] ? "sent as an attachment" : "sent as a CapHive link"
    safe_join([link_to(name, document_path(metadata["document_id"]), target: "_top"), " · #{note}"])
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
