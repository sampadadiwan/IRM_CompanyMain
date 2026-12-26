# ⑤ What writing off an amount on a date does to a loan and its holding. The popup, the checks and the write-off itself all
# read it, so the figures shown are the figures saved. Works everything out and saves nothing.
#
#   Everything written off: every unpaid payment is given up too, all units leave the holding, and the loan closes.
#   Part of it:             unpaid payments stay owed, later interest is on the smaller loan, and the units left keep the
#                           value they had, up to the principal still owed.
# Worked example H57 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanWriteOffPreview
  attr_reader :loan, :on, :amount

  # amount_cents — nil is everything still owed
  def initialize(loan, on:, amount_cents: nil)
    @loan = loan
    @on = on || Time.zone.today
    @amount = amount_cents.nil? ? owed : amount_cents.to_d
  end

  # ---------- The loan, in its own currency ----------

  # Principal still owed on the date
  def owed = @owed ||= LoanPositionRefresher.principal_on(loan, on).to_d

  def left = [owed - amount, 0].max

  # Nothing but unpaid interest can be left too, as after a settlement for the whole principal
  def everything? = amount >= owed

  # Payments the borrower no longer owes: due by the date, charges, and any already part paid
  def given_up
    @given_up ||= unpaid.select { |d| d.due_on <= on || d.kind == "charge" || d.settled_cents.positive? }
  end

  # Not due yet: they simply go, as nothing is owed any more
  def not_due = unpaid - given_up

  # Interest and fees already due
  def unpaid_income
    @unpaid_income ||= given_up.select { |d| d.due_on <= on || d.kind == "charge" }.sum(0.to_d) { |d| d.left_by_part.values_at(:fee, :interest).sum }
  end

  # Principal in payments already late. A write-off of part can't reach it: those payments stay owed
  def late_principal
    @late_principal ||= unpaid.select { |d| d.due_on <= on }.sum(0.to_d) { |d| d.left_by_part[:principal] }
  end

  # ---------- The holding ----------

  def units = @units ||= LoanHoldingSale.held(loan)

  def units_sold = @units_sold ||= amount.positive? ? LoanHoldingSale.units_for(units, amount, owed) : 0.to_d

  def units_left = units - units_sold

  # In the loan's currency, before and after
  def value_before = @value_before ||= price.value_cents(units)

  # H57: what is left is worth what the whole was worth, but never more than is still owed. Another fund's holding of the
  # same loan would be revalued with it, so then the price is left alone
  def value_after
    return 0.to_d unless units_left.positive?

    keeps_value? ? [value_before, left].min : price.value_cents(units_left)
  end

  # Is a new price needed for the units that are left?
  def new_price?
    units_left.positive? && keeps_value? && price.per_unit(value_after, units_left) != price.current&.per_share_value_cents.to_d
  end

  def others_hold? = holders.others?

  # What the units given up cost, in the fund's currency: the loss on the holding. It differs from the principal when the
  # fund paid more or less than face value, or lent in another currency
  def cost_lost
    @cost_lost ||= everything? ? lots.sum(0.to_d, &:last) : cost_of(units_sold)
  end

  private

  def price = @price ||= LoanHoldingPrice.new(loan)

  def holders = @holders ||= LoanHolders.new(loan)

  def keeps_value? = !others_hold?

  # Each payment's receipts in one query
  def unpaid
    @unpaid ||= loan.loan_dues.live.unpaid.preload(:live_matches).select { |d| d.unpaid_cents.positive? || d.pik_cents.positive? || d.state == "waiting_for_rate" }
  end

  # [units, cost left in the fund's currency] of each purchase, oldest first
  def lots = @lots ||= LoanHoldingSale.lots(loan).pluck(:net_quantity, :cost_of_remaining_cents).map { |pair| pair.map(&:to_d) }

  # In the order the fund sells: the oldest purchase first, or the same share of each (AttributionService)
  def cost_of(sold)
    return 0.to_d unless sold.positive? && units.positive?
    return lots.sum(0.to_d, &:last) * sold / units if loan.fund.portfolio_cost_type == "WTD_AVG"

    lots.sum(0.to_d) do |held, cost|
      taken = [held, sold].min
      sold -= taken
      cost * taken / held
    end
  end
end
