# ② Corrects a draw recorded with the wrong date or amount, or removes one that never happened. The draw, the holding
# purchase it made, the payments and the position change together, so the loan and the fund never disagree. Holdings
# can't change a purchase in place, so the old one is deleted and a new one bought. History keeps the old values.
# A restructure is not a correction: the money was lent, so new terms are approved instead.
# Worked examples H32, H33, X26 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanDrawCorrector < LoanDrawRecorder
  MIN_REASON = 5

  def self.call(draw, user:, reason:, drawn_on: nil, amount_cents: 0, remove: false)
    new(draw, user:, reason:, drawn_on:, amount_cents:, remove:).call
  end

  def initialize(draw, user:, reason:, drawn_on:, amount_cents:, remove:)
    super(draw.loan, drawn_on, amount_cents, draw.client_token, user)
    @draw = draw
    @reason = reason.to_s.strip.first(500)
    @remove = remove
  end

  def call
    @loan.with_lock do
      # Read again under the lock: someone may have corrected or removed it meanwhile
      @draw = @loan.reload.loan_draws.find_by(id: @draw.id)
      @version = @loan.active_version
      check_correction
      check if @errors.none? && !@remove
      raise ActiveRecord::Rollback if @errors.any?

      was_on = @draw.drawn_on
      undo_purchase
      @remove ? remove_draw : rebook
      rebuild(was_on)
      LoanPositionRefresher.call(@loan)
    end
    Result.new(draw: @draw, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  end

  private

  def check_correction
    return @errors << "This draw has already been removed" if @draw.nil?

    @errors << "Say why the draw is being changed" if @reason.length < MIN_REASON
    # Its own date; the new one is checked with the rest
    closed = LoanReceiptPoster.period_refusal(@loan, @draw.drawn_on, instead: false)
    @errors << closed if closed
    @errors << "Nothing was changed" if !@remove && @drawn_on == @draw.drawn_on && @amount_cents == @draw.amount_cents
    # X-K: named before any receipt, as it must be undone first
    changed = @loan.loan_receipts.live.non_cash.where(created_at: @draw.created_at..).maximum(:received_on)
    return @errors << "A restructure from #{I18n.l(changed)} followed this draw. Undo it first" if changed

    # X26: that money was split using the old figures
    paid = @loan.loan_receipts.live.cash.where(received_on: @draw.drawn_on..).maximum(:received_on)
    @errors << "A repayment was recorded on #{I18n.l(paid)}, after this draw. Reverse it first" if paid
    @errors << "Part of this draw's purchase has been sold in the fund's holding" if @draw.portfolio_investment&.buys_portfolio_attributions&.exists?
  end

  # What this draw used is free again
  def left_to_lend = super + @draw.amount_cents

  def undo_purchase
    purchase = @draw.portfolio_investment
    # The link alone, with no History entry of its own: the reason and the values are written together below
    @draw.update_columns(portfolio_investment_id: nil)
    return if purchase.nil?

    raise ActiveRecord::RecordNotDestroyed.new("The purchase couldn't be removed", purchase) unless purchase.destroy

    drop_purchase_price(purchase)
  end

  # A purchase records its cost as that day's price. Without the purchase there is nothing behind it
  def drop_purchase_price(purchase)
    same_day = PortfolioInvestment.where(investment_instrument_id: purchase.investment_instrument_id, investment_date: purchase.investment_date)
    return if same_day.exists?

    Valuation.where(entity_id: purchase.entity_id, investment_instrument_id: purchase.investment_instrument_id, valuation_date: purchase.investment_date,
                    source: "cost", provider: "Purchase").find_each(&:destroy)
  end

  def rebook
    @draw.update!(correction_reason: @reason, drawn_on: @drawn_on, amount_cents: @amount_cents)
    buy(@draw)
    keep_last_price
  end

  def remove_draw
    # Saved before the delete, so History explains it
    @draw.update!(correction_reason: @reason)
    @draw.destroy!
    return if @loan.loan_draws.reload.exists?

    # Nothing is lent any more: ready to lend again, with no empty holding left behind
    holding = @loan.aggregate_portfolio_investment
    @loan.update!(status: "approved", aggregate_portfolio_investment_id: nil)
    holding.destroy if holding && holding.portfolio_investments.reload.none?
  end

  # From the earlier of the two dates. The first draw decides the whole plan, so it is worked out afresh
  def rebuild(was_on)
    from = [was_on, (@drawn_on unless @remove)].compact.min
    earlier = @loan.loan_draws.reload.any? { |d| d.id != @draw.id && d.drawn_on < from }
    LoanDuesRebuilder.call(@loan, @version, from: earlier ? from : nil)
  end
end
