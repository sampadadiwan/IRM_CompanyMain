# ⑩ A split: moves part of one line a recipe writes into an account the fund picks — the way to record more detail than
# the fixed recipes do, without ever unbalancing a transaction (the line shrinks by exactly what the split takes).
#   part   which recipe line (PARTS): e.g. distribution_deductions = the distribution's "other deductions" in Fee payable
#   basis  how much moves:
#            fee      — a call fee / distribution fee, by name (its amount on each remittance / payment, as CapHive
#                       computed it); only on the parts a fee type feeds (Other Fees, Tax, Expense)
#            amount   — a number custom field on the record (e.g. "Exit Cost" on a sale)
#            category — a choice custom field: records whose value matches move whole (e.g. Distribution Type = Income)
#   name   the fee's name, or the custom field's name; value: the choice (category only)
# FundLedgerSplitter works out the amounts; the recipes and the Transactions page apply them.
# Worked examples H30–H35, E82, E83, X28 — openspec/changes/fund-ledger-derived/business-rules.md#7-splits-and-event-checks--phase-6
class FundLedgerSplit < ApplicationRecord
  # part => the record it reads, the system account of the line it splits, the line's sign (as the recipe writes it),
  #         the fee type whose fees make up the line (nil: no fee basis), and how the screens name it
  PARTS = {
    "call_other_fees" => { record: "CapitalRemittance", kind: "other_fees", sign: 1, fee_type: "Other Fees",
                           event: "Capital call", label: "Other Fees charged with the call" },
    "distribution_gross" => { record: "CapitalDistributionPayment", kind: "distributions", sign: -1, fee_type: nil,
                              event: "Distribution", label: "Gross distribution" },
    "distribution_tax" => { record: "CapitalDistributionPayment", kind: "tds_payable", sign: 1, fee_type: "Tax",
                            event: "Distribution", label: "Tax withheld" },
    "distribution_deductions" => { record: "CapitalDistributionPayment", kind: "fee_payable", sign: 1, fee_type: "Expense",
                                   event: "Distribution", label: "Other deductions (Expense fees)" },
    "purchase_bank" => { record: "PortfolioInvestment", kind: "bank", sign: -1, fee_type: nil,
                         event: "Purchase", label: "Paid from the bank" },
    "sale_bank" => { record: "PortfolioInvestment", kind: "bank", sign: 1, fee_type: nil,
                     event: "Sale", label: "Received in the bank" }
  }.freeze

  BASES = { "fee" => "A fee, by name", "amount" => "A number custom field", "category" => "A choice custom field, by value" }.freeze

  audited associated_with: :fund

  belongs_to :entity
  belongs_to :fund
  belongs_to :account, class_name: "FinancialStatementAccount", foreign_key: :financial_statement_account_id
  attr_readonly :entity_id, :fund_id

  normalizes :name, :value, with: ->(v) { v.to_s.strip.presence }
  # Only a choice field matches a value
  before_validation { self.value = nil unless basis == "category" }

  validates :part, inclusion: { in: PARTS.keys }
  validates :basis, inclusion: { in: BASES.keys }
  validates :name, presence: true, length: { maximum: 100 }
  validates :value, length: { maximum: 100 }
  validates :name, uniqueness: { scope: %i[fund_id part basis value], message: "already has a split on this line" }
  validate :basis_fits_part
  validate :account_allowed

  def self.part_info(part) = PARTS.fetch(part.to_s)

  def info = PARTS.fetch(part)

  # "Distribution — Other deductions (Expense fees)"
  def part_label = "#{info[:event]} — #{info[:label]}"

  # What the split matches, as the screens say it: fee "Carry Paid in distribution" / field exit_cost / Distribution Type = Income
  def rule_label
    case basis
    when "fee" then "#{info[:fee_type]} fee \"#{name}\""
    when "amount" then "custom field \"#{name}\""
    else "\"#{name}\" = \"#{value}\""
    end
  end

  private

  def basis_fits_part
    return unless PARTS.key?(part) && BASES.key?(basis)

    # Fees only feed the Other Fees, Tax and Expense lines
    errors.add(:basis, "can't be a fee for this line: no fee type feeds it") if basis == "fee" && info[:fee_type].nil?
    errors.add(:value, "is needed for a choice field") if basis == "category" && value.blank?
    # A custom field's name is its JSON key: letters, digits and underscores (FormCustomField.to_name)
    errors.add(:name, "must be a custom field's name (letters, digits, underscores)") if basis != "fee" && name.to_s !~ /\A\w+\z/
  end

  def account_allowed
    return if account.nil?

    errors.add(:financial_statement_account_id, "belongs to another fund") if account.fund_id != fund_id
    return unless PARTS.key?(part)

    # The line's own system account can't take its own split (nothing would move)
    own = FundLedgerSystemAccount.where(fund_id:, kind: info[:kind]).pick(:financial_statement_account_id)
    errors.add(:financial_statement_account_id, "is the account this line already goes to") if own == account.id
  end
end
