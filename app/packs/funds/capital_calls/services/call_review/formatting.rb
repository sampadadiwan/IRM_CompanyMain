# frozen_string_literal: true

# How the capital call lookups (CallReview::*) write amounts, dates and links, so every answer reads the same:
# amounts ready to show in the currency they are in, dates in the screen's format, links as app paths.
# The model copies them; it never works an amount out (design: "all arithmetic in Ruby").
module CallReview
  module Formatting
    # B9 review 4 - upper bound for a figure a client sends (in major units): far above any real fund amount
    MAX_FIGURE = 10**15

    # The most investors any one finding names; the rest are a count (design card ③, E11)
    MAX_NAMES = 5

    private

    # @param cents [Numeric, nil]
    # @param currency [String]
    # @return [String, nil] e.g. "₹4,20,000.00"
    def money(cents, currency)
      return if cents.nil?

      # A cut reads "-₹80,000.00": Money#format puts the sign after the symbol ("₹-80,000.00")
      amount = cents.to_d.round
      formatted = Money.new(amount.abs, currency).format
      amount.negative? ? "-#{formatted}" : formatted
    end

    def date(value) = value && I18n.l(value.to_date)

    # B9 review 2: a figure the model passes is a Numeric or a strictly numeric string; "12abc" or "1,00,000" must not be read
    # as its leading digits by String#to_d (12 / 1), so callers refuse anything else.
    # @param value [Object]
    # @param percent [Boolean] a trailing "%" is accepted (percentage fields only)
    # @return [Boolean]
    def plain_number?(value, percent: false)
      # A "%" is read only on a percentage field ("50%"), then the rest must still be a strict number
      value = value.sub(/%\s*\z/, "") if percent && value.is_a?(String)
      case value
      when Integer then value.abs < MAX_FIGURE
      when Float, BigDecimal then value.finite? && value.abs < MAX_FIGURE
      when String
        # Ruby's strict parser: "1e6", "1_000", "+5", ".5" pass; "12abc", "1,00,000" and "" raise (nil here). NaN/Infinity parse, so test finite
        parsed = BigDecimal(value.strip, exception: false)
        # B9 review 4: a huge exponent ("1e99999999") is finite but rounding it to cents builds a millions-digit Integer and
        # hangs the thread - nothing real is near 10^15, so refuse it here
        !parsed.nil? && parsed.finite? && parsed.abs < MAX_FIGURE
      else false
      end
    end

    def call_link(call) = "/capital_calls/#{call.id}"

    def remittance_link(id) = "/capital_remittances/#{id}"

    def commitment_link(id) = "/capital_commitments/#{id}"

    # At most MAX_NAMES investors of a relation, and how many more there are. Two queries whatever its size.
    # @param scope [ActiveRecord::Relation] of capital_remittances or capital_commitments (both have investor_name, folio_id)
    # @param link [Symbol] :remittance_link or :commitment_link
    # @return [Hash] { investors: [{investor, folio_id, view_link}], more: Integer }
    def first_names(scope, link)
      total = scope.count
      rows = scope.order(:investor_name, :id).limit(MAX_NAMES).pluck(:investor_name, :folio_id, :id)
      { investors: rows.map { |name, folio, id| { investor: name, folio_id: folio, view_link: send(link, id) } },
        more: [total - rows.size, 0].max }
    end
  end
end
