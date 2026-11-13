# Setup wizard step 2: which of the fund's accounts is probably each system account, so the user confirms rather than
# hunts. Only accounts of the kind's type are considered; an account already set (or suggested) for another kind isn't
# offered twice. Each suggestion says how sure it is:
#   :set      — already set as this system account
#   :same     — named exactly like the system account (any case)        "Drawdown receivable" → Drawdown receivable
#   :similar  — the name has the kind's usual words                      "TDS payable u/s 194LBB" → TDS payable
#   :only     — the only free account of that type, so worth a check     "HDFC Current A/c 0123" → Bank, if it's the only asset left
#   nil       — no suggestion: the user picks one or "Create new"
#   FundLedgerSystemAccountSuggester.new(fund, accounts, assigned).call(kinds) → { kind => [account or nil, reason] }
# Worked examples W2, W3 — features/funds/fund_ledger/setup_wizard.feature
class FundLedgerSystemAccountSuggester
  # The words a fund's own name for each system account usually has (India and US charts)
  PATTERNS = {
    "bank" => %r{\b(bank|cash)\b|current a/c|current account|savings a/c},
    "drawdown_receivable" => /drawdown|contributions? receivable|capital (call|contributions?) receivable|call receivable/,
    "investments_cost" => /investments?.*\bcost\b|cost of investments?/,
    "fv_adjustment" => /fair value|\bfv\b|unreali[sz]ed appreciation/,
    "contributions" => /contribut|unit capital|called capital|capital called/,
    "distributions" => /distribut/,
    "realised_gain" => /(?<!un)reali[sz]ed (gain|profit)/,
    "unrealised_gain" => /unreali[sz]ed|change in fair value/,
    "tds_payable" => /\btds\b|withholding/,
    "fee_payable" => /fees? payable|due to (the )?(manager|gp|general partner)/,
    "other_fees" => /other fees/
  }.freeze

  # accounts: the fund's FinancialStatementAccounts; assigned: { kind => account } already set
  def initialize(fund, accounts, assigned)
    @fund = fund
    @accounts = accounts
    @assigned = assigned
  end

  def call(kinds)
    taken = @assigned.values.to_set(&:id)
    kinds.index_with do |kind|
      next [@assigned[kind], :set] if @assigned[kind]

      account, reason = suggest(kind, taken)
      taken << account.id if account
      [account, reason]
    end
  end

  private

  def suggest(kind, taken)
    free = @accounts.select { |a| a.account_type == FundLedgerSystemAccount.required_type(kind) && taken.exclude?(a.id) }
    label = FundLedgerChartBuilder.normalise(FundLedgerSystemAccount.label(kind))
    same = free.find { |a| FundLedgerChartBuilder.normalise(a.name) == label }
    return [same, :same] if same

    similar = free.find { |a| PATTERNS[kind]&.match?(FundLedgerChartBuilder.normalise(a.name)) }
    return [similar, :similar] if similar
    return [free.first, :only] if free.one?

    [nil, nil]
  end
end
