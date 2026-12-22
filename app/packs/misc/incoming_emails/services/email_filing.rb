# frozen_string_literal: true

# Smart email filing: the one switch, the email domain and the records that can take filed email.
# Design: openspec/changes/smart-email-filing/design.md (D3)
module EmailFiling
  # Records with an Emails tab and an address of their own => the word their address starts with.
  # A fixed map: a type named by a request or an address is only ever looked up here, never constantized.
  RECORD_TYPES = {
    "Investor" => "stakeholder",
    "InvestorKyc" => "kyc",
    "CapitalCommitment" => "commitment",
    "Fund" => "fund"
  }.freeze

  # UpdateInvestor.merge keeps the stakeholder that was merged away, renamed to end in this
  MERGED_AWAY = "- Defunct/Inactive"

  module_function

  # E34 — Edge case: a stakeholder merged into another keeps its primary email and its address, but takes no more email
  #   openspec/changes/smart-email-filing/business-rules.md#1-receiving-and-matching--phase-1
  def merged_away?(record)
    record.is_a?(Investor) && record.investor_name.to_s.end_with?(MERGED_AWAY)
  end

  # The domain SendGrid delivers to this environment, or nil when none is configured
  def domain
    ENV["INCOMING_EMAIL_DOMAIN"].presence&.downcase
  end

  # Addresses are shown, and email is filed without a person choosing, only where the webhook is verified:
  # without the token anyone could post an email that claims to have passed SendGrid's sender check (D3).
  # X4 — Error case: verification is off, so nothing is filed automatically
  #   openspec/changes/smart-email-filing/business-rules.md#1-receiving-and-matching--phase-1
  def enabled?
    domain.present? && ENV["SENDGRID_INBOUND_ENFORCE"] == "1"
  end

  # The type key of a record. KYCs are STI, so ask for the base class ("InvestorKyc")
  def type_of(record)
    name = record.class.base_class.name
    name if RECORD_TYPES.key?(name)
  end

  # The record replies to an email about `record` are saved on, or nil when it has no Emails tab.
  # E26 — a call or distribution notice is about a payment: its replies go on the investor's commitment
  #   openspec/changes/smart-email-filing/business-rules.md#5-save-replies--phase-4
  def reply_record(record)
    # A payment received against a call: the call's own row first
    record = record.capital_remittance if record.is_a?(CapitalRemittancePayment)
    record = record.capital_commitment if record.is_a?(CapitalRemittance) || record.is_a?(CapitalDistributionPayment)
    record if record && type_of(record)
  end

  # The record a type and id name, or nil: an unknown type never reaches a class lookup
  def find_record(type, id)
    return nil unless RECORD_TYPES.key?(type.to_s)

    type.to_s.constantize.find_by(id:)
  end

  # Many records at once: { ["InvestorKyc", 5] => record }, one query per type (the Needs Filing list)
  def load_records(pairs)
    pairs.uniq.group_by(&:first).each_with_object({}) do |(type, typed), found|
      next unless RECORD_TYPES.key?(type)

      typed_ids = typed.map(&:last)
      type.constantize.where(id: typed_ids).find_each { |record| found[[type, record.id]] = record }
    end
  end
end
