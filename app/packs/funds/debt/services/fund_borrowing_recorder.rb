# ⑧ Records and reverses the fund's draws and repayments. Everything happens with the facility locked and its drawn amount
# read afresh, so two people drawing at once can't go past the limit together. All or nothing.
# Worked examples H72, H73, X43 — openspec/changes/debt-fund-management/business-rules.md#7-fund-borrowing-and-compliance--phase-6
class FundBorrowingRecorder
  MIN_REASON = 5

  Result = Struct.new(:record, :errors, keyword_init: true) do
    def ok? = errors.empty?
    def error = errors.to_sentence
  end

  # attrs: drawn_on, due_on, amount_cents, client_token
  def self.draw(facility, attrs, user:) = new(facility, user).draw(attrs)
  # attrs: paid_on, amount_cents, interest_cents, client_token
  def self.repay(borrowing, attrs, user:) = new(borrowing.fund_facility, user).repay(borrowing, attrs)
  def self.reverse_draw(borrowing, reason:, user:) = new(borrowing.fund_facility, user).reverse_draw(borrowing, reason)
  def self.reverse_repayment(repayment, reason:, user:) = new(repayment.fund_borrowing.fund_facility, user).reverse_repayment(repayment, reason)

  def initialize(facility, user)
    @facility = facility
    @user = user
    @errors = []
  end

  def draw(attrs)
    locked do
      # The second click finds the first one's draw
      @facility.fund_borrowings.find_by(client_token: attrs[:client_token]) || begin
        check_draw(attrs)
        @facility.fund_borrowings.create!(entity_id: @facility.entity_id, fund_id: @facility.fund_id, user: @user, **attrs) if @errors.empty?
      end
    end
  end

  def repay(borrowing, attrs)
    locked do
      borrowing = @facility.fund_borrowings.find(borrowing.id)
      borrowing.repayments.find_by(client_token: attrs[:client_token]) || begin
        check_repayment(borrowing, attrs)
        next unless @errors.empty?

        made = borrowing.repayments.create!(entity_id: borrowing.entity_id, user: @user, **attrs)
        add_up(borrowing)
        made
      end
    end
  end

  def reverse_draw(borrowing, reason)
    locked do
      borrowing = @facility.fund_borrowings.find(borrowing.id)
      check_reversal(borrowing, reason)
      @errors << "A repayment is recorded on this draw. Reverse the repayment first" if @errors.empty? && borrowing.repayments.live.exists?
      mark_reversed(borrowing, reason)
    end
  end

  def reverse_repayment(repayment, reason)
    locked do
      borrowing = @facility.fund_borrowings.find(repayment.fund_borrowing_id)
      repayment = borrowing.repayments.find(repayment.id)
      check_reversal(repayment, reason)
      # The money may have been drawn again since
      over = @facility.drawn_cents + repayment.amount_cents - @facility.limit_cents
      @errors << "Reversing this would take the facility #{money(over)} over its limit of #{money(@facility.limit_cents)}. Reverse the later draw first" if @errors.empty? && over.positive?
      mark_reversed(repayment, reason)
      add_up(borrowing) if @errors.empty?
      repayment
    end
  end

  private

  # Every write takes the same one lock, so two of them can't wait for each other
  def locked(&)
    record = @facility.with_lock(&)
    Result.new(record: (record if @errors.empty?), errors: @errors)
  rescue ActiveRecord::RecordInvalid => e
    Result.new(errors: e.record.errors.full_messages)
  end

  def check_draw(attrs)
    on, due_on, amount = attrs.values_at(:drawn_on, :due_on, :amount_cents)
    return @errors << "Enter the date the money was drawn" if on.nil?
    return @errors << "Enter an amount more than zero" unless amount.positive?

    @errors << "The date can't be in the future" if on > Time.zone.today
    @errors << "The last day to draw on this facility was #{I18n.l(@facility.ends_on)}" if @facility.ended?(on)
    @errors << "Repay by can't be before the day the money was drawn" if due_on && due_on < on
    # X43
    room = [@facility.limit_cents - @facility.drawn_cents, 0].max
    @errors << "Only #{money(room)} is available" if amount > room
  end

  def check_repayment(borrowing, attrs)
    on, amount, interest = attrs.values_at(:paid_on, :amount_cents, :interest_cents)
    return @errors << "This draw was reversed, so nothing is owed on it" unless borrowing.live?
    return @errors << "Enter the date the money was paid" if on.nil?
    return @errors << "Amounts can't be less than zero" if amount.negative? || interest.negative?
    return @errors << "Enter the amount repaid, the interest paid, or both" if amount.zero? && interest.zero?

    @errors << "The date can't be in the future" if on > Time.zone.today
    @errors << "The money was drawn on #{I18n.l(borrowing.drawn_on)}, so it can't be repaid before that" if on < borrowing.drawn_on
    @errors << "Only #{money(borrowing.owed_cents)} is still owed on this draw" if amount > borrowing.owed_cents
  end

  def check_reversal(record, reason)
    return @errors << "This has already been reversed" unless record.live?

    @errors << "Say why it is being reversed" if reason.to_s.strip.length < MIN_REASON
  end

  # The row stays, with who reversed it and why
  def mark_reversed(record, reason)
    return unless @errors.empty?

    record.update!(reversed_at: Time.current, reversed_by: @user, reversal_reason: reason.to_s.strip.first(500))
    record
  end

  # The draw's totals, from the repayments that count
  def add_up(borrowing)
    counted = borrowing.repayments.live.reload.to_a
    repaid = counted.sum(0.to_d, &:amount_cents)
    # Interest paid after the last principal doesn't make the borrowing longer
    ended = counted.select { |r| r.amount_cents.positive? }.map(&:paid_on).max if repaid >= borrowing.amount_cents
    borrowing.update!(repaid_cents: repaid, interest_cents: counted.sum(0.to_d, &:interest_cents), repaid_on: ended)
  end

  def money(cents) = FundLedgerFormat.money(cents, @facility.currency)
end
