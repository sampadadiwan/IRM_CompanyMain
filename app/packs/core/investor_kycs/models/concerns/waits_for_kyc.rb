# An interest or deal investor whose opportunity, deal or sale asks for a KYC (AsksForKyc) does not move forward until
# its linked KYC is verified. Moving back, declining, withdrawing and editing details are never held up, and what
# already moved stays, also when the setting is turned on or the KYC un-verified later.
#
# The including model says what forward is: `moves_forward?`.
module WaitsForKyc
  extend ActiveSupport::Concern
  include KycFormRequired

  included do
    belongs_to :investor_kyc, optional: true

    validate :kyc_is_the_investors_own
    validate :kyc_verified_before_moving
    # Again on save: some callers save without validations (InterestAction#save)
    before_save :stop_without_verified_kyc
  end

  def waiting_for_kyc?
    kyc_settings.asks_for_kyc? && !investor_kyc&.verified
  end

  # What to tell the person who tried to move it
  def kyc_wait_message
    need = investor_kyc ? "the KYC of #{investor_kyc.full_name.presence || investor&.investor_name} must be verified first" : "link a KYC and verify it first"
    "Waiting for KYC: #{need}"
  end

  # The KYC's id comes from the request: a new link must be to a KYC of this investor, at this firm
  def another_investors_kyc?
    return false unless investor_kyc_id && (will_save_change_to_investor_kyc_id? || will_save_change_to_investor_id?)
    # No such KYC
    return true if investor_kyc.nil?

    investor_kyc.investor_id != investor_id || investor_kyc.entity_id != entity_id
  end

  private

  def kyc_is_the_investors_own
    errors.add(:investor_kyc, "belongs to another investor") if another_investors_kyc?
  end

  def kyc_verified_before_moving
    errors.add(:base, kyc_wait_message) if moves_forward? && waiting_for_kyc?
  end

  def stop_without_verified_kyc
    return unless (moves_forward? && waiting_for_kyc?) || wrong_kyc_form? || another_investors_kyc?

    # The callers that skip validations read the reason from here
    valid? if errors.empty?
    throw :abort
  end
end
