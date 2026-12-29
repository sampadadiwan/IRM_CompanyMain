# frozen_string_literal: true

# What each investor's own return is, and why they are not the same (fund_performance, view investors).
#
# Investors of one fund hold the same companies, so a difference is never about what they own. It comes from when and how much each paid in
# while the value is shared by commitment: a call not paid in full, a call they were not in, a commitment raised later, or a payment to them
# counted before it was made. Each row has those facts. Paid in and value come from the working stored with the return.
#
# Queries do not grow with investors. Beyond MAX_INVESTORS the user is asked for one fund: a working is read for each.
class FundPerformanceInvestors
  include FundMoneyReading
  include FundPerformanceMoney

  MAX_INVESTORS = 2_000
  TOP_UP = "Top Up"
  DOUBTFUL = "Doubtful: %<amount>s not marked completed is counted as paid to them (%<names>s). If the money is still in cash it is counted twice."
  CHECK = "With it left out the IRR would be %<rate>s%%: a check worked out now, not a CapHive figure."
  PART = "Only the investors you can open are listed and ranked here: the fund has others."
  Commitment = Struct.new(:id, :fund_id, :investor_id, :investor, :folio, :unit_type, :kyc_id, :committed_on)

  # @param funds [Hash{Integer => FundInfo}] the funds the user may see
  # @param days [Hash{Integer => Date}] fund id => the date of its returns
  # @param dates [Hash{Integer => Array<Date>}] every date with stored returns / @param as_of [Date, nil] the date asked for
  def initialize(user:, funds:, ratios:, days:, dates:, as_of: nil, investor_id: nil, below_paid_in: nil)
    @user = user
    @funds = funds
    @ratios = ratios
    @days = days
    @dates = dates
    @as_of = as_of
    @investor_id = investor_id
    @below_paid_in = below_paid_in
  end

  def call
    raise Refused, "That investor has no commitment here that you can see." if commitments.empty?

    rows = @ratios.investor_rows(@days, commitments.keys)
    raise Refused, "That is more than #{MAX_INVESTORS} investors: pass one fund in fund_ids." if rows.distinct.count(:capital_commitment_id) > MAX_INVESTORS

    @readings = @ratios.readings(rows, flows: false)
    raise Refused, left_out.map { |fund, why| "#{fund.name}: #{why}" }.join(" ") if @readings.empty?

    listed = ranked.map { |reading, rank| row(reading, rank) }
    # A fund with nothing to list is named with the reason: without it, "the best investor" would seem to be of all funds. In a list too long to
    # be given whole these come first, so that they are not the rows cut off
    missing = left_out.map { |fund, why| { fund: fund.name, note: "Not in this list. #{why}", view_link: "/funds/#{fund.id}?tab=fund-ratios-tab" } }
    listed.size + missing.size > MAX_ROWS ? missing + listed : listed + missing
  end

  private

  attr_reader :funds

  # The investors whose commitments the user may open
  def commitments
    @commitments ||= begin
      seen = visible(::CapitalCommitment).where(fund_id: funds.keys).unscope(:order)
      seen = seen.where(investor_id: @investor_id) if @investor_id
      seen.pluck(:id, :fund_id, :investor_id, :investor_name, :folio_id, :unit_type, :investor_kyc_id, :commitment_date).to_h { |values| [values.first, Commitment.new(*values)] }
    end
  end

  # The funds they are in that have no investor returns to show, each with why
  # @return [Hash{FundInfo => String}]
  def left_out
    @left_out ||= funds.values_at(*(commitments.values.map(&:fund_id).uniq - @readings.map(&:fund_id))).sort_by(&:name).index_with { |fund| why_left_out(fund.id) }
  end

  def why_left_out(fund_id)
    return [no_returns(@dates[fund_id], @as_of), unit_price_note(fund_id)].compact.join(" ") unless @days[fund_id]

    @investor_dates ||= @ratios.investor_dates(commitments.keys)
    whose = @investor_id ? "this investor" : "each investor"
    other = @investor_dates[fund_id]
    "Returns for #{day(@days[fund_id])} are stored for the fund but not for #{whose}. #{"The nearest dates with them are #{nearest(other, @days[fund_id])}. " if other}" \
      "They are made on the fund's Ratios tab: Compute Ratios with Generate For Each Folio ticked."
  end

  # Best first, fund by fund. Those with no IRR come last
  def ranked
    by_fund = @readings.group_by(&:fund_id).sort_by { |fund_id, _| funds[fund_id].name }
    places = by_fund.flat_map { |_, list| list.sort_by { |reading| [reading.irr ? 0 : 1, -reading.irr.to_d, investor(reading).investor] }.each_with_index.map { |reading, index| [reading, index + 1] } }
    # The place is among everybody, also when only some are listed
    @below_paid_in ? places.select { |reading, _| reading.multiple && reading.multiple < 1 } : places
  end

  def investor(reading) = commitments[reading.commitment_id]

  # At investor level one return covers all of the investor's folios in the fund
  def folios(reading)
    one = investor(reading)
    return [one] unless reading.owner_type == "InvestorKyc"

    @by_kyc ||= commitments.values.group_by { |commitment| [commitment.fund_id, commitment.kyc_id] }
    @by_kyc.fetch([one.fund_id, one.kyc_id], [one])
  end

  def row(reading, rank)
    one = investor(reading)
    fund = fund_readings[reading.fund_id]
    held = folios(reading)
    { investor: one.investor, investor_id: one.investor_id, folio_id: held.map(&:folio).join(", "), fund: funds[one.fund_id].name, as_of: day(reading.date), rank: (rank unless @investor_id),
      irr_percent: percent(reading.irr), multiple: times(reading.multiple), fund_irr_percent: percent(fund&.irr), fund_multiple: times(fund&.multiple),
      given_back_multiple: times(reading.value("DPI")), **carry(reading, held), **shares(reading, fund), **reasons(held),
      note: note(reading, held), view_link: "/capital_commitments/#{one.id}" }
  end

  def carry(reading, held)
    @carry ||= investor_carry(@days, commitments.keys)
    entries = held.filter_map { |folio| @carry[folio.id] }
    return {} if entries.empty?

    built_up = entries.sum(&:cents)
    { carry_built_up: amount(built_up, reading.fund_id), carry_as_of: day(entries.map(&:on).min), multiple_after_carry: multiple_after(reading, built_up) }
  end

  # Paid in against its part of the companies, which are shared by commitment: the main reason one investor is ahead of another
  def shares(reading, fund)
    return {} unless reading.paid_in

    { paid_in: amount(reading.paid_in, reading.fund_id), value_still_held: amount(reading.held, reading.fund_id),
      share_of_paid_in_percent: share(reading.paid_in, fund&.paid_in), share_of_value_percent: share(reading.companies, fund&.companies) }
  end

  def reasons(held)
    { unpaid_calls: texts(held, unpaid), not_in_calls: texts(held, missed), commitment_raised: texts(held, raised),
      paid_not_completed: amounts(held.flat_map { |folio| unfinished.fetch(folio.id, []) }.map { |payment| [payment.first, payment.last] }) }
  end

  def texts(held, found) = held.flat_map { |folio| found.fetch(folio.id, []) }.join("; ").presence

  def fund_readings = @fund_readings ||= @ratios.funds(@days)

  # Approved calls due by the date of the returns
  def calls
    @calls ||= @days.map { |fund_id, day| ::CapitalCall.where(fund_id:, approved: true, due_date: ..day) }.reduce(:or)
                    .where.not(id: settlement_call_ids).unscope(:order).order(:due_date).pluck(:id, :name, :fund_id, :call_date, :due_date)
  end

  def remittances = visible(::CapitalRemittance).where(capital_commitment_id: commitments.keys, capital_call_id: calls.map(&:first)).unscope(:order)

  # commitment id => ["Call 4: ₹80,00,000.00 of ₹..."], as things stand today
  def unpaid
    @unpaid ||= owing(remittances).joins(:capital_call).order("capital_calls.due_date")
                                  .pluck(:capital_commitment_id, :fund_id, "capital_calls.name", Arel.sql(::CapitalRemittance::OUTSTANDING_CENTS_SQL))
                                  .group_by(&:first).transform_values { |list| list.map { |_, fund_id, name, cents| "#{name}: #{amount(cents, fund_id)} still owed" } }
  end

  # Calls made after they joined that they were never in: they shared the value without paying that part
  def missed
    @missed ||= begin
      had = remittances.distinct.pluck(:capital_commitment_id, :capital_call_id).to_set
      commitments.values.to_h do |folio|
        [folio.id, calls.select { |id, _, fund_id, on, due| fund_id == folio.fund_id && folio.committed_on && folio.committed_on <= (on || due) && had.exclude?([folio.id, id]) }.map(&:second)]
      end
    end
  end

  # When and by how much. The reason somebody typed is not returned
  def raised
    @raised ||= visible(::CommitmentAdjustment).where(capital_commitment_id: commitments.keys, adjustment_type: TOP_UP).where(fund_id: @days.keys).where("commitment_adjustments.amount_cents > 0")
                                               .unscope(:order).order(:as_of).pluck(:capital_commitment_id, :fund_id, :as_of, :pre_adjustment_cents, :post_adjustment_cents)
                                               .select { |_, fund_id, on, *| on.nil? || on <= @days[fund_id] }.group_by(&:first)
                                               .transform_values { |list| list.map { |_, fund_id, on, before, after| "#{day(on)}: from #{amount(before, fund_id)} to #{amount(after, fund_id)}" } }
  end

  def unfinished = @unfinished ||= unfinished_payments(@days).group_by(&:second)

  def note(reading, held)
    payments = held.flat_map { |folio| unfinished.fetch(folio.id, []) }
    oldest = held.filter_map { |folio| @carry[folio.id] }.min_by(&:on)
    [basis(reading.fund_id, reading.date), (older_carry(oldest, reading.date) if oldest), (PART if part_only?(reading.fund_id)), (doubt(reading, payments) if payments.any?),
     ("Their commitment was raised after the start, so they share gains made before that money came in." if texts(held, raised)),
     ("Value is shared by commitment, so paying in less lifts the return. It is not a reason to pay late." if texts(held, unpaid) || texts(held, missed)),
     (FundPerformance::FORMULAS if reading.formulas?), (FundPerformance::NO_WORKING unless reading.paid_in)].compact.join(" ")
  end

  # Some of the fund's investors are closed to this user: "the best return" is then only the best of those shown
  def part_only?(fund_id)
    return false if @investor_id

    @all ||= ::CapitalCommitment.where(fund_id: @days.keys).unscope(:order).group(:fund_id).count
    @seen ||= commitments.values.map(&:fund_id).tally
    @all.fetch(fund_id, 0) > @seen.fetch(fund_id, 0)
  end

  def doubt(reading, payments)
    said = format(DOUBTFUL, amount: amounts(payments.map { |payment| [payment.first, payment.last] }), names: payments.pluck(3).uniq.join(", "))
    rate = check_rate(reading, payments)
    rate ? "#{said} #{format(CHECK, rate:)}" : said
  end

  # Asked for the first few only: each is a call to the IRR service
  def check_rate(reading, payments)
    @checked = @checked.to_i + 1
    return if @checked > MAX_WORKED_OUT

    id = reading.id(FundPerformanceRatios::IRR)
    irr_without(@ratios.flows_of([id])[id], payments)
  end
end
