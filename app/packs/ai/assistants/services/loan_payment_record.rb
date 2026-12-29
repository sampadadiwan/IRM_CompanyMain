# frozen_string_literal: true

# How each borrower has paid so far: on time, late and by how many days, part paid, or not at all. Read by the loan_payment_record lookup.
#
# Counted once and by what happened to it:
# - a payment replaced when terms or draws changed is left out; the one that took its place counts
# - a payment settled without money (added to the loan, forgiven or swapped in a restructure) was not paid late: it was never paid. It has
#   its own count, with the days it had been unpaid
# - a payment given up in a write-off has its own count too
# - days the terms allow (grace) are not late, though the days since the due date are still given
class LoanPaymentRecord < LoanLookup
  Payment = Struct.new(:due, :loan, :outcome, :days, keyword_init: true)
  # What each outcome is called in the answer, worst first
  OUTCOMES = { unpaid: "Not paid", part_paid: "Part paid", late: "Paid late", restructured: "Unpaid until a restructure dealt with it",
               written_off: "Given up in a write-off", in_grace: "Late, within the days the terms allow", waiting_for_rate: "Waiting for a benchmark rate" }.freeze
  COLUMNS = %i[id loan_id kind charge_type due_on settled_on state interest_cents principal_cents fee_cents settled_cents non_cash_cents loan_terms_version_id].freeze

  # @param some [ActiveRecord::Relation] the loans asked about, already the user's own
  def call(some)
    ids = some.unscope(:order).pluck(:id).to_set
    asked = loans.select { |loan| ids.include?(loan.id) }
    rows = asked.group_by(&:portfolio_company_id).filter_map { |_, theirs| borrower_row(theirs) }
                .sort_by { |row| [-row.values_at(:unpaid, :part_paid).sum, -(row[:paid_late] + row[:settled_by_restructure]), -row[:written_off], row[:borrower]] }
    { fund: fund.name, up_to: on, **shown(:borrowers, rows), never_late: rows.select { |row| row[:record] == "Never late" }.pluck(:borrower), payments_not_on_time: not_on_time(asked),
      not_counted: "Payments replaced when terms or draws changed. The ones that took their place are counted", message: ("No payment has fallen due yet" if rows.empty?) }.compact
  end

  private

  def borrower_row(theirs)
    list = theirs.flat_map { |loan| payments.fetch(loan.id, []) }
    return if list.empty?

    count = list.group_by(&:outcome).transform_values(&:size)
    count.default = 0
    days = ->(*outcomes) { list.select { |payment| payment.outcome.in?(outcomes) }.map(&:days).max }
    { borrower: theirs.first.borrower_name, record: record(list, count), fell_due: list.size, on_time: count[:on_time], paid_late: count[:late], longest_paid_late_days: days.call(:late),
      unpaid: count[:unpaid], part_paid: count[:part_paid], longest_unpaid_days: days.call(:unpaid, :part_paid), settled_by_restructure: count[:restructured], written_off: count[:written_off],
      within_grace: count[:in_grace].nonzero?, waiting_for_rate: count[:waiting_for_rate].nonzero?,
      **still_owed(list), credit_status: theirs.map { |loan| loan.status == "closed" ? "Closed" : loan.credit_label }.uniq.to_sentence, view_link: loan_link(theirs.first) }.compact
  end

  # The one thing to say about the borrower
  def record(list, count)
    return "#{count[:unpaid] + count[:part_paid]} of #{list.size} not fully paid" if (count[:unpaid] + count[:part_paid]).positive?
    return "Paid now, but #{count[:late]} of #{list.size} came late" if count[:late].positive?
    return "On time now. #{count[:restructured]} earlier went unpaid until a restructure dealt with them" if count[:restructured].positive?
    return "#{count[:written_off]} of #{list.size} never paid, given up in a write-off" if count[:written_off].positive?
    return "Never late" if count[:on_time] == list.size

    # Not a late payer, and not somebody who paid everything on time either
    ["No payment late", ("#{count[:in_grace]} of #{list.size} after the due date but within the days the terms allow" if count[:in_grace].positive?),
     ("#{count[:waiting_for_rate]} of #{list.size} waiting for a benchmark rate" if count[:waiting_for_rate].positive?)].compact.join(", ")
  end

  def still_owed(list)
    owed = totals(list.select { |payment| payment.outcome.in?(%i[unpaid part_paid]) }.map { |payment| [payment.loan.currency, payment.due.unpaid_cents] })
    return {} if owed.empty?

    owed.one? ? { still_owed: owed.first } : { still_owed_by_currency: owed }
  end

  # Each payment that wasn't simply on time, the oldest first
  def not_on_time(asked)
    list = asked.flat_map { |loan| payments.fetch(loan.id, []) }.reject { |payment| payment.outcome == :on_time }.sort_by { |payment| [payment.due.due_on, payment.due.id] }
    rows = most_rows(list).map do |payment|
      due = payment.due
      { **loan_name(payment.loan),
        due_on: due.due_on, what_for: loan_words.loan_due_for(due), happened: OUTCOMES.fetch(payment.outcome), days_late: payment.days,
        amount: loan_money(due.total_cents, payment.loan.currency), received: loan_money_if_any(due.received_cents, payment.loan.currency), settled_on: due.settled_on }.compact
    end
    { **cut_note(rows.size, list.size), payments: rows } if rows.any?
  end

  # { loan id => every payment that fell due }. One due today and still open isn't late, so it isn't judged yet
  def payments
    @payments ||= begin
      by_id = lent.index_by(&:id)
      LoanDue.live.where(loan_id: by_id.keys, due_on: ..on).order(:due_on, :id).select(COLUMNS).filter_map do |due|
        next if due.due_on == on && due.state != "paid"

        loan = by_id[due.loan_id]
        outcome, days = judge(due, loan)
        Payment.new(due:, loan:, outcome:, days:)
      end.group_by { |payment| payment.loan.id }
    end
  end

  # @return [Array(Symbol, Integer)] what happened, and the days past the due date
  def judge(due, loan)
    days = due.days_late(on)
    return [:waiting_for_rate, nil] if due.state == "waiting_for_rate"
    # Interest stops being asked for on the day of the write-off, which the payment doesn't keep
    return [:written_off, nil] if due.state == "written_off"
    return [:restructured, days] if due.state == "paid" && due.non_cash_cents.positive?
    # A payment of nothing, such as a period without interest
    return [:on_time, nil] if days.zero? || due.total_cents.zero?
    return [:in_grace, days] if days <= grace(due, loan)

    case due.state
    when "paid" then [:late, days]
    when "part" then [:part_paid, days]
    else [:unpaid, days]
    end
  end

  # From the terms the payment was worked out by, else those in force
  def grace(due, loan)
    version = loan.versions.find { |one| one.id == due.loan_terms_version_id } || loan.active_version
    version&.terms.to_h["grace_days"].to_i
  end
end
