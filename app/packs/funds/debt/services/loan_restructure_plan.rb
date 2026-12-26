# ⑤ What a restructure does to a loan, its payments and its holding, worked out and not saved. The popup, the checks and the
# approval all read it, so the figures shown are the figures saved. Units and cost come from LoanWriteOffPreview: units leave a
# holding the same way, whether principal is written off, forgiven or swapped.
#
#   forgive — principal and ticked interest are given up. Units leave for ₹0, so their cost becomes a final loss
#   add     — ticked interest becomes principal. Units and cost stay, because no new money left the fund
#   swap    — principal becomes shares, and the units' cost moves to them. Interest stays owed
#
# Late principal goes first; the rest lowers the loan ahead of schedule, as an early repayment does.
# Worked examples H-C, H-D, H-E, E-B, E-C, E-D, E-E, E-G–E-J, E-M, E-N — openspec/changes/debt-fund-management/phase4-restructure.md
class LoanRestructurePlan
  # One payment that is already due, with the interest and charges still unpaid in it
  Payment = Struct.new(:due, :income, :days_late, keyword_init: true)
  # What the row that records the change settles of one payment
  Match = Struct.new(:due, :fee, :interest, :principal, keyword_init: true)

  attr_reader :loan, :choice, :on, :principal, :details

  def self.of(decision, loan: decision.loan) = new(loan, choice: decision.choice, on: decision.effective_on, principal_cents: decision.amount_cents, details: decision.details)

  # details — as LoanRestructureInputs reads them: due_ids, value_cents, share_name, share_count, share_price_cents, share_currency
  def initialize(loan, choice:, on:, principal_cents:, details: nil)
    @loan = loan
    @choice = choice
    @on = on || Time.zone.today
    @details = details.to_h
    # Adding interest takes no principal away; its amount is the interest itself
    @principal = choice == "add" ? 0.to_d : principal_cents.to_d
  end

  # ---------- The loan, in its own currency ----------

  delegate :owed, :value_before, to: :sums

  # Can the sums be done at all? A negative or too large amount is refused in words instead
  def possible? = !principal.negative? && principal <= owed

  # Payments already due with interest or charges unpaid. Late principal isn't listed: it is part of the loan already
  def payable
    @payable ||= due_by_then.filter_map do |due|
      income = due.left_by_part.values_at(:fee, :interest).sum
      Payment.new(due:, income:, days_late: due.days_late(on)) if income.positive?
    end
  end

  def ticked = @ticked ||= choice == "swap" ? [] : payable.select { |payment| Array(details["due_ids"]).map(&:to_i).include?(payment.due.id) }

  # Interest and charges forgiven, or added to the loan
  def income = ticked.sum(0.to_d, &:income)

  def added = choice == "add" ? income : 0.to_d

  # Principal in payments already due
  def late_principal = @late_principal ||= due_by_then.sum(0.to_d) { |due| due.left_by_part[:principal] }

  # E-C: only what is still unpaid. Oldest payment first
  def matches
    @matches ||= begin
      left = principal
      chosen = ticked.to_set { |payment| payment.due.id }
      due_by_then.filter_map do |due|
        parts = due.left_by_part
        taken = [parts[:principal], left].min
        left -= taken
        fee, interest = chosen.include?(due.id) ? parts.values_at(:fee, :interest) : [0.to_d, 0.to_d]
        Match.new(due:, fee:, interest:, principal: taken) if (fee + interest + taken).positive?
      end
    end
  end

  # Principal taken off before it was due
  def early = principal - matches.sum(0.to_d, &:principal)

  def left = owed - principal + added

  # ---------- The holding ----------

  def units_before = sums.units
  def units_out = sums.units_sold
  def units_after = sums.units_left

  # In the fund's currency: the final loss when forgiven, the cost of the shares when swapped (E-D, E-N)
  def cost_out = sums.cost_lost

  def cost_before = @cost_before ||= LoanHoldingSale.lots(loan).sum(:cost_of_remaining_cents).to_d

  # As typed; nil until it is
  def value_after = left.positive? ? details["value_cents"]&.to_d : 0.to_d

  # Orion's last ₹1.60 cr at the same rate would be ₹0.64 cr, and Kaveri's ₹5.00 cr at today's value would be ₹5.70 cr: so both
  # are offered, and a person chooses
  def same_rate = owed.positive? ? (value_before * left / owed).round : 0.to_d

  def keep_offered? = value_before <= left

  # ---------- Shares ----------

  def share_count = details["share_count"].to_d
  def share_price = details["share_price_cents"].to_d
  def share_currency = details["share_currency"].presence || loan.currency
  def share_value = (share_count * share_price).round

  # ---------- Payments still to come ----------

  # LoanScheduleBuilder lines after the date: [as they are, as they would be]
  def lines_before = @lines_before ||= coming(loan)
  # A payment list can't be worked out again, and settling a late payment doesn't change the later ones
  def lines_after = @lines_after ||= loan.active_version.uploaded? ? lines_before : coming(changed_loan)

  # What is late today, before and after. A request approved late may leave a payment that has fallen due since (E-B)
  def overdue_before = @overdue_before ||= late(unpaid).sum(0.to_d, &:unpaid_cents)

  def overdue_after
    settled = matches.to_h { |m| [m.due.id, m.fee + m.interest + m.principal] }
    now_due = late(unpaid)
    gone, stays = now_due.partition { |due| due.kind == "scheduled" && due.settled_cents.zero? && due.original_on > on }
    # Those rebuilt are counted from their new amounts
    rebuilt = gone.any? ? lines_after.select { |line| line.due_on < Time.zone.today }.sum(0.to_d, &:total) : 0.to_d
    stays.sum(0.to_d) { |due| due.unpaid_cents - settled.fetch(due.id, 0) } + rebuilt
  end

  # ---------- As kept with the request ----------

  # [before, after] of everything the popup shows, as text, so the page reads the same from memory and from the database
  def figures
    @figures ||= {
      "principal" => principal, "income" => income, "added" => added, "owed" => [owed, left], "overdue" => [overdue_before, overdue_after],
      "next" => coming_pair(0), "later" => coming_pair(1), "units" => [units_before, units_after], "cost" => [cost_before, choice == "add" ? cost_before : cost_before - cost_out],
      "value" => [value_before, value_after], "loss" => (choice == "forgive" ? cost_out : 0), "paper" => [paper(cost_before, value_before), paper_after],
      "shares" => (choice == "swap" ? { "count" => share_count, "cost" => cost_out, "value" => share_value, "currency" => share_currency } : nil)
    }.then { |all| as_text(all) }
  end

  # Interest on the whole amount lent doesn't fall when part of it is forgiven (E-M)
  def on_full_amount? = loan.active_version.terms.dig("interest", "charged_on") == "face"

  private

  def sums = @sums ||= LoanWriteOffPreview.new(loan, on:, amount_cents: principal)

  # Each payment's receipts in one query
  def unpaid = @unpaid ||= loan.loan_dues.live.unpaid.where.not(state: "waiting_for_rate").reload.preload(live_matches: :loan_receipt).select { |due| due.unpaid_cents.positive? }

  # A weekend can move a payment past the date although its period has ended: it is fixed by then, so it counts as due
  def due_by_then = @due_by_then ||= unpaid.select { |due| [due.original_on, due.due_on].min <= on }

  def late(dues) = dues.select { |due| due.due_on < Time.zone.today }

  # Leaves out one the borrower has already started to pay: it no longer changes
  def coming(from_loan)
    started = @started ||= loan.loan_dues.live.where(kind: "scheduled", settled_cents: 0.01.., original_on: (on + 1)..).pluck(:original_on)
    LoanDuesRebuilder.new(from_loan, loan.active_version, on).preview.select { |line| line.period_to > on && started.exclude?(line.period_to) }
  end

  # The loan as it would be, for the schedule only
  def changed_loan
    change = [on, early - added]
    loan.clone.tap { |copy| copy.define_singleton_method(:early_repayments) { super() + [change] } }
  end

  # The nth payment to come. each: every one after it but the last is the same, so one line can stand for them all
  def coming_pair(index)
    before = lines_before[index]
    after = lines_after[index]
    return if before.nil? && after.nil?

    middle = lines_after[index..-2].to_a
    { "on" => (before || after).due_on.iso8601, "before" => before&.total.to_d, "after" => after&.total.to_d, "waiting" => [before, after].compact.any?(&:waiting),
      "each" => middle.size > 1 && middle.map(&:total).uniq.one? }
  end

  # Cost less value, in the fund's currency; nil when the value or the rate isn't known
  def paper(cost, value, currency = loan.currency)
    rate = rate_from(currency)
    cost - (value * rate) if value && rate
  end

  def paper_after
    rest = paper(choice == "add" ? cost_before : cost_before - cost_out, value_after)
    return rest unless choice == "swap" && rest

    shares = paper(cost_out, share_value, share_currency)
    # Both together: the loan that is left, and the shares
    rest + shares if shares
  end

  def rate_from(currency)
    (@rates ||= {})[currency] ||= if currency == loan.fund.currency then 1.to_d
                                  else
                                    FxRateResolver.resolve(entity_id: loan.entity_id, from: currency, to: loan.fund.currency, as_of: on, policy: SourcePolicy.for(loan.fund), store: false).rate.to_d
                                  end
  rescue FxRateResolver::MissingRate
    nil
  end

  def as_text(value)
    case value
    when Hash then value.transform_values { |inner| as_text(inner) }
    when Array then value.map { |inner| as_text(inner) }
    when Numeric then value.to_d.to_s("F")
    else value
    end
  end
end
