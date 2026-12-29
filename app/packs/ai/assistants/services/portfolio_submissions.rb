# frozen_string_literal: true

# What one portfolio company has sent us, period by period: which KPIs, which papers, and what is missing (company_submissions).
#
# Why it exists (Dec 27, 2026): "which papers do we have for September", "what is missing from SkillSprout" and "which KPIs does Meridian not
# send" needed the KPI reports, the figures and the documents set side by side. No lookup did that, and a quarter with no report had no row
# at all, so nobody was told of it.
#
# One row for each period, newest first, then one for the papers that belong to no period (the IC note, annual accounts).
# Read only. Papers are named and linked, never read: find_in_company_documents reads them. Reports, figures and papers each come through the
# user's own policy, and a paper they may not open is neither named nor counted.
#
# A fixed number of queries, however many periods and papers: reports (PortfolioKpiReports), KPI names, other companies' KPI names, papers.
class PortfolioSubmissions
  include PortfolioCompanyPapers

  DEFAULT_PERIODS = 8
  MAX_PERIODS = 13
  # Thirteen quarters beside the thirteen years or the thirty-nine months the same company may also report
  MAX_REPORTS = 60
  MAX_DOCUMENTS = 150
  # A kind of paper is expected once it was filed for this many periods, shown or not: a one-off letter is not missing from the others
  REGULAR = 2
  # What the other companies send is read from their last fifteen months
  PEER_WINDOW = 15.months
  MAX_NEVER_SENT = 12
  # The firm's own name for a KPI, else the company's
  STANDARD_NAME = "COALESCE(NULLIF(investor_kpi_mappings.standard_kpi_name, ''), kpis.name)"

  # @param periods [Integer, nil] how many of the latest periods
  def initialize(user:, portfolio_company_id:, periods: nil)
    @user = user
    @company_id = portfolio_company_id
    @periods = (periods.presence || DEFAULT_PERIODS).to_i.clamp(1, MAX_PERIODS)
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    # The KPI report screens need enable_kpis
    return [] unless Pundit.policy(@user, KpiReport).index?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    load_reports
    load_papers
    return { error: "#{@company.investor_name} has no KPI report and no document you can open." } if @reports.empty? && @papers.empty?

    @dates = shown_dates
    load_names
    rows = @dates.map { |date| period_row(date) }
    mark_first(rows.first) if rows.any?
    [*rows, other_papers].compact
  end

  private

  # ---- What is on record --------------------------------------------------------------------------------------------------------

  # The reports of actual figures by date, in the period the company mostly reports in. Status, dates and counts are list_kpi_reports' own
  def load_reports
    rows = PortfolioKpiReports.new(user: @user).list(portfolio_company_ids: [@company.id], scope: "actuals", limit: MAX_REPORTS).to_a
    # A quarterly company with one yearly report is a quarterly company; as many of each is read as the shorter
    @period = rows.pluck(:period).compact_blank.map(&:downcase).tally.max_by { |period, n| [n, -PortfolioPeriodGaps::MONTHS.fetch(period, 99)] }&.first
    @reports = rows.select { |row| row[:period].to_s.downcase == @period.to_s }.index_by { |row| Date.iso8601(row[:as_of]) }
  end

  def load_papers
    @papers_open = Pundit.policy(@user, Document).index?
    # folder and owner are read by the policy, for each document
    newest = filed_papers.includes(:folder, :owner).order(created_at: :desc, id: :desc).limit(MAX_DOCUMENTS + 1).to_a
    @more = newest.size > MAX_DOCUMENTS
    # One answer for each owner, not one for each paper: three papers share a report
    owners = {}
    @papers = newest.first(MAX_DOCUMENTS).select do |document|
      policy = Pundit.policy(@user, document)
      policy.owner_visibility = owners
      # A leftover import archive is the firm's audit trail, not a paper
      !document.import_archive? && policy.show?
    end
  end

  # The periods to show, newest first: those with a report, those skipped between them, and those that have ended since the last one
  def shown_dates
    dates = @reports.keys.sort
    return [] if dates.empty?

    skipped = dates.each_cons(2).flat_map { |earlier, later| PortfolioPeriodGaps.between(earlier, later, @period) }
    skipped += since(dates.last) if still_held?
    (dates + skipped).sort.reverse.first(@periods)
  end

  # Period ends that have passed since the last report, with nobody having asked for one
  def since(last)
    slack = PortfolioPeriodGaps::MONTHS.fetch(@period.to_s, 0) * PortfolioPeriodGaps::SLACK_DAYS
    PortfolioPeriodGaps.between(last, Time.zone.today + slack + 1, @period)
  end

  # Nothing more is expected of a company that was sold. One we hold no position in at all is not "sold"
  def still_held?
    most = Pundit.policy_scope(@user, AggregatePortfolioInvestment).unscope(:order).where(portfolio_company_id: @company.id).maximum(:quantity)
    most.nil? || most.to_d.positive?
  end

  # Which KPIs each report holds, by the firm's standard name where there is one
  def load_names
    ids = @reports.slice(*@dates).values.pluck(:id)
    found = Pundit.policy_scope(@user, Kpi).unscope(:order).where(kpi_report_id: ids).where.not(value: nil).left_joins(:investor_kpi_mapping)
                  .distinct.pluck(:kpi_report_id, Arel.sql(STANDARD_NAME))
    @names = found.group_by(&:first).transform_values { |pairs| pairs.map(&:last).uniq(&:downcase) }
    @every_name = @names.values.flatten.uniq(&:downcase).sort
  end

  # KPIs at least half of our other companies send and this one never has, in the periods shown
  def never_sent
    return if @every_name.empty?

    others = Pundit.policy_scope(@user, Kpi).unscope(:order).joins(:kpi_report).left_joins(:investor_kpi_mapping)
                   .where(kpi_reports: { tag_list: "Actual", as_of: (Time.zone.today - PEER_WINDOW)..Time.zone.today })
                   .where.not(portfolio_company_id: @company.id)
                   .distinct.pluck(:portfolio_company_id, Arel.sql(STANDARD_NAME))
    companies = others.map(&:first).uniq.size
    # One other company is no custom to be measured against
    return if companies < 2

    senders = others.group_by { |_id, name| name.downcase }.transform_values { |pairs| [pairs.first.last, pairs.map(&:first).uniq.size] }
    own = @every_name.map(&:downcase)
    senders.except(*own).values.select { |_name, n| n * 2 >= companies }.sort_by { |name, n| [-n, name] }
           .first(MAX_NEVER_SENT).map(&:first).join(", ").presence
  end

  # ---- The rows ----------------------------------------------------------------------------------------------------------------

  def period_row(date)
    report = @reports[date]
    papers = papers_for(date)
    # Every row has every key: the table's columns are read from the first row
    { portfolio_company: @company.investor_name, portfolio_company_id: @company.id, row_type: "period", as_of: date.iso8601, period: @period,
      figures: figures_words(report), kpis_approved: report&.fetch(:kpis_approved), kpis_waiting_for_approval: report&.fetch(:kpis_waiting_for_approval),
      kpis_missing: missing_kpis(report), kpis_never_sent: nil, requested_on: report&.fetch(:requested_on), submitted_on: report&.fetch(:submitted_on),
      days_after_period_end: report&.fetch(:days_after_period_end), papers: papers.map(&:name).join("; ").presence, papers_missing: missing_papers(papers),
      papers_filed_on: papers.map { |paper| paper.created_at.to_date }.max&.iso8601, note: report&.fetch(:note), view_link: report&.fetch(:view_link),
      paper_links: links(papers) }
  end

  def figures_words(report)
    return "no report: nothing was asked for and nothing came" unless report

    approved, waiting = report.values_at(:kpis_approved, :kpis_waiting_for_approval)
    # No figure in it: where the request has got to
    return report[:status] if approved.zero? && waiting.zero?
    return "in and approved" if waiting.zero?

    approved.zero? ? "in, not approved yet" : "in, some not approved yet"
  end

  # Sent for another of these periods and not for this one. Nothing for a period with no figures at all: there everything is missing
  def missing_kpis(report)
    sent = @names[report[:id]] if report
    return if sent.blank?

    here = sent.map(&:downcase)
    @every_name.reject { |name| here.include?(name.downcase) }.join(", ").presence
  end

  def papers_for(date) = papers_by_period.fetch(date, [])

  # Each paper goes to the period shown that its report is for
  def papers_by_period
    @papers_by_period ||= @papers.group_by do |paper|
      filed_for = paper_period(paper)
      filed_for && @dates.find { |date| (date - filed_for).abs <= PERIOD_SLACK }
    end
  end

  # "Board Meeting Notes": the tag it was filed under, else its name up to the dash
  def kind(paper) = paper.tag_list.to_s.split(",").first.presence&.squish || paper.name.to_s.split(" - ").first.squish

  # Judged on every paper there is: asked for two periods with nothing in one of them, the other alone would make no paper regular
  def regular_kinds
    @regular_kinds ||= @papers.filter_map { |paper| [paper_period(paper), kind(paper)] if paper_period(paper) }.uniq.map(&:last).tally.select { |_kind, n| n >= REGULAR }.keys
  end

  def missing_papers(papers) = (regular_kinds - papers.map { |paper| kind(paper) }).sort.join(", ").presence

  # What is true of the whole list is said once, on the newest period
  def mark_first(row)
    row[:kpis_never_sent] = never_sent
    said = [row[:note]]
    said << "Papers were not looked at: this user has no access to documents." unless @papers_open
    said << "Only the newest #{MAX_DOCUMENTS} papers were looked at." if @more
    row[:note] = said.compact.join(" ").presence
  end

  # The IC note, annual accounts, and papers of periods older than those shown
  def other_papers
    papers = papers_by_period.fetch(nil, [])
    return if papers.empty?

    period_row(Time.zone.today).transform_values { nil }.merge(
      portfolio_company: @company.investor_name, portfolio_company_id: @company.id, row_type: "other papers", papers: papers.map(&:name).join("; "),
      papers_filed_on: papers.map { |paper| paper.created_at.to_date }.max.iso8601, note: "Not filed for one of the periods above.", paper_links: links(papers)
    )
  end

  def links(papers) = papers.map { |paper| { name: paper.name, view_link: "/documents/#{paper.id}" } }.presence
end
