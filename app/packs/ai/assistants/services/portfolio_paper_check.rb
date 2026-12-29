# frozen_string_literal: true

# Do a company's papers agree with the figures we hold? (check_papers_against_kpis)
#
# Why it exists (Dec 27, 2026): CareFirst's board notes say 6.05 for March's EBITDA and the KPI on record is 4.84. Nobody finds that by reading
# one or the other. Every figure in the tables of the papers is set against the approved KPI for the same period, and what does not agree is
# listed. What it means is for a person: neither side is called right.
#
# A figure differs when the two are more than 1% apart and further apart than the paper's own rounding.
# Read only. Papers pass DocumentPolicy#show?, KPIs KpiPolicy's scope. One query for the papers, one for the KPIs.
class PortfolioPaperCheck
  TOLERANCE = BigDecimal("0.01")
  # A period end typed a few days off is still that period
  SLACK = 15
  MAX_ROWS = 40
  COMMENT_LENGTH = 200
  # How far apart two figures are when one of them was entered in the wrong unit
  UNIT_STEPS = [100, 1000, 100_000, 1_000_000, 10_000_000].freeze

  # @param as_of [String, nil] only the papers of this period end; without it, the newest papers
  # @param reader [PortfolioPaperReader, nil] one that has read the papers already
  def initialize(user:, portfolio_company_id:, as_of: nil, reader: nil)
    @user = user
    @company_id = portfolio_company_id
    @as_of = as_of.presence
    @reader = reader
  end

  # @return [Array<Hash>, Hash] the summary row first, then what does not agree; or { error: }
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return [] unless Pundit.policy(@user, Kpi).index?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    period_end = PortfolioCompanyReading.whole_date(@as_of) if @as_of
    @reader ||= PortfolioPaperReader.new(user: @user, company: @company, period_end:)
    return { error: nothing_read } if @reader.papers.empty?

    compare
    [summary, *@rows.values.sort_by { |row| order(row) }.first(MAX_ROWS)]
  rescue Date::Error
    { error: "as_of must be a date as YYYY-MM-DD." }
  end

  private

  def nothing_read
    ["No paper filed with a KPI report of #{@company.investor_name}#{" for #{@as_of}" if @as_of} could be read.", @reader.not_read].compact.join(" ")
  end

  def compare
    fiscal_start = KpiDateUtils.resolve_fiscal_year_start_month(@company, @company.entity_id)
    found = @reader.papers.map { |paper| [paper, PortfolioPaperFigures.new(paper, fiscal_start:).call] }
    @without_figures = found.select { |_paper, figures| figures.empty? }.map { |paper, _figures| paper.name }
    load_kpis(found.flat_map { |_paper, figures| figures.map(&:date) })
    # A KPI and a period, counted once however many papers give it
    @compared = Set.new
    @apart = Set.new
    # One row for a KPI, a period and a figure, however many papers repeat it
    @rows = {}
    found.each { |paper, figures| figures.each { |figure| check(paper, figure) } }
  end

  # name => { period end => KPI }, under every name a KPI goes by
  def load_kpis(dates)
    @kpis = Hash.new { |hash, name| hash[name] = {} }
    return if dates.empty?

    period = @reader.papers.map(&:period).tally.max_by(&:last).first
    relation = Pundit.policy_scope(@user, Kpi).actuals.unscope(:order).where(portfolio_company_id: @company.id)
                     .where(kpi_reports: { as_of: (dates.min - SLACK)..(dates.max + SLACK) }).where("LOWER(kpi_reports.period) = ?", period)
                     .where.not(value: nil).includes(:kpi_report, :investor_kpi_mapping)
    # The latest entry stands when a company has two for one period
    relation.sort_by(&:id).each do |kpi|
      mapping = kpi.investor_kpi_mapping
      [kpi.name, mapping&.standard_kpi_name, mapping&.reported_kpi_name].compact_blank.uniq(&:downcase)
                                                                        .each { |name| @kpis[name.downcase][kpi.kpi_report.as_of.to_date] = kpi }
    end
  end

  def check(paper, figure)
    # Not a KPI of this company under any name: nothing to set it against
    return unless @kpis.key?(figure.name.downcase)

    same_name = @kpis[figure.name.downcase]
    kpi = same_name.find { |date, _kpi| (date - figure.date).abs <= SLACK }&.last
    return add(paper, figure, same_name.values.last, "not on record", "We hold no figure for this period.") if kpi.nil?

    # An amount with neither a unit nor a currency could be in anything
    return if kpi.investor_kpi_mapping&.data_type == "money" && !figure.unit_said
    return add(paper, figure, kpi, "not approved", "Our figure for this period is in but not approved yet.") if kpi.unapproved?

    @compared << [kpi.id]
    apart = (figure.amount - kpi.value.to_d).abs
    return if apart <= figure.rounding * 2 || apart <= kpi.value.to_d.abs * TOLERANCE

    @apart << [kpi.id]
    add(paper, figure, kpi, "differs", unit_slip(figure.amount, kpi.value.to_d))
  end

  def add(paper, figure, kpi, status, note)
    row = @rows[[figure.name.downcase, figure.date, figure.written]] ||= build(figure, kpi, status, note).merge(view_link: paper.view_link)
    row[:documents] = [row[:documents], paper.name].compact.join("; ")
  end

  def build(figure, kpi, status, note)
    mapping = kpi.investor_kpi_mapping
    ours = kpi.value.to_d if status == "differs"
    { row_type: "figure", portfolio_company: @company.investor_name, portfolio_company_id: @company.id, kpi: mapping&.standard_kpi_name.presence || kpi.name,
      # The paper's own word, when it is another one
      name_in_paper: (figure.name unless figure.name.casecmp?(mapping&.standard_kpi_name.presence || kpi.name)), as_of: figure.date.iso8601,
      paper_figure: in_unit(figure.amount, mapping), our_figure: (in_unit(ours, mapping) if ours), difference: (in_unit(figure.amount - ours, mapping) if ours),
      difference_percent: (((figure.amount - ours) / ours.abs * 100).round(1).to_f if ours&.nonzero?), unit: KpiUnit.label(mapping) || "number", currency: mapping.try(:currency).presence,
      status:, our_comment: (kpi.notes.to_s.squish.truncate(COMMENT_LENGTH).presence if ours), documents: nil, note:, figures_compared: nil, figures_that_agree: nil,
      figures_that_differ: nil, view_link: nil }
  end

  def in_unit(amount, mapping)
    value = KpiUnit.reported(amount, mapping).to_d
    value.round(value.abs < 1 ? 4 : 2).to_f
  end

  def unit_slip(paper, ours)
    return if paper.zero? || ours.zero?

    ratio = [(paper / ours).abs, (ours / paper).abs].max
    step = UNIT_STEPS.find { |times| ((ratio / times) - 1).abs <= TOLERANCE }
    "One is #{step} times the other: that looks like a unit entered wrongly, not another figure." if step
  end

  def summary
    differ = @apart.size
    build_blank.merge(row_type: "summary", portfolio_company: @company.investor_name, portfolio_company_id: @company.id, status: verdict(differ),
                      documents: @reader.papers.map { |paper| "#{paper.name}#{' (no table of KPIs found in it)' if @without_figures.include?(paper.name)}" }.uniq.join("; "),
                      figures_compared: @compared.size, figures_that_agree: @compared.size - differ, figures_that_differ: differ, note: summary_note)
  end

  def verdict(differ)
    return "nothing could be compared" if @compared.empty?

    return "every figure compared agrees" if differ.zero?

    "#{differ} of the #{@compared.size} figures compared #{differ == 1 ? 'differs' : 'differ'} from ours"
  end

  def summary_note
    words = [@reader.not_read]
    words << "Only the first #{MAX_ROWS} are listed, of #{@rows.size}." if @rows.size > MAX_ROWS
    words.compact.join(" ").presence
  end

  # Every row has every key: the table's columns are read from the first row
  def build_blank
    %i[row_type portfolio_company portfolio_company_id kpi name_in_paper as_of paper_figure our_figure difference difference_percent unit currency status our_comment documents
       note figures_compared figures_that_agree figures_that_differ view_link].index_with(nil)
  end

  # What differs first, the widest apart at the top; then what we do not hold, newest first
  def order(row) = [%w[differs].include?(row[:status]) ? 0 : 1, -row[:difference_percent].to_f.abs, -Date.iso8601(row[:as_of]).jd, row[:kpi]]
end
