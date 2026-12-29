# ⑦ ⑧ The part of a loan's price that is already income, so that it is never booked a second time as a gain: a discount
# spread over the loan's life, and PIK added to the principal (H68, E58, E60). In the loan's currency; saves nothing.
#
#   discount   face value less what the fund paid, spread evenly from each draw to maturity. Principal repaid early gives
#              its unspread part at once. When the terms move the maturity, only what is left is spread to the new one, so
#              closed periods keep their figures. While the loan is in default nothing is spread; what was missed comes with the repayment
#   PIK        what counted as income when it joined the principal, by its due date or by a restructure
#   given back the share of both that belongs to principal repaid or written off. The holding's sale books it as a
#              realised gain, so the journals move it out of there. Forgiven principal is given back as a write-off is. Swapped
#              principal isn't sold: its cost moves to the shares, and nothing is realised until they are sold
#
# Only what is earned from the fund's first closed day counts: earlier amounts were never booked as income. A loan bought
# above its face value works the same way with the signs turned round.
# Worked examples H68, E58, E60 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanUplift
  # income — discount earned between two dates; given_back — by principal; by_receipt — the same, for each receipt
  Moves = Struct.new(:income, :given_back, :by_receipt, keyword_init: true)
  # The parts of a payment LoanAccrual reads
  Spread = Struct.new(:period_from, :original_on, :due_on, :interest_cents, :pik_cents)
  # One draw's discount. left — the share of it whose principal is still owed; amount, from, to — what is being spread now,
  # and spread — how much of that is done
  Pool = Struct.new(:draw, :discount, :left, :amount, :from, :to, :spread)
  Event = Struct.new(:on, :order, :kind, :amount, :record)

  # @param records [LoanRecords]
  # @param since [Date] the fund's first closed day
  def initialize(loan, records, since:)
    @loan = loan
    @records = records
    @since = since
  end

  # For most loans there is nothing to follow, and nothing is worked out
  def any? = pools.any? { |pool| !pool.discount.zero? } || dues.any? { |due| due.pik_cents.positive? } || additions.any?

  # From the start of `from` to the end of `to`
  def moves(from, to)
    @moves = Moves.new(income: 0.to_d, given_back: 0.to_d, by_receipt: {})
    return @moves unless any?

    @from = from
    @counted = @old = @pik = @owed = 0.to_d
    # Started afresh, so one object can be asked about several periods
    @pools = nil
    events(to).each { |event| step(event) }
    @moves.income = @moves.income.round
    @moves.given_back = @moves.given_back.round
    @moves.by_receipt.transform_values!(&:round)
    @moves
  end

  private

  def dues = @records.dues(@loan)

  def pools
    @pools ||= @loan.loan_draws.map do |draw|
      discount = draw.amount_cents - @records.draw_costs.fetch(draw.id)
      Pool.new(draw, discount, 1.to_d, discount, draw.drawn_on, maturity_on(draw.drawn_on), 0.to_d)
    end
  end

  # In the order they count on one day: the end of the day before, then money lent, PIK, money received, principal given up.
  # A `mark` only spreads the discount up to a date, so that the days on each side can be counted differently
  def events(to)
    marks = [@since, @from].uniq.map { |date| Event.new(date - 1, 9, :mark, nil, nil) }
    marks += @loan.non_accrual_periods.flatten.compact.map { |date| Event.new(date, 0, :stop, nil, nil) }
    marks += changes.map { |version| Event.new(version.effective_from, 0, :terms, nil, nil) }
    list = marks + draws + pik + added + receipts + write_offs + [Event.new(to, 9, :mark, nil, nil)]
    list.select { |event| event.on <= to }.sort_by { |event| [event.on, event.order] }
  end

  def draws = @loan.loan_draws.map { |draw| Event.new(draw.drawn_on, 1, :draw, draw.amount_cents, draw) }

  def pik
    dues.select { |due| due.pik_cents.positive? }.map { |due| Event.new([due.due_on, first_lent].max, 2, :pik, due.pik_cents, due) }
  end

  # Unpaid interest a restructure added to the loan (H-D)
  def additions = @additions ||= @records.receipts(@loan).select { |receipt| receipt.added_principal_cents.positive? }

  def added = additions.map { |receipt| Event.new(receipt.received_on, 2, :pik, receipt.added_principal_cents, receipt) }

  # A restructure's row takes principal off like the rest, but nobody paid it
  def receipts
    @records.receipts(@loan).map do |receipt|
      next Event.new(receipt.received_on, 4, receipt.kind.to_sym, principal_of(receipt), nil) if receipt.non_cash?

      Event.new(receipt.received_on, 3, :receipt, principal_of(receipt), receipt)
    end
  end

  def principal_of(receipt) = receipt.loan_receipt_matches.sum(0.to_d, &:principal_cents) + receipt.early_principal_cents

  def write_offs
    decided = @loan.loan_credit_decisions.select { |decision| decision.kind == "write_off" && decision.approved? }
    decided.map { |decision| Event.new(decision.effective_on, 4, :write_off, decision.amount_cents.to_d, nil) }
  end

  def first_lent = @first_lent ||= @loan.loan_draws.map(&:drawn_on).min

  def step(event)
    spread_to(event)
    case event.kind
    when :draw then @owed += event.amount
    when :pik then add_pik(event)
    when :terms then spread_again(event.on)
    when :receipt, :write_off, :forgiven, :swapped then give_back(event)
    end
  end

  # The discount earned since the last event, on the principal still there
  def spread_to(event)
    # The end of a day for a mark, its start for anything that happened on it
    earned = pools.sum(0.to_d) do |pool|
      reached = spread_by(pool, event.on, whole_day: event.order == 9)
      (reached - pool.spread).tap { pool.spread = reached } * pool.left
    end
    # Nothing counts for the days of a default. The day interest starts again belongs to the default until its start
    stopped = event.kind == :stop ? stopped?(event.on - 1) : stopped?(event.on)
    count(earned, event) unless stopped
  end

  def spread_by(pool, date, whole_day:)
    return 0.to_d if pool.amount.zero? || date < pool.from
    return pool.amount if pool.to.nil? || date >= pool.to

    whole_day &&= date == date.end_of_month
    LoanAccrual.earned(@loan, date, dues: [Spread.new(pool.from, pool.to, pool.to, pool.amount, 0.to_d)], whole_day:)
  end

  # New terms: what isn't spread yet goes to the new maturity
  def spread_again(date)
    pools.each do |pool|
      next if date <= pool.draw.drawn_on

      pool.amount -= pool.spread
      pool.from = date
      pool.to = maturity_on(date)
      pool.spread = 0.to_d
    end
  end

  # Approved changes of the terms, oldest first
  def changes = @changes ||= @loan.versions.select { |version| version.approved && version.version_no > 1 && version.effective_from }

  # The agreed end by the terms in force that day; for a payment list without one, its last payment
  def maturity_on(date)
    version = changes.rfind { |change| change.effective_from <= date } || @loan.versions.find { |first| first.version_no == 1 }
    version&.maturity_on || dues.select { |due| due.kind == "scheduled" }.map(&:original_on).max
  end

  # Earlier than the first closed day it was a gain, and stays one
  def count(cents, event)
    return @old += cents if event.on < @since

    @counted += cents
    @moves.income += cents if event.on >= @from
  end

  def add_pik(event)
    @owed += event.amount
    @pik += counted_pik(event) if event.on >= @since
  end

  # PIK that joined while the loan was in default was never income
  def counted_pik(event)
    return event.amount if @loan.non_accrual_periods.empty?

    @non_accrual ||= LoanNonAccrual.new(@loan, dues:, receipts: @records.receipts(@loan), periods: @loan.non_accrual_periods)
    # One payment's share when two fall on the same day
    same_day = (pik + added).select { |other| other.on == event.on }.sum(0.to_d, &:amount)
    @non_accrual.moves(event.on - 1, event.on)[:added] * event.amount / same_day
  end

  # The share of the principal that is repaid or given up takes the same share of everything here with it
  def give_back(event)
    return unless event.amount.positive? && @owed.positive?

    share = [event.amount / @owed, 1.to_d].min
    back = ((@counted + @pik) * share) + released_discount(event, share)
    keep = 1 - share
    @counted *= keep
    @pik *= keep
    @old *= keep
    pools.each { |pool| pool.left *= keep }
    @owed -= [event.amount, @owed].min
    # A swap realises nothing
    return if event.on < @from || event.kind == :swapped

    @moves.given_back += back
    @moves.by_receipt[event.record.id] = back if event.record
  end

  # Repaid at face value, so the part of the discount not spread yet is earned now. Not for a loan in default: what comes in
  # above cost is then a gain on the holding
  def released_discount(event, share)
    return 0.to_d if event.on < @since || event.kind != :receipt || event.record.kind == "settlement" || stopped?(event.on)

    left = pools.sum(0.to_d) { |pool| pool.discount * pool.left }
    released = (left - @counted - @old) * share
    @moves.income += released if event.on >= @from
    released
  end

  def stopped?(date) = @loan.non_accrual_on?(date)
end
