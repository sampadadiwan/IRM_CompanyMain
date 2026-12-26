# ④ Which interest and fees count as income when a loan has been in default. The borrower owes the same throughout; only
# what the fund counts changes:
#
#   default from a date — what was counted and never received is taken back (H55); after it, money counts when it arrives
#   back to performing  — interest counts as it is earned again, from that day (E49). What was earned meanwhile stays
#                         out until it is received
#
# One rule per payment and part (interest, fees, PIK), as an amount counted so far:
#   before any default  what was earned
#   in non-accrual      what was received
#   after a return      earned − held + the held part received since, where held = earned but not received on the return
# Every figure is worked out from dates, so earlier months never change when a loan defaults or returns.
#
# PIK is never received by itself: while the loan is in default it still joins the principal, and isn't income.
# A payment given up by a write-off is treated as stopped from the write-off (H57).
#
# A restructure settles interest without money (E-G, E-H — openspec/changes/debt-fund-management/phase4-restructure.md). Only the
# part that had counted leaves the balance: forgiving interest nobody counted changes nothing, and is never income.
#
# Pure: reads what it is given, saves nothing. Used only for loans with such decisions.
# Worked examples H55, E49, H60 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanNonAccrual
  PARTS = %i[interest fees pik].freeze
  # The parts paid in cash
  CASH = %i[interest fees].freeze

  # At the end of a day: receivable = unpaid + accrued − ahead, counting only what counts as income
  Balance = Struct.new(:receivable, :unpaid, :accrued, :ahead, keyword_init: true)
  # What going into default takes back: due and unpaid, plus earned and not due, less paid before it was due
  Reversal = Struct.new(:unpaid, :accrued, :ahead, keyword_init: true) do
    def total = unpaid + accrued - ahead
  end
  # The parts of a due LoanAccrual reads
  Accruing = Struct.new(:period_from, :original_on, :due_on, :interest_cents, :pik_cents, :earned_from)

  # With the loan's own records
  def self.of(loan, periods: loan.non_accrual_periods)
    new(loan, dues: loan.loan_dues.live.to_a, receipts: loan.loan_receipts.live.eager_load(:loan_receipt_matches).to_a, periods:)
  end

  # H55: what is taken back when the loan stops counting on `date`, from receipts dated by then
  def self.reversal(loan, date) = of(loan, periods: loan.non_accrual_periods.select { |from, _| from < date }).reversal(date)

  # E49: earned by `date` and not received, which stays out of income after a return that day
  def self.held(loan, date) = of(loan).held(date)

  # periods — [[from, to or nil], …], `to` being the first day interest counts again
  def initialize(loan, dues:, receipts:, periods:, given_up_on: nil)
    @loan = loan
    @dues = dues
    @periods = periods.sort_by(&:first)
    @given_up_on = given_up_on
    @first_lent = loan.loan_draws.map(&:drawn_on).min
    money, rest = receipts.partition { |r| !r.non_cash? }
    @matches = money.flat_map { |r| r.loan_receipt_matches.map { |m| [r.received_on, m] } }.group_by { |_, m| m.loan_due_id }
    settle_without_money(rest)
  end

  # From the day after `before` to the end of `to`: { interest:, fees:, pik:, added:, forgiven:, reversed: }
  def moves(before, to)
    back = PARTS.index_with { |part| taken_back(part, before, to) }
    flows = PARTS.index_with { |part| counted(part, to) - counted(part, before) + back[part] }
    # PIK leaves for the principal on its due date; only what had counted was interest to receive
    joined = @dues.select { |d| owed_on(d) > before && owed_on(d) <= to }.sum(0.to_d) { |d| counted_of(d, :pik, to) }
    given = @gone.values.flatten(1).select { |on, _, _| on > before && on <= to }.group_by(&:last).transform_values { |list| list.sum(0.to_d) { |_, cents, _| cents } }
    flows.merge(added: joined + given.fetch("added", 0.to_d), forgiven: given.fetch("forgiven", 0.to_d), reversed: back.values.sum)
  end

  def at(date)
    owed, later = @dues.partition { |d| owed_on(d) <= date }
    # Paid since the due date counts as received, whichever the period
    unpaid = owed.sum(0.to_d) { |d| CASH.sum { |part| counted_of(d, part, date) - paid(d, part, date) } }
    receivable = unpaid + later.sum(0.to_d) { |d| PARTS.sum { |part| counted_of(d, part, date) - paid(d, part, date) } }
    accruing = later.select { |d| d.kind == "scheduled" && !(given_up?(d) && date >= @given_up_on) }
    accrued = LoanAccrual.as_of(@loan, date, dues: accruing, whole_day: month_end?(date))
    Balance.new(receivable:, unpaid:, accrued:, ahead: unpaid + accrued - receivable)
  end

  def reversal(date)
    owed, later = @dues.partition { |d| owed_on(d) <= date }
    # The day itself doesn't count: interest stops from it
    Reversal.new(unpaid: owed.sum(0.to_d) { |d| PARTS.sum { |part| back_of(d, part, date) } },
                 accrued: later.sum(0.to_d) { |d| PARTS.sum { |part| counted_of(d, part, date, before: true) } },
                 ahead: later.sum(0.to_d) { |d| PARTS.sum { |part| paid(d, part, date) } })
  end

  # Less what a restructure settled: nobody will pay that as interest any more
  def held(date) = @dues.sum(0.to_d) { |d| PARTS.sum { |part| part == :pik && owed_on(d) <= date ? 0 : held_of(d, part, date) } } - @uncounted.sum(0.to_d) { |on, cents| on <= date ? cents : 0 }

  private

  # [due id, part] => [[date, cents that had counted, kind], …], and what had not counted as [[date, cents], …]. In date
  # order, as each one lowers what is left to count
  def settle_without_money(receipts)
    @gone = Hash.new { |all, key| all[key] = [] }
    @uncounted = []
    dues = @dues.index_by(&:id)
    receipts.sort_by { |r| [r.received_on, r.id] }.each do |receipt|
      receipt.loan_receipt_matches.each do |match|
        due = dues[match.loan_due_id] or next
        { interest: match.interest_cents, fees: match.fee_cents }.each do |part, cents|
          next unless cents.positive?

          counted = (counted_of(due, part, receipt.received_on) - paid(due, part, receipt.received_on)).clamp(0, cents)
          @gone[[due.id, part]] << [receipt.received_on, counted, receipt.kind]
          @uncounted << [receipt.received_on, cents - counted]
        end
      end
    end
  end

  def counted(part, date) = @dues.sum(0.to_d) { |due| counted_of(due, part, date) }

  # Counted as income by the end of `date`. before: as if nothing stopped on that day, and without the day itself
  def counted_of(due, part, date, before: false)
    # PIK is settled on its due date, by joining the principal
    date = [date, owed_on(due)].min if part == :pik
    whole_day = !before && month_end?(date)
    from, to = stops_of(due).rfind { |start, _| before ? start < date : start <= date }
    earned = earned(due, part, date, whole_day:)
    return earned if from.nil?

    received = paid(due, part, date)
    return received if to.nil? || date < to

    held = held_of(due, part, to)
    counting = earned - held
    # The held part counts once the rest is paid; what counted while in default never goes down
    [counting + (received - counting).clamp(0, held), paid(due, part, to)].max
  end

  def held_of(due, part, date) = [earned(due, part, date, whole_day: false) - paid(due, part, date), 0].max

  def taken_back(part, before, to)
    @dues.sum(0.to_d) { |due| stops_of(due).select { |from, _| from > before && from <= to }.sum(0.to_d) { |from, _| back_of(due, part, from) } }
  end

  def back_of(due, part, from)
    # Already part of the principal
    return 0.to_d if part == :pik && owed_on(due) < from

    counted_of(due, part, from, before: true) - paid(due, part, from)
  end

  def stops_of(due) = given_up?(due) ? (@periods + [[@given_up_on, nil]]).sort_by(&:first) : @periods

  def given_up?(due) = due.state == "written_off" && !@given_up_on.nil?

  # What the borrower owes for it by `date`, whether or not it counts
  def earned(due, part, date, whole_day:)
    owed = owed_on(due) <= date
    case part
    when :fees then owed ? due.fee_cents : 0.to_d
    when :pik then owed ? due.pik_cents : accrued(due, date, whole_day, interest: false)
    # Rounded together with the PIK, as the loan page does
    else owed ? due.interest_cents : accrued(due, date, whole_day) - accrued(due, date, whole_day, interest: false)
    end
  end

  def accrued(due, date, whole_day, interest: true)
    return 0.to_d if due.kind != "scheduled" || due.period_from > date

    LoanAccrual.earned(@loan, date, dues: [Accruing.new(due.period_from, due.original_on, due.due_on, interest ? due.interest_cents : 0.to_d, due.pik_cents, interest ? due.earned_from : due.pik_earned_from)], whole_day:)
  end

  def paid(due, part, date)
    return 0.to_d if part == :pik

    @matches.fetch(due.id, []).select { |on, _| on <= date }.sum(0.to_d) { |_, m| part == :fees ? m.fee_cents : m.interest_cents } +
      @gone.fetch([due.id, part], []).sum(0.to_d) { |on, cents, _| on <= date ? cents : 0 }
  end

  # A payment dated before the money went out is owed from the day it did
  def owed_on(due) = [due.due_on, @first_lent].max

  def month_end?(date) = date == date.end_of_month
end
