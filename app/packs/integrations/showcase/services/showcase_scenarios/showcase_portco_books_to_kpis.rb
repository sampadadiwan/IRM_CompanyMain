# Showcase scenario (integration-showcase M3, xero-connector H12): Showcase Portco's books in the simulated
# Xero become monthly KPIs through the existing KPI import; the fund approves the latest month; the
# accountant corrects it in Xero; the correction waits as an unapproved KPI until it is approved.
class ShowcasePortcoBooksToKpis < IntegrationShowcaseScenario
  scenario key: "portco_books_to_kpis", title: "Portco books → KPIs", milestone: "M3",
           description: "A portfolio company's P&L arrives as KPIs to approve; a later correction waits for approval.", vendor: "Xero"

  REVENUE_CODES = %w[200 260].freeze # Sales and Other revenue, both mapped to Revenue

  step "The accountant closes the last three months in Xero", side: "vendor", method_name: :close_books
  step "Map the company's Xero accounts to its KPIs", side: "caphive", method_name: :map_accounts
  step "Sync now: three months through the KPI import", side: "caphive", method_name: :fetch_months
  step "Approve the latest month", side: "caphive", method_name: :approve_month
  step "The accountant corrects the latest month's Sales", side: "vendor", method_name: :correct_sales
  step "Sync now: the correction waits, unapproved", side: "caphive", method_name: :fetch_correction
  step "Approve the correction", side: "caphive", method_name: :approve_correction

  def ready_checks
    super + [{ ok: showcase&.xero_connection&.deliverable?, label: "Simulated Xero connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  # New figures every run (a run's own ±10%), so each run imports and approves something
  def close_books
    factor = BigDecimal(rand(90..110).to_s) / 100
    ctx["factor"] = factor.to_s
    base = XeroProvider::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }
    months.map { |m| m.strftime("%Y-%m") }.each do |month|
      base.each { |code, amount| write_amount(code, month, (amount * factor).round) }
    end
    Result.of(vendor: "#{I18n.l(months.first, format: '%b %Y', locale: :en)}: Sales #{integration_number(base['200'] * factor)} and five more accounts")
  end

  def map_accounts
    fetch! if accounts.none? # the accounts arrive with a first fetch
    IntegrationAccountMapping.add_standard_kpis!(connection)
    suggestions = IntegrationAccountMapping.suggest(connection)
    IntegrationAccountMapping.confirm!(connection, suggestions.to_h { |s| [s.mapping_id, s.kpi_mapping_id] })
    mapped = accounts.mapped.count
    check!(mapped >= 6, expected: "6 accounts mapped", got: "#{mapped} mapped")
    Result.of(caphive: "#{mapped} accounts mapped (Revenue, COGS, Operating expenses, Cash)",
              links: [{ "label" => "Mapping tab", "path" => url_helpers.integration_connection_path(connection, tab: "mapping") }])
  end

  def fetch_months
    pass, upload = fetch!
    check!(upload && unapproved("Revenue", months.first).exists?, expected: "an import with unapproved KPIs", got: "#{pass&.display_status}: #{pass&.error_message}")
    ctx["revenue"] = revenue_total.to_s
    Result.of(caphive: "Import “#{upload.name}”: #{upload.processed_row_count} figures, unapproved",
              links: [{ "label" => "Open the import", "path" => url_helpers.import_upload_path(upload) }])
  end

  def approve_month
    ids = Kpi.where(kpi_report: report(months.first), status: "unapproved").pluck(:id)
    ids.each { |id| KpiApprover.call(id, user.id) }
    check!(approved("Revenue", months.first)&.value.to_d == BigDecimal(ctx["revenue"]), expected: "Revenue approved", got: "not approved")
    Result.of(caphive: "#{ids.size} KPIs approved for #{I18n.l(months.first, format: '%b %Y', locale: :en)}",
              links: [{ "label" => "Open the KPI report", "path" => url_helpers.kpi_report_path(report(months.first)) }])
  end

  def correct_sales
    sales = (XeroProvider::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }["200"] * BigDecimal(ctx["factor"])).round + 50_000
    write_amount("200", months.first.strftime("%Y-%m"), sales)
    ctx["corrected"] = revenue_total.to_s # Sales (now corrected) + Other revenue
    Result.of(vendor: "Sales for #{I18n.l(months.first, format: '%b %Y', locale: :en)} corrected to #{integration_number(sales)}")
  end

  def fetch_correction
    pass, upload = fetch!
    waiting = unapproved("Revenue", months.first).first
    check!(upload && waiting&.value.to_d == BigDecimal(ctx["corrected"]) && approved("Revenue", months.first)&.value.to_d == BigDecimal(ctx["revenue"]),
           expected: "approved value kept; the correction waits unapproved", got: "#{pass&.display_status}: waiting #{waiting&.value.inspect}")
    Result.of(caphive: "Revenue: #{integration_number(ctx['revenue'])} approved; #{integration_number(ctx['corrected'])} waits for approval",
              links: [{ "label" => "Open the KPI report", "path" => url_helpers.kpi_report_path(report(months.first)) }])
  end

  def approve_correction
    unapproved("Revenue", months.first).pluck(:id).each { |id| KpiApprover.call(id, user.id) }
    check!(approved("Revenue", months.first)&.value.to_d == BigDecimal(ctx["corrected"]) && unapproved("Revenue", months.first).none?,
           expected: "the correction approved", got: "approved #{approved('Revenue', months.first)&.value.inspect}")
    Result.of(caphive: "Revenue #{integration_number(ctx['corrected'])} approved; nothing waiting")
  end

  private

  def connection = @connection ||= showcase.xero_connection
  def company = connection.owner
  def accounts = IntegrationAccountMapping.where(integration_connection_id: connection.id)
  def months = @months ||= (1..XeroProvider::MONTHS).map { |i| (Time.zone.today << i).beginning_of_month }
  # As the integration screens show amounts: ISO code and the currency's own grouping ("INR 12,49,500")
  def integration_number(value) = ApplicationController.helpers.integration_amount(value.to_d.round, entity.currency.presence || "INR", nil)

  def report(month)
    KpiReport.find_by(entity_id: entity.id, portfolio_company_id: company.id, period: "Month", tag_list: "Actual", as_of: month.end_of_month)
  end

  def kpis(name, month) = Kpi.where(kpi_report: report(month), name:)
  def approved(name, month) = kpis(name, month).find_by(status: "approved")
  def unapproved(name, month) = kpis(name, month).where(status: "unapproved")

  # Sales and Other revenue are both mapped to Revenue
  def revenue_total
    month = months.first.strftime("%Y-%m")
    REVENUE_CODES.sum { |code| BigDecimal(amount_records[[code, month]]&.reload&.fields&.dig("Amount").to_s.presence || "0") }
  end

  # The simulated monthly amounts, loaded once per step: { [code, "YYYY-MM"] => record }
  def amount_records
    @amount_records ||= connection.integration_simulated_records.live.of_type("MonthlyAmount")
                                  .index_by { |r| [r.fields["AccountCode"], r.fields["Month"]] }
  end

  def write_amount(code, month, amount)
    record = amount_records[[code, month]]
    if record
      record.update!(fields: record.fields.merge("Amount" => amount.to_s))
    else
      IntegrationSimulatedRecord.write!(connection, "MonthlyAmount", { "AccountCode" => code, "Month" => month, "Amount" => amount.to_s },
                                        origin: "console", user:)
    end
  end

  # The fetch, and the import it hands to the KPI import (run here as a visible step, as Sidekiq would)
  def fetch!
    connection.update_columns(sync_started_at: nil)
    IntegrationPassJob.perform_now(connection.id, "manual", user&.id)
    pass = connection.integration_sync_runs.where(kind: "pass").order(:id).last
    upload = pass&.subject_type == "ImportUpload" ? ImportUpload.find_by(id: pass.subject_id, entity_id: entity.id) : nil
    ImportUploadJob.perform_now(upload.id) if upload
    [pass, upload&.reload]
  end
end
