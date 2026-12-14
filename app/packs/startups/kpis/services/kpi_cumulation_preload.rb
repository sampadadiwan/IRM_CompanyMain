# What a cumulation run reads once for all the KPI names it is about to autofill, instead of once per name.
#
# E.g. 36 names for one company used to mean 36 reads of its Quarter / YTD / Year reports, 36 of the saved
# cumulative rows and 36 of the monthly figures. Here each is one read.
#
# Only for one KpiCumulateJob run. Rows are handed out ONCE per name and tag: a second autofill of the same name
# (another mapping) gets nil and reads the database, so it sees what the first one wrote. Autofilling one name never
# changes another name's figures, which is what makes reading them all up front safe.
class KpiCumulationPreload
  # @param kpis [Array<Kpi>] the run's autofill KPIs, with kpi_report loaded
  def initialize(kpis)
    @kpis = kpis
    @reports = {}
    @taken = Set.new
  end

  # The report lookup for one company and tag, shared by every name. The caller fills it on first use and adds the
  # reports it creates, so the next name finds them.
  def reports(entity_id, portfolio_company_id, tag)
    @reports[[entity_id, portfolio_company_id, tag.to_s.downcase]] ||= yield
  end

  # @return [Hash, nil] { months:, cumulative: } for the KPI's name and report tag, oldest first; nil once taken
  def take_rows(kpi)
    key = key_for(kpi, kpi.kpi_report.tag_list)
    return unless @taken.add?(key)

    found = rows.fetch(key, [])
    months, cumulative = found.partition { |row| row.kpi_report.period.casecmp?("Month") }
    { months: months, cumulative: cumulative }
  end

  private

  def rows
    @rows ||= Kpi.approved.joins(:kpi_report).preload(:kpi_report, :investor_kpi_mapping, :entity)
                 .where(entity_id: @kpis.map(&:entity_id).uniq, portfolio_company_id: @kpis.map(&:portfolio_company_id).uniq,
                        name: @kpis.map(&:name).uniq, kpi_reports: { period: ["Month", *Kpi::CUMULATIVE_PERIODS] })
                 .order("kpi_reports.as_of ASC").to_a
                 .group_by { |row| key_for(row, row.kpi_report.tag_list) }
  end

  # Names and tags compared without case, as MySQL's collation compared them
  def key_for(kpi, tag)
    [kpi.entity_id, kpi.portfolio_company_id, kpi.name.to_s.downcase, tag&.downcase]
  end
end
