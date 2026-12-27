# frozen_string_literal: true

# Investors and their classes: do the shares add up to 100%, has every class its settings, and is the fund set to work out only a few investors.
class FormulaPeopleChecks < FormulaFinding::Check
  # Shares are stored rounded
  NEAR = BigDecimal("0.01")
  FEW = 0.5
  RATES = { "management_fee" => 0, "carry" => 1 }.freeze

  private

  def find = [shares, no_settings, nil_rates, test_list, few_reached]

  def shares
    total = data.folios.sum { |folio| folio.share.to_d }
    largest = data.folios.max_by { |folio| folio.share.to_d }
    return clean!("the fund has no investors yet") unless largest
    return clean!("the #{data.folios.size} investors' shares add up to 100%; the largest is #{largest.investor}, #{percent(largest.share)}") if (total - 100).abs <= NEAR

    finding("investors' shares", "problem", "The #{data.folios.size} investors' shares add up to #{percent(total)}, not 100%.", rules: book.running.select { |rule| rule.text.calls?("percentage") },
                                                                                                                                affects: "costs and values shared by percentage are shared #{total < 100 ? 'only in part' : 'more than once'}", todo: "Ask CapHive support to work the shares out again")
  end

  def percent(number) = "#{number.to_d.round(2).to_s('F').sub(/\.?0+\z/, '')}%"

  # A rule that reads a class setting raises when the class has none, unless it asks first
  def no_settings
    without = data.folios.group_by { |folio| folio.unit_class.to_s }.reject { |name, _| data.classes.key?(name) }
    reading = book.running.select { |rule| rule.text.calls?("fund_unit_setting") || rule.text.mentions?(/\bfund_unit_setting\b/) }
    return clean!("no rule reads a class setting") if reading.empty?

    asks, stops = reading.partition { |rule| rule.text.conditions.any? { |test| test.include?("fund_unit_setting") } || rule.text.mentions?(/fund_unit_setting&\./) }
    what_if = "for a class with no settings #{stops.any? ? "the run stops at #{listed(stops.map(&:name), 3)}" : "#{listed(asks.map(&:name), 3)} charges nothing, with no warning"}; with a rate left at nil it charges nothing, with no warning"
    return clean!("every class in use has settings (#{data.classes.keys.sort.to_sentence}). Before opening a new class set its rates: #{what_if}") if without.empty?

    finding("classes without settings", stops.any? ? "problem" : "check", "#{without.map { |name, folios| "#{name.presence || 'No class'} (#{count(folios.size, 'investor')})" }.to_sentence} has no settings.",
            rules: stops.presence || asks, affects: stops.any? ? "the run stops at the first of these investors" : "they are charged nothing, with no warning", todo: "Add the class and its rates under the fund's unit settings")
  end

  # The sponsor's own class is meant to pay nothing
  def nil_rates
    used = data.folios.map(&:unit_class).uniq
    found = RATES.flat_map do |rate, place|
      reading = book.running.select { |rule| rule.text.calls?(rate) }
      next [] if reading.empty?

      clean!("#{listed(reading.map(&:name))} #{reading.one? ? 'reads' : 'read'} the #{rate.humanize.downcase} rate from the investor's class: it is not typed in")

      data.classes.select { |name, rates| used.include?(name) && rates[place].to_d.zero? }.map { |name, rates| [name, rate.humanize.downcase, rates.last] }
    end
    others = found.reject(&:last)
    clean!("#{found.select(&:last).map(&:first).uniq.to_sentence} is the sponsor's class, charged 0% on purpose") if found.any?(&:last)
    return [] if others.empty?

    finding("classes with a nil rate", "note", "#{others.group_by(&:first).map { |name, rows| "#{name} has no #{rows.map(&:second).to_sentence(two_words_connector: ' or ')}" }.to_sentence}.",
            affects: count(data.folios.count { |folio| others.map(&:first).include?(folio.unit_class) }, "investor"), todo: "Nothing, if that is what was agreed")
  end

  def test_list
    return clean!("the fund is not limited to a test list of investors") if data.test_list.empty?

    finding("limited to a test list", "problem", "The fund is set to work out only #{count(data.test_list.size, 'test investor')} of #{data.folios.size}.", affects: "the others get no entries at all",
                                                                                                                                                            todo: "Clear the test list on the fund before a real run")
  end

  # A sample run works out three investors and removes the others' entries of the period
  def few_reached
    period = data.last_period
    return [] if period.nil? || data.test_list.any?

    due = data.folios_in(period).size
    reached = data.entries(period.dates).optimizer_hints(FormulaCheckData::BY_DAY).not_cumulative.where.not(capital_commitment_id: nil).distinct.count(:capital_commitment_id)
    return [] unless reached.between?(1, (due * FEW).ceil - 1)

    finding("few investors reached", "problem", "Only #{reached} of #{due} investors have entries for #{data.period_words(period.dates)}. It may have been a sample run.", sure: :likely,
                                                                                                                                                                           affects: "the other investors have no figures for that period", todo: "Run the period again for everyone")
  end
end
