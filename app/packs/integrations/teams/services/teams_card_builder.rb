# Builds the Teams message for a business event (openspec/changes/teams-alerts D3): an Adaptive Card 1.4
# with the same sentence as Slack (SlackMessageBuilder's parts), names in bold as TextRuns — never parsed
# as markdown, so a name can't add links or formatting (E31) — and an "Open in CapHive" button.
module TeamsCardBuilder
  CARD = "application/vnd.microsoft.card.adaptive".freeze

  module_function

  def build(payload, details: nil)
    parts = case payload["event"]
            when "capital_call.approved" then SlackMessageBuilder.call_approved(payload)
            when "capital_remittance.paid"
              details ? SlackMessageBuilder.payment_with_details(payload, details) : SlackMessageBuilder.payment(payload)
            when "capital_distribution.approved" then SlackMessageBuilder.distribution(payload)
            else [SlackMessageBuilder.plain("CapHive event #{payload['event']}")]
            end
    card(parts, payload["url"])
  end

  def text_card(text) = card([SlackMessageBuilder.plain(text)], nil)

  def card(parts, url)
    runs = parts.map do |part|
      run = { "type" => "TextRun", "text" => part["text"].to_s }
      run["weight"] = "Bolder" if part.dig("style", "bold")
      run
    end
    content = { "$schema" => "http://adaptivecards.io/schemas/adaptive-card.json", "type" => "AdaptiveCard", "version" => "1.4",
                "body" => [{ "type" => "RichTextBlock", "inlines" => runs }],
                "fallbackText" => parts.pluck("text").join }
    content["actions"] = [{ "type" => "Action.OpenUrl", "title" => "Open in CapHive", "url" => url }] if url.present?
    { "type" => "message", "attachments" => [{ "contentType" => CARD, "contentUrl" => nil, "content" => content }] }
  end
end
