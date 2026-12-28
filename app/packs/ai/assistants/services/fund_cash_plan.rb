# frozen_string_literal: true

# What money is due in from capital calls and due out in distributions, month by month, and the cash last recorded (fund_cash_plan).
#
# In and out are never taken from each other, approved and not approved are kept apart, and currencies are never added: a net figure would treat a
# call nobody has approved as money in the bank. Only calls and distributions are here; purchases, fees and expenses are not planned in CapHive.
class FundCashPlan
  include FundMoneyReading

  VIEWS = %w[months cash headroom].freeze
  # The fund's cash as the reports read it (FundPortfolioCalcs#cash_in_hand_cents): the fund's own ledger entry of this name
  CASH_ENTRY = "Cash In Hand"
  NOTHING_SINCE = { received_on_calls_since: nil, received_since_not_verified: nil }.freeze
  # Overdue money sorts first, under a month that never was
  OVERDUE = Date.new(1, 1, 1)
  NOT_WORKED_OUT = "%<names>s: no amounts worked out yet, so not counted"
  # Money due: the day, in or out, approved, whose and which
  Due = Struct.new(:date, :way, :approved, :fund_id, :cents, :name)

  # @param to_date [String, nil] an ISO day; money due after it is left out
  def initialize(user:, view: nil, fund_id: nil, to_date: nil)
    @user = user
    @view = view.presence || "months"
    @fund_id = fund_id
    @to = to_date.presence
  end

  # @return [Array<Hash>, Hash] rows, or { error: }
  def call
    @to = Date.iso8601(@to) if @to
    check_funds
    cut(send(:"#{@view}_rows"))
  rescue Date::Error
    { error: "Dates are written YYYY-MM-DD." }
  rescue Refused => e
    { error: e.message }
  end

  private

  # ---- Months ----------------------------------------------------------------------------------------------------------------------------

  # A row for each fund and month, earliest first; what is already past its date is one row of its own, before them
  def months_rows
    rows = due.group_by { |item| [month_of(item.date), item.fund_id] }.sort_by { |(month, fund_id), _| [month || Date.new(9999), funds[fund_id].name] }
    rows = rows.map do |(month, fund_id), items|
      { month: month_words(month), fund: funds[fund_id].name, **sides(items, fund_id),
        due_from: items.filter_map(&:date).min, made_up_of: items.sort_by { |item| item.date || Date.new(9999) }.map { |item| words(item) }.join("; "), note: nil, fund_id: }
    end
    with_not_worked_out(rows).map { |row| row.except(:fund_id) }
  end

  # Said once for each fund, on its last row whatever month that is; a fund with nothing else due gets a row that says only this
  def with_not_worked_out(rows)
    not_worked_out.each do |fund_id, names|
      note = format(NOT_WORKED_OUT, names: names.join(", "))
      last = rows.rfind { |row| row[:fund_id] == fund_id }
      last ? last[:note] = note : rows << { month: month_words(nil), fund: funds[fund_id].name, **sides([], fund_id), due_from: nil, made_up_of: nil, note:, fund_id: }
    end
    rows
  end

  def month_of(date) = date && (date < today ? OVERDUE : date.beginning_of_month)

  def month_words(month)
    return "No date set" unless month

    month == OVERDUE ? "Overdue" : I18n.l(month, format: "%B %Y")
  end

  # Four amounts kept apart; nil where there is nothing
  def sides(items, fund_id)
    { due_in_approved: ["in", true], due_in_not_approved: ["in", false], due_out_approved: ["out", true], due_out_not_approved: ["out", false] }.transform_values do |way, approved|
      amount_or_nil(items.select { |item| item.way == way && item.approved == approved }.sum { |item| item.cents.to_d }, fund_id)
    end
  end

  def words(item)
    "#{item.name}, #{item.way} #{amount(item.cents, item.fund_id)}#{", due #{date(item.date)}" if item.date}#{', not approved' unless item.approved}"
  end

  def due = @due ||= (money_in + money_out).select { |item| item.cents.to_d.positive? && (@to.nil? || item.date.nil? || item.date <= @to) }

  # Still owed on each call. A call not approved yet has its investors' amounts already, and is marked so
  def money_in
    owed = owing(visible(::CapitalRemittance).where(fund_id: funds.keys))
    by_call = ::CapitalRemittance.outstanding_cents_by_call(owed)
    visible(::CapitalCall).where(id: by_call.keys).unscope(:order).pluck(:id, :name, :fund_id, :due_date, :approved)
                          .map { |id, name, fund_id, on, approved| Due.new(on, "in", approved ? true : false, fund_id, by_call[id], name) }
  end

  # Payments not completed; before a distribution has payments, its own amount, which is before any deduction
  def money_out
    open = visible(::CapitalDistributionPayment).where(fund_id: funds.keys, completed: false).unscope(:order).group(:capital_distribution_id).sum(:net_payable_cents)
    seen = visible(::CapitalDistribution).where(fund_id: funds.keys).unscope(:order)
    columns = %i[id title fund_id distribution_date approved income_cents cost_of_investment_cents]
    paid_from = seen.where(id: open.keys).pluck(*columns).map { |id, name, fund_id, on, approved, *| Due.new(on, "out", approved ? true : false, fund_id, open[id], name) }
    without = seen.where(completed: [false, nil], manual_generation: [false, nil]).where.not(id: ::CapitalDistributionPayment.where(fund_id: funds.keys).unscope(:order).select(:capital_distribution_id))
    planned = without.pluck(*columns).map do |_id, name, fund_id, on, approved, income, face_value|
      Due.new(on, "out", approved ? true : false, fund_id, income.to_d + face_value.to_d, "#{name} (before deductions)")
    end
    paid_from + planned
  end

  # A call whose remittances are not made yet has no amount to plan with: it is named, never left out in silence
  # @return [Hash{Integer => Array<String>}] fund id => names of its calls
  def not_worked_out
    @not_worked_out ||= visible(::CapitalCall).where(fund_id: funds.keys, approved: [false, nil]).where.not(id: ::CapitalRemittance.where(fund_id: funds.keys).unscope(:order).select(:capital_call_id))
                                              .unscope(:order).pluck(:fund_id, :name).group_by(&:first).transform_values { |list| list.map(&:last) }
  end

  # ---- Cash ------------------------------------------------------------------------------------------------------------------------------

  # The cash last recorded for each fund (each unit class of an open-ended one), with the money due beside it, never taken from it
  def cash_rows
    totals = due.group_by(&:fund_id)
    funds.values.sort_by(&:name).flat_map do |fund|
      found = newer(nav_cash[fund.id], ledger_cash[fund.id]) || [[nil, nil, nil, "No cash balance is recorded for this fund"]]
      found.each_with_index.map do |(unit_class, on, cents, source), index|
        # The money due is the whole fund's: said once, on its first row
        money_due = sides(index.zero? ? totals.fetch(fund.id, []) : [], fund.id)
        { fund: fund.name, unit_class:, cash_recorded: cents && amount(cents, fund.id), as_of: on, days_old: on && (today - on).to_i, source:,
          **(index.zero? ? received_since(fund.id, on) : NOTHING_SINCE), **money_due, view_link: "/funds/#{fund.id}" }
      end
    end
  end

  # Paid by investors on calls after the balance was recorded, and the part of it not verified yet
  def received_since(fund_id, on)
    return NOTHING_SINCE unless on

    since = paid_by_day.select { |id, day, _, _| id == fund_id && day > on }
    { received_on_calls_since: amount_or_nil(since.sum { |*, cents| cents.to_d }, fund_id), received_since_not_verified: amount_or_nil(since.sum { |_, _, verified, cents| verified ? 0 : cents.to_d }, fund_id) }
  end

  # [fund id, day, verified, cents], added up in SQL
  def paid_by_day
    @paid_by_day ||= ::CapitalRemittancePayment.where(fund_id: funds.keys, payment_date: ..today, capital_remittance_id: visible(::CapitalRemittance).unscope(:order).select(:id))
                                               .unscope(:order).joins(:capital_remittance).group("capital_remittance_payments.fund_id", "capital_remittance_payments.payment_date", "capital_remittances.verified")
                                               .sum("capital_remittance_payments.amount_cents").map { |key, cents| [*key, cents] }
  end

  # An open-ended fund has both: the later one, and for the same day the NAV, which has it by unit class
  def newer(nav, ledger)
    return nav || ledger unless nav && ledger

    ledger.first[1] > nav.pluck(1).max ? ledger : nav
  end

  # fund id => [[nil, date, cents, source]]: the newest entry up to today, of the fund's own (no commitment). Entries of a commitment are parts of it
  def ledger_cash
    @ledger_cash ||= McpAreas.open?(@user, "account_entries") ? newest_entries.transform_values { |on, cents| [[nil, on, cents, "Ledger entry #{CASH_ENTRY}"]] } : {}
  end

  # fund id => [date, cents]. The ledger is very large: the newest date of each fund first, in SQL, then only those entries, three columns of them
  def newest_entries
    entries = ::AccountEntry.unscope(:order).where(fund_id: funds.keys, capital_commitment_id: nil, name: CASH_ENTRY, reporting_date: ..today)
    entries.group(:fund_id).maximum(:reporting_date).map { |fund_id, on| entries.where(fund_id:, reporting_date: on) }.reduce(:or)
           &.order(:id)&.pluck(:fund_id, :reporting_date, :amount_cents).to_a.to_h { |fund_id, on, cents| [fund_id, [on, cents]] }
  end

  # fund id => a row for each unit class, from its newest approved NAV (open-ended funds)
  def nav_cash
    @nav_cash ||= begin
      navs = visible(::FundNav).where(fund_id: funds.keys, status: "approved", nav_date: ..today).unscope(:order)
      newest = navs.group(:fund_id, :unit_type).maximum(:nav_date)
      rows = newest.empty? ? [] : navs.where(nav_date: newest.values.uniq).pluck(:fund_id, :unit_type, :nav_date, :cash_cents)
      rows.select { |fund_id, unit_class, on, _| newest[[fund_id, unit_class]] == on }.sort_by { |_, unit_class, *| unit_class }
          .group_by(&:first).transform_values { |list| list.map { |_, unit_class, on, cents| [unit_class, on, cents, "Approved NAV"] } }
    end
  end

  # ---- How much can be called ------------------------------------------------------------------------------------------------------------

  def headroom_rows
    raise Refused, "view headroom is about one fund: give fund_id." unless @fund_id

    result = CallHeadroom.new(@user, visible(::Fund).find(@fund_id)).call
    result.is_a?(Hash) ? raise(Refused, result[:error]) : result
  end
end
