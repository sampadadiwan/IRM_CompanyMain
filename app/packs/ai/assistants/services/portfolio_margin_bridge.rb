# frozen_string_literal: true

# Which cost line moved a margin, in points of revenue (explain_margin_change).
#
# "Why did Tandoor's EBITDA margin fall 3 points?" needs each cost as a share of revenue, then and now. The lines between the ones a company reports
# are worked out as what is left:
#   its cost of goods          reported
#   other direct costs         revenue less cost of goods less contribution
#   overheads                  contribution less EBITDA
#   interest, depreciation...  EBITDA less PAT, for the PAT margin
# The points of the lines add up to the change in the margin. It says which line moved and never why: the reason is in the papers, if anywhere.
class PortfolioMarginBridge
  MEASURES = %w[EBITDA PAT].freeze
  COMPARISONS = %w[year_ago previous budget].freeze
  AGAINST = { "year_ago" => "a year earlier", "previous" => "the period before", "budget" => "budget" }.freeze
  # Below this many points a worked-out line is rounding, not a cost
  NOTHING = 0.02

  def initialize(user:, portfolio_company_id:, measure: nil, compare_with: nil, as_of: nil)
    @user = user
    @company_id = portfolio_company_id
    @measure = measure.presence || "EBITDA"
    @compare_with = compare_with.presence || "year_ago"
    @as_of = as_of.presence
  end

  # @return [Array<Hash>, Hash] the margin first, then the lines that moved it, most points lost first; or { error: }
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return [] unless Pundit.policy(@user, Kpi).index?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    found = read
    return found if found.is_a?(Hash) && found[:error]

    @rows = found
    margin = pair("#{@measure} margin")
    return { error: "#{@company.investor_name}'s #{@measure} margin cannot be set against #{AGAINST.fetch(@compare_with)}. #{reason}".strip } unless margin

    steps = lines(margin)
    return { error: "#{@company.investor_name} reports no cost line between revenue and #{@measure} for both periods, so what moved the margin cannot be split." } if steps.empty?

    [total(margin), *steps.sort_by { |step| step[:points] }]
  end

  private

  # One read, by the comparison lookup: approved figures, the period most used, and the right period to set them against
  # @return [Hash] asked name => its row, or { error: }
  def read
    costs = PortfolioKpiFormula::COST_NAMES
    kpis = ["Revenue", *costs, *costs.map { |name| "#{name} % of Revenue" }, "Contribution margin", "EBITDA margin", "PAT margin"]
    comparison = PortfolioKpiComparison.new(user: @user, kpis:, portfolio_company_ids: [@company.id], compare_with: @compare_with, as_of: @as_of, skip_unknown: true)
    rows = comparison.call
    return rows if rows.is_a?(Hash)

    by_name = rows.index_by { |row| row[:name] }
    comparison.labels.transform_values { |label| by_name[label] }.compact
  end

  # @return [Array(Float, Float), nil] a share of revenue before and now. Both must be there, and of the period the margin is for
  def pair(asked)
    row = @rows[asked]
    return if row.nil? || row[:value].nil? || row[:compared_value].nil? || row[:unit_doubtful]
    return if asked != "#{@measure} margin" && row[:as_of] != @rows["#{@measure} margin"]&.dig(:as_of)

    [row[:compared_value], row[:value]]
  end

  def reason = @rows["#{@measure} margin"]&.dig(:note) || "It does not report what the margin needs."

  # Down from the whole of revenue: what each line takes, until the margin asked about is what is left
  def lines(margin)
    left = [100.0, 100.0]
    steps = []
    cost_name = PortfolioKpiFormula::COST_NAMES.find { |name| pair("#{name} % of Revenue") }
    if cost_name
      # Stored as a minus by some firms: a cost all the same
      cost = pair("#{cost_name} % of Revenue").map(&:abs)
      steps << step(@rows.dig(cost_name, :reported_name) || cost_name, cost, "reported")
      left = less(left, cost)
    end
    if (contribution = pair("Contribution margin"))
      other = less(left, contribution)
      steps << step(cost_name ? "Other direct costs" : "Direct costs", other, "worked out: what is left between the reported lines") if other.any? { |share| share.abs > NOTHING }
      left = contribution
    end
    return [] if steps.empty?

    ebitda = pair("EBITDA margin")
    if ebitda
      steps << step(contribution ? "Overheads" : "All other operating costs", less(left, ebitda), "worked out: what is left down to EBITDA")
      left = ebitda
    end
    steps << step(ebitda ? "Interest, depreciation, tax and other" : "All other costs", less(left, margin), "worked out: what is left down to PAT") if @measure == "PAT"
    steps
  end

  def less(from, taken) = from.zip(taken).map { |whole, part| whole - part }

  # A cost that takes more of revenue than before takes points off the margin
  def step(line, shares, how)
    before, now = shares
    row(line, before, now, before - now).merge(row_type: "line", how:, note: nil)
  end

  def total(margin)
    revenue = @rows["Revenue"]
    row("#{@measure} margin", *margin, margin.last - margin.first).merge(
      row_type: "margin", revenue: revenue&.dig(:value), revenue_before: revenue&.dig(:compared_value), revenue_unit: revenue&.dig(:unit),
      note: ["Each line is a share of revenue, and their points add up to this change. This is which line moved, not why.", @rows["#{@measure} margin"][:note]].compact.join(" ")
    )
  end

  # Every row has every key: the table's columns are read from the first row
  def row(line, before, now, points)
    margin = @rows["#{@measure} margin"]
    { row_type: nil, portfolio_company: @company.investor_name, portfolio_company_id: @company.id, line:, as_of: margin[:as_of_date], compared_with: AGAINST.fetch(@compare_with),
      compared_as_of: margin[:compared_as_of_date], percent_of_revenue_before: before.round(2), percent_of_revenue_now: now.round(2), points: points.round(2), how: nil,
      revenue: nil, revenue_before: nil, revenue_unit: nil, note: nil, view_link: "/investors/#{@company.id}" }
  end
end
