# frozen_string_literal: true

# "Which companies should I worry about?" as one ranked list (companies_needing_attention).
#
# Why it exists (Dec 21, 2026): the question took five lookups (budget, last year, reports, holdings, price ages), Jarvis made two of them, and the
# company written down to nothing was left out. The checks are fixed here, so the same question gives the same list.
#
# Five checks, one point each, so the count can be explained:
#   revenue     10% or more below budget, or below the same period last year
#   profit      EBITDA is a loss, or 10% or more below budget or last year
#   reporting   the latest figures are missing, not approved, or a request is unanswered
#   value       worth less than it cost, or nothing
#   price       the price is more than six months old, or there is none
# Ranked by points, then by how much of our money is in the company. These are what the records show: it never says what to do.
class PortfolioAttention < PortfolioCompanyReading
  BEHIND_PERCENT = 10
  OLD_PRICE_MONTHS = 6
  # Companies' quarters may end some days apart and still be the same quarter
  SAME_PERIOD_DAYS = 45
  # The last row, naming the companies with nothing to raise. It is not one of the companies counted
  OTHERS = "others"

  def initialize(user:, limit: nil, **)
    super(user:, **)
    @limit = (limit.presence || 50).to_i.clamp(1, 200)
  end

  private

  def rows
    @kpis_open = kpis_open?
    @budget = kpi_rows(compare_with: "budget")
    @year_ago = kpi_rows(compare_with: "year_ago")
    @requests = open_requests
    @waiting = unapproved_figures
    @prices = @figures.prices_with_previous(@today)
    @total_cost = @figures.at(@today).group_by { |id, _| @figures.currency(@figures.holdings[id]) }.transform_values { |same| same.sum { |_, position| position.cost } }

    built = @companies.map { |id, name| row(id, name) }
    raised, quiet = built.partition { |row| row[:points].positive? }
    raised = raised.sort_by { |row| [-row[:points], -row[:share_of_cost_percent].to_f, row[:portfolio_company]] }
    shown = raised.first(@limit).each.with_index(1).map { |row, rank| { rank: }.merge(row) }
    shown + others(quiet, raised.drop(@limit))
  end

  def row(id, name)
    # One column of reasons, not one for each check: five columns of sentences do not fit the panel
    failed = [revenue(id), profit(id), value(id), price(id), reporting(id)].compact_blank
    { portfolio_company: name, portfolio_company_id: id, points: failed.size, reasons: failed.map { |words| words.delete_suffix(".") }.join("; ").presence, note: nil, **money(id), view_link: "/investors/#{id}", row_type: "company" }
  end

  def others(quiet, left_out)
    words = []
    words << "Nothing to raise: #{quiet.pluck(:portfolio_company).join(', ')}." if quiet.any?
    words << "#{left_out.size} more with fewer points: #{left_out.pluck(:portfolio_company).join(', ')}." if left_out.any?
    return [] if words.empty?

    # How many need attention is the listed ones and these
    [{ portfolio_company: "Other companies", points: nil, reasons: words.join(" "), note: nil, rows_not_listed: left_out.size, row_type: OTHERS }]
  end

  # ---- The checks. Each answers in words with the figures in them, or nil ------------------------------------------------------------

  def revenue(id)
    budget = @budget[[id, "Revenue"]]
    last_year = @year_ago[[id, "Revenue"]]
    parts = [behind(budget, "the budget of"), behind(last_year, "last year's")].compact
    "Revenue #{figure(budget || last_year)}, #{parts.join(' and ')}" if parts.any?
  end

  def profit(id)
    budget = @budget[[id, "EBITDA"]]
    last_year = @year_ago[[id, "EBITDA"]]
    now = budget || last_year
    return if now.nil? || now[:value].nil? || now[:unit_doubtful]

    parts = [behind(budget, "the budget of"), behind(last_year, "last year's")].compact
    return "EBITDA #{figure(now)}, #{parts.join(' and ')}" if parts.any? && !now[:value].to_d.negative?
    return unless now[:value].to_d.negative?

    set_against = { "budget" => budget, "a year earlier" => last_year }.filter_map { |label, row| "#{label} #{number(row[:compared_value])}" if row && row[:compared_value] }
    "An EBITDA loss of #{figure(now, now[:value].to_d.abs)}#{" (#{set_against.join(', ')})" if set_against.any?}"
  end

  def reporting(id)
    # A firm without the KPI screens cannot be told that its companies have not reported
    return unless @kpis_open

    row = @budget[[id, "Revenue"]] || @budget[[id, "EBITDA"]]
    words = []
    if row.nil?
      words << (kpi_there?("Revenue") || kpi_there?("EBITDA") ? "No Revenue or EBITDA is on record." : "No KPI called Revenue or EBITDA is reported here.")
    elsif row[:value].nil? || behind_the_others?(row)
      # The comparison already says why there is no figure: not approved yet, last sent in March, never sent
      words << (row[:value] && row[:note].blank? ? "The latest figures are to #{day(row[:as_of_date])}." : row[:note])
    elsif @waiting[id] && @waiting[id].iso8601 > row[:as_of_date]
      words << "Figures to #{day(@waiting[id])} are in but not approved yet."
    end
    @requests.fetch(id, []).each { |as_of, asked, due| words << owed(as_of, asked, due) }
    words.compact.join(" ")
  end

  # Late is only said of a report with a due date
  def owed(as_of, asked, due)
    return "Figures to #{day(as_of)} were due on #{day(due)}, #{(@today - due).to_i} days late." if due && due < @today

    "Figures to #{day(as_of)} were asked for #{(@today - asked).to_i} days ago, nothing back."
  end

  def value(id)
    positions = positions_of(id)
    cost = positions.sum(&:cost)
    # No price is not a low price: that is the check below
    return if cost.zero? || positions.any?(&:unpriced)

    fmv = positions.sum(&:fmv)
    return "Valued at nothing" if fmv.zero?

    # Funds in different currencies are never added: each fund's own shows it
    return if currencies(id).many?

    "Worth #{number(((cost - fmv) / cost * 100).round(1))}% less than it cost" if fmv < cost
  end

  def price(id)
    held(id).filter_map do |holding|
      latest = @prices[holding.id]&.first
      next "No price is recorded" if latest.nil?
      next unless latest.date < (@today << OLD_PRICE_MONTHS)

      "#{latest.source == 'cost' ? 'Still at the price paid on' : 'Last valued on'} #{day(latest.date)}, #{(@today - latest.date).to_i} days ago"
    end.uniq.join("; ")
  end

  # ---- Reading --------------------------------------------------------------------------------------------------------------------

  # "18% below the budget of 34.94 crores"
  def behind(row, against)
    return if row.nil? || row[:value].nil? || row[:compared_value].nil? || row[:unit_doubtful]

    now = row[:value].to_d
    base = row[:compared_value].to_d
    gap = base - now
    return unless base.positive? && now >= 0 && gap / base * 100 >= BEHIND_PERCENT

    "#{number((gap / base * 100).round(1))}% below #{against} #{number(base)}#{" #{row[:unit]}" unless %w[number units].include?(row[:unit])}"
  end

  # "28.64 crores to 30/09/2026"
  def figure(row, amount = row[:value]) = "#{number(amount)} #{row[:unit] unless %w[number units].include?(row[:unit])} to #{day(row[:as_of_date])}".squish

  # An older quarter standing in for the one the others have reported
  def behind_the_others?(row)
    # The quarter most companies are at, not the first one to send the next
    @newest ||= @budget.values.filter_map { |other| other[:as_of_date] if other[:value] }.tally.max_by { |date, n| [n, date] }.first
    (Date.iso8601(@newest) - Date.iso8601(row[:as_of_date])).to_i > SAME_PERIOD_DAYS
  end

  # company id => the newest date with figures nobody has approved yet. Every company in one query
  def unapproved_figures
    return {} unless @kpis_open

    Pundit.policy_scope(@user, Kpi).unapproved.actuals.where(portfolio_company_id: @companies.keys).unscope(:order)
          .joins(:kpi_report).group(:portfolio_company_id).maximum("kpi_reports.as_of")
  end

  # company id => [[as of, asked on, due on]], the unanswered requests for actual figures, newest first. Every company in one query
  def open_requests
    return {} unless Pundit.policy(@user, KpiReport).index?

    # One whose figures are in already is not owed, whatever its request still says
    Pundit.policy_scope(@user, KpiReport).actuals.where(portfolio_company_id: @companies.keys).owed.where.not(link_sent_at: nil)
          .unscope(:order).order(as_of: :desc).pluck(:portfolio_company_id, :as_of, :link_sent_at, :due_on)
          .group_by(&:first).transform_values { |list| list.map { |_id, as_of, asked, due| [as_of, asked.to_date, due] } }
  end

  def currencies(id) = holdings_of.fetch(id, []).map { |holding| @figures.currency(holding) }.uniq

  # What is in it and what it is worth. Held by funds in two currencies there is no one amount to give
  def money(id)
    positions = positions_of(id)
    return {} if positions.empty?
    return { note: "Held by funds in different currencies: use compare_portfolio_holdings for the amounts." } if currencies(id).many?

    cost = positions.sum(&:cost)
    total = @total_cost.fetch(currencies(id).first, 0)
    { currency: currencies(id).first, cost_of_remaining: major(cost), fmv: (major(positions.sum(&:fmv)) unless positions.any?(&:unpriced)),
      share_of_cost_percent: (total.positive? ? (cost / total * 100).round(1).to_f : nil) }
  end
end
