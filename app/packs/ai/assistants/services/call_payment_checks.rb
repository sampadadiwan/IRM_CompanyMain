# frozen_string_literal: true

# What is odd about the money that came in on capital calls: late, late more than once, part paid, too much, one payment reference used by several
# investors, paid with no units, and commitments left out of a call (check_call_payments).
#
# Two things are always said beside the fact, because without them the answer accuses somebody wrongly:
#   - a commitment dated after the call was due (an investor who joined later) is not a late payer
#   - a reference shared by two investors may be one transfer for both, or a typing mistake; only the bank statement tells
#
# Late is worked out from each payment's own date against the call's due date; an investor who still owes is late up to today. Unapproved calls are
# nobody's debt and are left out. `CapitalRemittance::LATE_ALLOWANCE_CENTS` or less counts as paid.
class CallPaymentChecks
  include FundMoneyReading

  VIEWS = %w[late repeat_late part_paid overpaid shared_references no_units left_out].freeze
  JOINED_AFTER = "Commitment dated %<date>s, after this call was due: not a late payer"
  ASK_BANK = "The same reference on more than one investor's payment. It may be one transfer for both or a typing mistake: check the bank statement. Not proof of a duplicate payment"
  SPLIT = "One payment, split between seller and buyer when the holding was transferred. Not a duplicate"
  SETTLEMENT = "A dealing date's settlement: units are given when that date is processed"
  EXCLUDED = "Left out on purpose: excluded when the call was made"
  # Calls looked at in one query for commitments left out (a part for each call)
  CALLS_A_QUERY = 60
  COLUMNS = %w[capital_remittances.id capital_remittances.investor_id capital_remittances.investor_name capital_remittances.folio_id capital_remittances.capital_call_id
               capital_remittances.call_amount_cents capital_remittances.other_fee_cents capital_remittances.collected_amount_cents capital_remittances.verified
               capital_remittances.payment_date capital_calls.name capital_calls.fund_id capital_calls.due_date capital_commitments.commitment_date].freeze
  Row = Struct.new(:id, :investor_id, :investor, :folio, :call_id, :called, :fee, :collected, :verified, :paid_on, :call, :fund_id, :due, :committed_on) do
    def due_cents = called.to_d + fee.to_d
    def owed_cents = [due_cents - collected.to_d, 0].max
    def owes? = owed_cents > ::CapitalRemittance::LATE_ALLOWANCE_CENTS
    # They were not an investor yet when the call was due
    def joined_after? = committed_on.present? && due.present? && committed_on > due
  end

  def initialize(user:, view:, fund_id: nil, capital_call_id: nil, investor_name: nil)
    @user = user
    @view = view
    @fund_id = fund_id
    @call_id = capital_call_id
    @investor_name = investor_name.presence
  end

  # @return [Array<Hash>, Hash] rows, or { error: }
  def call
    check_funds
    raise Refused, "That capital call was not found." if @call_id && calls.none?

    cut(send(:"#{@view}_rows"))
  rescue Refused => e
    { error: e.message }
  end

  private

  def calls
    seen = visible(::CapitalCall).where(fund_id: funds.keys)
    @call_id ? seen.where(id: @call_id) : seen
  end

  # A list that stopped in SQL (@stopped) does not know how many there are in all
  def cut(rows) = @stopped ? CutList.new(rows.first(MAX_ROWS), total_count: nil) : super

  # The remittances asked about, on approved calls
  def remittances
    seen = visible(::CapitalRemittance).unscope(:order).where(capital_call_id: calls.where(approved: true).unscope(:order).select(:id))
    named(seen, "capital_remittances").joins(:capital_call).left_joins(:capital_commitment)
  end

  def named(scope, table) = @investor_name ? scope.where("#{table}.investor_name LIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(@investor_name)}%") : scope
  def read(scope) = scope.pluck(*COLUMNS.map { |column| Arel.sql(column) }).map { |values| Row.new(*values) }

  def base(row) = { investor: row.investor, folio_id: row.folio, capital_call: row.call, fund: funds[row.fund_id].name }
  def link(row) = "/capital_remittances/#{row.id}"

  # ---- Late ------------------------------------------------------------------------------------------------------------------------------

  # [row, the day it was paid in full or nil, days late], the longest first
  def late
    @late ||= begin
      paid_after = ::CapitalRemittancePayment.where("capital_remittance_payments.capital_remittance_id = capital_remittances.id AND capital_remittance_payments.payment_date > capital_calls.due_date")
                                             .unscope(:order)
      past = remittances.where(capital_calls: { due_date: ...today })
      rows = read(past.where("(#{::CapitalRemittance::OUTSTANDING_CENTS_SQL}) > ? OR capital_remittances.payment_date > capital_calls.due_date OR #{paid_after.arel.exists.to_sql}",
                             ::CapitalRemittance::LATE_ALLOWANCE_CENTS))
      # A payment the seller made late, before the transfer, does not make the buyer a late payer
      copied = ::TransferredUnits.for_remittances(rows.map(&:id)).copies
      rows = rows.reject { |row| copied.key?(row.id) && !row.owes? }
      paid = payments_of(rows.map(&:id))
      rows.filter_map { |row| late_row(row, paid.fetch(row.id, [])) }.sort_by { |row, _, days| [-days, row.investor.to_s] }
    end
  end

  # An extra payment made after the call was already paid in full does not make it late
  def late_row(row, paid)
    return [row, nil, (today - row.due).to_i] if row.owes?

    full_on = paid_in_full_on(row, paid) || row.paid_on
    [row, full_on, (full_on - row.due).to_i] if full_on && full_on > row.due
  end

  # The day the payments, oldest first, reached what was called
  def paid_in_full_on(row, paid)
    so_far = 0
    paid.each do |on, cents|
      so_far += cents.to_d
      return on if so_far >= row.due_cents - ::CapitalRemittance::LATE_ALLOWANCE_CENTS
    end
    paid.last&.first
  end

  # remittance id => [[date, cents]], oldest first
  def payments_of(ids)
    ::CapitalRemittancePayment.where(capital_remittance_id: ids).where.not(payment_date: nil).unscope(:order).order(:payment_date, :id)
                              .pluck(:capital_remittance_id, :payment_date, :amount_cents).group_by(&:first).transform_values { |list| list.map { |_, on, cents| [on, cents] } }
  end

  def late_rows
    late.map do |row, full_on, days|
      base(row).merge(
        due_date: row.due, paid_in_full_on: full_on, days_late: days, state: full_on ? "paid late" : "still owes",
        still_owed: amount_or_nil(row.owed_cents, row.fund_id), commitment_date: row.committed_on, note: (format(JOINED_AFTER, date: date(row.committed_on)) if row.joined_after?), view_link: link(row)
      )
    end
  end

  # Investors late on two calls or more. A call they joined after does not count, and two folios on one call are one call
  def repeat_late_rows
    late.reject { |row, *| row.joined_after? }.group_by { |row, *| row.investor_id }.filter_map do |_, list|
      count = list.map { |row, *| row.call_id }.uniq.size
      next if count < 2

      owing = list.map(&:first).select(&:owes?)
      { investor: list.first.first.investor, times_late: count, days_late_longest: list.map(&:last).max, days_late_average: (list.sum(&:last) / list.size.to_f).round,
        capital_calls: list.map { |row, _, days| "#{row.call} (#{days} days#{', still owes' if row.owes?})" }.join("; "),
        still_owed: amounts(owing.map { |row| [row.fund_id, row.owed_cents] }), note: nil, view_link: "/investors/#{list.first.first.investor_id}" }
    end.sort_by { |row| [-row[:times_late], -row[:days_late_longest]] }
  end

  # ---- The amount ------------------------------------------------------------------------------------------------------------------------

  def part_paid_rows
    read(owing(remittances).where("capital_remittances.collected_amount_cents > 0")).sort_by { |row| [row.due || Date.new(9999), row.investor.to_s] }.map do |row|
      base(row).merge(
        due_date: row.due, called: amount(row.due_cents, row.fund_id), collected: amount(row.collected, row.fund_id), still_owed: amount(row.owed_cents, row.fund_id),
        paid_percent: (row.collected.to_d * 100 / row.due_cents).round(1).to_f, days_late: ((today - row.due).to_i if row.due && row.due < today), view_link: link(row)
      )
    end
  end

  def overpaid_rows
    over = remittances.where("capital_remittances.collected_amount_cents - capital_remittances.call_amount_cents - capital_remittances.other_fee_cents > ?", ::CapitalRemittance::LATE_ALLOWANCE_CENTS)
    read(over).sort_by { |row| [-(row.collected.to_d - row.due_cents), row.investor.to_s] }.map do |row|
      base(row).merge(
        called: amount(row.due_cents, row.fund_id), collected: amount(row.collected, row.fund_id), overpaid_by: amount(row.collected.to_d - row.due_cents, row.fund_id),
        payment_date: row.paid_on, view_link: link(row)
      )
    end
  end

  # ---- References ------------------------------------------------------------------------------------------------------------------------

  # A reference on the payments of two investors or more. Named investor: the references they share, with everybody on them
  def shared_references_rows
    seen = visible(::CapitalRemittance).unscope(:order).where(capital_call_id: calls.unscope(:order).select(:id))
    payments = ::CapitalRemittancePayment.unscope(:order).joins(:capital_remittance).where(capital_remittance_id: seen.select(:id)).where.not(reference_no: [nil, ""])
    # Named: their own references first, or one past the limit would be missed
    asked = @investor_name ? payments.where(reference_no: named(payments, "capital_remittances").select(:reference_no)) : payments
    shared = asked.group(:reference_no).having("COUNT(DISTINCT capital_remittances.investor_id) > 1").order(:reference_no).limit(MAX_ROWS + 1).pluck(:reference_no)
    @stopped = shared.size > MAX_ROWS
    list = payments.where(reference_no: shared).joins(capital_remittance: :capital_call).order(:payment_date, :id)
                   .pluck(:reference_no, "capital_remittances.investor_name", "capital_calls.name", "capital_calls.fund_id", :amount_cents, :payment_date, :capital_remittance_id)
    copied = ::TransferredUnits.for_remittances(list.pluck(6)).copies
    list.group_by { |row| same_reference(row.first) }.values.map do |rows|
      { payment_reference: rows.pluck(0).uniq.join(" / "), investors: rows.pluck(1).uniq.join("; "), capital_calls: rows.pluck(2).uniq.join("; "), funds: rows.map { |row| funds[row[3]].name }.uniq.join("; "),
        payments: rows.size, amounts_paid: rows.map { |row| "#{amount(row[4], row[3])} (#{row[1]})" }.join("; "), payment_dates: rows.filter_map { |row| date(row[5]) }.uniq.join("; "), note: split?(rows, copied) ? SPLIT : ASK_BANK }
    end
  end

  # "utr1" and "UTR1" are one reference to the database, which takes no notice of case and accents
  def same_reference(text) = text.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase.strip

  # Without the copies a transfer made, only one investor is left on the reference
  def split?(rows, copied) = rows.any? { |row| copied.key?(row[6]) } && rows.reject { |row| copied.key?(row[6]) }.pluck(1).uniq.size == 1

  # ---- Units and commitments left out -----------------------------------------------------------------------------------------------------

  # Paid, in a fund that gives units, and none given. The reason in full is why_no_units'
  def no_units_rows
    with_units = ::FundUnit.where(owner_type: "CapitalRemittance", fund_id: funds.keys).unscope(:order)
    unit_funds = with_units.distinct.pluck(:fund_id)
    rows = read(remittances.where("capital_remittances.collected_amount_cents > 0").where(capital_calls: { fund_id: unit_funds }).where.not(id: with_units.select(:owner_id)))
    # A buyer's copied remittances have no units of their own: those came in one block with the transfer, so none are missing
    # (one the buyer has paid more on since stays: those units are still due)
    moved = ::TransferredUnits.for_remittances(rows.map(&:id)).settled.to_set
    rows.reject { |row| moved.include?(row.id) }.sort_by { |row| [row.due || Date.new(9999), row.investor.to_s] }.map do |row|
      base(row).merge(collected: amount(row.collected, row.fund_id), payment_date: row.paid_on, verified: row.verified, why_no_units: why_no_units(row), view_link: link(row))
    end
  end

  def why_no_units(row)
    return "The payment is not verified, and units are given only after that" unless row.verified

    settlement_call_ids.include?(row.call_id) ? SETTLEMENT : "Verified, and no units have been given"
  end

  # The model's own rule for who should be in a call (CapitalCall#missing_remittance_commitments), asked of every call in one query. A dealing date's
  # settlement, an import and an uploaded call are for the investors named in them, so nobody is left out of those
  def left_out_rows
    asked = calls.where(manual_generation: [false, nil]).where("capital_calls.call_basis IS NULL OR capital_calls.call_basis <> 'Upload'")
                 .where(id: ::CapitalRemittance.unscope(:order).where(fund_id: funds.keys).select(:capital_call_id)).includes(:fund).reorder(due_date: :desc, id: :desc)
    by_id = asked.reject { |call| settlement_call_ids.include?(call.id) }.index_by(&:id)
    # The newest calls first, until there is more than anybody can read
    found = by_id.values.each_slice(CALLS_A_QUERY).with_object([]) { |some, list| list.concat(missing(some)) if list.size <= MAX_ROWS }
    @stopped = found.size > MAX_ROWS
    found.map do |call_id, excluded, id, name, folio, committed_on, cents|
      call = by_id[call_id]
      # A plain query: SQLite gives the date as text
      committed_on = committed_on&.to_date
      # Dates decide what to say: an investor who joined later was not forgotten
      later = committed_on && call.call_date && committed_on > call.call_date
      { investor: name, folio_id: folio, capital_call: call.name, fund: funds[call.fund_id].name, due_date: call.due_date, commitment_date: committed_on, committed: amount(cents, call.fund_id),
        left_out: excluded.to_i == 1 ? "on purpose" : "no remittance", note: left_out_note(excluded.to_i == 1, later), view_link: "/capital_commitments/#{id}" }
    end
  end

  def left_out_note(excluded, later)
    return EXCLUDED if excluded

    later ? "Commitment dated after the call was made" : "Had a commitment when the call was made, and has no remittance in it"
  end

  # Those with no remittance, and those the call was told to leave out (the model's rule does not count them as missing)
  def missing(asked)
    may_see = visible(::CapitalCommitment).unscope(:order).select(:id)
    lists = asked.flat_map do |call|
      excluded = call.fund.capital_commitments.where(id: call.excluded_commitment_ids) if call.excluded_commitment_ids.any?
      [[call, 0, call.missing_remittance_commitments], ([call, 1, excluded] if excluded)].compact
    end
    parts = lists.map do |call, excluded, commitments|
      named(commitments.unscope(:order).where(id: may_see), "capital_commitments")
        .select("#{call.id} AS call_id, #{excluded} AS excluded, capital_commitments.id, capital_commitments.investor_name, capital_commitments.folio_id, capital_commitments.commitment_date, capital_commitments.committed_amount_cents").to_sql
    end
    ::CapitalCommitment.connection.select_rows("SELECT * FROM (#{parts.join(' UNION ALL ')}) AS left_out ORDER BY call_id DESC, investor_name LIMIT #{MAX_ROWS + 1}")
  end
end
