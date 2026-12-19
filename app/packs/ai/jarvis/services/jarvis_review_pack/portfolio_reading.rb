# frozen_string_literal: true

# What the two portfolio packs (FundPortfolio, PortfolioCompany) share: reading a tool as the user, and the small conversions the tools'
# output needs. Everything is read through McpToolBridge, so Pundit scopes and area gates are the ones every lookup has.
module JarvisReviewPack::PortfolioReading # rubocop:disable Style/ClassAndModuleChildren
  LIST_LIMIT = 500
  # Companies named in one flag; the rest are counted ("and 4 others") with the count as its own fact
  NAMED = 6
  # "No valuation in the last 2 quarters"
  STALE_MONTHS = 6
  # Fund-level reads are one tool call per company; the largest holdings by FMV are checked first
  VALUATION_CHECKS = 25

  private

  def step(label) = @on_step&.call(label)

  # @return [Hash, Array, nil] the tool's JSON; nil when it refused or failed (the pack then says what it could not read)
  def read(name, **args)
    parsed = JSON.parse(@tools.fetch(name).execute(**args).to_s)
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

  def money_text(value, currency) = JarvisReviewPack.display({ value: value, unit: "currency", currency: currency })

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
