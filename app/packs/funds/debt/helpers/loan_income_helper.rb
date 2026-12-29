# ⑥ What the Income tab says: amounts, month names and the sums written out.
# Worked examples H30, H31 — openspec/changes/debt-fund-management/business-rules.md#2-dues-receipts-and-overdue--phase-2
# H55, E49 — business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanIncomeHelper
  # Unit => cents in 0.01 of it, the smallest amount shown
  UNITS = { "Lakhs" => 100_000, "Crores" => 10_000_000, "Million" => 1_000_000 }.freeze

  def loan_month(date) = l(date, format: :month_year)

  def loan_month_options(statement, selected)
    options_for_select(statement.choices.reverse.map { |month| [loan_month(month), month.strftime("%Y-%m")] }, selected.strftime("%Y-%m"))
  end

  # Under an amount: what it is made of, or nothing when there is nothing to say
  def loan_income_note(cents, text)
    tag.div("#{loan_money(cents, @loan.currency)} #{text}", class: "text-muted") unless cents.zero?
  end

  # Above the table, for a loan that has been in default. to: the first day interest counted again
  def loan_stop_note(from, to)
    return "Interest hasn’t counted as income since #{l(from)}, because the loan is in default. Money received counts when it arrives, and the borrower still owes every payment." if to.nil?

    "The loan was in default from #{l(from)}, so interest didn’t count as income until #{l(to)}. Money received in between counted when it arrived."
  end

  # The lines of a balance that moved: [label, sign, cents, help]
  def loan_receivable_lines(statement)
    total = statement.total
    lines = [["Interest earned", "+", total.interest]]
    lines << ["PIK interest earned", "+", total.pik] unless total.pik.zero?
    lines << ["Fees and charges", "+", total.fees] unless total.fees.zero?
    lines << ["Recovery", "+", total.recovery, "Money that came after the loan was written off"] unless total.recovery.zero?
    lines << ["Received", "−", total.received, "Interest and fees the borrower paid in these months, with any tax withheld"]
    lines << [loan_added_label(total), "−", total.added, "It is now part of the principal, so it is no longer interest to receive"] unless total.added.zero?
    lines << ["Forgiven", "−", total.forgiven, "Counted earlier and never received. The borrower no longer owes it"] unless total.forgiven.zero?
    lines << ["Reversed", "−", total.reversed, "Counted earlier and not received when the loan went into default. The borrower still owes it"] unless total.reversed.zero?
    lines
  end

  def loan_principal_lines(statement)
    principal = statement.principal
    lines = [["Lent", "+", principal.lent]]
    lines << [loan_added_label(statement.total), "+", principal.added] unless principal.added.zero?
    lines << ["Repaid", "−", principal.repaid, "Principal received in these months, early repayments included"]
    lines << ["Forgiven", "−", principal.forgiven, "Agreed in a restructure. The fund took the loss"] unless principal.forgiven.zero?
    lines << ["Swapped for shares", "−", principal.swapped, "Agreed in a restructure. Its cost moved to the shares"] unless principal.swapped.zero?
    lines << ["Written off", "−", principal.written_off, "Principal the fund gave up"] unless principal.written_off.zero?
    lines
  end

  # PIK by the terms, or unpaid interest added by a restructure (H-D)
  def loan_added_label(total) = total.pik.zero? ? "Unpaid interest added to the loan" : "PIK added to the loan"

  # "₹24,00,000.00 unpaid + ₹12,13,483.15 accrued": what the closing balance is
  def loan_receivable_parts(row)
    parts = "#{loan_money(row.unpaid_income, @loan.currency)} due and unpaid + #{loan_money(row.accrued, @loan.currency)} accrued"
    row.ahead.zero? ? parts : "#{parts} − #{loan_money(row.ahead, @loan.currency)} paid before it was due"
  end
end
