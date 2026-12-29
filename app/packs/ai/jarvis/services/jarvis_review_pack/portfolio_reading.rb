# frozen_string_literal: true

# What the two portfolio packs (FundPortfolio, PortfolioCompany) share: reading a tool as the user, and the small conversions the tools'
# output needs. Everything is read through McpToolBridge, so Pundit scopes and area gates are the ones every lookup has.
module JarvisReviewPack::PortfolioReading # rubocop:disable Style/ClassAndModuleChildren
  LIST_LIMIT = 500
  # Companies named in one flag; the rest are counted ("and 4 others") with the count as its own fact
  NAMED = 6
  # "No valuation in the last 2 quarters"
  STALE_MONTHS = 6

  private

  def step(label) = @on_step&.call(label)

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed (the pack then says what it could not read)
  def read(name, **args)
    parsed = JSON.parse(McpToolBridge.split_cut(@tools.fetch(name).execute(**args).to_s).first)
    parsed.is_a?(Hash) && parsed["error"] ? nil : parsed
  rescue JSON::ParserError, KeyError
    nil
  end

  # Tool rows come back as the screen's locale date ("19/12/2026") or as ISO; the pack needs the day itself
  # @return [Date, nil]
  def day(text)
    return text if text.is_a?(Date)

    Date.iso8601(text.to_s)
  rescue Date::Error
    begin
      Date.strptime(text.to_s, I18n.t("date.formats.default"))
    rescue Date::Error
      nil
    end
  end

  def stale_cutoff = @today.advance(months: -STALE_MONTHS)

  def percent(part, whole) = whole.to_d.zero? ? 0.0 : (part.to_d / whole * 100).round(1).to_f

  def sum(rows, key) = rows.sum { |row| row[key].to_d }.to_f.round(2)

  CURRENCY_SYMBOLS = { "INR" => "₹", "USD" => "$", "EUR" => "€", "GBP" => "£" }.freeze

  # Amounts as a CFO reads them (owner, Dec 19, 2026, the Kirana review: "INR 344,535,600.00" is unreadable): a lakh and above in the
  # firm's scale words with two decimals ("₹34.45 crore", "$4.20 million"; a thousand crore and above whole, "₹2,160 crore"); smaller
  # amounts exact with paise ("₹154.02"). JarvisReviewNumbers reads the scale words back, so the figure check still holds.
  def money_text(value, currency)
    number = value.to_d
    symbol = CURRENCY_SYMBOLS.fetch(currency.to_s.upcase) { "#{currency} " }
    sign = number.negative? ? "-" : ""
    amount = number.abs
    words = if amount >= 100_000
              JarvisSpokenMoney.words(amount, JarvisSpokenMoney.scale_for("by_currency", currency), 2)
            else
              grouped_number(amount.round(2), currency, decimals: 2)
            end
    "#{sign}#{symbol}#{words}"
  end

  # Digit groups in the currency's style: Indian (55,50,000) for rupees and for an INR firm's plain counts, else thousands (5,550,000)
  def grouped_number(number, currency = nil, decimals: nil)
    number = number.to_d
    whole, fraction = (decimals ? format("%.#{decimals}f", number) : number.round(2).to_s("F").delete_suffix(".0")).split(".")
    negative = whole.start_with?("-")
    whole = whole.delete("-")
    indian = (currency.presence || @user&.entity&.currency).to_s.upcase == "INR"
    grouped = if indian && whole.size > 3
                "#{whole[0..-4].reverse.scan(/\d{1,2}/).join(',').reverse},#{whole[-3..]}"
              else
                whole.reverse.scan(/\d{1,3}/).join(",").reverse
              end
    "#{'-' if negative}#{grouped}#{".#{fraction}" if fraction.present?}"
  end

  # "A, B and C" for the first NAMED names; "and N others" when more, with N as a fact (returned as the second element)
  # @return [Array(String, Array<String>)] the text and the fact ids it needs
  def names_text(names)
    shown = names.first(NAMED)
    return [shown.to_sentence, []] if names.size <= NAMED

    others = names.size - NAMED
    ["#{shown.join(', ')} and #{others} others", [@sheet.fact("Others not named", others)]]
  end

  # @return [Array(Array<Hash>, Integer), nil] the holding rows read (up to LIST_LIMIT) and how many holdings the filter matches
  def holding_rows(args)
    counted = read("list_portfolio_holdings", **args, aggregate: "count")
    listed = read("list_portfolio_holdings", **args, limit: LIST_LIMIT)
    return nil unless listed.is_a?(Array) && counted.is_a?(Hash)

    [listed, counted["count"].to_i]
  end

  # (fmv + proceeds) / invested for rows of one currency; nil when nothing was invested
  def multiple(rows)
    invested = sum(rows, "invested")
    return nil unless invested.positive?

    ((sum(rows, "fmv") + sum(rows, "sale_proceeds")) / invested).round(2).to_f
  end
end
