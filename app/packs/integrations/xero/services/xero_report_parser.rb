# Reads Xero's report JSON (Header / Section / Row / SummaryRow) into totals per account and month
# (xero-connector card ⑥). Only rows whose first cell carries an `account` attribute count; summary
# rows are ignored. Column dates come from the header ("Oct 2026" or "31 Oct 2026"). Worked example E20.
module XeroReportParser
  module_function

  # @return [{ account_id => { Date (month start) => BigDecimal } }]
  def totals(report)
    return {} unless report.is_a?(Hash)

    rows = Array(report["Rows"])
    months = header_months(rows.find { |r| r["RowType"] == "Header" })
    rows.select { |r| r["RowType"] == "Section" }.flat_map { |s| Array(s["Rows"]) }.each_with_object({}) do |row, out|
      next unless row["RowType"] == "Row"

      cells = Array(row["Cells"])
      account_id = Array(cells.first&.dig("Attributes")).find { |a| a["Id"] == "account" }&.dig("Value")
      next unless account_id

      months.each_with_index do |month, i|
        next unless month

        value = cells[i + 1]&.dig("Value").to_s.delete(",")
        out[account_id] ||= {}
        out[account_id][month] = value.match?(/\A-?\d+(\.\d+)?\z/) ? BigDecimal(value) : BigDecimal(0)
      end
    end
  end

  def header_months(header)
    Array(header&.dig("Cells")).drop(1).map do |cell|
      Date.parse(cell["Value"].to_s).beginning_of_month
    rescue Date::Error
      nil
    end
  end
end
