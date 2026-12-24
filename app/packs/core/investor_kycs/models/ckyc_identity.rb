# One CKYC registry person per fund entity and PAN (design ④, D3). Every KYC of the entity whose PAN
# matches points here, so consent, the CKYC number, OTP limits and (later) registration status are
# shared by e.g. an investor's own KYC and the joint KYC where they are first holder.
#
# Digio knows the identity by customer_ref ("CH-<entity_id>-<id>"), fixed at creation (assumption A13).
#
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/specs/kyc/ckyc-lookup/spec.md - CKYC identity per fund and PAN
class CkycIdentity < ApplicationRecord
  CUSTOMER_TYPES = %w[individual legal_entity].freeze
  STATUSES = %w[not_registered waiting_to_send in_progress awaiting_decision registered rejected failed].freeze
  LABELS = {
    "not_registered" => "Not registered", "waiting_to_send" => "Waiting to send", "in_progress" => "Awaiting registry",
    "awaiting_decision" => "Possible duplicate", "registered" => "Registered", "rejected" => "Rejected", "failed" => "Failed"
  }.freeze
  # An Indian PAN: 5 letters, 4 digits, 1 letter. Anything else (a foreign tax id kept in the PAN
  # field) gets no identity: CKYC only knows PANs, and the column holds 10 characters
  PAN_FORMAT = /\A[A-Z]{5}[0-9]{4}[A-Z]\z/
  # A search's reference id (and search key) is reused for this long (CERSAI's search_key validity)
  SEARCH_REUSE_FOR = 15.days

  # OTP limits per person, the same numbers KycData used per KYC
  OTP_MAX_SENDS = KycData::OTP_MAX_SENDS
  OTP_RESEND_WAIT = KycData::OTP_RESEND_WAIT
  OTP_WINDOW = KycData::OTP_WINDOW

  belongs_to :entity
  # Security item 11: number and status changes, and consent stamps; OTP counters change too often to keep
  audited only: %i[ckyc_number ckyc_status consent_on_file_at current_submission_id]
  has_many :investor_kycs, dependent: :nullify
  has_many :ckyc_submissions, dependent: :restrict_with_error
  belongs_to :current_submission, class_name: "CkycSubmission", optional: true

  attr_readonly :entity_id, :pan

  normalizes :pan, with: ->(pan) { pan.to_s.gsub(/\s+/, "").upcase }

  validates :pan, presence: true, uniqueness: { scope: :entity_id }
  validates :customer_type, inclusion: { in: CUSTOMER_TYPES }
  validates :ckyc_status, inclusion: { in: STATUSES }

  after_create :assign_customer_ref

  # The identity for this KYC's entity + PAN, created on first use; nil when the KYC has no PAN
  def self.for(investor_kyc)
    customer_type = investor_kyc.kyc_type.to_s == "non_individual" ? "legal_entity" : "individual"
    for_pan(investor_kyc.entity_id, investor_kyc.PAN, customer_type)
  end

  # Whether a KYC's PAN (as typed) is one CKYC can know
  def self.pan_shaped?(pan)
    normalize_value_for(:pan, pan).to_s.match?(PAN_FORMAT)
  end

  # The existing identity for a KYC, without creating one (safe on read-only requests)
  def self.existing_for(investor_kyc)
    return unless pan_shaped?(investor_kyc.PAN)

    find_by(entity_id: investor_kyc.entity_id, pan: normalize_value_for(:pan, investor_kyc.PAN))
  end

  def self.for_pan(entity_id, pan, customer_type = "individual")
    pan = normalize_value_for(:pan, pan)
    return if entity_id.blank? || !pan.to_s.match?(PAN_FORMAT)

    find_or_create_by!(entity_id:, pan:) { |identity| identity.customer_type = customer_type }
  rescue ActiveRecord::RecordNotUnique
    find_by!(entity_id:, pan:)
  end

  def individual? = customer_type == "individual"
  def legal_entity? = customer_type == "legal_entity"
  def consent_on_file? = consent_on_file_at.present?
  def registered? = ckyc_number.present?

  # The registration or update now under way for this person, from whichever KYC (E35)
  def submission_in_progress
    current_submission if current_submission&.in_progress?
  end

  # The registry reference from a search still fresh enough to skip searching again (E14)
  def fresh_reference_id
    ckyc_reference_id if ckyc_reference_id.present? && last_searched_at.present? && last_searched_at > SEARCH_REUSE_FOR.ago
  end

  def record_search!(reference_id)
    update!(ckyc_reference_id: reference_id, last_searched_at: Time.current)
  end

  # The kept reference didn't work (expired or replaced at the registry): the next lookup searches again
  def forget_search!
    update!(ckyc_reference_id: nil, last_searched_at: nil)
  end

  # After any successful download: the investor has consented to this fund, and the record's number is known
  def record_download!(ckyc_number:, reference_id: nil)
    attrs = { consent_on_file_at: consent_on_file_at || Time.current, otp_send_count: 0, otp_sent_at: nil }
    attrs[:ckyc_number] = ckyc_number if ckyc_number.present?
    attrs[:ckyc_reference_id] = reference_id if reference_id.present?
    attrs[:ckyc_status] = "registered" if ckyc_number.present? && ckyc_status == "not_registered"
    update!(attrs)
  end

  # ── OTP limits (per person, across all KYCs with this PAN) ──

  def otp_sends_in_window
    return 0 if otp_sent_at.nil? || otp_sent_at < OTP_WINDOW.ago

    otp_send_count.to_i
  end

  def remaining_otp_attempts
    [OTP_MAX_SENDS - otp_sends_in_window, 0].max
  end

  def otp_wait_seconds
    return 0 if otp_sent_at.nil?

    [(otp_sent_at + OTP_RESEND_WAIT - Time.current).ceil, 0].max
  end

  # Why an OTP can't be sent right now, in words the user can act on; nil when it can
  def otp_block_reason
    if remaining_otp_attempts.zero?
      minutes = ((otp_sent_at + OTP_WINDOW - Time.current) / 60).ceil
      "Too many OTP requests for this PAN. Please try again in #{minutes} minute#{'s' if minutes != 1}, or continue without CKYC."
    elsif otp_wait_seconds.positive?
      "Please wait #{otp_wait_seconds} seconds before requesting another OTP."
    end
  end

  def record_otp_sent!
    update!(otp_send_count: otp_sends_in_window + 1, otp_sent_at: Time.current)
  end

  private

  def assign_customer_ref
    update_column(:customer_ref, "CH-#{entity_id}-#{id}")
  end
end
