# frozen_string_literal: true

# How much of what we hold is in companies that are losing money, behind budget, or have not reported (value_by_kpi_result).
#
# Why it exists (Dec 27, 2026): "how much of our value sits in loss-making companies" took a KPI lookup, a holdings lookup and an addition that no
# assistant may do. "Six of thirteen companies have reported" also says little: they may be 86% of the money or 10%.
#
# Three tests, each of which puts every company held into one group, so that the shares of one test add up to 100%:
#   profit      EBITDA for the period most companies have reported: a loss, or not
#   budget      Revenue for that period against its budget: below, or not
#   reporting   whether there is an approved figure for that period at all
# What is not known is a group of its own and never counted as good news. Values are today's, from PortfolioHoldingFigures; currencies are never added.
class PortfolioValueByResult < PortfolioCompanyReading
  TESTS = %w[profit budget reporting].freeze
  NO_FIGURE = "no approved figure for the period"

  # @param test [String, nil] one of TESTS; all three when left out
  def initialize(test: nil, **)
    super(**)
    @test = test.presence
  end

  private

  def rows
    raise Refused, "The firm does not use KPIs, so there is nothing to set the value against." unless kpis_open?

    @budget = kpi_rows(compare_with: "budget")
    @waiting = unapproved_figures
    held = @companies.keys.select { |id| held(id).any? }
    raise Refused, "Nothing is held in these companies today." if held.empty?

    value_by_currency(held).flat_map { |currency, values| [whole(currency, values), *tests.flat_map { |test| groups(test, currency, values) }] }
  end

  def tests = @test ? [@test] : TESTS

  # currency => { company id => its value in cents }. A company held by a rupee fund and a dollar fund is in both
  def value_by_currency(ids)
    ids.each_with_object({}) do |id, found|
      held(id).group_by { |holding| @figures.currency(holding) }.each do |currency, same|
        (found[currency] ||= {})[id] = same.sum { |holding| @figures.at(@today)[holding.id].fmv }
      end
    end
  end

  def whole(currency, values)
    row("all", "everything held", currency, values, values)
  end

  # Largest share first, what is not known last
  def groups(test, currency, values)
    found = values.group_by { |id, _value| send(:"#{test}_of", id) }
    found.sort_by { |result, same| [result == NO_FIGURE ? 1 : 0, -same.sum(&:last)] }.map { |result, same| row(test, result, currency, same.to_h, values) }
  end

  def row(test, result, currency, group, values)
    total = values.values.sum
    ids = group.keys.sort_by { |id| [-group[id], @companies[id]] }
    { test:, result:, currency:, fmv: major(group.values.sum), share_of_value_percent: share(group.values.sum, total), company_count: ids.size,
      # Each company's own share, so that a group can be explained without another lookup
      portfolio_companies: ids.map { |id| "#{@companies[id]} #{share(group[id], total) || 'no'}%" }.join("; "), figures_to: (period if test != "all"),
      note: [unpriced_note(ids), (why(test, ids) if test != "all")].compact.join(" ").presence }
  end

  def share(part, total) = total.positive? ? (part.to_d / total * 100).round(1).to_f : nil

  # ---- The tests. Each answers for one company, from the figures of the period most companies have reported ---------------------------

  def profit_of(id)
    row = figure_for(id, "EBITDA")
    return NO_FIGURE unless row

    row[:value].to_d.negative? ? "loss making (EBITDA below zero)" : "not loss making"
  end

  def budget_of(id)
    row = figure_for(id, "Revenue")
    return NO_FIGURE unless row
    return "no budget to set it against" unless row[:compared_value]

    row[:value].to_d < row[:compared_value].to_d ? "revenue below budget" : "revenue at or above budget"
  end

  def reporting_of(id)
    return "approved figures for the period" if figure_for(id, "Revenue") || figure_for(id, "EBITDA")
    return "sent, not approved yet" if waiting?(id)

    reads_any?(id) ? "nothing sent for the period" : "no KPIs on record"
  end

  # The row when it can be judged: a value, of the period the others are at, in a unit that is not in doubt
  def figure_for(id, name)
    row = @budget[[id, name]]
    row if row && row[:value] && !row[:unit_doubtful] && !behind_the_others?(row)
  end

  # Its figure for this period is in and waiting; one for an older period is not what is asked about
  def waiting?(id) = @waiting[id] && period && (@waiting[id].to_date - Date.iso8601(period)).to_i > -SAME_PERIOD_DAYS

  # Whether this company has ever had an approved Revenue or EBITDA, or sent one
  def reads_any?(id) = @waiting.key?(id) || companies_with_kpis.include?(id)

  # Every company in one query
  def companies_with_kpis
    @companies_with_kpis ||= Pundit.policy_scope(@user, Kpi).actuals.where(portfolio_company_id: @companies.keys).unscope(:order).distinct.pluck(:portfolio_company_id).to_set
  end

  # The period end most companies' figures are for
  def period
    @period ||= @budget.values.filter_map { |row| row[:as_of_date] if row[:value] }.tally.max_by { |date, n| [n, date] }&.first
  end

  # Nothing valued is not worth nothing: the share is of what has a price
  def unpriced_note(ids)
    without = ids.select { |id| held(id).any? { |holding| @figures.at(@today)[holding.id].unpriced } }
    "Counted at nothing for want of a price: #{names(without)}." if without.any?
  end

  # What the figures behind the group say, for the groups that need explaining
  def why(test, ids)
    kpi = kpi_of(test)
    # Four companies with no such KPI are one line, not the same sentence four times
    never, others = ids.partition { |id| @budget[[id, kpi]].then { |row| row.nil? || row[:note].to_s.include?("not on record") } }
    words = others.filter_map { |id| reason(test, kpi, id) }
    [("#{words.join('; ').delete_suffix('.')}." if words.any?), ("No #{kpi} is on record for #{names(never)}." if never.any?)].compact.join(" ").presence
  end

  def kpi_of(test) = test == "budget" ? "Revenue" : "EBITDA"

  def reason(test, kpi, id)
    row = @budget[[id, kpi]]
    name = @companies[id].delete_suffix(".")
    unless figure_for(id, kpi)
      return "#{name}: the recorded unit looks wrong" if row[:unit_doubtful]
      # An older quarter, or the comparison's own words: when it last reported, or that a figure is waiting
      return "#{name}: the latest approved is #{number(row[:value])} #{row[:unit]} to #{day(row[:as_of_date])}#{', and a newer one is not approved yet' if waiting?(id)}" if row[:value]

      return "#{name}: #{row[:note].to_s.delete_suffix('.')}"
    end
    return "#{name} #{number(row[:value])} #{row[:unit]}" if test == "profit" && row[:value].to_d.negative?

    "#{name} #{number(row[:value])} against #{number(row[:compared_value])} #{row[:unit]}" if test == "budget" && row[:compared_value]
  end

  def names(ids) = ids.map { |id| @companies[id] }.to_sentence.delete_suffix(".")
end
