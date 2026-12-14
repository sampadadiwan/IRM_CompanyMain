# ⑧ Income by tax type (H19, E42, E44): the period and year-to-date figures of a statement set's income and gain
# accounts, grouped by each account's tax type (FundLedgerAccountSetting#tax_type); untagged ones are "Not tagged".
# Uses the statement's own figures (the frozen copy once locked), so it always agrees with the statements. One query.
class FundLedgerTaxSummary
  def initialize(statement)
    @statement = statement
  end

  # [{ key:, label:, period:, ytd: }] in TAX_TYPES order, "Not tagged" last; empty when nothing is income or gain
  def rows
    accounts = FinancialStatementAccount.where(fund_id: @statement.fund_id, account_type: FundLedgerAccountSetting::TAXED_TYPES)
                                        .left_joins(:ledger_setting).pluck(:id, "fund_ledger_account_settings.tax_type")
    return [] if accounts.empty?

    figures = @statement.figures
    totals = Hash.new { |h, k| h[k] = { period: 0.to_d, ytd: 0.to_d } }
    accounts.each do |account_id, tax_type|
      key = tax_type.presence || "untagged"
      totals[key][:period] += figures.dig(account_id, "period").to_d
      totals[key][:ytd] += figures.dig(account_id, "ytd").to_d
    end
    (FundLedgerAccountSetting::TAX_TYPES.keys + ["untagged"]).filter_map do |key|
      next unless totals.key?(key)

      { key:, label: FundLedgerAccountSetting.tax_type_label(key == "untagged" ? nil : key) || "Not tagged", **totals[key] }
    end
  end
end
