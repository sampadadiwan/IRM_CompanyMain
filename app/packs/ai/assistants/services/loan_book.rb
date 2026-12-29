# frozen_string_literal: true

# The loan book as a whole, one view at a time: who owes how much and what share that is, value against what is owed, when loans mature,
# what was lost, and what a change of rate would do. Read by the loan_book lookup.
#
# Shares, values and losses are DebtRatioFigures' own, so they agree with Largest borrower, Running yield and Loss rate.
class LoanBook < LoanLookup
  VIEWS = %w[borrowers values maturities losses rate_change].freeze
  # A change of more than this is a typing mistake, such as basis points given as points
  MOST_POINTS = 20

  def call(view, points: 1) = { fund: fund.name, view:, **(view == "rate_change" ? rate_change(points.to_d) : send(view)) }.compact

  # As LoanScheduleBuilder works a payment out: the floor is on the benchmark, the cap on the whole rate
  def self.all_in(interest, benchmark)
    floor, spread, cap = interest.values_at("floor_pct", "spread_pct", "cap_pct").map { |value| LoanTerms.number(value) }
    [[benchmark, floor].compact.max + (spread || 0), cap].compact.min
  end

  private

  # ---------- Who owes how much ----------

  # Every loan to a borrower counts together, as in the Largest borrower ratio
  def borrowers
    running = loans.select { |loan| loan.status.in?(%w[active approved]) }
    whole = running.sum(0.to_d) { |loan| owed(loan) }
    rows = running.group_by(&:portfolio_company_id).values.sort_by { |theirs| [-theirs.sum(0.to_d) { |loan| owed(loan) }, theirs.first.borrower_name] }
                  .map { |theirs| borrower_row(theirs, whole) }
    { **shown(:borrowers, rows),
      total_outstanding: totals(running.map { |loan| [loan.currency, loan.outstanding_cents] }), total_in_fund_currency: in_fund_currency(whole), converted_at: converted_at(running),
      **lent_since_start,
      total_left_to_draw: totals(running.map { |loan| [loan.currency, left_to_draw(loan)] }), largest_borrower_share: ratio("largest_borrower"),
      not_lent_yet: not_lent_yet.presence, left_out_no_exchange_rate: no_rate, view_link: "/funds/#{fund.id}/loans" }.compact
  end

  # Everything ever lent, loans since repaid, sold or closed too. Never one figure over several currencies: 61.00 crore rupees and 600,000
  # dollars were said as 66.2 crore (Dec 28, 2026)
  def lent_since_start
    dates = LoanDraw.where(loan_id: loans.map(&:id)).pick(Arel.sql("MIN(drawn_on)"), Arel.sql("MAX(drawn_on)"), Arel.sql("COUNT(*)"))
    return {} if dates.last.zero?

    { total_lent_since_start: ever_lent, draws_since_start: dates.last, first_lent_on: dates.first.to_date, last_lent_on: dates.second.to_date,
      borrowers_lent_to_since_start: loans.select { |loan| drawn.key?(loan.id) }.map(&:portfolio_company_id).uniq.size }
  end

  def ever_lent = totals(loans.map { |loan| [loan.currency, drawn.fetch(loan.id, 0)] })

  def borrower_row(theirs, whole)
    first = theirs.first
    share = theirs.sum(0.to_d) { |loan| owed(loan) }
    { borrower: first.borrower_name, loans: theirs.size, **by_currency(:outstanding, theirs, &:outstanding_cents), **by_currency(:left_to_draw, theirs) { |loan| left_to_draw(loan) },
      **by_currency(:overdue, theirs, &:overdue_cents), outstanding_in_fund_currency: (in_fund_currency(share) if theirs.any? { |loan| loan.currency != fund.currency }),
      share_percent: percent(share, whole), credit_status: theirs.map(&:credit_label).uniq.to_sentence, view_link: loan_link(first) }.compact
  end

  # One amount, or a list when the borrower's loans are in different currencies. Nothing for nothing
  def by_currency(name, theirs, &)
    amounts = totals(theirs.map { |loan| [loan.currency, yield(loan)] })
    return {} if amounts.empty?

    amounts.one? ? { name => amounts.first } : { "#{name}_by_currency": amounts }
  end

  # Today's principal in the fund's currency. A loan whose currency has no rate counts as nothing here and is named in the answer
  def owed(loan) = lent.include?(loan) ? (known(figures.amount("principal", loan)) || 0.to_d) : 0.to_d

  # "1 USD = 88.5 INR" for each other currency in the total: a converted total is only worth saying with its rate
  def converted_at(list)
    others = list.select { |loan| loan.currency != fund.currency && loan.outstanding_cents.to_d.positive? && owed(loan).positive? }.uniq(&:currency)
    others.map { |loan| "1 #{loan.currency} = #{rate_words(owed(loan) / loan.outstanding_cents)} #{fund.currency}" }.presence
  end

  # 88.5, but 0.01278: with two decimals a rupee was 0.01 of a dollar, which does not give the converted total
  def rate_words(rate) = rate.round([2, 4 - rate.exponent].max).to_s("F")

  def no_rate = lent.select { |loan| figures.amount("principal", loan).is_a?(DebtRatioFigures::Missing) }.map(&:currency).uniq.presence

  # As the loan page's Undrawn card: nothing can be lent before the terms are approved
  def left_to_draw(loan) = loan.active_version && loan.status != "closed" ? loan.commitment_cents.to_d - drawn.fetch(loan.id, 0) : 0.to_d

  def drawn = @drawn ||= LoanDraw.where(loan_id: loans.map(&:id)).group(:loan_id).sum(:amount_cents)

  # Drafts and loans waiting for approval: money nobody has promised yet
  def not_lent_yet
    loans.select { |loan| loan.status.in?(%w[draft submitted]) }.map do |loan|
      { **loan_name(loan), status: loan.status_label, loan_amount: loan_money(loan.commitment_cents, loan.currency), matures_on: terms(loan)&.maturity_on }.compact
    end
  end

  # ---------- Value against what is owed ----------

  def values
    rows = owing.map { |loan| value_row(loan) }.sort_by { |row| [-row[:below].to_d, row[:borrower]] }
    { **shown(:loans, rows.map { |row| row.except(:below) }),
      valued_below_what_is_owed: rows.count { |row| row[:value_below_owed] },
      of_those_only_from_interest_added_since: rows.count { |row| row[:only_from_interest_added_since] },
      value_is: "The latest value recorded, on its value_date. What is owed is today's", view_link: "/funds/#{fund.id}/loans" }
  end

  # Both in the fund's currency, at one rate, so the difference is never a difference of rates
  def value_row(loan)
    value = known(figures.amount("fair_value", loan))
    below = [owed(loan) - value, 0.to_d].max if value
    # Less than one unit of money is rounding of the price per unit, and with no value there is nothing to compare
    below = 0.to_d if below.to_d < 100
    { **loan_name(loan),
      outstanding: in_fund_currency(owed(loan)), value: value && in_fund_currency(value), value_date: value && value_dates[loan.investment_instrument_id],
      value_below_owed: (in_fund_currency(below) if below.positive?), only_from_interest_added_since: (true if below.positive? && added_since(loan) >= below), value_percent_of_owed: value && percent(value, owed(loan)),
      lent_in: (loan.currency if loan.currency != fund.currency), credit_status: loan.credit_label, note: ("No value is recorded" if value.nil?), below:, view_link: loan_link(loan) }.compact
  end

  # Interest added to the loan (PIK) after the day of the value: what is owed grew, the value wasn't marked down
  def added_since(loan)
    since = value_dates[loan.investment_instrument_id]
    own = added_interest.fetch(loan.id, []).sum(0.to_d) { |due_on, cents| due_on > since ? cents : 0 }
    # At the rate the amount owed was converted at, and one unit of money for rounding
    (own * owed(loan) / loan.outstanding_cents) + 100
  end

  # { loan id => [[date, cents], …] }: one query for every loan
  def added_interest
    @added_interest ||= LoanDue.live.where(loan_id: loans.map(&:id), due_on: (value_dates.values.min || on)..on).where("pik_cents > 0")
                               .pluck(:loan_id, :due_on, :pik_cents).group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
  end

  def owing = lent.select { |loan| loan.outstanding_cents.positive? }

  # The date of the price DebtRatioFigures takes: the newest from the sources the fund accepts
  def value_dates
    @value_dates ||= Valuation.where(investment_instrument_id: loans.map(&:investment_instrument_id), owner_type: "Investor", owner_id: loans.map(&:portfolio_company_id),
                                     valuation_date: ..on, source: SourcePolicy.for(fund).price_sources)
                              .unscope(:order).group(:investment_instrument_id).maximum(:valuation_date)
  end

  # ---------- When loans mature ----------

  def maturities
    dated = owing.map { |loan| [terms(loan)&.maturity_on, loan] }.sort_by { |date, loan| [date || Date.new(9999, 1, 1), loan.borrower_name] }
    rows = dated.map do |date, loan|
      { **loan_name(loan), matures_on: date, outstanding: loan_money(loan.outstanding_cents, loan.currency), past_maturity: (true if date && date < on), view_link: loan_link(loan) }.compact
    end
    { **shown(:loans, rows),
      by_year: dated.group_by { |date, _| date&.year }.map { |year, same| { year: year || "No date", loans: same.size, outstanding: totals(same.map { |_, loan| [loan.currency, loan.outstanding_cents] }) } },
      outstanding_is: "What is owed today. A loan that repays in parts will owe less by its last day", not_lent_yet: not_lent_yet.presence }.compact
  end

  # ---------- What was lost ----------

  # Closed loans, and any loan with principal written off or forgiven. The loss is Loss rate's own
  def losses
    ended = lent.select { |loan| loan.status == "closed" || lost(loan).to_d.positive? || loan.written_off_cents(on:).positive? }
    rows = ended.map { |loan| loss_row(loan) }
    { **shown(:loans, rows),
      as_of: on, loss_rate: ratio("loss_rate"), recovery_rate: ratio("recovery_rate"), total_lost: in_fund_currency(ended.sum(0.to_d) { |loan| lost(loan).to_d }),
      total_ever_lent: ever_lent, total_ever_lent_in_fund_currency: in_fund_currency(lent.sum(0.to_d) { |loan| known(figures.amount("principal_lent", loan)).to_d }),
      # Asked for, not decided: not a loss yet
      write_offs_waiting_for_approval: write_offs_waiting.presence, message: ("No loan is closed, written off or forgiven" if rows.empty?),
      # "What losses have we booked" was answered without the marks down on loans still running
      not_in_this_view: "Loans still running that are valued below what is owed: an unrealised loss, in view values" }.compact
  end

  def lost(loan) = known(figures.amount("written_off_net", loan))

  def loss_row(loan)
    money = ->(cents) { loan_money_if_any(cents, loan.currency) }
    { **loan_name(loan),
      status: loan.status_label, lent: loan_money(drawn.fetch(loan.id, 0), loan.currency), defaulted_on: loan.non_accrual_periods.last&.first,
      settled_for: money.call(received.dig([loan.id, "settlement"], :gross)), settled_on: received.dig([loan.id, "settlement"], :last_on),
      written_off: money.call(loan.written_off_cents(on:)), written_off_on: loan.loan_credit_decisions.select { |row| row.kind == "write_off" && row.approved? }.map(&:effective_on).max,
      recovered_after_write_off: money.call(received.dig([loan.id, "recovery"], :gross)), recovered_on: received.dig([loan.id, "recovery"], :last_on),
      lost: lost(loan) && in_fund_currency(lost(loan)), view_link: loan_link(loan) }.compact
  end

  # { [loan id, kind] => what came in and when }: one query for every loan
  def received
    @received ||= LoanReceipt.live.where(loan_id: loans.map(&:id), kind: %w[settlement recovery], received_on: ..on).group(:loan_id, :kind)
                             .pluck(:loan_id, :kind, Arel.sql("SUM(cash_cents + tax_cents)"), Arel.sql("MAX(received_on)"))
                             .to_h { |loan_id, kind, gross, last_on| [[loan_id, kind], { gross: gross.to_d, last_on: last_on.to_date }] }
  end

  def write_offs_waiting
    loans.flat_map { |loan| loan.loan_credit_decisions.select { |row| row.kind == "write_off" && row.requested? }.map { |row| { **loan_name(loan), amount: loan_money(row.amount_cents, loan.currency), requested_on: row.requested_at&.to_date }.compact } }
  end

  # ---------- What a change of rate would do ----------

  # Today's outstanding for one year, nothing else: repayments and the day of each reset are left out, and the answer says so
  def rate_change(points)
    floating, fixed = owing.partition { |loan| figures.counted?("floating", loan) }
    rows = floating.map { |loan| rate_row(loan, points) }
    # Interest that counts as no income while a loan is in default is not a gain or a loss of ours: it has a total of its own
    stopped, earning = rows.partition { |row| row[:stopped] }
    { change_in_points: points.to_f, **shown(:floating_loans, rows.map { |row| row.except(:cents, :stopped) }), total_change_a_year: change_of(earning),
      in_default_not_in_total: (change_of(stopped) if stopped.any?),
      not_affected: { fixed_rate_loans: fixed.size, outstanding: totals(fixed.map { |loan| [loan.currency, loan.outstanding_cents] }) },
      how: "Interest for one year on what is owed today. It leaves out repayments, and a new rate starts at each loan's next reset",
      message: ("No loan has a floating rate, so a change would alter no interest" if rows.empty?) }.compact
  end

  def change_of(rows) = totals(rows.map { |row| [row[:outstanding][:currency], row[:cents] || 0] })

  def rate_row(loan, points)
    interest = terms(loan).terms["interest"].to_h
    now = benchmarks[interest["benchmark"]]
    before, after = [0, points].map { |change| self.class.all_in(interest, now + change) } if now
    cents = loan.outstanding_cents.to_d * (after - before) / 100 if now
    { **loan_name(loan),
      outstanding: loan_money(loan.outstanding_cents, loan.currency), benchmark: interest["benchmark"], benchmark_percent: now&.to_f, rate_percent: before&.to_f,
      rate_after_percent: after&.to_f, change_a_year: cents && loan_money(cents, loan.currency), cents:, stopped: loan.interest_stopped? || nil,
      note: rate_note(loan, now, before, after, points), view_link: loan_link(loan) }.compact
  end

  def rate_note(loan, now, before, after, points)
    return "No benchmark rate is recorded" if now.nil?
    return "Interest on this loan doesn't count as income while it is in default" if loan.interest_stopped?

    "The loan's lowest or highest rate limits the change" if after - before != points
  end

  # { benchmark => its newest rate }
  def benchmarks
    @benchmarks ||= BenchmarkRate.where(entity_id: fund.entity_id, rate_on: ..on, benchmark: owing.filter_map { |loan| terms(loan)&.terms&.dig("interest", "benchmark") }.uniq)
                                 .order(:rate_on).pluck(:benchmark, :rate_pct).to_h
  end
end
