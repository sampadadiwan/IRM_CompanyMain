# frozen_string_literal: true

# MCP tool: the firm's recorded exchange rates (CFO review §2, FX exposure of a USD feeder into an INR master).
# Rows come from ExchangeRatePolicy's scope (the user's own firm), firm-wide rates unless a fund is named.
# Read-only; not offered to investor users, whose firm is not the one that keeps these rates.
class ListExchangeRatesTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_exchange_rates"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, from_currency: nil, to_currency: nil, from_date: nil, to_date: nil, fund_id: nil, limit: nil)
    user = server_context[:user]
    rates = Pundit.policy_scope(user, ExchangeRate)

    if fund_id.present?
      fund, message = McpRecordLookup.find(user, "Fund", fund_id)
      return error(message) unless fund

      rates = rates.where(owner_type: "Fund", owner_id: fund.id)
    else
      rates = rates.entity_wide
    end

    rates = rates.where(from: from_currency.to_s.upcase) if from_currency.present?
    rates = rates.where(to: to_currency.to_s.upcase) if to_currency.present?

    if from_date.present? || to_date.present?
      window = date_window(from_date, to_date)
      return error(window) if window.is_a?(String)

      rates = rates.where(as_of: window)
    else
      # No dates: the newest rate of each pair and source, not the whole history
      rates = rates.where(latest: true)
    end

    fixed_list(rates.reorder(as_of: :desc, from: :asc, to: :asc), limit:) do |rate|
      { from: rate.from, to: rate.to, rate: rate.rate.to_f, as_of: rate.as_of, latest: rate.latest, source: rate.source,
        rate_type: rate.rate_type, provider: rate.provider }
    end
  end
end
