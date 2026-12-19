# frozen_string_literal: true

# "Portfolio - KPI reports": reports submitted inside the window, and companies whose latest report (as_of) is a quarter or more behind
# the last quarter end. Left out when the firm has no portfolio companies. Latest dates come from one grouped MAX, not loaded reports.
module JarvisBrief
  class Portfolio
    COLUMNS = ["Company", "Last report", "Status", "Comment"].freeze
    LIMIT = 10
    # A company silent for longer than this has most likely been exited or written off: saying "28 quarters late" every morning is noise
    LATE_QUARTERS = 1..4

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      reports = @ctx.scoped(KpiReport).where.not(portfolio_company_id: nil)
      latest = reports.group(:portfolio_company_id).maximum(:as_of)
      return if latest.empty?

      names = Investor.where(id: latest.keys).pluck(:id, :investor_name).to_h
      rows = submitted(reports, names) + late(latest, names)
      @ctx.table(:portfolio, "Portfolio - KPI reports", COLUMNS, rows)
      quarter = reports.where(submitted_at: @ctx.today.beginning_of_quarter..).count
      @ctx.tile(:kpis, "KPI reports this quarter", quarter.to_s, tone: "neutral") if quarter.positive?
    end

    private

    def submitted(reports, names)
      reports.where(submitted_at: @ctx.window_start..).order(submitted_at: :desc).limit(LIMIT).pluck(:id, :portfolio_company_id, :as_of, :status, :submitted_at).map do |id, company, as_of, status, at|
        { cells: [names[company].to_s, @ctx.date(as_of), status.to_s.humanize, @ctx.new_since_marker?(at) ? "New - submitted #{@ctx.date(at)}" : "Submitted #{@ctx.date(at)}"],
          link: @ctx.paths.kpi_report_path(id) }
      end
    end

    def late(latest, names)
      last_quarter_end = @ctx.today.beginning_of_quarter - 1.day
      latest.filter_map do |company, as_of|
        next unless as_of

        behind = (((last_quarter_end.year * 12) + last_quarter_end.month) - ((as_of.year * 12) + as_of.month)) / 3
        { cells: [names[company].to_s, @ctx.date(as_of), "Late", "#{behind} #{'quarter'.pluralize(behind)} late"], tone: "warn" } if LATE_QUARTERS.cover?(behind)
      end.first(LIMIT)
    end
  end
end
