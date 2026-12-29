# frozen_string_literal: true

# The KPI reports behind the figures: what was asked of each portfolio company, what came back and when (list_kpi_reports).
#
# Why it exists (Dec 21, 2026): "have we chased SkillSprout?", "when did Sahaay submit?" and "what did they say about the numbers?" are all
# recorded on the report, and no lookup returned them: list_portfolio_kpis only returns figures, so a company that sent nothing had no row.
#
# Read only. Rows come through KpiReportPolicy's scope and only for portfolio companies the user can see. A report has a
# due date only when the firm set its days to report before asking: without one nothing here says "late".
class PortfolioKpiReports
  # In words, so that "link_sent" is not read out
  STATUS_WORDS = { "shell_created" => "not requested yet", "link_sent" => "requested, nothing back yet", "draft_saved" => "started by the company, not submitted",
                   "submitted" => "submitted, waiting for our review", "reviewed" => "reviewed" }.freeze
  FIGURES_IN = "figures are in, the request is still open"
  # The company still has to act
  OPEN = %w[link_sent draft_saved].freeze
  MAX_COMMENTS = 5
  COMMENT_LENGTH = 160
  NOTES_LENGTH = 600

  # The predefined filters, as the ontology describes them
  class ReportQuery
    include HasScope

    has_scope :actuals, type: :boolean
    has_scope :budgets, type: :boolean
    has_scope(:waiting_for_company, type: :boolean) { |_c, scope, _v| scope.owed }
    has_scope :late, type: :boolean
    has_scope(:waiting_for_review, type: :boolean) { |_c, scope, _v| scope.where(status: "submitted") }

    def perform(collection:, params:) = apply_scopes(collection, params)
  end

  def initialize(user:)
    @user = user
  end

  # @return [Array<Hash>, Hash] one row per report, newest period first unless sorted; an aggregate; or { error: }
  def list(portfolio_company_ids: nil, fund_id: nil, scope: nil, query: {}, sort: nil, limit: nil, aggregate: nil)
    # The KPI report screens need enable_kpis
    return [] unless Pundit.policy(@user, KpiReport).index?

    conditions = (query || {}).with_indifferent_access
    aggregate_field = conditions.delete(:aggregate_field)
    group_by = conditions.delete(:group_by)
    conditions[:s] ||= sort.presence || "as_of desc"

    relation = Pundit.policy_scope(@user, KpiReport).where(portfolio_company_id: companies(portfolio_company_ids, fund_id))
    relation = ReportQuery.new.perform(collection: relation, params: { scope.to_sym => true }) if scope.present?
    results = relation.ransack(conditions).result
    return FundAssistantDataManager.new(user: @user).send(:perform_aggregation, results.unscope(:order), aggregate, field: aggregate_field, group_by:) if aggregate.present?

    page = results.includes(:portfolio_company).limit(FundAssistantDataManager.row_cap(limit))
    load_figures(page.map(&:id))
    CutList.map(page) { |report| row(report) }.tap { |rows| point_to_papers(rows, portfolio_company_ids) }
  end

  private

  # Asked about one company and nothing was written beside its figures: say where else a reason may be. "A search of their documents did not
  # return notes" was said without any search (Dec 21, 2026)
  def point_to_papers(rows, company_ids)
    return if Array(company_ids).size != 1 || rows.empty? || rows.any? { |row| row[:report_notes] || row[:kpi_comments] }

    rows.first[:where_else] = "No reason is written on these reports. The company's documents have not been searched: call find_in_company_documents for that."
  end

  # Company ids, as a subquery
  def companies(ids, fund_id)
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    scope = scope.where(id: ids) if ids.present?
    scope = scope.where(id: Pundit.policy_scope(@user, PortfolioInvestment).where(fund_id:).select(:portfolio_company_id)) if fund_id.present?
    scope.unscope(:order).select(:id)
  end

  # How many figures each report holds, and what was written beside them: two queries for the page, not two per report
  def load_figures(report_ids)
    figures = Pundit.policy_scope(@user, Kpi).unscope(:order).where(kpi_report_id: report_ids)
    @counts = figures.group(:kpi_report_id, :status).count
    @with_figures = @counts.keys.to_set(&:first)
    @owed = KpiReport.owed.unscope(:order).where(id: report_ids).pluck(:id).to_set
    # The note CapHive writes on a figure it built from months is not something the company said
    written = figures.where.not(notes: [nil, ""]).where.not("kpis.notes LIKE ?", "#{Kpi::LEGACY_CALCULATED_NOTE_PREFIX}%")
    @comments = written.pluck(:kpi_report_id, :name, :notes).group_by(&:first)
  end

  def row(report)
    asked = report.link_sent_at&.to_date
    submitted = report.submitted_at&.to_date
    {
      id: report.id,
      portfolio_company: report.portfolio_company&.investor_name,
      portfolio_company_id: report.portfolio_company_id,
      as_of: report.as_of.iso8601,
      period: report.period,
      report_type: report.tag_list,
      status: owed?(report) || OPEN.exclude?(report.status.to_s) ? STATUS_WORDS.fetch(report.status.to_s, report.status) : FIGURES_IN,
      requested_on: asked&.iso8601,
      due_on: report.due_on&.iso8601,
      submitted_on: submitted&.iso8601,
      days_late: days_late(report, submitted),
      days_after_period_end: ((submitted - report.as_of).to_i if submitted && submitted >= report.as_of),
      days_waiting: ((Time.zone.today - asked).to_i if asked && owed?(report)),
      kpis_approved: @counts.fetch([report.id, "approved"], 0),
      kpis_waiting_for_approval: @counts.fetch([report.id, "unapproved"], 0),
      note: how_it_came(report, asked, submitted) || sent_back(report),
      report_notes: report.notes.to_s.squish.truncate(NOTES_LENGTH).presence,
      kpi_comments: comments_on(report),
      view_link: "/kpi_reports/#{report.id}"
    }
  end

  # KpiReport.owed says which: the same reports the Outbox drafts reminders for
  def owed?(report) = @owed.include?(report.id)

  # Days past the due date: until it came, or until today when it is still owed. Nil when it was on time or has no due date
  def days_late(report, submitted)
    return if report.due_on.nil? || (submitted.nil? && !owed?(report))

    days = ((submitted || Time.zone.today) - report.due_on).to_i
    days if days.positive?
  end

  # A report with figures and neither date was keyed in or uploaded by the firm: it was never late, and never submitted
  def how_it_came(report, asked, submitted)
    return if asked || submitted || @with_figures.exclude?(report.id)

    "Entered by our own team, so there is no request or submission date."
  end

  # Its figures are still there, and they are the ones it was sent back for
  def sent_back(report)
    "Sent back to the company on #{I18n.l(report.reopened_at.to_date)} for correction, and not answered yet." if report.reopened_at && owed?(report)
  end

  # "EBITDA: Restated after audit: lease costs moved above EBITDA"
  def comments_on(report)
    list = @comments.fetch(report.id, [])
    return if list.empty?

    words = list.first(MAX_COMMENTS).map { |_id, name, note| "#{name}: #{note.squish.truncate(COMMENT_LENGTH)}" }
    words << "and #{list.size - MAX_COMMENTS} more" if list.size > MAX_COMMENTS
    words.join("; ")
  end
end
