# ① System accounts: which of the fund's own statement accounts is the Bank, the Drawdown receivable, the TDS payable…
# — the fixed accounts the recipes write to (design Key concepts: System account). Funds keep their own account names;
# the recipe code only ever asks for a kind ("bank"). Called "roles" until 2026-11-11: renamed because "role" means a
# user's permission (Approver, Company admin) everywhere else in the app.
# Worked examples H2, X1, X5 — openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerSystemAccount < ApplicationRecord
  # kind => [account type it must have, label, one-line help]. The label and help shown are the market's
  # (FundLedgerTerms: config/locales/fund_ledger.*.yml — "Bank" in India, "Cash" in the US); these are the fallback.
  KINDS = {
    "bank" => ["asset", "Bank", "Collections, payments, purchases, sales, distributions and every expense or income that settles against the bank"],
    "drawdown_receivable" => ["asset", "Drawdown receivable", "Money investors have been asked for but haven't sent"],
    "investments_cost" => ["asset", "Investments at cost", "What the fund paid for the holdings it still has"],
    "fv_adjustment" => ["asset", "FV adjustment", "Fair value of the holdings minus their cost"],
    "contributions" => ["capital", "Contributions", "Capital called from investors (and reinvested distributions)"],
    "distributions" => ["capital", "Distributions", "Money paid back to investors, gross of tax withheld"],
    "realised_gain" => ["gain_loss", "Realised gain", "Sale proceeds minus the cost of what was sold"],
    "unrealised_gain" => ["gain_loss", "Change in unrealised gain", "Change in fair value minus cost of the holdings"],
    "tds_payable" => ["liability", "TDS payable", "Tax withheld from distributions, owed to the government until deposited"],
    "fee_payable" => ["liability", "Fee payable", "Fees owed to the manager (and other deductions from distributions)"],
    "other_fees" => ["liability", "Other fees collected", "Fees charged on top of capital calls (stamp duty, setup fees, default interest…), held until paid onward"]
  }.freeze

  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  belongs_to :account, class_name: "FinancialStatementAccount", foreign_key: :financial_statement_account_id
  attr_readonly :entity_id, :fund_id

  validates :kind, inclusion: { in: KINDS.keys }, uniqueness: { scope: :fund_id }, length: { maximum: 30 }
  validate :account_of_same_fund
  validate :account_of_kind_type

  def self.label(kind)
    FundLedgerTerms.account_label(kind)
  end

  def self.help(kind)
    FundLedgerTerms.account_help(kind)
  end

  def self.required_type(kind)
    KINDS.dig(kind.to_s, 0)
  end

  def label
    self.class.label(kind)
  end

  private

  # X5: a system account can only be one of the fund's own accounts
  def account_of_same_fund
    errors.add(:financial_statement_account_id, "belongs to another fund") if account && account.fund_id != fund_id
  end

  # X1: e.g. "Bank must be an asset account"
  def account_of_kind_type
    type = self.class.required_type(kind)
    return if account.nil? || type.nil? || account.account_type == type

    errors.add(:base, "#{label} must be #{%w[asset].include?(type) ? 'an' : 'a'} #{FinancialStatementAccount::TYPE_LABELS[type].downcase} account")
  end
end
