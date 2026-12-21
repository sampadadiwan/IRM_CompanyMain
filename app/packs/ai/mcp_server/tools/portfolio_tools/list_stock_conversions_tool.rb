# frozen_string_literal: true

# MCP tool: conversions of one instrument into another within a fund (CCD to equity, mergers).
# Limited to funds the user may open (Fund policy scope) on top of StockConversionPolicy's own scope.
class ListStockConversionsTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "list_stock_conversions"

  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, fund_ids: nil, portfolio_company_id: nil, from_date: nil, to_date: nil, limit: nil)
    user = server_context[:user]
    return error("Stock conversions are not available to you.") unless Pundit.policy(user, StockConversion).index?

    funds = Pundit.policy_scope(user, Fund)
    funds = funds.where(id: Array(fund_ids).compact) if fund_ids.present?
    conversions = Pundit.policy_scope(user, StockConversion).where(fund_id: funds.select(:id))
    conversions = conversions.where(from_instrument_id: InvestmentInstrument.where(portfolio_company_id: portfolio_company_id).select(:id)) if portfolio_company_id.present?

    window = conversion_window(from_date, to_date)
    return error(window) if window.is_a?(String)

    conversions = conversions.where(conversion_date: window) if window

    fixed_list(conversions.includes(:fund, :from_portfolio_investment, from_instrument: :portfolio_company, to_instrument: :portfolio_company)
                          .reorder(conversion_date: :desc, id: :desc), limit:) do |c|
      row(c)
    end
  end

  def self.conversion_window(from_date, to_date)
    return nil if from_date.blank? && to_date.blank?

    from = from_date.present? ? Date.iso8601(from_date.to_s) : nil
    to = to_date.present? ? Date.iso8601(to_date.to_s) : nil
    return "to_date must be on or after from_date" if from && to && to < from

    from..to
  rescue Date::Error
    "from_date and to_date must be dates as YYYY-MM-DD"
  end

  # What the units converted had cost, in the fund's currency: "three hundred thousand units" does not tell anyone it was 3 crore
  def self.cost_converted(conversion)
    from = conversion.from_portfolio_investment
    return unless from&.quantity.to_d.positive?

    Money.new((from.amount_cents.to_d / from.quantity * conversion.from_quantity.to_d).round, conversion.fund&.currency || from.fund.currency).format
  end

  def self.row(conversion)
    company = conversion.from_instrument&.portfolio_company&.investor_name
    to_company = conversion.to_instrument&.portfolio_company&.investor_name
    ratio = conversion.from_quantity.to_d.positive? ? (conversion.to_quantity.to_d / conversion.from_quantity).to_f.round(4) : nil
    { id: conversion.id, fund: conversion.fund&.name, fund_id: conversion.fund_id, conversion_date: conversion.conversion_date,
      portfolio_company: company, from_instrument: conversion.from_instrument&.name, from_quantity: conversion.from_quantity&.to_f,
      to_instrument: conversion.to_instrument&.name, to_quantity: conversion.to_quantity&.to_f, ratio: ratio, cost_converted: cost_converted(conversion),
      to_portfolio_company: (to_company if to_company != company), notes: conversion.notes.presence && cut_text(conversion.notes, 200) }
  end
end
