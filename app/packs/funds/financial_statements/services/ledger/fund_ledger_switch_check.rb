# ① Is the fund ready to switch the ledger on? Each check returns rows the Ledger tab lists with a fix button.
#   gaps        — required system accounts not set (E7–E9, X-gap list)
#   unruled     — income / expense accounts without a settles-against account (X2)
#   conflicts   — mapping rules feeding an account the ledger fills itself (D6: balance-sheet accounts and the
#                 realised / unrealised gain system accounts) (X4, E10–E12)
#   blockers    — every reason Switch on is refused, as sentences (incl. go-live, locked sets, opening balance)
#   blocker_items — the same, each with the setup step that fixes it
# Read only; a handful of exists?/pluck queries (Query budget: ≤ 8).
# Worked examples E5–E12, X2–X4 — openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerSwitchCheck
  ALWAYS_REQUIRED = %w[bank drawdown_receivable contributions distributions].freeze
  INVESTMENT_KINDS = %w[investments_cost fv_adjustment realised_gain unrealised_gain].freeze
  # Accounts of these types take no uploaded entries in ledger mode (D6)
  LEDGER_FILLED_TYPES = %w[asset liability capital].freeze

  attr_reader :fund, :setting

  def initialize(fund, setting = nil)
    @fund = fund
    @setting = setting || FundLedgerSetting.find_or_initialize_by(fund_id: fund.id) { |s| s.entity_id = fund.entity_id }
  end

  # kind => FundLedgerSystemAccount, e.g. "bank" => the fund's Bank
  def system_accounts
    @system_accounts ||= FundLedgerSystemAccount.where(fund_id: fund.id).includes(:account).index_by(&:kind)
  end

  # The system accounts a recipe will write to for this fund
  def required_kinds
    @required_kinds ||= begin
      required = ALWAYS_REQUIRED.dup
      # E9: investment system accounts only when the fund has holdings
      required += INVESTMENT_KINDS if PortfolioInvestment.exists?(fund_id: fund.id)
      # E7 / E8: TDS payable only when a distribution since go-live withheld tax
      required << "tds_payable" if taxed_distributions?
      # Fee payable when fees are collected for the manager, or a distribution deducted something else (LLD spike)
      required << "fee_payable" if setting.drawdown_fee_treatment == "manager" || distribution_deductions?
      # E79 / E81: Other fees collected only when a call since go-live charged Other Fees
      required << "other_fees" if other_fees_charged?
      required
    end
  end

  # [{ kind:, label:, help:, type: }]
  def gaps
    required_kinds.reject { |kind| system_accounts.key?(kind) }.map do |kind|
      type = FundLedgerSystemAccount.required_type(kind)
      { kind:, label: FundLedgerSystemAccount.label(kind), help: FundLedgerSystemAccount.help(kind), type: }
    end
  end

  # X2: income / expense accounts with no settles-against account
  def unruled
    @unruled ||= begin
      ruled = FundLedgerAccountSetting.where(fund_id: fund.id).where.not(settles_against_account_id: nil)
                                      .pluck(:financial_statement_account_id).to_set
      FinancialStatementAccount.where(fund_id: fund.id, account_type: FundLedgerAccountSetting::SETTLING_TYPES)
                               .order(:name).reject { |a| ruled.include?(a.id) }
    end
  end

  # X4 / E10–E12: non-excluded mapping rules into an account the ledger fills itself
  def conflicts
    @conflicts ||= begin
      gain_accounts = system_accounts.values_at("realised_gain", "unrealised_gain").compact.map(&:financial_statement_account_id)
      bank_id = system_accounts["bank"]&.financial_statement_account_id
      FinancialStatementMappingRule.where(fund_id: fund.id, excluded: false).includes(:account).filter_map do |rule|
        account = rule.account
        next unless account
        next unless LEDGER_FILLED_TYPES.include?(account.account_type) || gain_accounts.include?(account.id)

        why = if account.id == bank_id
                "#{rule.key_label} is mapped to #{account.name}, which the ledger now works out. Bank would count your cash twice."
              elsif gain_accounts.include?(account.id)
                "#{rule.key_label} is mapped to #{account.name}, which the ledger fills from portfolio sales and valuations."
              else
                "#{rule.key_label} is mapped to #{account.name} (#{account.type_label.downcase}), which the ledger fills from " \
                  "CapHive's records and journals."
              end
        { rule:, account:, why:, bank: account.id == bank_id }
      end
    end
  end

  # Review #1: the approved opening must be dated on this go-live's eve, else the ledger would start from nothing
  def opening_approved?
    return false if setting.go_live_eve.nil?

    FundLedgerJournal.approved.exists?(fund_id: fund.id, kind: "opening", journal_date: setting.go_live_eve)
  end

  # E5: a locked statement set on or after go-live would change underneath its frozen copy
  def locked_after_go_live
    return FinancialStatement.none if setting.go_live_date.blank?

    FinancialStatement.locked.where(fund_id: fund.id).where(end_date: setting.go_live_date..).order(:end_date)
  end

  # Every reason Switch on is refused, in the order the user should fix them
  def blockers
    blocker_items.map(&:first)
  end

  # Each reason with the setup step that fixes it (the Overview lists them as links):
  # [[sentence, :ledger_start | :locked | :system_accounts | :offsets | :opening | :conflicts]]
  def blocker_items
    @blocker_items ||= begin
      items = []
      items << ["Choose the #{FundLedgerTerms.t(:ledger_start).downcase}", :ledger_start] if setting.go_live_date.blank?
      locked = locked_after_go_live.to_a
      items << ["Unlock #{locked.map(&:period_label).to_sentence} first", :locked] if locked.any?
      items << ["Set the #{gaps.pluck(:label).to_sentence} system account#{'s' if gaps.size > 1}", :system_accounts] if gaps.any?
      items << ["Set the #{FundLedgerTerms.t(:offset_account).downcase} of #{unruled.map(&:name).to_sentence}", :offsets] if unruled.any?
      items << ["Approve the opening balance first", :opening] unless opening_approved?
      items << ["Resolve #{conflicts.size} mapping #{conflicts.size == 1 ? 'conflict' : 'conflicts'}", :conflicts] if conflicts.any?
      items
    end
  end

  def ready?
    blockers.empty?
  end

  # E8: a distribution payment since go-live withheld tax
  def taxed_distributions?
    distributions_since_go_live.where.not(tax_with_fees_cents: 0).exists?
  end

  private

  def distributions_since_go_live
    scope = CapitalDistributionPayment.where(fund_id: fund.id)
    setting.go_live_date ? scope.where(payment_date: setting.go_live_date..) : scope
  end

  # Something other than tax and reinvestment was taken off a payment (LLD spike: ~7% of payments)
  def other_fees_charged?
    scope = CapitalRemittance.joins(:capital_call).where(fund_id: fund.id, capital_calls: { deleted_at: nil }).where.not(other_fee_cents: 0)
    scope = scope.where(capital_calls: { due_date: setting.go_live_date.. }) if setting.go_live_date
    scope.exists?
  end

  def distribution_deductions?
    distributions_since_go_live
      .exists?(["ABS(gross_payable_cents - net_payable_cents - tax_with_fees_cents - reinvestment_with_fees_cents) >= 1"])
  end
end
