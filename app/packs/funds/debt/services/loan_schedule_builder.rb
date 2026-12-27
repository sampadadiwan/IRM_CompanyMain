# ② Turns terms into payments. Pure: plain values in, lines out, no database, so the wizard's preview, an approval and
# a rebuild after a draw always agree.
#
#   terms   — LoanTerms blocks of the version in force
#   draws   — [[date, cents], …]; none yet means the full amount on the issue date
#   repayments — [[date, cents], …] of principal repaid ahead of the schedule: the balance falls from that day (E26)
#   rates   — { benchmark => [[date, pct], …] oldest first }, for every benchmark these terms and the earlier ones use
#   history, effective — [[from, terms], …] of earlier versions, and the date `terms` took over from them, so a
#             period that straddles a change earns both rates
#   kept, from — lines already fixed (paid, or due by `from`): their principal and PIK move the balance, and nothing
#             is built for periods that end on or before `from`
#
# Worked examples H2–H5, H9, H12, E6–E11 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
class LoanScheduleBuilder
  # Cents throughout. period_to is the agreed date; due_on may move off a weekend.
  # earned_from — nil when the interest is earned evenly over the period, as almost always. Otherwise [[date, interest, pik], …]:
  # what is earned evenly from each date to the end of the period, so a change part-way never moves interest earned before it
  Line = Struct.new(:period_from, :period_to, :due_on, :interest, :principal, :fee, :pik, :estimated, :waiting, :rate_pct, :earned_from, keyword_init: true) do
    def total = interest + principal + fee
  end

  class InvalidTerms < StandardError; end

  def self.call(...) = new(...).call

  def initialize(terms:, draws: [], repayments: [], rates: {}, history: [], effective: nil, kept: [], from: nil, today: Time.zone.today)
    @terms = terms
    @issue = LoanTerms.date(terms["issue_on"])
    @maturity = LoanTerms.date(terms["maturity_on"])
    raise InvalidTerms, "Terms are incomplete" unless @issue && @maturity && @maturity > @issue

    @face = LoanTerms.cents(terms.dig("principal", "face_value"))
    @draws = draws.presence || [[@issue, @face]]
    @repayments = repayments
    @rates = rates
    @history = history
    @effective = effective
    @kept = kept
    @from = from
    @today = today
  end

  def call
    @balance = 0.to_d
    @drawn = 0.to_d
    @lines = upfront_fee
    periods.each { |from, to| @lines << build(from, to) if step(from, to) }
    premium_for_return
    # Nothing owed and nothing added: before a late first draw, or interest waived during a pause
    @lines.reject { |l| l.total.zero? && l.pik.zero? && !l.waiting }
  end

  private

  # Each version's own payment dates while it applied, so a changed frequency starts where the old one stopped and no
  # month is charged twice. Dates of fixed lines count too: an uploaded list has no terms to repeat them from
  def periods
    @periods ||= begin
      ends = grid(@terms).select { |d| @effective.nil? || d > @effective }
      starts = @history.map { |from, _| from || @issue }
      @history.each_with_index do |(_, terms), i|
        till = starts[i + 1] || @effective
        ends |= grid(terms).select { |d| d > starts[i] && d <= till }
      end
      ends |= @kept.map(&:period_to)
      ends = (ends.select { |d| d > @issue && d < @maturity } | [@maturity]).sort
      ([@issue] + ends[0..-2]).zip(ends)
    end
  end

  # The payment dates one version of the terms agrees, from the issue date to its maturity.
  # Counted from the issue date each time, so 31/01 → 28/02 → 31/03 never drifts (E10)
  def grid(terms)
    @grids ||= {}.compare_by_identity
    @grids[terms] ||= begin
      maturity = LoanTerms.date(terms["maturity_on"]) || @maturity
      months = LoanTerms::FREQUENCIES[terms.dig("interest", "frequency")]
      ends = months ? (1..).lazy.map { |n| @issue >> (months * n) }.take_while { |d| d < maturity }.to_a : []
      # A repayment on its own date needs a payment that day
      (ends | custom_repayments(terms).keys | [maturity]).sort
    end
  end

  # Fixed periods only move the balance; returns true when a line must be built
  def step(from, to)
    fixed = @kept.select { |k| k.period_to > from && k.period_to <= to }
    return true if fixed.empty? && (@from.nil? || to > @from)

    add_draws(from, to)
    @balance += fixed.sum(&:pik) - fixed.sum(&:principal)
    false
  end

  def build(from, to)
    opening = @balance
    opening_drawn = @drawn
    inside = add_draws(from, to)
    # Nothing left to charge interest on, as after a full early repayment, so no rate is needed either
    at_start = opening + inside.sum(0.to_d) { |on, amount| on == from ? amount : 0 }
    idle = !at_start.positive? && inside.none? { |_, amount| amount.positive? }
    rate, estimated, waiting = idle ? [nil, false, false] : rate_for(from)
    base = terms_on(from).dig("interest", "charged_on") == "face" ? opening_drawn : opening
    # Interest charged on the full loan amount counts the money lent alone: not what was repaid early, nor interest added since
    moved = inside
    inside = @draws.select { |on, _| on >= from && on < to } if terms_on(from).dig("interest", "charged_on") == "face"
    cash = waiting || idle ? 0.to_d : earned(base, from, to, from, rate) + inside.sum { |on, amount| earned(amount, on, to, from, rate) }
    pik = pik_for(opening, moved, from, to)
    cash, pik = pause(cash, pik, to)
    cash = cash.round
    pik = pik.round
    earned_from = waiting || idle ? nil : earned_parts([[from, base]] + inside, [[from, opening]] + moved, from, to, rate, cash, pik)
    @balance += pik
    principal = principal_for(from, to)
    @balance -= principal
    Line.new(period_from: from, period_to: to, due_on: working_day(to), interest: cash, principal:, fee: exit_fee(to), pik:,
             estimated:, waiting:, rate_pct: rate, earned_from:)
  end

  # Splits a payment's interest by the day each part of it starts to be earned: the opening balance from the start, then what
  # each draw, early repayment or new rate adds or takes away. The first part is what the payment was before the change, to
  # the cent, so interest a closed month already counted stays as it was
  def earned_parts(amounts, pik_amounts, from, to, rate, cash, pik)
    interest = amounts.flat_map { |on, amount| rate_parts(amount, on, to, from, rate) }
    added = pik_amounts.map { |on, amount| [on, pik_for(amount, [], on, to, from)] }
    # A payment pause: cash interest is dropped, or joins what is added to the loan
    if paused?(to)
      added = interest + added if closing(to).dig("moratorium", "treatment") == "added"
      interest = []
    end
    interest, added = [interest, added].map { |parts| parts.group_by(&:first).transform_values { |list| list.sum(0.to_d, &:last).round } }
    dates = (interest.keys | added.keys).select { |on| [interest[on], added[on]].any? { |cents| cents.to_i.nonzero? } }.sort
    return if dates.empty? || dates == [[from, @draws.map(&:first).min].max]

    parts = dates.map { |on| [on.iso8601, interest[on].to_i, added[on].to_i] }
    # The last part takes the rounding
    parts.last[1] += cash.to_i - parts.sum { |part| part[1] }
    parts.last[2] += pik.to_i - parts.sum(&:last)
    parts
  end

  # Interest on `amount` from `start` to `to`, then the difference each new rate makes from its own day
  def rate_parts(amount, start, to, period_start, rate)
    return [] if amount.zero?
    return [[start, fraction(start, to, period_start, to) * amount * rate / 100]] if floating?(period_start)

    before = 0.to_d
    [start, *rate_changes.select { |date| date > start && date < to }].map do |date|
      change = fixed_rate_on(date) - before
      before += change
      [date, fraction(date, to, period_start, to) * amount * change / 100]
    end
  end

  # Draws dated in [from, to) join the balance; returned so each earns for its own days (E11). The first period also
  # takes any draw dated on its start
  def add_draws(from, to)
    now = @draws.select { |on, _| on >= from && on < to }
    now.map(&:last).each do |amount|
      @balance += amount
      @drawn += amount
    end
    # Early repayments are draws in reverse: they lower the balance, never the amount lent
    back = @repayments.select { |on, _| on >= from && on < to }.map { |on, amount| [on, -amount] }
    @balance += back.sum(&:last)
    now + back
  end

  # Interest on `amount` from `start` to `to`, inside the period that began on `period_start`. A rate changed part-way
  # splits the period, and each part earns its own rate (H9)
  def earned(amount, start, to, period_start, rate)
    return 0.to_d if amount.zero?
    return fraction(start, to, period_start, to) * amount * rate / 100 if floating?(period_start)

    cuts = [start, *rate_changes.select { |d| d > start && d < to }, to]
    cuts.each_cons(2).sum { |a, b| fraction(a, b, period_start, to) * amount * fixed_rate_on(a) / 100 }
  end

  # The part of a year between two dates, by the agreed method
  def fraction(from, to, period_start, period_end)
    days = (to - from).to_i
    interest = terms_on(period_start)["interest"].to_h
    case interest["method"]
    when "act365" then days.to_d / 365
    when "act360" then days.to_d / 360
    when "30_360" then thirty_day_months(from, to).to_d / 360
    else
      # Equal instalments: whole months are twelfths of a year; part of a period goes by days of the full one
      months = LoanTerms::FREQUENCIES[interest["frequency"]]
      whole = whole_months(period_start, period_end) if from == period_start && to == period_end
      return whole.to_d / 12 if whole
      return days.to_d / 365 unless months

      months.to_d / 12 * days / full_days(period_start, months)
    end
  end

  # Months between two of the loan's dates, or nil when they aren't whole months apart. Counted from the issue date
  # where both are regular dates, as 28/02 → 31/03 is a month for a loan issued on a 31st
  def whole_months(from, to)
    a, b = [from, to].map { |d| ((d.year - @issue.year) * 12) + d.month - @issue.month }
    return b - a if @issue >> a == from && @issue >> b == to

    b - a if from >> (b - a) == to
  end

  # Days in the full period that starts on this date
  def full_days(start, months)
    n = ((start.year - @issue.year) * 12) + start.month - @issue.month
    regular = @issue >> n == start
    ((regular ? @issue >> (n + months) : start >> months) - start).to_i
  end

  def thirty_day_months(from, to)
    d1 = [from.day, 30].min
    d2 = to.day == 31 && d1 == 30 ? 30 : to.day
    ((to.year - from.year) * 360) + ((to.month - from.month) * 30) + (d2 - d1)
  end

  def floating?(date) = terms_on(date).dig("interest", "type") == "floating"

  # [yearly rate, estimated?, waiting?] for a period. Floating resets at the period's start (H5)
  def rate_for(from)
    return [fixed_rate_on(from), false, false] unless floating?(from)

    # The benchmark of the terms in force that day: a loan can move from one to another
    rates = @rates.fetch(terms_on(from).dig("interest", "benchmark"), [])
    # The last rate published in the week up to the reset (weekends and holidays have none)
    set = rates.rfind { |on, _| on.between?(from - 7, from) }
    return [all_in(set.last, from), false, false] if set
    # E8: the period has begun and nobody recorded its rate
    return [nil, true, true] if from <= @today

    latest = rates.last
    latest ? [all_in(latest.last, from), true, false] : [nil, true, true]
  end

  # E7: the floor is on the benchmark. H12: the cap is on the whole rate
  def all_in(benchmark, date)
    interest = terms_on(date)["interest"].to_h
    floor = LoanTerms.number(interest["floor_pct"])
    cap = LoanTerms.number(interest["cap_pct"])
    rate = [benchmark.to_d, floor].compact.max + (LoanTerms.number(interest["spread_pct"]) || 0)
    cap ? [rate, cap].min : rate
  end

  # The version in force that day, then its last step-up on or before it
  def fixed_rate_on(date)
    interest = terms_on(date)["interest"].to_h
    step = Array(interest["steps"]).rfind { |s| LoanTerms.date(s["from"]) <= date }
    LoanTerms.number(step ? step["rate_pct"] : interest["rate_pct"]) || 0.to_d
  end

  def terms_on(date)
    return @terms if @effective.nil? || date >= @effective

    @history.rfind { |from, _| from.nil? || from <= date }&.last || @terms
  end

  def rate_changes
    @rate_changes ||= [@effective, *([@terms] + @history.map(&:last)).flat_map { |t| Array(t.dig("interest", "steps")).map { |s| LoanTerms.date(s["from"]) } }].compact.uniq.sort
  end

  # H4: interest added to principal instead of paid. period_start: when `from` is later than the period's own start
  def pik_for(opening, inside, from, to, period_start = from)
    # A change starts on a payment date (LoanTermsValidator), so the whole period has one rate (H45)
    rate = LoanTerms.pik_rate_on(terms_on(period_start)["interest"].to_h, period_start)
    return 0.to_d unless rate&.positive?

    ([[from, opening]] + inside).sum { |on, amount| fraction(on, to, period_start, to) * amount * rate / 100 }
  end

  # The terms that decide the payment closing a period: those in force the day before, so a payment that falls on the
  # day of a change is still the old one (H9)
  def closing(to) = terms_on(to - 1)

  # A payment pause: no cash is due up to its end; interest is dropped or added to principal
  def pause(cash, pik, to)
    return [cash, pik] unless paused?(to)

    closing(to).dig("moratorium", "treatment") == "added" ? [0.to_d, pik + cash] : [0.to_d, pik]
  end

  def paused?(date, terms = closing(date))
    till = LoanTerms.date(terms.dig("moratorium", "until"))
    till.present? && date <= till
  end

  def principal_for(from, to)
    # Whatever is left clears at maturity, rounding included
    return @balance if to == @maturity
    return 0.to_d if paused?(to)

    terms = closing(to)
    case terms.dig("repayment", "type")
    when "equal"
      # What is left ÷ parts left, rounded down: the remainder reaches the last part by itself (E6)
      parts = grid(terms).count { |d| d > from && !paused?(d, terms) }
      (@balance / parts).floor.to_d
    when "custom"
      # Scaled to what was actually lent
      planned = custom_repayments(terms)[to] || 0
      [(planned * @drawn / LoanTerms.cents(terms.dig("principal", "face_value"))).floor.to_d, @balance].min
    else 0.to_d
    end
  end

  def custom_repayments(terms)
    return {} unless terms.dig("repayment", "type") == "custom"

    Array(terms.dig("repayment", "dates")).to_h { |r| [LoanTerms.date(r["on"]), LoanTerms.cents(r["amount"])] }
  end

  # Fees are for the whole loan, so they scale with nothing: due once, when the loan is issued
  def upfront_fee
    fee = LoanTerms.cents(@terms.dig("fees", "upfront"))
    return [] unless fee.positive? && (@from.nil? || @issue > @from)

    [Line.new(period_from: @issue, period_to: @issue, due_on: working_day(@issue), interest: 0.to_d, principal: 0.to_d, fee: fee.to_d, pik: 0.to_d, estimated: false, waiting: false)]
  end

  def exit_fee(to)
    return 0.to_d unless to == @maturity

    fee = LoanTerms.cents(@terms.dig("fees", "exit")).to_d
    premium = @terms["redemption_premium"].to_h
    case premium["type"]
    when "amount" then fee + LoanTerms.cents(premium["value"])
    when "pct" then fee + (@drawn * LoanTerms.number(premium["value"]) / 100).round
    else fee
    end
  end

  # The premium that brings the yearly return to the target: the shortfall today, grown to maturity
  def premium_for_return
    premium = @terms["redemption_premium"].to_h
    # Already paid at maturity: nothing left to add it to
    return unless premium["type"] == "irr" && @lines.last&.period_to == @maturity

    target = LoanTerms.number(premium["value"]) / 100
    # Payments already fixed count towards the return, as well as those to come
    flows = LoanReturn.flows(@terms, @draws, @kept + @lines) + @repayments
    last = @lines.last
    short = -flows.sum { |on, amount| amount.to_f * ((1 + target.to_f)**((last.due_on - on).to_i / 365.0)) }
    last.fee += short.round if short.positive?
  end

  # E9: weekends only; bank holidays come later
  def working_day(date)
    return date unless @terms["weekend_rule"] == "next_working_day"

    date += 1 while date.on_weekend?
    date
  end
end
