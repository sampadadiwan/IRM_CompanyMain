# Reads a QuickBooks Online report (ProfitAndLoss / BalanceSheet with summarize_column_by=Month) into totals per
# account and month (accounting-connectors ②). Columns carry their month in MetaData StartDate; the Total column has
# none and is skipped. Rows nest (Section → Rows → Row); only Data rows whose first cell carries an account `id`
# count, at any depth, so a parent account's own postings and its sub-accounts are each their own account and
# Summary rows ("Total Income") are never added twice.
module QuickbooksReportParser
  NUMBER = /\A-?\d+(\.\d+)?\z/

  module_function

  # @return [{ account_id => { Date (month start) => BigDecimal } }]
  def totals(report)
    return {} unless report.is_a?(Hash)

    months = Array(report.dig("Columns", "Column")).map { |column| column_month(column) }
    walk(Array(report.dig("Rows", "Row")), months, {})
  end

  def walk(rows, months, out)
    rows.each do |row|
      walk(Array(row.dig("Rows", "Row")), months, out) if row["Rows"].is_a?(Hash)
      cells = row["ColData"]
      next unless cells.is_a?(Array)

      account_id = cells.first&.dig("id").to_s
      next if account_id.empty?

      months.each_with_index do |month, i|
        next unless month

        value = cells[i]&.dig("value").to_s.delete(",")
        out[account_id] ||= {}
        out[account_id][month] = (out[account_id][month] || BigDecimal(0)) + (value.match?(NUMBER) ? BigDecimal(value) : BigDecimal(0))
      end
    end
    out
  end

  def column_month(column)
    return nil unless column["ColType"] == "Money"

    start = Array(column["MetaData"]).find { |m| m["Name"] == "StartDate" }&.dig("Value")
    start ? Date.iso8601(start).beginning_of_month : nil
  rescue Date::Error
    nil
  end
end
