# ② To Xero for a fund without the ledger (openspec/changes/xero-statements-funds D7, D8): each closed month's
# total of every To Xero mapping rule — the fund-level account entries the rule sends to its statement account,
# worked out by the statements' own calculator (running totals as the change over the month, flipped accounts
# turned to the account's natural sign) — is posted as one Xero manual journal against the Xero clearing account;
# later only the difference. Posting, read-back, corrections and a refused month are XeroLedgerOutbound's.
# No echo (D8): a rule is never both ways on a connection, and Xero's own entries are written only under From Xero
# rules (XeroStatementsInbound refuses a name another rule would take), so they never count here.
# Worked examples H5, E7–E9, X8.
class XeroStatementsOutbound < XeroLedgerOutbound
  # ④ — { code => amount (+ debit) } the statements say for the month
  def wanted(month, codes = outbound_codes)
    rules = FinancialStatementMappingRule.where(fund_id: @fund.id, id: codes.values, excluded: false).includes(:account).index_by(&:id)
    totals = rule_totals(month, rules.values)
    codes.to_h do |code, rule_id|
      rule = rules[rule_id]
      next [code, 0.to_d] unless rule&.account

      natural = totals.fetch(rule_id, 0.to_d) * (rule.account.flip_sign ? -1 : 1) / 100
      [code, FundLedgerLegs::DEBIT_TYPES.include?(rule.account.account_type) ? natural : -natural]
    end
  end

  private

  # { Xero code => rule id }, one Xero account per rule (the first mapped)
  def outbound_codes
    IntegrationAccountMapping.outbound.where(integration_connection_id: @connection.id, target_type: "FinancialStatementMappingRule")
                             .where.not(code: nil).order(:id).pluck(:code, :target_id)
                             .each_with_object({}) { |(code, rule_id), out| out[code] = rule_id unless out.value?(rule_id) }
  end

  # { rule id => raw cents over the month } — the pairs the statements' rules give each rule (exact name beats any
  # name), from the calculator's grouped queries; account_entries rows are never loaded
  def rule_totals(month, rules)
    return {} if rules.empty?

    result = FinancialStatementCalculator.new(fund: @fund, start_date: month, end_date: month.end_of_month).call
    by_key = rules.index_by { |r| [r.entry_type, r.name.to_s] }
    result.assignments.each_with_object(Hash.new(0.to_d)) do |(pair, rule), out|
      mine = by_key[[rule["entry_type"], rule["name"].to_s]]
      out[mine.id] += result.pairs.dig(pair, "period").to_d if mine
    end
  end

  def line_description = "CapHive statements"

  def link_local = FinancialStatementSetting.find_by(fund_id: @fund.id)
end
