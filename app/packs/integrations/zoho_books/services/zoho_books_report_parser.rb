# Reads a Zoho Books report (profit and loss, or balance sheet) for one period into a total per account
# (accounting-connectors ③). Zoho nests groups ("Gross Profit" → "Operating Income" → accounts) under
# `account_transactions`; only nodes that carry an `account_id` are accounts, at any depth, so group totals are
# never added twice. Amounts are numbers, or strings with thousands separators in some answers.
module ZohoBooksReportParser
  NUMBER = /\A-?\d+(\.\d+)?\z/

  module_function

  # @param key [String] "profit_and_loss" or "balance_sheet"
  # @return [{ account_id => BigDecimal }]
  def totals(body, key)
    return {} unless body.is_a?(Hash)

    walk(Array(body[key]), {})
  end

  def walk(nodes, out)
    nodes.each do |node|
      next unless node.is_a?(Hash)

      id = node["account_id"].to_s
      out[id] = (out[id] || BigDecimal(0)) + amount(node["total"]) if id.present?
      walk(Array(node["account_transactions"]), out)
    end
    out
  end

  def amount(value)
    text = value.to_s.delete(",")
    text.match?(NUMBER) ? BigDecimal(text) : BigDecimal(0)
  end
end
