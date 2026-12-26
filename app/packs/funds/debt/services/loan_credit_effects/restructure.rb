# ⑤ Changes the deal with a borrower who can't pay as agreed, once an approver agrees: forgives part of the loan, adds unpaid
# interest to it, or swaps part for shares. New terms are the fourth choice, and stay LoanTermsAction's.
#
# What was agreed is saved as a LoanReceipt with no cash, beside the money received, so the payments, the balance and the
# schedule follow as they do for an early repayment. The fund's holding changes through its own operations, unchanged: a sale
# for ₹0 (LoanHoldingSale) or a conversion (LoanShareSwap). LoanRestructurePlan does the sums, LoanRestructureSnapshot tells
# whether the loan changed while the request waited.
#
# The loan's status becomes Restructured. A loan whose interest had stopped counting stays so until it returns to performing.
# Worked examples: every row of openspec/changes/debt-fund-management/phase4-restructure.md#3-worked-examples
module LoanCreditEffects
  class Restructure
    # How the row that records it is kept
    ROW_KINDS = { "forgive" => "forgiven", "add" => "added", "swap" => "swapped" }.freeze
    LIST_REFUSED = "Not available for a loan with a payment list. You can still forgive unpaid payments".freeze

    def self.check(decision) = new(decision).check
    def self.apply(decision, user:) = new(decision).apply(user)
    def self.undo(decision, user:) = new(decision).undo(user)
    def self.undo_refusal(decision) = new(decision).undo_refusal

    def initialize(decision)
      @decision = decision
      @loan = decision.loan
      # Kept by the first figure asked for, so what is saved is what was worked out before anything changed
      @plan = LoanRestructurePlan.of(decision)
    end

    # @return [Array<String>] every reason it can't be sent or approved
    def check
      return ["Choose what you agreed with the borrower"] unless @decision.choice.in?(LoanCreditDecision::CHOICES.keys)

      # E-A: on approval only. The approver never decides on figures nobody has seen
      changed = LoanRestructureSnapshot.change(@decision)
      return ["#{changed} #{preparer} needs to check the figures and send it again"] if changed
      return [blocker] if blocker

      date = date_problem
      problems = [("Say why" if @decision.reason.blank?), date].compact
      # The sums need a date
      problems += amount_problems unless date
      keep_figures if problems.empty?
      problems
    end

    # Inside the decider's transaction, with the loan locked
    def apply(user)
      # Worked out in full before anything changes
      figures = @plan.figures
      made = { "figures" => figures, "status_was" => @loan.credit_status }
      row = save_row(user)
      # When units are sold, the price comes first: a purchase remembers the price it last looked up and works its value out
      # again after commit, so a price saved after the sale would be missed there. A swap's units are known only afterwards
      swapped = @decision.choice == "swap"
      made["price"] = save_value(@plan.units_after) unless swapped
      made.merge!(change_holding(row))
      made["price"] = save_value(LoanHoldingSale.held(@loan)) if swapped
      LoanDuesRebuilder.call(@loan, @loan.active_version, from: on) unless @loan.active_version.uploaded?
      # D-I: only the status. When interest stopped counting, it stays stopped (E-G, E-H)
      @loan.update!(credit_status: "restructured")
      # The decider saves them
      @decision.assign_attributes(principal_cents: @plan.owed, before_cents: @plan.value_before, details: @decision.details.merge(made))
      check_holding
      LoanCreditSuggester.after_decision(@loan)
    rescue ActiveRecord::RecordInvalid => e
      raise Refused, e.record.errors.full_messages.to_sentence
    rescue FxRateResolver::MissingRate => e
      raise Refused, e.message
    end

    # H-F: everything it made goes, and the payments are owed again from their own dates. Both rows stay in History
    def undo(user)
      refusal = undo_refusal
      raise Refused, refusal if refusal

      was = @decision.details.to_h
      row = live_row
      row.update!(reversed_at: Time.current)
      @loan.loan_receipts.create!(entity_id: @loan.entity_id, user:, kind: "reversal", reversal_of: row, received_on: Time.zone.today, loan_credit_decision: @decision,
                                  reversal_reason: @decision.decision_note, client_token: SecureRandom.uuid)
      # The price first, as in apply
      restore_value(was["price"])
      # Through its own model, so the holding's units and cost follow
      row.portfolio_investment&.destroy!
      LoanShareSwap.new(@loan).undo(@decision.share_instrument, was["notes"]) if @decision.share_instrument
      row.loan_receipt_matches.includes(:loan_due).map(&:loan_due).each(&:settle!)
      @loan.update!(credit_status: was["status_was"].presence || "performing")
      LoanDuesRebuilder.call(@loan, @loan.active_version, from: on) unless @loan.active_version.uploaded?
      check_holding
      LoanCreditSuggester.after_decision(@loan)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed => e
      raise Refused, e.record&.errors&.full_messages&.to_sentence.presence || e.message
    end

    # Why Undo is refused, or nil: anything recorded since was worked out on the changed loan (X-H, X-I, X-R)
    def undo_refusal
      row = live_row or return "This restructure has already been undone"
      closed = LoanReceiptPoster.period_refusal(@loan, row.received_on, instead: false)
      return closed if closed

      later = @loan.loan_receipts.live.reload.select { |r| r.id > row.id }.max_by(&:id)
      return "#{later.non_cash? ? 'The loan was restructured again' : "#{money(received(later))} was received"} on #{I18n.l(later.received_on)}. #{later.non_cash? ? 'Undo that first' : 'Reverse it first, or agree a new change'}" if later

      change_since(row) || LoanShareSwap.new(@loan).undo_refusal(@decision.share_instrument) || distribution_refusal(row)
    end

    # What nobody can put right in the popup, or nil. The popup says so at once
    def blocker
      return @blocker if defined?(@blocker)

      @blocker = if @loan.on_account_cents.positive? then "Use the #{money(@loan.on_account_cents)} on account first"
                 elsif @loan.active_version.uploaded? && (@decision.choice != "forgive" || @plan.principal.positive?) then LIST_REFUSED
                 else holders_problem
                 end
    end

    private

    def on = @decision.effective_on

    def live_row = @loan.loan_receipts.live.find_by(loan_credit_decision_id: @decision.id)

    # An applied receipt has no cash of its own
    def received(receipt) = receipt.kind == "applied" ? receipt.on_account_cents.abs : receipt.gross_cents

    def preparer = @decision.requested_by&.first_name || "Whoever asked"

    # ---------- Checks ----------

    # X-Q: a price belongs to the instrument, so a new value would change the other fund's investment too
    def holders_problem
      holders = LoanHolders.new(@loan, user: @decision.requested_by)
      return unless holders.others?

      # Named only when the person who asked can see that fund
      names = holders.visible.map(&:fund).reject { |fund| fund.id == @loan.fund_id }.map(&:name) if @decision.requested_by
      "#{names.presence&.to_sentence || 'Another fund'} also holds #{@loan.investment_instrument.name}, so a restructure here would change the value of that investment too"
    end

    # X-D: later interest and receipts were worked out on the loan as it was
    def date_problem
      first = [@loan.loan_draws.map(&:drawn_on).max, @loan.loan_receipts.live.maximum(:received_on), LoanReceiptPoster.write_offs(@loan).maximum(:effective_on)].compact.max
      if on.nil? then "Choose the date the new deal starts"
      elsif on > Time.zone.today || (first && on < first) then "Choose a date from #{I18n.l(first)} to today"
      elsif LoanReceiptPoster.period_closed?(@loan, on) then LoanReceiptPoster.period_refusal(@loan, on)
      end
    end

    def amount_problems
      problem = principal_problem
      # Nothing below makes sense on an impossible amount
      return [problem] if problem

      [*(share_problems if @decision.choice == "swap"), value_problem, rate_problem].compact
    end

    def principal_problem
      # X-B
      return "Enter the principal as zero or more" if @plan.principal.negative?
      return "Only #{money(@plan.owed)} of principal is owed" if @plan.principal > @plan.owed

      case @decision.choice
      when "forgive" then "Enter the principal to forgive, or tick an unpaid payment" unless (@plan.principal + @plan.income).positive?
      when "add" then "Tick the interest to add to the loan" unless @plan.income.positive?
      when "swap" then "Enter the principal to swap" unless @plan.principal.positive?
      end
    end

    def share_problems
      count = @plan.share_count
      [LoanShareSwap.name_problem(@loan, @decision.details["share_name"], @plan.share_currency),
       (if !count.positive? then "Enter the number of shares"
        elsif count != count.round(2) then "The number of shares can have at most 2 decimals"
        end),
       # Shares can be worth nothing, but someone has to say so
       ("Enter what each share is worth" if @decision.details["share_price_cents"].blank? || @plan.share_price.negative?)].compact
    end

    # X-C
    def value_problem
      return unless @plan.left.positive?
      return "Enter what the rest is worth" if @plan.value_after.nil? || @plan.value_after.negative?

      LoanHoldingPrice.new(@loan).refusal(on) if new_price?
    end

    # X-O: the loss, the shares and the new value all reach the fund in its own currency
    def rate_problem
      [@loan.currency, (@plan.share_currency if @decision.choice == "swap")].compact.uniq.each do |currency|
        next if currency == @loan.fund.currency

        FxRateResolver.resolve(entity_id: @loan.entity_id, from: currency, to: @loan.fund.currency, as_of: on, policy: SourcePolicy.for(@loan.fund), store: false)
      end
      nil
    rescue FxRateResolver::MissingRate => e
      e.message
    end

    # What the approver compares with. On approval the figures are worked out again, and match unless the loan changed
    def keep_figures
      @decision.amount_cents = @plan.income if @decision.choice == "add"
      details = @decision.details.to_h
      @decision.details = details.merge("snapshot" => details["snapshot"] || LoanRestructureSnapshot.take(@loan, @plan), "figures" => @plan.figures)
    end

    # ---------- Making it happen ----------

    # No cash, dated from the day of the new deal. It settles the ticked payments and changes the principal
    def save_row(user)
      # The unpaid interest is read before the row that settles it
      matches = @plan.matches
      early = @plan.early
      row = @loan.loan_receipts.create!(entity_id: @loan.entity_id, user:, kind: ROW_KINDS.fetch(@decision.choice), received_on: on, loan_credit_decision: @decision,
                                        early_principal_cents: early, added_principal_cents: @plan.added, client_token: SecureRandom.uuid)
      matches.each do |m|
        row.loan_receipt_matches.create!(entity_id: @loan.entity_id, loan_due: m.due, fee_cents: m.fee, interest_cents: m.interest, principal_cents: m.principal)
        m.due.settle!
      end
      row
    end

    # @return [Hash] what undoing it needs
    def change_holding(row)
      return {} unless @plan.principal.positive?
      return swap(row) if @decision.choice == "swap"

      sell(row, @plan.principal, "Loan principal forgiven")
      {}
    end

    def swap(row)
      details = @decision.details
      whole = @plan.principal >= @plan.owed
      made = LoanShareSwap.new(@loan).call(units: @plan.units_out, all: whole, count: @plan.share_count, name: details["share_name"], currency: @plan.share_currency,
                                           price_cents: @plan.share_price, on:)
      @decision.share_instrument = made[:line]
      # E-J: a conversion keeps 2 decimals of a unit and a holding 8, so a crumb worth less than one unit may be left
      sell(row, @plan.owed, "Rest of a unit after a loan was swapped for shares") if whole && LoanHoldingSale.held(@loan).positive?
      { "notes" => made[:notes] }
    end

    # No money came in, so the units go for ₹0
    def sell(row, principal, notes)
      result = LoanHoldingSale.call(@loan, on:, principal_cents: principal, owed_cents: @plan.owed, proceeds_cents: 0.to_d, ref_id: row.id, notes:)
      raise Refused, result.errors.to_sentence unless result.ok?

      row.update_columns(portfolio_investment_id: result.sale.id)
    end

    def new_price?
      price = LoanHoldingPrice.new(@loan)
      @plan.units_after.positive? && price.per_unit(@plan.value_after, @plan.units_after) != price.current&.per_share_value_cents.to_d
    end

    # The value the approver agreed to, for the units that are left. @return [Hash, nil] how to take it back
    def save_value(units)
      return unless @plan.left.positive? && units.positive?

      price = LoanHoldingPrice.new(@loan)
      value = @plan.value_after
      current = price.current
      # The same price is already in use on that day or later
      return if current && current.valuation_date >= on && price.per_unit(value, units) == current.per_share_value_cents.to_d

      same_day = Valuation.find_by(owner: @loan.portfolio_company, entity_id: @loan.entity_id, investment_instrument_id: @loan.investment_instrument_id, valuation_date: on, source: "manual")
      was = same_day&.per_share_value_cents
      valuation = price.save!(value, units:, on:)
      @decision.valuation = valuation
      # The holding settles only after commit
      ActiveRecord.after_all_transactions_commit { price.check(value) }
      { "was" => was&.to_d&.to_s("F"), "saved" => valuation.reload.per_share_value_cents.to_d.to_s("F") }
    end

    # ---------- Taking it back ----------

    # Only while the price this restructure saved is still the one in use
    def restore_value(price)
      saved = @decision.valuation
      return if price.nil? || saved.nil? || LoanHoldingPrice.new(@loan).current != saved || saved.per_share_value_cents.to_d != price["saved"].to_d
      return saved.update!(per_share_value_cents: price["was"].to_d) if price["was"]

      @decision.update!(valuation: nil)
      saved.destroy!
    end

    # Draws, terms and decisions since, by when they were saved
    def change_since(row)
      since = row.created_at
      draw = @loan.loan_draws.reload.select { |d| d.created_at > since }.max_by(&:id)
      return "A draw was recorded on #{I18n.l(draw.drawn_on)}, after this restructure. Agree a new change instead" if draw
      return "New terms were approved after this restructure. Agree a new change instead" if @loan.versions.any? { |version| version.approved_at && version.approved_at > since }

      decided = @loan.loan_credit_decisions.where(status: "approved", kind: %w[default performing write_off], decided_at: since..).where.not(id: @decision.id).order(:id).last
      return if decided.nil?
      return "The write-off of #{I18n.l(decided.effective_on)} followed this restructure. Undo that first" if decided.kind == "write_off"

      "#{decided.label} was approved after this restructure. Agree a new change instead"
    end

    # Its loss has been paid out by, so taking the sale back would change what investors were told
    def distribution_refusal(row)
      "This restructure's sale is already in a distribution to investors. Remove it from the distribution first" if row.portfolio_investment&.capital_distribution_id
    end

    # The decider refreshes the position and closes or reopens the loan. The holding settles only after commit
    def check_holding
      loan = @loan
      ActiveRecord.after_all_transactions_commit { LoanReceiptPoster.check_holding(loan) }
    end

    def money(cents) = FundLedgerFormat.money(cents, @loan.currency)
  end
end
