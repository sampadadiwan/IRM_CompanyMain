# frozen_string_literal: true

# The investor's open request to unlock a submitted or verified KYC ("Updates Required"), kept in
# InvestorKyc#json_fields["update_request"] so the fund sees it on the KYC page until someone acts on it.
# KycVerificationStore::AGENT_KEYS lists the key, so saving the KYC form does not wipe it.
class KycUpdateRequest
  KEY = "update_request"

  # @param kyc [InvestorKyc]
  # @param user [User] the investor, or their advisor
  # @param message [String] what they wrote (InvestorKyc.update_request_note)
  def self.record(kyc, user:, message:)
    write(kyc, { "by_id" => user.id, "by" => user.full_name, "at" => Time.current.iso8601(3), "message" => message })
  end

  # The fund re-opened the KYC, or dismissed the request
  def self.clear(kyc)
    write(kyc, nil)
  end

  # @return [Hash, nil] by, at (Time) and message of the request still waiting for the fund
  def self.pending(kyc)
    request = kyc.json_fields&.dig(KEY)
    # An open KYC can be edited already: nothing to unlock. The verified flag too: submission_status was added later
    # without filling in existing KYCs, so thousands of verified ones still read "not_sent"
    return if request.blank? || !(kyc.verified || kyc.submission_completed? || kyc.submission_verified?)

    asked_at = Time.zone.parse(request["at"].to_s)
    # Sent to the fund again since they asked: the request was dealt with some other way
    return if asked_at.nil? || (kyc.submitted_at && kyc.submitted_at > asked_at)

    request.merge("at" => asked_at)
  end

  # Under the row's lock and on a fresh copy: json_fields also holds the custom fields and the document check's data
  def self.write(kyc, request)
    InvestorKyc.transaction do
      fresh  = InvestorKyc.lock.find(kyc.id)
      fields = (fresh.json_fields || {}).except(KEY)
      fields[KEY] = request if request
      # Bookkeeping, not the KYC's details: skips the callbacks, as KycVerificationStore does
      fresh.update_columns(json_fields: fields)
    end
  end
  private_class_method :write
end
