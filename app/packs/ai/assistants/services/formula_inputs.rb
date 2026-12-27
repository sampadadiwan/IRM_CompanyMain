# frozen_string_literal: true

# View inputs: what a run for a period would work from. What is usually typed and whether it is in, valuations and exchange rates with their dates,
# class settings, opening figures, and money the rules would count although nobody has approved or verified it.
class FormulaInputs
  # Earlier periods looked at for what is usual
  PERIODS = 8
  USUAL = 0.5

  # @param period_end [Date, nil] the last day of the run; the next period when left out
  def initialize(data, period_end: nil)
    @data = data
    @period = data.next_period(period_end)
  end

  def call
    rows = typed_rows + valuation_rows + rate_rows + class_rows + call_rows + payment_rows
    open = rows.count { |row| row[:state] != "in" }
    { period: data.period_words(@period.dates), period_over: @period.to < data.today, already_run: data.periods.any? { |period| period.to == @period.to } || nil,
      overall: "#{open.zero? ? 'everything the rules read is in' : "#{open} of #{rows.size} things to look at before the run"}#{"; the period is not over until #{data.date(@period.to)}" if @period.to >= data.today}",
      rows: rows, remember: "Whether a typed amount is right is not checked." }.compact
  end

  private

  attr_reader :data

  def book = data.book
  def row(input, state, detail, amount: nil, todo: nil, rules: []) = { input:, state:, detail:, amount:, used_by: FormulaFinding.listed(rules.map(&:name), 3), what_to_do: todo }

  # ---- Typed entries -----------------------------------------------------------------------------------------------------------------------

  # Only what a rule shares out. A line nobody shares is a matter for coverage
  def typed_rows
    return [row("typed entries", "in", "no rule reads costs typed for the fund, so nothing has to be typed")] if book.running.none?(&:shares_typed?)

    now = typed_in(@period.dates)
    lines = usual.map { |line, times| typed_row(line, times, now[line]) }
    extra = now.except(*usual.keys).map { |(type, name), cents| row(name, "in", "typed as #{type}, not a usual one", amount: data.money(cents), rules: sharers(type, name)) }
    return [row("typed entries", "nothing usual", "no cost or income has been typed regularly, so what is missing cannot be told")] if lines.empty? && extra.empty?

    lines + extra
  end

  def typed_row(line, times, cents)
    type, name = line
    often = times.size == past.size ? "typed for each of the last #{times.size} periods" : "typed for #{times.size} of the last #{past.size} periods"
    often = "typed for the same period last year" if times.size < past.size * USUAL
    return row(name, "in", often, amount: data.money(cents), rules: sharers(type, name)) if cents

    row(name, "not typed yet", "#{often}, as #{type}", todo: "Type it before the run, or leave it if there is none this time", rules: sharers(type, name))
  end

  def sharers(type, name) = data.sharers(FormulaCheckData::Typed.new(type, name))

  # { [type, name] => the earlier periods it was typed for }: half of them or more, or the same period a year before
  def usual
    @usual ||= begin
      found = Hash.new { |hash, key| hash[key] = [] }
      if past.any?
        data.typed_entries(past.last.from..past.first.to).distinct.pluck(:entry_type, :name, :reporting_date).each do |type, name, day|
          period = past.find { |one| one.dates.cover?(day.to_date) }
          found[[type, name]] |= [period] if period
        end
      end
      found.select { |(type, name), times| sharers(type, name).any? && (times.size >= past.size * USUAL || times.any? { |period| period.to == @period.to.prev_year.end_of_month || period.to == @period.to.prev_year }) }
    end
  end

  def past = @past ||= data.periods.select { |period| period.to < @period.from }.uniq(&:to).first(PERIODS)
  def typed_in(dates) = data.typed_rows(dates).select { |line| data.sharers(line).any? }.to_h { |line| [[line.type, line.name], line.cents] }

  # ---- Prices, rates and classes -----------------------------------------------------------------------------------------------------------

  def market = @market ||= FormulaMarketData.new(data, @period)

  def valuation_rows
    return [] if market.held.empty?

    old = market.old_valuations
    fresh = market.valued_in_period
    said = fresh.any? ? "#{fresh.size} of #{market.held.size} companies held have a valuation in the period" : "none of the #{market.held.size} companies held has a valuation after #{data.date(@period.from - 1)}, so the run would use the older ones"
    last = market.held.filter_map(&:last).max
    rows = [row("valuations", fresh.size == market.held.size ? "in" : "older ones would be used", "#{said}#{"; the newest is of #{data.date(last)}" if last}", todo: ("Add valuations for the period end" if fresh.size < market.held.size))]
    rows << row("valuations that are old", "old", "#{market.valuation_words(old)}. #{market.day_limit_words}", todo: "Add a valuation before the run") if old.any?
    rows
  end

  def rate_rows
    market.pairs.map do |pair|
      state = pair.old ? "old" : "in"
      state = "missing" if pair.last.nil?
      row("exchange rate #{pair.from} to #{pair.to}", state, "#{pair.words}; needed by #{pair.needed_by.first(3).to_sentence}", todo: ("Add the rate" unless state == "in"))
    end
  end

  def class_rows
    used = data.folios_in(@period).map { |folio| folio.unit_class.to_s }.uniq.sort
    without = used.reject { |name| data.classes.key?(name) }
    return [row("class settings", "in", "every class in use has its rates: #{used.to_sentence}")] if without.empty?

    [row("class settings", "missing", "#{without.map { |name| name.presence || 'investors with no class' }.to_sentence} has no settings", todo: "Add the class and its rates before the run")]
  end

  # ---- Money ---------------------------------------------------------------------------------------------------------------------------------

  def money = @money ||= FormulaMoneyCounted.new(data, @period)

  def call_rows
    rules = money.rules_counting_calls
    return [] if rules.empty?

    waiting = money.calls_not_approved
    return [row("calls not approved", "in", "every call dated by the last day is approved", rules:)] if waiting.empty?

    [row("calls not approved", "would be counted", "#{money.call_words(waiting)}. The rules count every call dated by the last day, approved or not. With #{waiting.one? ? 'it' : 'them'}, #{data.money(money.called_not_received)} would be called and not received",
         amount: data.money(waiting.sum(&:cents)), rules:, todo: "Approve the call, or move its date, before the run")]
  end

  def payment_rows
    rules = money.rules_counting_payments
    return [] if rules.empty?

    waiting = money.payments_not_verified
    received = "#{data.money(money.received_in_period)} was received since #{data.date(@period.from)}"
    return [row("payments not verified", "in", "every payment recorded is verified; #{received}", rules:)] if waiting.empty?

    [row("payments not verified", "would be counted", "#{money.payment_words(waiting)}. The rules count every payment recorded, verified or not. #{received}#{both(rules)}", amount: data.money(waiting.sum(&:cents)), rules:, todo: "Verify them before the run")]
  end

  # A balance that adds what was called and takes off what was paid does not move when a payment is counted
  def both(rules)
    even = rules & money.rules_counting_calls
    even.any? ? ". #{even.map(&:name).to_sentence} takes off the same amount from what is owed, so it does not move" : ""
  end
end
