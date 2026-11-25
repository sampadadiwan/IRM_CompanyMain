# Base for the accounting connectors' showcase scenarios (accounting-connectors ⑥): a Showcase Portco's books in a
# simulated QuickBooks Online, Zoho Books or Tally become monthly KPIs through the existing KPI import; the fund approves
# the latest month; the accountant corrects it; the correction waits as an unapproved KPI until it is approved — the
# Xero scenario (ShowcasePortcoBooksToKpis), for each system. Provider, client, parser, mapping, pass job and KPI import
# all run for real; only the books are simulated. A subclass names its system with `books`.
class ShowcaseBooksToKpis < IntegrationShowcaseScenario
  class << self
    attr_reader :books_key, :books_label, :amount_field

    # fetch_title: what "Sync now" is for this system (Tally: export and upload)
    def books(key, label, amount_field:, fetch_title: "Sync now: three months through the KPI import",
              refetch_title: "Sync now: the correction waits, unapproved")
      @books_key = key
      @books_label = label
      @amount_field = amount_field
      step "The accountant closes the last three months in #{label}", side: "vendor", method_name: :close_books
      step "Map the company's #{label} accounts to its KPIs", side: "caphive", method_name: :map_accounts
      step fetch_title, side: "caphive", method_name: :fetch_months
      step "Approve the latest month", side: "caphive", method_name: :approve_month
      step "The accountant corrects the latest month's Sales", side: "vendor", method_name: :correct_sales
      step refetch_title, side: "caphive", method_name: :fetch_correction
      step "Approve the correction", side: "caphive", method_name: :approve_correction
    end
  end

  def ready_checks
    super + [{ ok: connection&.deliverable?, label: "Simulated #{self.class.books_label} connection is connected (Prepare again to add it)", fix: :prepare }]
  end

  # New figures every run (a run's own ±10%), so each run imports and approves something
  def close_books
    factor = BigDecimal(rand(90..110).to_s) / 100
    ctx["factor"] = factor.to_s
    months.map { |m| m.strftime("%Y-%m") }.each do |month|
      base.each { |code, amount| write_amount(code, month, (amount * factor).round) }
    end
    Result.of(vendor: "#{month_label(months.first)}: #{sales_name} #{integration_number(base[sales_code] * factor)} and five more accounts")
  end

  def map_accounts
    fetch! if accounts.none? # the accounts arrive with a first fetch (Tally: a first upload)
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
    Result.of(caphive: "#{ids.size} KPIs approved for #{month_label(months.first)}",
              links: [{ "label" => "Open the KPI report", "path" => url_helpers.kpi_report_path(report(months.first)) }])
  end

  def correct_sales
    sales = (base[sales_code] * BigDecimal(ctx["factor"])).round + 50_000
    write_amount(sales_code, months.first.strftime("%Y-%m"), sales)
    ctx["corrected"] = revenue_total.to_s
    Result.of(vendor: "#{sales_name} for #{month_label(months.first)} corrected to #{integration_number(sales)}")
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

  def connection = @connection ||= showcase&.books_connection(self.class.books_key)
  def provider = connection.connector
  def company = connection.owner
  def accounts = IntegrationAccountMapping.where(integration_connection_id: connection.id)
  def months = @months ||= IntegrationBooks.closed_months
  def base = provider.class::STANDARD_ACCOUNTS.to_h { |code, *, amount| [code, amount] }
  def sales_code = provider.class::STANDARD_ACCOUNTS.first.first
  def sales_name = provider.class::STANDARD_ACCOUNTS.first.second
  def month_label(month) = I18n.l(month, format: "%b %Y", locale: :en)
  def integration_number(value) = ApplicationController.helpers.integration_amount(value.to_d.round, entity.currency.presence || "INR", nil)

  # The accounts the connector suggests for Revenue (both are mapped to it)
  def revenue_codes
    provider.class::STANDARD_ACCOUNTS.select { |_, _, type, *| provider.account_suggestions[type] == "Revenue" }.map(&:first)
  end

  def report(month)
    KpiReport.find_by(entity_id: entity.id, portfolio_company_id: company.id, period: "Month", tag_list: "Actual", as_of: month.end_of_month)
  end

  def kpis(name, month) = Kpi.where(kpi_report: report(month), name:)
  def approved(name, month) = kpis(name, month).find_by(status: "approved")
  def unapproved(name, month) = kpis(name, month).where(status: "unapproved")

  def revenue_total
    month = months.first.strftime("%Y-%m")
    revenue_codes.sum { |code| BigDecimal(amount_records[[code, month]]&.reload&.fields&.dig("Amount").to_s.presence || "0") }
  end

  # The simulated monthly amounts, loaded once per step: { [account, "YYYY-MM"] => record }
  def amount_records
    @amount_records ||= connection.integration_simulated_records.live.of_type("MonthlyAmount")
                                  .index_by { |r| [r.fields[self.class.amount_field], r.fields["Month"]] }
  end

  def write_amount(code, month, amount)
    record = amount_records[[code, month]]
    if record
      record.update!(fields: record.fields.merge("Amount" => amount.to_s))
    else
      IntegrationSimulatedRecord.write!(connection, "MonthlyAmount", { self.class.amount_field => code, "Month" => month, "Amount" => amount.to_s },
                                        origin: "console", user:)
    end
  end

  # The pass, and the import it hands to the KPI import (run here as a visible step, as Sidekiq would)
  def fetch!
    connection.update_columns(sync_started_at: nil)
    run_pass!
    pass = connection.integration_sync_runs.where(kind: "pass").order(:id).last
    upload = pass&.subject_type == "ImportUpload" ? ImportUpload.find_by(id: pass.subject_id, entity_id: entity.id) : nil
    ImportUploadJob.perform_now(upload.id) if upload && upload.status != "Completed"
    [pass, upload&.reload]
  end

  def run_pass! = IntegrationPassJob.perform_now(connection.id, "manual", user&.id)
end
