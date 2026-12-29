# ⑤ Approves a new value for a loan: saved as a manual price, so every fund holding the instrument shows it (H56). What the
# borrower owes doesn't change. The value typed is for this loan's units, in its currency; how much of the loan it expects
# back is worked out from it, never asked for, so the two can't disagree.
# Worked examples H56, X36 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditEffects
  class Value
    # A loan worth more than its principal, for interest still to come, still expects all of it back
    MAX_PCT = 100.to_d

    # Value as a share of the principal owed, or nil when nothing is owed. Orion: 1.60 ÷ 4.00 = 40%
    def self.recovery_pct(value_cents, owed_cents)
      [(value_cents.to_d * 100 / owed_cents).round(2), MAX_PCT].min if owed_cents.to_d.positive?
    end

    def self.check(decision) = new(decision).check
    def self.apply(decision, user:) = new(decision).apply(user)

    def initialize(decision)
      @decision = decision
      @loan = decision.loan
      @price = LoanHoldingPrice.new(@loan)
    end

    # @return [Array<String>] every reason it can't be sent or approved
    def check
      return ["This loan is closed"] if @loan.status == "closed"
      return ["The fund holds nothing of this loan yet. Record the draw first"] unless units.positive?

      # X36
      [("Say why the value is changing" if @decision.reason.blank?), amount_problem, date_problem].compact
    end

    # Inside the decider's transaction, with the loan locked
    def apply(_user)
      value = @decision.amount_cents
      owed = LoanPositionRefresher.principal_on(@loan, @decision.effective_on)
      # Read before the price changes
      before = @price.value_cents(units)
      valuation = @price.save!(value, units:, on: @decision.effective_on)
      # The decider saves them
      @decision.assign_attributes(valuation:, before_cents: before, principal_cents: owed, recovery_pct: self.class.recovery_pct(value, owed))
      # The holding settles only now
      ActiveRecord.after_all_transactions_commit { @price.check(value) }
    rescue ActiveRecord::RecordInvalid => e
      # A missing exchange rate, or a rule of the firm that blocks this price
      raise Refused, e.record.errors.full_messages.to_sentence
    rescue FxRateResolver::MissingRate => e
      raise Refused, e.message
    end

    private

    def units = @units ||= LoanHoldingSale.held(@loan)

    def amount_problem
      value = @decision.amount_cents
      # Nothing at all is a real answer: the fund expects no money back
      return "Enter what the loan is worth. Enter 0 if nothing is expected back" if value.nil? || value.negative?

      "The loan is already valued at #{FundLedgerFormat.money(value, @loan.currency)}" if @price.current && @price.per_unit(value, units) == @price.current.per_share_value_cents.to_d
    end

    def date_problem
      on = @decision.effective_on
      first = @loan.loan_draws.map(&:drawn_on).min
      if on.nil? then "Choose the date the new value applies from"
      elsif on > Time.zone.today then "The date can't be in the future"
      elsif on < first then "The loan was first lent on #{I18n.l(first)}, so it has no value before that"
      elsif LoanReceiptPoster.period_closed?(@loan, on) then LoanReceiptPoster.period_refusal(@loan, on)
      else @price.refusal(on)
      end
    end
  end
end
