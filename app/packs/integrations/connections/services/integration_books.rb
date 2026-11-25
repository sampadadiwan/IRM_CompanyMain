# What every accounting connector shares after it has read a company's books (accounting-connectors ①): the
# accounts it saw go to the Mapping tab, the month totals of the mapped accounts go through the KPI import as one
# sheet, and the pass's Activity entry links to that import. Xero's own pass (XeroProvider#sync_pass) predates it
# and is unchanged; QuickBooks Online, Zoho Books and Tally call this.
module IntegrationBooks
  MONTHS = 3 # the closed months an API connector reads each day, like Xero

  module_function

  # The last `count` closed months (latest first) — never the current one (xero-connector E8)
  def closed_months(count = MONTHS, today: Time.zone.today)
    (1..count).map { |i| (today << i).beginning_of_month }
  end

  # @param accounts [Array<Hash>] in the common shape: AccountID, Code, Name, Type, Class
  # @param totals [Hash{AccountID => Hash{Date month start => BigDecimal}}]
  # @param months [Array<Date>] the months to send, latest first
  # @return [Hash] the pass's counts
  def finish_pass!(connection, run, accounts:, totals:, months:)
    latest = months.max
    IntegrationAccountMapping.upsert_seen!(connection, accounts, latest: totals.transform_values { |m| m[latest] }.compact, period: latest)
    result = IntegrationKpiSheet.import!(connection, IntegrationAccountMapping.kpi_totals(connection, totals, months))
    run.update_columns(subject_type: "ImportUpload", subject_id: result[:import_upload].id) if result[:import_upload]
    { read: months.size, written: result[:written], skipped: result[:skipped], failed: 0 }
  end

  # A simulated month's amount: the account's base, a little lower each month back, a little different per account
  # (the same curve as the simulated Xero, so the showcases read alike)
  def simulated_amount(base, months_back, account_index)
    (base * (1 - (0.04 * months_back)) * (1 + (0.01 * account_index))).round(2)
  end

  # The simulators' months: the last three closed months and the current one ("YYYY-MM")
  def simulated_months(today: Time.zone.today) = (0..3).map { |i| (today << i).beginning_of_month }
end
