# frozen_string_literal: true

# How the fund ratio lookups (RatioReview::*) write amounts, ratios, dates and links, so every answer reads the same:
# money ready to show in its currency, ratios the way the Ratios tab shows them, dates in the screen's format, links
# as app paths. The model copies them; it never works a figure out (design: "all arithmetic in Ruby").
#
# Same conventions as CallReview::Formatting; the extras are the ratio shapes and `figure`, the one shape every
# number in an answer has (plan §3.0: every number can be checked).
module RatioReview
  module Formatting
    private

    # @param cents [Numeric, nil]
    # @param currency [String]
    # @return [String, nil] e.g. "₹2,00,00,000.00"; a negative reads "-₹80,000.00"
    def money(cents, currency)
      return if cents.nil?

      # Money#format puts the sign after the symbol ("₹-80,000.00"); a reader expects it first
      amount = cents.to_d.round
      formatted = Money.new(amount.abs, currency).format
      amount.negative? ? "-#{formatted}" : formatted
    end

    def date(value) = value && I18n.l(value.to_date)

    # A multiple as the Ratios tab shows it: "1.45x"
    def multiple(value) = value && "#{value.to_d.round(2).to_s('F')}x"

    # An IRR as the Ratios tab shows it: "25.63 %"
    def percent(value) = value && "#{value.to_d.round(2).to_s('F')} %"

    def fund_ratio_link(id) = "/fund_ratios/#{id}"

    def fund_link(id) = "/funds/#{id}"

    def commitment_link(id) = "/capital_commitments/#{id}"

    def remittance_payment_link(id) = "/capital_remittance_payments/#{id}"

    def distribution_payment_link(id) = "/capital_distribution_payments/#{id}"

    def valuation_link(id) = "/valuations/#{id}"

    def remittance_link(id) = "/capital_remittances/#{id}"

    def capital_call_link(id) = "/capital_calls/#{id}"

    def capital_distribution_link(id) = "/capital_distributions/#{id}"

    def holding_link(id) = "/aggregate_portfolio_investments/#{id}"

    def portfolio_investment_link(id) = "/portfolio_investments/#{id}"

    def exchange_rate_link(id) = "/exchange_rates/#{id}"

    def account_entry_link(id) = "/account_entries/#{id}"

    # The one shape of a number in an answer (plan §3.0). Keys that are nil are left out, so a plain record amount
    # is just { value: } plus its link and a derived one adds its sum.
    # @param value [String] the figure as shown
    # @param arithmetic [String, nil] the sum with the real numbers, in the engine's order
    # @param rule [String, nil] which records count, in screen words
    # @param inputs [Hash, nil] how to open the records, e.g. { lookup: "list_ratio_inputs", input: "paid_in" }
    # @param left_out [Array<Hash>, nil] records the rule excludes that a reviewer would expect to see
    # @return [Hash]
    def figure(value:, arithmetic: nil, rule: nil, inputs: nil, left_out: nil)
      { value:, arithmetic:, rule:, inputs:, left_out: }.compact
    end
  end
end
