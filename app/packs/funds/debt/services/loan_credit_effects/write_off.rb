# ⑤ Gives up money a borrower in default won't pay. The principal leaves the loan, and its units leave the holding in a sale
# for ₹0, so the fund's cost becomes a final loss (H57). Writing off everything also gives up the unpaid payments and closes
# the loan; writing off part works out later payments again on the smaller loan. What was received is never touched.
# An approver can undo it until more money arrives. LoanWriteOffPreview does the sums.
#
# LoanCreditDecider saves the decision as approved (or undone) first: Loan#written_off_cents and #early_repayments count approved
# ones only, and the payments and position worked out here depend on both.
# Worked example H57 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class WriteOff
    # A payment that falls on a weekend moves at most this many days (E9)
    WEEKEND_SHIFT = 2

    def self.check(decision) = new(decision).check
    def self.apply(decision, user:) = new(decision).apply(user)
    def self.undo(decision, user:) = new(decision).undo(user)
    # Why Undo is refused, or nil: for a greyed-out button
    def self.undo_refusal(decision) = new(decision).undo_refusal

    def initialize(decision)
      @decision = decision
      @loan = decision.loan
    end

    # @return [Array<String>] every reason it can't be sent or approved. Run again on approval, as a receipt may have come in
    def check
      state = state_problem
      return [state] if state

      date = date_problem
      problems = [("Say why this can't be recovered" if @decision.reason.blank?), date].compact
      # The sums need a date
      problems += [amount_problem, rate_problem].compact unless date
      problems
    end

    # Inside the decider's transaction, with the loan locked
    def apply(_user)
      # Worked out as it stood before this write-off, which the loan already counts
      before = figures
      value = before.value_after
      new_price = before.new_price?
      # Figures of the holding as it is now, before anything below changes it
      before.value_before
      # The price first, then the sale: a purchase remembers the price it last looked up and works its value out again
      # after commit, so a price saved after the sale would be missed there
      valuation = LoanHoldingPrice.new(@loan).save!(value, units: before.units_left, on:) if new_price
      sale = sell(before)
      # The decider saves them
      @decision.assign_attributes(principal_cents: before.owed, before_cents: before.value_before, portfolio_investment: sale, valuation:)
      before.everything? ? give_up(before) : LoanDuesRebuilder.call(@loan, @loan.active_version, from: on)
      check_holding
    rescue ActiveRecord::RecordInvalid => e
      raise Refused, e.record.errors.full_messages.to_sentence
    rescue FxRateResolver::MissingRate => e
      raise Refused, e.message
    end

    # The sale goes, the payments are owed again from their own dates, and the value comes back unless it was changed since
    def undo(_user)
      refusal = undo_refusal
      raise Refused, refusal if refusal

      whole = closed_by_this?
      old_price = price_to_restore
      sale = @decision.portfolio_investment
      # The price first, as in apply
      @decision.valuation.update!(per_share_value_cents: old_price) if old_price
      # Through its own model, so the holding's units and cost follow
      @decision.update!(portfolio_investment: nil)
      sale&.destroy!
      reopen if whole
      # A payment moved off a weekend was replaced although its period had ended, so the whole weekend is worked out again
      LoanDuesRebuilder.call(@loan, @loan.active_version, from: whole ? on - WEEKEND_SHIFT : on)
      check_holding
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed => e
      raise Refused, e.record&.errors&.full_messages&.to_sentence.presence || e.message
    end

    def undo_refusal
      later = LoanReceiptPoster.write_offs(@loan).where.not(id: @decision.id).where(decided_at: approved_at..).maximum(:effective_on)
      return "A later write-off, of #{I18n.l(later)}, was worked out after this one. Undo that one first" if later

      receipt = received_since
      return "#{money(receipt.gross_cents)} was received on #{I18n.l(receipt.received_on)}, after this write-off. Reverse that receipt first" if receipt

      closed = LoanReceiptPoster.period_refusal(@loan, on, instead: false)
      return closed if closed

      "This write-off's sale is already in a distribution to investors. Remove it from the distribution first" if @decision.portfolio_investment&.capital_distribution_id
    end

    private

    def on = @decision.effective_on

    def figures = LoanWriteOffPreview.new(uncounted, on:, amount_cents: @decision.amount_cents)

    # On approval the loan already counts this decision, but the sums start from what was owed without it
    def uncounted
      return @loan unless @decision.status == "approved"

      this = @decision.amount_cents.to_d
      @loan.clone.tap { |loan| loan.define_singleton_method(:written_off_cents) { |on: nil| super(on:) - this } }
    end

    def state_problem
      return "This loan is closed" if @loan.status == "closed"
      # Its interest has stopped counting as income by then, so nothing earned is left behind
      return "Only a loan in default can be written off. Mark it as Default first" unless LoanReceiptPoster.settles?(@loan)

      "#{money(@loan.on_account_cents)} is on account. Use it for a payment first" if @loan.on_account_cents.positive?
    end

    # Not before anything already recorded: later interest and receipts were worked out on the larger loan
    def date_problem
      first = [@loan.loan_draws.map(&:drawn_on).max, @loan.loan_receipts.live.maximum(:received_on), @loan.non_accrual_from].compact.max
      if on.nil? then "Choose the date of the write-off"
      elsif on > Time.zone.today || (first && on < first) then "Choose a date from #{I18n.l(first)} to today"
      elsif LoanReceiptPoster.period_closed?(@loan, on) then LoanReceiptPoster.period_refusal(@loan, on)
      end
    end

    def amount_problem
      return "Enter the principal to write off" if @decision.amount_cents.nil?

      sums = figures
      return "Enter the principal to write off" if !sums.amount.positive? && (sums.owed.positive? || sums.unpaid_income.zero?)
      return "Only #{money(sums.owed)} of principal is still owed" if sums.amount > sums.owed

      part_problem(sums) unless sums.everything?
    end

    # Only part is given up, so the payments that remain must still make sense
    def part_problem(sums)
      return "This loan uses a payment list, so its later payments can't be worked out on a smaller loan. Write off all #{money(sums.owed)}, or use Change value" if @loan.active_version.uploaded?

      most = sums.owed - sums.late_principal
      return "#{money(sums.late_principal)} of the principal is in payments already due, so at most #{money(most)} can be written off in part. To give up everything, write off #{money(sums.owed)}" if sums.amount > most

      LoanHoldingPrice.new(@loan).refusal(on) if sums.new_price?
    end

    # The loss is worked out in the fund's currency, so a sale needs that day's rate even for ₹0
    def rate_problem
      return if @loan.currency == @loan.fund.currency

      FxRateResolver.resolve(entity_id: @loan.entity_id, from: @loan.currency, to: @loan.fund.currency, as_of: on, policy: SourcePolicy.for(@loan.fund), store: false)
      nil
    rescue FxRateResolver::MissingRate => e
      e.message
    end

    # H57: no money came in, so the units go for ₹0. Nothing to sell when only interest is given up
    def sell(sums)
      return unless sums.amount.positive?

      result = LoanHoldingSale.call(@loan, on:, principal_cents: sums.amount, owed_cents: sums.owed, proceeds_cents: 0.to_d, ref_id: @decision.id, notes: "Loan principal written off")
      raise Refused, result.errors.to_sentence unless result.ok?

      result.sale
    end

    # Unpaid interest must go too, or the loan would never close
    def give_up(sums)
      now = Time.current
      LoanDue.where(id: sums.given_up.map(&:id)).update_all(state: "written_off", updated_at: now)
      LoanDue.where(id: sums.not_due.map(&:id)).update_all(state: "replaced", updated_at: now)
      @loan.loan_dues.reset
    end

    # Only one live write-off can have given payments up: it closed the loan
    def reopen = @loan.loan_dues.where(state: "written_off").find_each(&:reopen!)

    def closed_by_this? = @loan.status == "closed"

    # The decider refreshes the position and closes or reopens the loan. The holding settles only after commit
    def check_holding
      loan = @loan
      ActiveRecord.after_all_transactions_commit { LoanReceiptPoster.check_holding(loan) }
    end

    # The price before, per unit: only while the price this write-off saved is still the one in use
    def price_to_restore
      saved = @decision.valuation
      current = LoanHoldingPrice.new(@loan).current
      return if saved.nil? || current != saved

      units = LoanHoldingSale.held(@loan)
      set = [@decision.before_cents, @decision.principal_cents - @decision.amount_cents].min
      price = LoanHoldingPrice.new(@loan)
      return unless saved.per_share_value_cents.to_d == price.per_unit(set, units)

      price.per_unit(@decision.before_cents, units + @decision.portfolio_investment.quantity.abs)
    end

    # When it was approved. The sale is read first, as undoing may stamp the decision with its own time
    def approved_at = @approved_at ||= @decision.portfolio_investment&.created_at || @decision.decided_at

    # A recovery can only follow a write-off, whatever the clock says
    def received_since = @loan.loan_receipts.live.reload.select { |r| r.kind == "recovery" || r.created_at > approved_at }.max_by(&:id)

    def money(cents) = FundLedgerFormat.money(cents, @loan.currency)
  end
end
