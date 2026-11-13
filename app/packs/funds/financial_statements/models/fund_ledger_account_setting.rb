# ① Per-account ledger settings, kept off the FS accounts table (design D15):
#   settles_against — for an income or expense account, the asset or liability account that takes the other leg
#                     of every entry mapped to it (design Key concepts: Settles against)
#   tax_type        — for an income or gain account, the AIF pass-through label (Income by tax type summary)
# Worked examples H3, E43, X6, X7 — openspec/changes/fund-ledger-derived/business-rules.md#1-availability-mode-and-switch-on--phase-1
class FundLedgerAccountSetting < ApplicationRecord
  TAX_TYPES = { "interest" => "Interest", "dividend" => "Dividend", "stcg" => "STCG", "ltcg" => "LTCG",
                "business" => "Business income", "unrealised" => "Not taxable until realised" }.freeze
  # Accounts whose entries take a settles-against leg
  SETTLING_TYPES = %w[income expense].freeze
  # Accounts that may carry a tax type
  TAXED_TYPES = %w[income gain_loss].freeze
  # Accounts a settles-against leg may land on
  TARGET_TYPES = %w[asset liability].freeze

  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  belongs_to :account, class_name: "FinancialStatementAccount", foreign_key: :financial_statement_account_id, inverse_of: :ledger_setting
  belongs_to :settles_against, class_name: "FinancialStatementAccount", foreign_key: :settles_against_account_id, optional: true
  attr_readonly :entity_id, :fund_id, :financial_statement_account_id

  validates :financial_statement_account_id, uniqueness: true
  validates :tax_type, inclusion: { in: TAX_TYPES.keys }, allow_blank: true
  validate :same_fund
  validate :settles_against_allowed
  validate :tax_type_allowed

  before_validation { self.tax_type = nil if tax_type.blank? }

  # The market's label (fund_ledger.tax_types: STCG / LTCG in India, short- / long-term capital gain in the US)
  def tax_type_label
    self.class.tax_type_label(tax_type)
  end

  def self.tax_type_label(key)
    return if key.blank?

    I18n.t("fund_ledger.tax_types.#{key}", locale: FundLedgerTerms.locale, default: TAX_TYPES[key])
  end

  # [[label, key]] for a select, in the market's words
  def self.tax_type_options = TAX_TYPES.keys.map { |key| [tax_type_label(key), key] }

  private

  def same_fund
    errors.add(:financial_statement_account_id, "belongs to another fund") if account && account.fund_id != fund_id
    errors.add(:settles_against_account_id, "belongs to another fund") if settles_against && settles_against.fund_id != fund_id
  end

  # X6: the other leg lands on an asset or liability; X7: only income and expense accounts settle
  def settles_against_allowed
    return if settles_against.nil?

    errors.add(:base, "Offset account is only for income and expense accounts") unless SETTLING_TYPES.include?(account&.account_type)
    return if TARGET_TYPES.include?(settles_against.account_type)

    errors.add(:base, "Offset account must be an asset or liability account")
  end

  # E43: a tax type on an expense (or a balance-sheet account) is refused
  def tax_type_allowed
    return if tax_type.blank? || TAXED_TYPES.include?(account&.account_type)

    errors.add(:base, "Tax type is only for income and gain accounts")
  end
end
