# ③ Records money received on a loan, or money already on account being used: the receipt and its split over the payments
# due, the fund's income row (interest and fees, tax included), the holding sale for principal, then the dues, position
# and status. All or nothing, under the loan's lock. A receipt is never edited: `reverse` undoes everything it made.
#
# A holding settles only after commit, so nothing here reads its value or gain; its units are compared after commit.
# Worked examples H18, H19, H21–H23, H25, E22, E23, E25–E28, X22, X25 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanReceiptPoster
  MIN_REASON = 5
  # Units differ in the 6th decimal under weighted average cost; more than this is a real mismatch
  UNIT_TOLERANCE = BigDecimal("0.001")

  # What saving does, for the popup: which payments are settled, what is income, what is principal, and what stays late
  Plan = Struct.new(:matches, :excess, :early, :on_account, :rate, :overdue_cents, :overdue_from, :closes, keyword_init: true) do
    def income = matches.sum(0.to_d) { |m| m.fee + m.interest }
    def principal = matches.sum(0.to_d, &:principal) + early
  end

  Result = Struct.new(:receipt, :errors, :plan, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  class << self
    # Works out the split and every problem, and saves nothing
    def preview(loan, attrs) = new(loan, attrs, nil).preview

    # attrs: received_on, cash_cents, tax_cents, reference, excess_use ("on_account"/"early"), client_token, due_ids,
    # and apply_cents instead of cash and tax to use money already on account
    def call(loan, attrs, user:) = post_all([[loan, attrs]], user:).first

    # Several receipts, all or nothing (the upload). dry — rolls back at the end and touches no holding, so a preview of
    # many rows splits each exactly as saving would, one after the other
    # @param entries [Array<[Loan, Hash]>] one Loan object per loan
    # @return [Array<Result>]
    def post_all(entries, user:, dry: false)
      posters = entries.map { |loan, attrs| new(loan, attrs, user, dry:) }
      Loan.transaction do
        # Always by id, so two uploads can't wait for each other
        entries.map(&:first).uniq.sort_by(&:id).each(&:lock!)
        posters.each(&:post)
        raise ActiveRecord::Rollback if dry || posters.any?(&:refused?)
      end
      saved = !dry && posters.none?(&:refused?)
      entries.map(&:first).uniq.each { |loan| check_holding(loan) } if saved
      posters.map(&:result)
    end

    def reverse(receipt, user:, reason:) = Reversal.new(receipt, user, reason).call

    # One place for "this period is closed", used by receipts and charges. Always open until period close is built (phase 5)
    def period_closed?(_loan, _date) = false

    # Repaid, with nothing unpaid and nothing on account: closed. Anything owed again: open (H22). The caller holds the
    # lock and has refreshed the position
    def set_status(loan)
      done = finished?(loan)
      loan.update!(status: "closed") if done && loan.status == "active"
      loan.update!(status: "active") if !done && loan.status == "closed"
    end

    # The holding follows the loan only once everything is committed; a step that failed there would go unnoticed
    def check_holding(loan)
      holding = loan.aggregate_portfolio_investment&.reload
      return if holding.nil?

      ids = loan.loan_draws.reload.map(&:portfolio_investment_id) + loan.loan_receipts.live.pluck(:portfolio_investment_id)
      expected = PortfolioInvestment.where(id: ids.compact).sum(:quantity).to_d
      return if (holding.quantity.to_d - expected).abs <= UNIT_TOLERANCE

      ErrorReport.notify(StandardError.new("Loan #{loan.id}: the holding has #{holding.quantity} units, the loan's draws and receipts #{expected}"),
                         entity_id: loan.entity_id, loan_id: loan.id)
    end

    private

    def finished?(loan)
      return false unless loan.loan_draws.exists? && !loan.outstanding_cents.positive? && loan.on_account_cents.zero?

      last = loan.loan_receipts.live.maximum(:received_on)
      loan.loan_dues.live.unpaid.reload.none? do |due|
        # A floating period that begins after the loan was repaid waits for a rate on nothing
        due.state == "waiting_for_rate" ? last.nil? || due.period_from < last : due.unpaid_cents.positive?
      end
    end
  end

  def initialize(loan, attrs, user, dry: false)
    @loan = loan
    @attrs = attrs.to_h.symbolize_keys
    @user = user
    @dry = dry
    @on = @attrs[:received_on]
    @apply = @attrs[:apply_cents].to_d
    @applied = @attrs.key?(:apply_cents)
    @errors = []
  end

  def refused? = @errors.any?

  def result = Result.new(receipt: (@receipt unless refused?), errors: @errors, plan: @plan)

  def preview
    work_out
    result
  end

  # Inside post_all's transaction, with the loan locked
  def post
    # E28: the second click finds the first one's receipt
    return if (@receipt = @loan.loan_receipts.find_by(client_token: @attrs[:client_token]))

    work_out
    return if refused?

    save_receipt
    unless @dry
      add_income
      sell
      return if refused?
    end
    follow_up
  rescue ActiveRecord::RecordInvalid => e
    @errors.concat(e.record.errors.full_messages)
  end

  private

  def gross = @applied ? @apply : @attrs[:cash_cents].to_d + @attrs[:tax_cents].to_d

  # The checks that need no split first; then the split, and what only the split can show
  def work_out
    check_loan
    check_date if @errors.empty?
    check_amount if @errors.empty?
    return if refused?

    check_reference
    split
    check_excess
    check_principal
    find_rate
  end

  def check_loan
    return @errors << "This loan is closed" if @loan.status == "closed"

    @lent = @loan.loan_draws.reload.to_a
    @errors << "Nothing has been lent on this loan yet. Record the draw first" if @lent.empty?
  end

  def check_date
    first = @lent.map(&:drawn_on).min
    # X22
    if @on.nil? then @errors << "Enter the date the money was received"
    elsif @on > Time.zone.today then @errors << "Receipt date can't be in the future"
    elsif @on < first then @errors << "The loan was first lent on #{I18n.l(first)}, so money can't be received before that"
    elsif self.class.period_closed?(@loan, @on) then @errors << "#{I18n.l(@on)} falls in a closed period"
    end
  end

  def check_amount
    if [@attrs[:cash_cents], @attrs[:tax_cents], @apply].any? { |a| a.to_d.negative? } then @errors << "Amounts can't be negative"
    # X25
    elsif !gross.positive? then @errors << (@applied ? "Enter the amount to use" : "Enter the amount received")
    elsif @applied then check_on_account
    end
  end

  # Money can be used from the day it came in
  def check_on_account
    held, used = @loan.loan_receipts.live.reload.partition { |r| r.on_account_cents.positive? }
    free = held.select { |r| r.received_on <= @on }.sum(0.to_d, &:on_account_cents) + used.sum(0.to_d, &:on_account_cents)
    @errors << "Only #{money([free, 0].max)} is on account on #{I18n.l(@on)}" if gross > free
  end

  def check_reference
    reference = @attrs[:reference].to_s.strip
    return if reference.empty? || !@loan.loan_receipts.live.exists?(reference:)

    # X21
    @errors << "#{reference} is already recorded for #{@loan.borrower_name}"
  end

  def split
    # Each payment's receipts in one query, for what is left of its fee, interest and principal
    @dues = @loan.loan_dues.live.reload.preload(:live_matches).to_a
    chosen = Array(@attrs[:due_ids]).map(&:to_i).reject(&:zero?)
    # The user may tick any unpaid payment of this loan; otherwise the oldest due by the date (E23, E27)
    payable = chosen.any? ? @dues.select { |d| d.state.in?(%w[open part]) && chosen.include?(d.id) } : LoanReceiptMatcher.payable(@dues, on: @on)
    @errors << "The payments you ticked are no longer unpaid" if chosen.any? && payable.empty?
    split = LoanReceiptMatcher.call(payable, gross, chosen: chosen.presence)
    early = @attrs[:excess_use] == "early" ? split.excess : 0.to_d
    @plan = Plan.new(matches: split.matches, excess: split.excess, early:, on_account: split.excess - early)
    late_after
  end

  # What is still late once this is saved, and since when (H21, E22)
  def late_after
    paid = @plan.matches.to_h { |m| [m.due.id, m.total] }
    late = @dues.select { |d| d.state.in?(%w[open part]) && d.due_on < Time.zone.today }
                .map { |d| [d.due_on, d.unpaid_cents - paid.fetch(d.id, 0)] }.select { |_, left| left.positive? }
    @plan.overdue_cents = late.sum(0.to_d, &:last)
    @plan.overdue_from = late.map(&:first).min
  end

  # E25, E26: money beyond what is due needs a decision
  def check_excess
    return unless @plan.excess.positive?
    return @errors << "Only #{money(gross - @plan.excess)} is owed on the payments being settled, so use that much or less" if @applied
    return @errors << "Choose what to do with the extra #{money(@plan.excess)}" unless @attrs[:excess_use].in?(LoanReceipt::EXCESS_USES.keys)
    return unless @plan.early.positive? && @loan.active_version&.uploaded?

    # The list can't be worked out again on a smaller amount
    @errors << "This loan uses a payment list, so later payments can't be worked out again. Keep the extra on account"
  end

  # The holding accepts a sale dated before the purchase it sells, so the limit is checked here
  def check_principal
    return if refused? || !@plan.principal.positive?

    left = principal_left(@lent.select { |d| d.drawn_on <= @on })
    if @plan.principal > left
      @errors << "Only #{money([left, 0].max)} of principal was still owed on #{I18n.l(@on)}"
    else
      @plan.closes = @plan.principal == principal_left(@lent) && @plan.on_account.zero? && nothing_else_owed?
    end
  end

  # Lent, plus interest added to the loan, less principal received so far
  def principal_left(draws)
    settling = @plan.matches.to_set { |m| m.due.id }
    added = @dues.select { |d| d.due_on <= @on || d.state.in?(%w[part paid]) || settling.include?(d.id) }.sum(0.to_d, &:pik_cents)
    draws.sum(0.to_d, &:amount_cents) + added - received_principal
  end

  def received_principal
    @received_principal ||= LoanReceiptMatch.live.where(loan_receipts: { loan_id: @loan.id }).sum(:principal_cents).to_d +
                            @loan.loan_receipts.live.sum(:early_principal_cents).to_d
  end

  # After an early repayment, interest up to its date is still to come
  def nothing_else_owed?
    return false if @plan.early.positive? && @dues.any? { |d| d.kind == "scheduled" && d.period_from < @on && d.original_on > @on }

    paid = @plan.matches.to_h { |m| [m.due.id, m.total] }
    @dues.none? { |d| d.state.in?(LoanDue::UNPAID) && (@plan.early.zero? || d.due_on <= @on || d.kind == "charge") && d.unpaid_cents > paid.fetch(d.id, 0) }
  end

  # H25: the fund's income is in its own currency, at the rate of the day the money came in
  def find_rate
    return if refused? || @loan.currency == @loan.fund.currency

    @plan.rate = FxRateResolver.resolve(entity_id: @loan.entity_id, from: @loan.currency, to: @loan.fund.currency, as_of: @on,
                                        policy: SourcePolicy.for(@loan.fund), store: @user.present?).rate.to_d
  rescue FxRateResolver::MissingRate => e
    @errors << e.message
  end

  def save_receipt
    @receipt = @loan.loan_receipts.create!(
      entity_id: @loan.entity_id, user: @user, kind: @applied ? "applied" : "received", received_on: @on,
      cash_cents: @applied ? 0 : @attrs[:cash_cents].to_d, tax_cents: @applied ? 0 : @attrs[:tax_cents].to_d,
      reference: @attrs[:reference].to_s.strip.presence, client_token: @attrs[:client_token],
      excess_use: (@attrs[:excess_use] if @plan.excess.positive?), early_principal_cents: @plan.early,
      on_account_cents: @applied ? -gross : @plan.on_account, exchange_rate: @plan.rate
    )
    @plan.matches.each do |m|
      @receipt.loan_receipt_matches.create!(entity_id: @loan.entity_id, loan_due: m.due, fee_cents: m.fee, interest_cents: m.interest, principal_cents: m.principal)
      m.due.settle!
    end
  end

  # H18: interest and fees, with the tax the borrower withheld
  def add_income
    return unless @plan.income.positive?

    row = PortfolioCashflow.create!(
      entity_id: @loan.entity_id, fund_id: @loan.fund_id, portfolio_company_id: @loan.portfolio_company_id, investment_instrument_id: @loan.investment_instrument_id,
      aggregate_portfolio_investment_id: @loan.aggregate_portfolio_investment_id, payment_date: @on, tag: "Actual",
      amount_cents: (@plan.income * (@plan.rate || 1)).round, notes: "Interest and fees received on the loan"
    )
    @receipt.update_columns(portfolio_cashflow_id: row.id)
  end

  # H22: principal leaves the holding as a sale. The last repayment sells every unit left, so rounding never leaves a crumb
  def sell
    return unless @plan.principal.positive?

    held = @loan.fund.portfolio_investments.allocatable_buys(@loan.portfolio_company_id, @loan.investment_instrument_id).sum(:net_quantity).to_d
    # The receipt is saved already, so what was owed before it is worked out from the figures read earlier
    owed = principal_left(@lent)
    units = @plan.principal >= owed ? held : (held * @plan.principal / owed).round(8)
    sale = PortfolioInvestment.new(
      entity_id: @loan.entity_id, fund_id: @loan.fund_id, portfolio_company_id: @loan.portfolio_company_id, portfolio_company_name: @loan.borrower_name,
      investment_instrument_id: @loan.investment_instrument_id, investment_date: @on, quantity: -units,
      ex_expenses_base_amount_cents: @plan.principal.round, ref_id: @receipt.id, notes: "Loan principal received"
    )
    # Units come off at once, not in a background job: the next repayment must see what is left
    sale.created_by_import = true
    result = PortfolioInvestmentCreate.call(portfolio_investment: sale)
    unless result.success?
      @errors.concat(Array(result[:errors]).presence || sale.errors.full_messages.presence || ["The holding sale could not be saved"])
      return
    end
    @receipt.update_columns(portfolio_investment_id: sale.id)
  end

  def follow_up
    # E26: later interest is worked out on the smaller loan
    LoanDuesRebuilder.call(@loan, @loan.active_version, from: @on) if @plan.early.positive?
    LoanPositionRefresher.call(@loan)
    self.class.set_status(@loan)
  end

  def money(cents) = FundLedgerFormat.money(cents, @loan.currency)

  # Undoes one receipt: a second row records who and why, the income row and the sale go, and the payments reopen from
  # their own dates. Worked example H23
  class Reversal
    def initialize(receipt, user, reason)
      @receipt = receipt
      @loan = receipt.loan
      @user = user
      @reason = reason.to_s.strip
      @errors = []
    end

    def call
      @loan.with_lock do
        # Read again under the lock: a second click finds it reversed
        @receipt = @loan.loan_receipts.find(@receipt.id)
        check
        raise ActiveRecord::Rollback if @errors.any?

        undo
      end
      LoanReceiptPoster.check_holding(@loan) if @errors.empty?
      Result.new(receipt: @receipt, errors: @errors)
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotDestroyed => e
      Result.new(errors: e.record.errors.full_messages.presence || [e.message])
    end

    private

    def check
      return @errors << "This receipt has already been reversed" unless @receipt.live?

      @errors << "Say why this receipt is being reversed" if @reason.length < MIN_REASON
      @errors << "#{I18n.l(@receipt.received_on)} falls in a closed period" if LoanReceiptPoster.period_closed?(@loan, @receipt.received_on)
      live = @loan.loan_receipts.live.reload.to_a
      @errors << "Money this receipt put on account has been used since. Reverse the receipt that used it first" if @receipt.on_account_cents.positive? && live.sum(0.to_d, &:on_account_cents) < @receipt.on_account_cents
      # Later payments were worked out, and paid, on the smaller loan
      later = live.select { |r| r.id > @receipt.id && r.received_on >= @receipt.received_on }.max_by(&:id)
      @errors << "A later receipt, of #{I18n.l(later.received_on)}, was worked out after this early repayment. Reverse that one first" if @receipt.early_principal_cents.positive? && later
      @errors << "The principal from this receipt is already in a distribution to investors. Remove it from the distribution first" if @receipt.portfolio_investment&.capital_distribution_id
    end

    def undo
      income = @receipt.portfolio_cashflow
      sale = @receipt.portfolio_investment
      @receipt.update!(reversed_at: Time.current, portfolio_cashflow_id: nil)
      @loan.loan_receipts.create!(entity_id: @loan.entity_id, user: @user, kind: "reversal", reversal_of: @receipt, received_on: Time.zone.today, reference: @receipt.reference,
                                  cash_cents: @receipt.cash_cents, tax_cents: @receipt.tax_cents, reversal_reason: @reason.first(500), client_token: SecureRandom.uuid)
      # Through their own models, so the holding's income and units follow
      [income, sale].compact.each(&:destroy!)
      reopen_dues
      LoanPositionRefresher.call(@loan)
      LoanReceiptPoster.set_status(@loan)
    end

    def reopen_dues
      dues = @receipt.loan_receipt_matches.includes(:loan_due).map(&:loan_due)
      dues.each(&:settle!)
      version = @loan.active_version
      from = @receipt.received_on if @receipt.early_principal_cents.positive?
      # Terms approved while the payment was settled left it alone; now that it is unpaid they apply to it
      changed = version.effective_from
      stale = changed && dues.any? { |d| d.state == "open" && d.kind == "scheduled" && d.loan_terms_version_id != version.id && d.original_on > changed }
      from = [from, changed].compact.min if stale
      LoanDuesRebuilder.call(@loan, version, from:) if from
    end
  end
end
