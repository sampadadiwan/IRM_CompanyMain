# ⑤ ⑥ Settles-against: for every income and expense account with a rule, the account it settles against takes the
# mirror leg of each of its figures (design Key concepts "Settles against and the capital effect"):
#   capital effect = +figure for income, −figure for expense
#   asset target   += capital effect      (audit fee 2 → Bank −2;  interest 1.2 → Bank +1.2)
#   liability target −= capital effect    (management fee 4.72 → Fee payable +4.72)
# Figures are already in natural sign (flip_sign applied by the calculator, E17). Pure: no queries.
# Returns [figures with mirrors added, unruled] — unruled lists income / expense accounts with a non-zero balance and
# no rule (X17: the Balance check note names them).
# Worked examples H8, H9, E17, E18, X17 — openspec/changes/fund-ledger-derived/business-rules.md#2-legs-and-figures--phase-2
module FundLedgerMirror
  module_function

  # figures:  { account_id => { "period" =>, "ytd" =>, "balance" =>, "opening" =>, "ytd_opening" => } } (cents)
  # accounts: { account_id => { "name", "account_type", … } } (the calculator's saved mapping)
  def apply(figures, accounts:, context:)
    unruled = []
    accounts.each do |account_id, account|
      type = account["account_type"]
      next unless FundLedgerAccountSetting::SETTLING_TYPES.include?(type)

      own = figures[account_id]
      next unless own

      target_id = context.settles_against(account_id)
      target = target_id && accounts[target_id]
      if target.nil?
        # X17: no rule (or a rule pointing outside the mapping) — nothing mirrored, the Balance check shows the gap
        unruled << { "account_id" => account_id, "name" => account["name"], "balance" => own["balance"].to_d } unless own["balance"].to_d.zero?
        next
      end

      # H8 / H9 / E18: the other leg, key by key
      sign = target["account_type"] == "asset" ? 1 : -1
      effect = type == "income" ? 1 : -1
      figures[target_id] ||= FinancialStatementCalculator::FIGURE_KEYS.index_with { 0.to_d }
      FinancialStatementCalculator::FIGURE_KEYS.each do |key|
        figures[target_id][key] += sign * effect * own[key].to_d
      end
    end
    [figures, unruled]
  end
end
