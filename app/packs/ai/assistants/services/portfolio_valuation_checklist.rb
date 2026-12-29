# frozen_string_literal: true

# What is still to do before a quarter's valuations are closed: view marks, read as a checklist (compare_portfolio_holdings, view checklist).
#
# Why it exists (Dec 27, 2026): "which holdings still need a December value?" was answered from the age of the price, and a price from 30
# September looks fresh in October. Here each holding is asked five plain questions about ONE quarter end:
#   valued_for_quarter   is there a valuation dated within 15 days before the quarter end (or on it)?
#   at cost              has it only ever been carried at what was paid?
#   old                  is the price more than six months old on that day?
#   moved a lot          did the price move by a fifth or more against the valuation before it?
#   reason_on_file       when it moved a lot: is a reason to be found in the papers of that period?
#
# The price itself, its date, source and change are view marks', unchanged. Papers are only searched for a sentence that gives a reason beside the
# valuation. Their words are not returned, only the paper's name: find_in_company_documents reads them out.
class PortfolioValuationChecklist < PortfolioHoldingComparison
  include AssistantDocumentAccess

  VIEW = "checklist"
  DAYS_BEFORE = 15
  OLD_MONTHS = 6
  BIG_MOVE = 20
  # Reading a PDF takes up to half a second: the largest moves first, and what was not read is said
  MAX_PAPERS = 12
  # How many are looked at to find those
  MAX_FILED = 200
  # How the answer to "is there a reason?" begins when there is none, and when the papers were not read
  NONE = "none"
  NOT_LOOKED = "not looked for"
  VALUATION = /\b(valuations?|valued|fair value|carrying value|marked? (up|down)|written? (off|down)|write-?(off|down)|impair)/i
  BECAUSE = /\b(because|due to|owing to|on account of|as a result of|reflect(s|ing)?|driven by|following|given the|in view of|after the)\b/i

  Paper = Struct.new(:company_id, :name, :reason, :read, keyword_init: true)

  def initialize(view: nil, **) = super(view: "marks", **)

  # @return [Array<Hash>, Hash] most to do first, then a total row for each currency
  def call
    rows = super
    return rows if rows.is_a?(Hash)

    totals, lines = rows.partition { |row| row[:row_type] == TOTAL }
    # Counted before the limit cut the list
    totals.each { |total| total[:note] = [counts(total[:currency]), total[:note]].compact.join(" ").presence }
    # One holding in a currency has no total row to carry the counts: its own row says it all
    [*lines, *totals]
  end

  private

  # The quarter end asked about; today when that day has not come yet, because nothing can be valued ahead
  def check_dates
    today = Time.zone.today
    @quarter_end = @as_of ? PortfolioCompanyReading.whole_date(@as_of) : today.end_of_quarter
    raise Refused, "from is not for view checklist: pass as_of, the quarter end." if @from
    raise Refused, "as_of must be a quarter end, such as 2026-09-30." unless @quarter_end == @quarter_end.end_of_quarter
    raise Refused, "That quarter has not begun." if @quarter_end.beginning_of_quarter > today

    @as_of = (@quarter_end.iso8601 if @quarter_end < today)
    super
  end

  def check_combination
    raise Refused, "view checklist is one row for each holding: leave by out." if @by != "holding"
    raise Refused, "view checklist does not take price_older_than_months or a what-if." if @older_than || what_if?
  end

  def marks_columns(group)
    marks = super
    return marks.merge(blank_checks) unless group.one

    price, = prices[group.one.id]
    moved = moved?(marks, price)
    checks = { quarter_end: @quarter_end.iso8601, valued_for_quarter: valued?(group.one), to_do: to_do(group.one, marks, price, moved), reason_on_file: (reason(group.one) if moved) }
    (@checked ||= {})[group.one.id] = [group.currency, checks, marks]
    marks.merge(checks)
  end

  def blank_checks = %i[quarter_end valued_for_quarter to_do reason_on_file].index_with(nil)

  # A purchase price is what was paid, whatever its date; and a purchase made after the valuation does not undo it
  def valued?(holding) = @figures.valued_in?(holding, (@quarter_end - DAYS_BEFORE)..@to)

  # What somebody paid is not a valuation that moved, so no reason is owed for it
  def moved?(marks, price) = price && price.source != "cost" && marks[:price_change_percent].to_f.abs >= BIG_MOVE

  def to_do(holding, marks, price, moved)
    words = []
    words << "needs a valuation for #{I18n.l(@quarter_end)}" unless valued?(holding)
    words << at_cost(holding, price) if price&.source == "cost"
    words << "the price is more than six months old" if price && price.date < (@to << OLD_MONTHS)
    words << move_words(marks, price) if moved
    words << "no reason for the move was found" if moved && reason(holding).start_with?(NONE)
    words << "whether the papers give a reason was not looked for" if moved && reason(holding).start_with?(NOT_LOOKED)
    words.join("; ").presence || "nothing"
  end

  def move_words(marks, price)
    on = I18n.l(price.date)
    price.cents.to_d.zero? ? "it was written down to nil on #{on}" : "the price moved #{number(marks[:price_change_percent])}% on #{on} against the valuation before it"
  end

  def at_cost(holding, price)
    return "the latest price is the one a note was turned into shares at, not a valuation" if conversions.include?([holding.fund_id, holding.instrument_id, price.date])

    prices[holding.id].last ? "the latest price is what was paid in a later purchase, not a valuation" : "still at what was paid"
  end

  # A conversion is recorded as a purchase at the agreed price, dated the day the note was bought (CareFirst, 5 July 2026 at 264.16)
  def conversions = @conversions ||= @figures.lots.select(&:converted?).to_set { |lot| [lot.fund_id, lot.investment_instrument_id, lot.investment_date] }

  # Most to do first, then the most money. Asked for in another order, the parent's
  def ranked(rows)
    return super if @sort

    rows.group_by { |built| built[:currency] }.sort_by { |_currency, same| -same.size }.flat_map do |_currency, same|
      same.sort_by { |built| [built[:to_do] == "nothing" ? 1 : 0, -built[:to_do].count(";"), -built[:fmv].to_f] }.each.with_index(1) { |built, place| built[:rank] = place }
    end
  end

  def counts(currency)
    checks = @checked.values.select { |held, *| held == currency }
    missing = checks.count { |_held, check, _marks| !check[:valued_for_quarter] }
    moved = checks.select { |_held, check, _marks| check[:reason_on_file] }
    ["#{missing} of #{checks.size} holdings have no valuation for #{I18n.l(@quarter_end)}.", (moved_words(moved.map { |_held, check, _marks| check[:reason_on_file] }) if moved.any?), not_read].compact.join(" ")
  end

  # "Not looked for" is kept apart from "none found": nobody may be told a reason is missing when the papers were not read
  def moved_words(reasons)
    none, unread = [NONE, NOT_LOOKED].map { |start| reasons.count { |reason| reason.start_with?(start) } }
    parts = [("#{none} of them with no reason found" if none.positive?), ("#{unread} of them not looked into" if unread.positive?)].compact
    "#{reasons.size} of the holdings moved by #{BIG_MOVE}% or more, #{parts.any? ? parts.join(' and ') : 'each with a reason in the papers'}."
  end

  # ---- Is there a reason in the papers? -------------------------------------------------------------------------------------------

  # No column holds a reason: a valuation is a price, a date and at most an attached report
  def reason(holding)
    price, = prices[holding.id]
    return "a report is attached to the valuation: its words have not been read" if with_report.include?(price.id)

    found = papers.select { |paper| paper.company_id == holding.company_id }
    paper = found.find(&:reason)
    return "in #{paper.name}" if paper
    return "#{NOT_LOOKED}: the papers of this company were not all read" if found.any? { |one| !one.read }

    return "#{NONE}: no paper is filed for that period" if found.empty?

    "#{NONE} in its #{found.size} #{'paper'.pluralize(found.size)} for that period"
  end

  # The valuations that have a report attached, among those that moved a lot
  def with_report = @with_report ||= Valuation.where(id: movers.map { |id| prices[id].first.id }).where.not(report_data: [nil, ""]).pluck(:id).to_set

  # Holding ids, largest move first
  def movers
    @movers ||= prices.select { |id, (price, previous)| price && previous && price.source != "cost" && asked_for?(@figures.holdings[id]) && @figures.at(@to)[id]&.units&.positive? && change_percent(previous.cents, price.cents).to_f.abs >= BIG_MOVE }
                      .sort_by { |_id, (price, previous)| -change_percent(previous.cents, price.cents).abs }.map(&:first)
  end

  # The papers filed with the KPI report of the period a price belongs to, for every company that moved: two reads, and the files
  def papers
    @papers ||= begin
      days = movers.group_by { |id| @figures.holdings[id].company_id }.transform_values { |ids| prices[ids.first].first.date }
      reports = reports_near(days)
      scope = Pundit.policy_scope(@user, Document).unscope(:order).where(owner_type: "KpiReport", owner_id: reports.keys).includes(:folder, :owner).order(:id).limit(MAX_FILED)
      # Whether one may be opened is asked of each paper, as on the Documents screen
      open = visible_documents(scope).sort_by { |document| days.keys.index(reports[document.owner_id]) }
      open.each_with_index.map { |document, at| read(document, reports[document.owner_id], at) }
    end
  end

  # KPI report id => company id
  def reports_near(days)
    return {} if days.empty?

    slack = PortfolioCompanyPapers::PERIOD_SLACK
    base = Pundit.policy_scope(@user, KpiReport).unscope(:order)
    days.map { |company, day| base.where(portfolio_company_id: company, as_of: (day - slack)..(day + slack)) }.reduce(:or).pluck(:id, :portfolio_company_id).to_h
  end

  def read(document, company_id, position)
    pages = AssistantDocumentText.call(document) if position < MAX_PAPERS
    Paper.new(company_id:, name: document.name, read: !pages.nil?, reason: pages.to_a.any? { |page| gives_reason?(page) })
  end

  # One sentence with both the valuation and a "because": "up 33% on the previous mark" says how much, and not why
  def gives_reason?(page) = page.to_s.squish.split(/(?<=[.!?])\s+|\s[•·▪]\s/).any? { |sentence| sentence.match?(VALUATION) && sentence.match?(BECAUSE) }

  def not_read
    count = papers.count { |paper| !paper.read }
    "#{count} papers were not read." if count.positive?
  end
end
