# Xero's month totals as a KPI sheet that goes through the existing KPI import (xero-connector card ⑦, D7).
# The sheet has the KPI template's columns (ImportKpi::STANDARD_HEADERS); the import, not this class,
# creates and updates KPI reports and KPIs, with its own rules (D8): unapproved updated, approved never
# changed, a different value staged beside it. Figures equal to what CapHive already holds aren't sent,
# so an unchanged day creates no import. Worked examples H7, E9–E12, X11.
module XeroKpiSheet
  NOTE = "From Xero".freeze
  TAG = "Actual".freeze
  PERIOD = "Month".freeze

  module_function

  # @param totals [Hash{Date month start => Hash{kpi_mapping_id => BigDecimal}}]
  # @return [Hash] written (rows sent), skipped (unchanged), import_upload (or nil)
  def import!(connection, totals)
    user = connection.connected_by
    raise IntegrationProvider::Skip.new("no user", plain: "Reconnect Xero: no one to run the import as") unless user # X11

    company = connection.owner
    names = InvestorKpiMapping.unscope(:order).where(id: totals.values.flat_map(&:keys).uniq, investor_id: company.id)
                              .pluck(:id, :reported_kpi_name).to_h
    held = held_values(company, totals.keys, names.keys)
    rows = []
    skipped = 0
    totals.sort.each do |month, by_kpi|
      by_kpi.each do |kpi_id, amount|
        next unless names[kpi_id]

        if held[[month.end_of_month, kpi_id]] == amount.round(2)
          skipped += 1
        else
          rows << [names[kpi_id], PERIOD, amount.round(2).to_f, month.end_of_month, NOTE]
        end
      end
    end
    return { written: 0, skipped:, import_upload: nil } if rows.empty?

    { written: rows.size, skipped:, import_upload: create_upload(company, user, rows, rows.pluck(3).uniq) }
  end

  # { [as_of, kpi_mapping_id] => value } — the unapproved value where there is one (the import updates
  # it), else the approved one (the import skips an equal value). One query for all months (budget 3).
  def held_values(company, months, kpi_ids)
    return {} if months.empty? || kpi_ids.empty?

    rows = Kpi.joins(:kpi_report)
              .where(kpi_reports: { entity_id: company.entity_id, portfolio_company_id: company.id, period: PERIOD, tag_list: TAG,
                                    as_of: months.map(&:end_of_month) },
                     investor_kpi_mapping_id: kpi_ids)
              .pluck("kpi_reports.as_of", :investor_kpi_mapping_id, :status, :value)
    rows.sort_by { |_, _, status, _| status == "unapproved" ? 1 : 0 }.each_with_object({}) do |(as_of, kpi_id, _status, value), out|
      out[[as_of.to_date, kpi_id]] = value.to_d.round(2) # unapproved sorted last, so it wins
    end
  end

  def create_upload(company, user, rows, months)
    file = Tempfile.new(["xero_kpis", ".xlsx"])
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "KPIs") do |sheet|
      sheet.add_row(ImportKpi::STANDARD_HEADERS)
      rows.each { |row| sheet.add_row(row, types: %i[string string float date string]) }
    end
    package.serialize(file.path)
    # Named after the months it actually carries (a one-month correction reads "Oct 2026")
    File.open(file.path) do |io|
      ImportUpload.create!(entity_id: company.entity_id, owner: company, user:, import_type: "Kpi",
                           name: "Xero · #{company.investor_name} · #{month_range(months)}".truncate(250), import_file: io)
    end
  ensure
    file&.close
    file&.unlink
  end

  # "Aug–Oct 2026", "Dec 2026–Feb 2027", "Oct 2026"
  def month_range(months)
    first, last = months.minmax
    label = ->(d, year) { I18n.l(d, format: year ? "%b %Y" : "%b", locale: :en) }
    return label.call(last, true) if first == last

    "#{label.call(first, first.year != last.year)}–#{label.call(last, true)}"
  end
end
