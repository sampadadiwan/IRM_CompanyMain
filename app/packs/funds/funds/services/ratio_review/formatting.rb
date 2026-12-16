# frozen_string_literal: true

# How the fund ratio lookups (RatioReview::*) write amounts, ratios, dates and links, so every answer reads the same:
# money ready to show in its currency, ratios the way the Ratios tab shows them, dates in the screen's format, links
# as app paths. The model copies them; it never works a figure out (design: "all arithmetic in Ruby").
#
# Same conventions as CallReview::Formatting; the extras are the ratio shapes and `figure`, the one shape every
# number in an answer has (plan §3.0: every number can be checked).
module RatioReview
  module Formatting
    # B10 review 4 — rows listed for the other level; the rest are counted
    MAX_OTHER_LEVEL = 10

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

    # B10-1 — for a company row, the holding rows of the same name and date; for a holding row, the company row.
    # Lets the model say "25.3% is the OCGRGQJF debenture; Ace Limited as a whole is 19.44%" and never compare the two
    # as like for like. Only rows the user may see, and only rows of the asked row's own scenario and computation context:
    # a Default recorded figure never sits beside a scenario projection, nor the reverse (B10 review 3).
    # @return [Array(Array<Hash>, Integer), nil] up to MAX_OTHER_LEVEL rows (largest value first) and how many more there are
    def other_level_ratios(user, ratio)
      scope = Pundit.policy_scope(user, FundRatio).unscope(:order)
                    .where(fund_id: ratio.fund_id, name: ratio.name, end_date: ratio.end_date, scenario: ratio.scenario,
                           computation_context_type: ratio.computation_context_type, computation_context_id: ratio.computation_context_id)
      case ratio.owner_type
      when "AggregatePortfolioInvestment"
        company_id = AggregatePortfolioInvestment.unscoped.where(id: ratio.owner_id).pick(:portfolio_company_id)
        rows = company_id ? scope.where(owner_type: "Investor", owner_id: company_id) : scope.none
      when "Investor"
        ids = AggregatePortfolioInvestment.unscoped.where(fund_id: ratio.fund_id, portfolio_company_id: ratio.owner_id).pluck(:id)
        rows = scope.where(owner_type: "AggregatePortfolioInvestment", owner_id: ids)
      else return nil
      end
      # B10 review 4 — a fixed order (largest value first, then id), and a count of the rows not listed
      total = rows.count
      return nil if total.zero?

      list = rows.order(value: :desc, id: :asc).limit(MAX_OTHER_LEVEL).map { |row| { level: level_label(row), shown_as: row.display_value.presence || row.value.to_s, view_link: fund_ratio_link(row.id) } }
      [list, [total - list.size, 0].max]
    end

    # The two keys a result carries for the other level (empty when there is none)
    def other_level_keys(user, ratio)
      list, more = other_level_ratios(user, ratio)
      return {} unless list

      # B10 review 5 — any ratio a company and a holding both have (IRR, MOIC, Value To Cost), not IRR only
      { same_date_at_other_level: list, same_date_at_other_level_more: (more if more.positive?),
        level_note: "A portfolio company's figure covers all its holdings in the fund and a holding's covers one instrument: they are different figures. " \
                    "Say which level each is, and never compare a company figure with a holding figure as like for like" }.compact
    end

    # B10-1 — which level a stored row is at. An Investor-owned row is the portfolio COMPANY (all its holdings in the
    # fund); an AggregatePortfolioInvestment row is ONE holding. Their IRRs are different figures and must never be
    # compared as like for like. Fund, folio and investor (KYC) keep their short names.
    # @param row [FundRatio]
    # @return [String]
    def level_label(row)
      case row.owner_type
      when "Fund" then "fund"
      when "CapitalCommitment" then "folio"
      when "InvestorKyc" then "investor"
      when "Investor" then "portfolio company (all its holdings in the fund)"
      when "AggregatePortfolioInvestment"
        api = AggregatePortfolioInvestment.unscoped.find_by(id: row.owner_id)
        return "one holding" unless api

        # The instrument's name often starts with the company's (B10 review 7): say the company once
        company = api.portfolio_company_name.to_s
        instrument = api.investment_instrument&.name.to_s
        "one holding: #{instrument.downcase.include?(company.downcase) ? instrument : "#{company} #{instrument}"}".squish
      else row.owner_type.to_s.underscore
      end
    end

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
