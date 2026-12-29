# ⑤ Every fund of the firm that holds a loan's instrument, with its units and value, so the approver sees all that a new
# value changes. Reads holdings, not loans: another fund may hold it as an ordinary investment. A fund this user can't open
# is only counted, never named.
# Worked example H56 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanHolders
  # value_cents is in the fund's own currency
  Holder = Struct.new(:fund, :units, :value_cents, keyword_init: true)

  # user — nil when no name is shown, only whether others hold it
  def initialize(loan, user: nil)
    @loan = loan
    @user = user
  end

  # The loan's own fund first. @return [Array<Holder>]
  def visible
    @visible ||= begin
      funds = Pundit.policy_scope!(@user, Fund).where(id: totals.keys).includes(:entity).index_by(&:id)
      totals.filter_map { |fund_id, (units, value)| Holder.new(fund: funds[fund_id], units:, value_cents: value) if funds[fund_id] }
            .sort_by { |h| [h.fund.id == @loan.fund_id ? 0 : 1, h.fund.name] }
    end
  end

  def hidden_count = totals.size - visible.size

  def others? = totals.keys.any? { |fund_id| fund_id != @loan.fund_id }

  # What a holder's units would be worth at a new price, in its fund's currency at today's accepted rate; nil without a rate
  def value_at(holder, price_cents) = LoanFundCurrency.new(holder.fund).convert(holder.units * price_cents, @loan.currency)

  private

  # { fund id => [units, value] } in one grouped query
  def totals
    @totals ||= PortfolioInvestment.buys.where(entity_id: @loan.entity_id, investment_instrument_id: @loan.investment_instrument_id).where("portfolio_investments.net_quantity > 0")
                                   .group(:fund_id).pluck(:fund_id, Arel.sql("SUM(portfolio_investments.net_quantity)"), Arel.sql("SUM(portfolio_investments.fmv_cents)"))
                                   .to_h { |fund_id, units, value| [fund_id, [units.to_d, value.to_d]] }
  end
end
