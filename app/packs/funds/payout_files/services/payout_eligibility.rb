# frozen_string_literal: true

# ④ Ready or left out: one row per payment of a distribution, ready for the payout file or left out with the first
# matching reason, in the spec's order (the last three are NACHA only). Reads only; rows are plain structs, so the
# file writers (⑤) never query.
# openspec/changes/distribution-payout-files/design.md (card ④)
# Worked examples H11, H12, H18, E24–E42, E102, X21 — openspec/changes/distribution-payout-files/business-rules.md
class PayoutEligibility
  # The largest amount one ACH entry can carry: 10 digits of cents (E38, E39)
  NACHA_MAX_CENTS = 9_999_999_999
  # E30–E33 — what NACHA accepts as an account number once spaces and dashes are dropped
  NACHA_ACCOUNT = /\A[A-Za-z0-9]{4,17}\z/
  # E102 — the left-out reason for a KYC nobody has verified
  KYC_NOT_VERIFIED = "KYC not verified"

  # routing_values: routing field → the KYC's value, for every routing field the format reads (a template can read two)
  ReadyRow = Struct.new(:payment_id, :kyc_id, :investor_name, :investing_entity, :folio_id, :routing, :account,
                        :account_type_label, :account_type_code, :sec_code, :amount_cents, :bank_name, :routing_values,
                        keyword_init: true)
  # what_to_do: :kyc (fix the KYC), :format (map it on the format page), :batch (see the open batch), or nil
  LeftOutRow = Struct.new(:payment_id, :kyc_id, :investor_name, :amount_cents, :reason, :what_to_do, keyword_init: true)
  Result = Struct.new(:ready, :left_out, keyword_init: true) do
    def ready_total_cents = ready.sum(&:amount_cents)
    def left_out_total_cents = left_out.sum(&:amount_cents)
    def ready? = ready.any?
  end

  def self.call(distribution, format)
    new(distribution, format).call
  end

  # H6 — the mapping page's example: the first payment of the fund's latest approved distribution, as a ReadyRow
  # whatever its state (it only shows what each column would hold). nil when the fund has none.
  def self.example_row(fund, format)
    distribution = CapitalDistribution.where(fund_id: fund.id, approved: true).order(distribution_date: :desc, id: :desc).first
    return nil unless distribution

    payment = distribution.capital_distribution_payments.select(:id, :investor_name, :net_payable_cents, :folio_id, :capital_commitment_id)
                          .includes(capital_commitment: :investor_kyc).order(:id).first
    kyc = payment&.capital_commitment&.investor_kyc
    return nil unless kyc

    [new(distribution, format).ready_row(payment, kyc, payment.net_payable_cents.to_d.truncate.to_i), distribution]
  end

  def initialize(distribution, format)
    @distribution = distribution
    @format = format
  end

  def call
    # Read 1 (+2 preloads): the payments with only the columns used (large table), their commitment and KYC
    payments = @distribution.capital_distribution_payments
                            .select(:id, :investor_name, :net_payable_cents, :completed, :folio_id, :capital_commitment_id, :fund_id)
                            .includes(capital_commitment: :investor_kyc)
                            .order(:id).to_a
    kyc_ids = payments.filter_map { |payment| payment.capital_commitment&.investor_kyc_id }
    # Read 2: KYCs with a bank change awaiting a second approver
    @awaiting = awaiting_kyc_ids(kyc_ids)
    # Read 3: payments held by an open batch → its number
    @held = PayoutBatch.held_payment_ids(@distribution.id)

    result = Result.new(ready: [], left_out: [])
    payments.each do |payment|
      row = classify(payment)
      row.is_a?(ReadyRow) ? result.ready << row : result.left_out << row
    end
    result
  end

  private

  def awaiting_kyc_ids(kyc_ids)
    return Set.new if kyc_ids.empty?

    # unscope(:order) before DISTINCT: MySQL refuses ORDER BY columns outside the select list
    BankDetailChange.awaiting.where(investor_kyc_id: kyc_ids).unscope(:order).distinct.pluck(:investor_kyc_id).to_set
  end

  # The 10 reasons in order; the first that matches wins (E24)
  def classify(payment)
    kyc = payment.capital_commitment&.investor_kyc
    # Whole cents, as the payments grid shows them (E27: 0.4 cents is nothing to pay; E43: 123456.7 → 123456)
    cents = payment.net_payable_cents.to_d.truncate.to_i
    name = kyc&.full_name.presence || payment.investor_name

    left = ->(reason, what_to_do = :kyc) { LeftOutRow.new(payment_id: payment.id, kyc_id: kyc&.id, investor_name: name, amount_cents: cents, reason:, what_to_do:) }

    # 1 — E24
    return left.call("Already completed", nil) if payment.completed
    # 2 — H18
    return left.call("Already in open Batch ##{@held[payment.id]}", :batch) if @held.key?(payment.id)
    # 3 — E25, E26, E27
    return left.call("Nothing to pay", nil) unless cents.positive?
    # 4 — E28
    return left.call("No KYC on this folio", nil) if kyc.nil?
    # 5 — H11 (Blue Pine). Before 6: a bank change also unverifies the KYC, and this is the more useful reason
    return left.call("Bank change awaiting a second approver") if @awaiting.include?(kyc.id)
    # 6 — E102: only a KYC someone verified is paid (user decision 2026-12-09) — an investor's own first entry of
    # bank details makes no bank change record, so without this it could be paid unchecked. NACHA and templates alike.
    return left.call(KYC_NOT_VERIFIED) unless kyc.verified

    # 7 — E29–E33: spaces and dashes dropped before checking (and writing)
    account = kyc.bank_account_number.to_s.gsub(/[\s-]/, "")
    return left.call("Account number missing") if account.empty?
    # Only the last 4 characters are ever shown on a screen (Security item 9)
    return left.call("Account number ending #{account.last(4)} is not valid (#{account.size} characters)") if @format.nacha? && !account.match?(NACHA_ACCOUNT)

    routing = AbaRouting.normalize(@format.routing_for(kyc))
    type_label = kyc.bank_account_type.to_s.strip
    type_code = @format.account_type_code(type_label)
    # H12 — a bank template checks none of these: the template decides what its bank needs
    if @format.nacha?
      # 8 — E34, E35, H11 (Harbor)
      return left.call("Routing number missing") if routing.blank?
      return left.call("Routing number #{routing} is not valid") unless AbaRouting.valid?(routing)
      # 9 — E36, E37
      return left.call(type_label.empty? ? "Account type missing" : "Account type '#{type_label}' is not set up for ACH", :format) if type_code.nil?
      # 10 — E38, E39
      return left.call("Amount over $99,999,999.99 is too large for one ACH entry", nil) if cents > NACHA_MAX_CENTS
    end

    ready_row(payment, kyc, cents)
  end

  public

  # A payment as the writers need it: no query, and only cleaned-up values (spaces and dashes dropped, E30, E35)
  def ready_row(payment, kyc, cents)
    type_label = kyc.bank_account_type.to_s.strip
    routing_values = @format.routing_fields.index_with { |field| AbaRouting.normalize(@format.routing_for(kyc, field)) }
    # The bank code recorded on the batch item: NACHA's routing number, or the first bank code a template writes
    # (the column holds 20 characters; a template's codes are written in full, from routing_values)
    routing = @format.nacha? ? AbaRouting.normalize(@format.routing_for(kyc)) : routing_values.values.compact.first&.first(20)
    ReadyRow.new(payment_id: payment.id, kyc_id: kyc.id, investor_name: payment.investor_name,
                 investing_entity: kyc.full_name.presence || payment.investor_name, folio_id: payment.folio_id,
                 routing:, account: kyc.bank_account_number.to_s.gsub(/[\s-]/, ""),
                 account_type_label: type_label, account_type_code: @format.account_type_code(type_label),
                 sec_code: kyc.individual? ? "PPD" : "CCD", amount_cents: cents, bank_name: kyc.bank_name, routing_values:)
  end
end
