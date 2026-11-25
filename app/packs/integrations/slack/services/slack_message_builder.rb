# Builds Slack messages for business events (integration-connections card ⑥, D11): one rich_text block
# whose text elements are never parsed as mrkdwn (names are literal, E31), bold call and fund names,
# and an "Open in CapHive" link. The fallback `text` escapes &, <, >.
# Dates: I18n.l(date, format: :email, locale: :en). Amounts: ISO code + the app's digit grouping.
module SlackMessageBuilder
  module_function

  # @param details [Hash, nil] {investor:, amount:} — only when the connection opted in (D14, H18)
  def build(payload, details: nil)
    parts = case payload["event"]
            when "capital_call.approved" then call_approved(payload)
            when "capital_remittance.paid" then details ? payment_with_details(payload, details) : payment(payload)
            when "capital_distribution.approved" then distribution(payload)
            else [plain("CapHive event #{payload['event']}")]
            end
    message(parts, payload["url"])
  end

  def call_approved(payload)
    figures = payload["figures"]
    amount = amount(figures["call_amount_cents"], payload["fund"]["currency"])
    due = figures["due_date"].present? ? " due on #{I18n.l(Date.parse(figures['due_date']), format: :email, locale: :en)}" : ""
    [plain("Capital call "), bold(payload["subject"]["name"]), plain(" approved for "), bold(payload["fund"]["name"]),
     plain(": #{amount}#{due}.")]
  end

  def payment(payload)
    [plain("Investor payment received in full on "), bold(payload["subject"]["name"]), plain(" ("), plain(payload["fund"]["name"]),
     plain("): #{paid_count(payload)}")]
  end

  # H18 — "Rhea Family Trust paid INR 1,25,00,000 in full on Q3 2026 Drawdown (Alpha Growth Fund I): 14 of 20 investors paid."
  def payment_with_details(payload, details)
    [bold(details[:investor]), plain(" paid #{amount(details[:amount_cents], payload['fund']['currency'])} in full on "),
     bold(payload["subject"]["name"]), plain(" (#{payload['fund']['name']}): #{paid_count(payload)}")]
  end

  def distribution(payload)
    amount = amount(payload["figures"]["gross_amount_cents"], payload["fund"]["currency"])
    [plain("Distribution "), bold(payload["subject"]["name"]), plain(" approved for "), bold(payload["fund"]["name"]),
     plain(": #{amount}.")]
  end

  def paid_count(payload)
    "#{payload['figures']['paid_count']} of #{payload['figures']['total_count']} investors paid."
  end

  def message(parts, url)
    elements = parts + [plain(" "), { "type" => "link", "url" => url, "text" => "Open in CapHive" }]
    sentence = parts.pluck("text").join
    { "text" => escape(sentence),
      "blocks" => [{ "type" => "rich_text", "elements" => [{ "type" => "rich_text_section", "elements" => elements }] }] }
  end

  def plain(text) = { "type" => "text", "text" => text.to_s }
  def bold(text) = { "type" => "text", "text" => text.to_s, "style" => { "bold" => true } }

  def escape(text)
    text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end

  def amount(cents, currency)
    money = Money.new(cents.to_d, currency)
    grouped = ApplicationController.helpers.money_to_currency(money, {}, true, decimals: 0).sub(/\A[^\d-]+/, "")
    "#{money.currency.iso_code} #{grouped}"
  end
end
