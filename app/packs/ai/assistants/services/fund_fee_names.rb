# frozen_string_literal: true

# Which entry names are a management fee, the tax on it, or carry (fund_fees). Firms name their own entries, so they are known by their words.
module FundFeeNames
  MANAGEMENT = /\b(management|mgmt\.?|advisory)\s*fees?\b/i
  TAX = /\b[csi]?gst\b|\bvat\b|\btax\b/i
  # "Management Fee (incl. GST)" and "Management Fee + GST" are the fee with its tax in it, not a tax
  WITH_TAX = /\bincl|(?:\+|&|\band\b|\bplus\b|\bwith\b)\s*[csi]?(?:gst|vat|tax)\b/i
  # "Management Fee (excl. GST)" is the fee alone
  BEFORE_TAX = /\b(?:excl\w*\.?|before|without)\s*(?:of\s+)?[csi]?(?:gst|vat|tax)\b/i
  # Names that hold a fee's balance, its payment, its rate, tax held back on it or a total of it, or a line of the financial statements ("FS · …"), not a charge
  NOT_A_CHARGE = /\bto date\b|\b(paid|payable|accrued|rebate|waiver|waived|balance|income|tds|withh\w+|rate|offsets?|opening|closing)\b|\A(fs|quarterly|ytd|since inception|total)\b/i
  CARRY = /\bcarry\b|\bcarried interest\b|\bperformance fees?\b/i
  # Of these, the ones that can only be a balance: a performance fee may also be a charge
  CARRY_BALANCE = /\bcarry\b|\bcarried interest\b/i
  # The name CapHive itself reads for net IRR
  ESTIMATED_CARRY = "Estimated Carry"

  def fee?(name) = charge?(name) && (!name.to_s.match?(TAX) || name.to_s.match?(WITH_TAX) || name.to_s.match?(BEFORE_TAX))
  def tax?(name) = charge?(name) && !fee?(name)
  # The fee and its tax in one amount: neither a rate nor a tax percent can be tested on it
  def fee_with_tax?(name) = charge?(name) && name.to_s.match?(TAX) && name.to_s.match?(WITH_TAX)

  private

  def charge?(name) = name.to_s.match?(MANAGEMENT) && !name.to_s.match?(NOT_A_CHARGE)
end
