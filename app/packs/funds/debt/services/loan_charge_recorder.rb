# ③ Money owed that the terms don't schedule: penal interest, a revenue share or another fee. A charge is one more
# payment due, in the loan's currency, so matching, overdue and the position treat it like any other; new terms leave it
# alone. The loan's History keeps who added it, why, and why it was cancelled.
# Worked examples H26–H28, E20, E21, X23, X24 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
class LoanChargeRecorder
  TYPES = { "penal_interest" => "Penal interest", "revenue_share" => "Revenue share", "other_fee" => "Other fee" }.freeze

  Result = Struct.new(:due, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end
  # base_cents was late from `from` to `to`
  Part = Struct.new(:base_cents, :from, :to, keyword_init: true) do
    def days = (to - from).to_i
  end
  Suggestion = Struct.new(:amount_cents, :rate_pct, :year_days, :parts, :from, :to, keyword_init: true)

  class << self
    # Penal interest not yet charged, with its working, or nil when there is none (H26, E20). Only on scheduled payments:
    # a charge that is late earns no penal interest of its own
    def suggest(loan, on:)
      version = loan.active_version
      rate = LoanTerms.number(version&.terms&.dig("penal_rate_pct"))
      return if rate.nil? || !rate.positive? || loan.loan_draws.none?

      # E20: the days already charged for, unless that charge was cancelled
      since = charged_to(loan)
      dues = loan.loan_dues.live.where(kind: "scheduled", due_on: ...on).preload(live_matches: :loan_receipt).reload
      # Nothing is late before the money was lent
      first = loan.loan_draws.map(&:drawn_on).min
      parts = dues.flat_map { |due| late_parts(due, [due.due_on, since, first].compact.max, on) }
      return if parts.empty?

      year = version.terms.dig("interest", "method").in?(%w[act360 30_360]) ? 360 : 365
      amount = (parts.sum(0.to_d) { |p| p.base_cents * p.days } * rate / 100 / year).round
      Suggestion.new(amount_cents: amount, rate_pct: rate, year_days: year, parts:, from: parts.map(&:from).min, to: on) if amount.positive?
    end

    # attrs: charge_type, amount_cents, due_on, charge_reason, client_token
    def call(loan, attrs, user:) = new(loan, user).add(attrs.to_h.symbolize_keys)

    def cancel(due, user:, reason:) = new(due.loan, user).cancel(due, reason)

    def charged_to(loan) = loan.loan_dues.live.where(kind: "charge", charge_type: "penal_interest").maximum(:charged_to)

    private

    # The late amount falls each time part of it is paid, so each stretch is counted on what was still unpaid
    def late_parts(due, from, to)
      return [] unless from < to

      paid = due.live_matches.group_by { |m| m.loan_receipt.received_on }.transform_values { |ms| ms.sum(0.to_d, &:total_cents) }
      dates = [from, *paid.keys.select { |d| d > from && d < to }.sort, to]
      dates.each_cons(2).filter_map do |a, b|
        base = due.total_cents - paid.sum(0.to_d) { |on, cents| on <= a ? cents : 0 }
        Part.new(base_cents: base, from: a, to: b) if base.positive?
      end
    end
  end

  def initialize(loan, user)
    @loan = loan
    @user = user
    @errors = []
  end

  def add(attrs)
    due = nil
    @loan.with_lock do
      # A double click finds the first one's charge
      due = @loan.loan_dues.find_by(client_token: attrs[:client_token])
      next if due

      @loan.reload
      check(attrs)
      raise ActiveRecord::Rollback if @errors.any?

      due = @loan.loan_dues.create!(
        entity_id: @loan.entity_id, fund_id: @loan.fund_id, user: @user, kind: "charge", charge_type: attrs[:charge_type], charge_reason: attrs[:charge_reason].to_s.strip,
        client_token: attrs[:client_token], due_on: attrs[:due_on], period_from: attrs[:due_on], original_on: attrs[:due_on],
        fee_cents: attrs[:amount_cents], original_total_cents: attrs[:amount_cents], **penal_days(attrs)
      )
      log("Charge added", nil, "#{describe(due)}. #{due.charge_reason}")
      refresh
    end
    Result.new(due:, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  end

  def cancel(due, reason)
    reason = reason.to_s.strip
    @loan.with_lock do
      # Read again under the lock: a receipt may have settled it meanwhile
      due = @loan.loan_dues.where(kind: "charge").find(due.id)
      check_cancel(due, reason)
      raise ActiveRecord::Rollback if @errors.any?

      due.update!(state: "cancelled", cancel_reason: reason)
      log("Charge cancelled", describe(due), reason)
      refresh
    end
    Result.new(due:, errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  end

  private

  def check(attrs)
    return @errors << "This loan is closed" if @loan.status == "closed"

    first = @loan.loan_draws.map(&:drawn_on).min
    return @errors << "Nothing has been lent on this loan yet, so nothing can be charged" if first.nil?

    on = attrs[:due_on]
    @errors << "Choose what the charge is for" unless TYPES.key?(attrs[:charge_type])
    @errors << "Enter an amount more than zero" unless attrs[:amount_cents].to_d.positive?
    if on.nil? then @errors << "Enter the date it is due"
    elsif on < first then @errors << "The loan was first lent on #{I18n.l(first)}, so nothing can be due before that"
    elsif LoanReceiptPoster.period_closed?(@loan, on) then @errors << "#{I18n.l(on)} falls in a closed period"
    end
    check_reason(attrs[:charge_reason].to_s.strip, "Say why this is owed")
    # Someone else charged the same days while this popup was open
    done = self.class.charged_to(@loan) if attrs[:charge_type] == "penal_interest"
    @errors << "Penal interest is already charged up to #{I18n.l(done)}" if done && done >= Time.zone.today
  end

  def check_cancel(due, reason)
    return @errors << "This charge has already been cancelled" if due.state == "cancelled"
    # X24
    return @errors << "Money has been received against this. Reverse the receipt first" if due.settled_cents.positive?

    @errors << "#{I18n.l(due.due_on)} falls in a closed period" if LoanReceiptPoster.period_closed?(@loan, due.due_on)
    check_reason(reason, "Say why this is no longer owed")
  end

  def check_reason(reason, message)
    # X23
    @errors << message if reason.empty?
    @errors << "Keep the reason under 500 characters" if reason.length > 500
  end

  # The days this penal interest covers, so the next suggestion starts after them
  def penal_days(attrs)
    return {} unless attrs[:charge_type] == "penal_interest"

    today = Time.zone.today
    suggestion = self.class.suggest(@loan, on: today)
    suggestion ? { charged_from: suggestion.from, charged_to: today } : {}
  end

  def describe(due) = "#{TYPES[due.charge_type]} of #{FundLedgerFormat.money(due.total_cents, @loan.currency)}, due #{I18n.l(due.due_on)}"

  # On the loan itself, in words. Dues are rebuilt in bulk, so auditing the model would only half work
  def log(what, before, after) = @loan.audits.create!(action: "update", audited_changes: { what => [before, after] }, comment: what)

  def refresh
    LoanPositionRefresher.call(@loan)
    LoanReceiptPoster.set_status(@loan)
  end
end
