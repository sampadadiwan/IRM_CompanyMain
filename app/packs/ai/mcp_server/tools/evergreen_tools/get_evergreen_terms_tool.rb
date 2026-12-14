# frozen_string_literal: true

# MCP tool: an open-ended fund's dealing terms (add-support-assistant-coverage, card ④; H15, E17, X14). The
# terms are shown as the fund's open-ended settings screen shows them (EvergreenFundSettingPolicy#show?), and
# never with the fund's payment instructions (X14).
class GetEvergreenTermsTool < ApplicationMcpTool
  extend McpEvergreenFund

  ontology "get_evergreen_terms"

  def self.call(server_context:, fund_id:)
    user = server_context[:user]
    fund, message = evergreen_fund(user, fund_id)
    return error(message) unless fund

    setting = EvergreenFundSetting.includes(:evergreen_class_terms).find_by(fund_id: fund.id)
    # Staff who may read the fund; an investor reads the terms from the fund's documents instead
    return error("Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}") unless setting && Pundit.policy(user, setting).show?

    # X14 — named fields only: payment_instructions is never among them
    json(terms(setting, fund).merge(class_terms: setting.evergreen_class_terms.map { |term| class_terms(term, fund) }))
  end

  # @return [Hash] the fund-level terms
  def self.terms(setting, fund)
    { fund: fund.name, subscription_calendar: setting.subscription_calendar, subscription_dates: setting.subscription_dates,
      redemption_calendar: setting.redemption_calendar, redemption_dates: setting.redemption_dates,
      dealing_day: setting.dealing_day, dealing_day_n: setting.dealing_day_n, payment_timing: setting.payment_timing,
      subscription_cutoff_days: setting.subscription_cutoff_days, redemption_settlement_days: setting.redemption_settlement_days,
      notice_days: setting.notice_days, lock_up_months: setting.lock_up_months, lock_up_type: setting.lock_up_type,
      early_redemption_fee: setting.early_redemption_fee,
      gate: { percent: setting.gate_pct&.to_f, level: setting.gate_level, period: setting.gate_period,
              method: setting.gate_method, investor_percent: setting.investor_gate_pct&.to_f },
      minimums: minimums(setting, fund) }
  end

  # @return [Hash] one unit class's own terms
  def self.class_terms(term, fund)
    { unit_type: term.unit_type, initial_price: fund_money(term.initial_price_cents, fund), perf_fee_model: term.perf_fee_model,
      perf_fee_pct: term.perf_fee_pct&.to_f, hurdle_pct: term.hurdle_pct&.to_f, hurdle_type: term.hurdle_type,
      crystallisation: term.crystallisation, notice_days: term.notice_days, lock_up_months: term.lock_up_months,
      lock_up_type: term.lock_up_type, early_redemption_fee: term.early_redemption_fee, minimums: minimums(term, fund) }
  end

  # @return [Hash] minimum initial and additional subscription and minimum holding
  def self.minimums(source, fund)
    { initial_subscription: fund_money(source.min_initial_subscription_cents, fund),
      additional_subscription: fund_money(source.min_additional_subscription_cents, fund),
      holding: fund_money(source.min_holding_cents, fund) }
  end
end
