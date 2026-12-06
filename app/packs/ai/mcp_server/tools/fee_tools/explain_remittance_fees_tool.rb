# frozen_string_literal: true

# MCP tool: the fee lines behind one remittance's fees (add-support-assistant-coverage, card ④; H18, E19, X15).
# CapitalRemittance#setup_call_fees (capital_remittance_fees.rb) records each call fee's lines — [name, date,
# cents] — under three json_fields keys when the call is made. Only those keys are read: json_fields also holds
# the firm's custom fields, which are never returned (lld › Security Detail).
class ExplainRemittanceFeesTool < ApplicationMcpTool
  ontology "explain_remittance_fees"

  # The keys setup_call_fees writes, and the name each is returned under
  FEE_AUDIT_KEYS = {
    "capital_fees_audit" => :capital_fees,
    "other_fees_audit" => :other_fees,
    "investment_amount_audit" => :investment_amount
  }.freeze

  def self.call(server_context:, capital_remittance_id:)
    # X15 — another firm's remittance reads as not found
    remittance, message = McpRecordLookup.find(server_context[:user], "CapitalRemittance", capital_remittance_id)
    return error(message) unless remittance

    currency = remittance.fund.currency
    audit = remittance.json_fields.to_h.slice(*FEE_AUDIT_KEYS.keys)
    buckets = FEE_AUDIT_KEYS.to_h { |key, label| [label, bucket(audit[key], currency)] }
    total_cents = buckets[:capital_fees][:total_cents] + buckets[:other_fees][:total_cents]
    result = buckets.transform_values { |bucket| bucket.except(:total_cents) }
    result[:total_fees] = Money.new(total_cents, currency).format
    # E19 — nothing recorded: say so rather than return empty lists only
    result[:message] = "There are no fee lines on this remittance." if buckets.values.all? { |bucket| bucket[:lines].empty? }
    json(result)
  end

  # @param recorded [Array<Array>, nil] one array of [name, date, cents] lines per call fee
  # @return [Hash] { lines:, total:, total_cents: }
  def self.bucket(recorded, currency)
    lines = Array(recorded).flatten(1).select { |line| line.is_a?(Array) && line.size >= 3 }
    total_cents = lines.sum { |line| line[2].to_d }
    { lines: lines.map { |name, date, cents| { name:, date:, amount: Money.new(cents.to_d, currency).format } },
      total: Money.new(total_cents, currency).format, total_cents: }
  end
end
