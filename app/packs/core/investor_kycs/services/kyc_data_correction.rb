# Saves what a user typed on the CKYC / KRA data form and decides what that may do to the KYC:
# refuse it (the KYC is verified) or carry the corrected PAN / date over to the KYC.
#
# Two doors lead here, one rule: the data form (#save) and the KYC lookup form
# (.locked_message, called by InvestorKycsController#compare_kyc_datas).
#
# The check runs before the row is saved: KycData#reset_fetched_data clears the downloaded record when a PAN or
# date changes, so a refused change must never reach #save on the row.
# Worked examples: openspec/changes/ckyc-data-form-fixes/design.md
class KycDataCorrection
  attr_reader :kyc_data

  # @param kyc_data [KycData] a row whose attributes are assigned and not yet saved
  # @param user [User, nil] who is saving, for the log only
  def initialize(kyc_data, user: nil)
    @kyc_data = kyc_data
    @user = user
  end

  # @return [Boolean] true when saved; false with the reason in kyc_data.errors
  def save
    return false unless date_acceptable?
    return refuse_verified if verified_change?

    persist
  end

  # The date the registry is asked with: CKYC checks a company's date of incorporation, KRA asks everyone's
  def date_used?
    kyc_data.kra? || kyc_data.ckyc_business?
  end

  # Name of the date, as the form labels it
  def date_label
    kyc_data.investor_kyc&.non_individual? ? "Date of incorporation" : "Date of birth"
  end

  # What the verified lock says for this row: it names the fields this form has
  def verified_message
    self.class.verified_message(date_used? ? "its PAN and #{date_label.downcase}" : "its PAN")
  end

  def self.verified_message(fields)
    "This KYC is verified, so #{fields} can't be changed. The KYC has to be marked unverified first."
  end

  # The lookup form's door: the refusal message when a verified KYC's PAN or date would change, else nil.
  # A value that was not submitted is not compared; PAN is compared normalised, dates as dates.
  # @param investor_kyc [InvestorKyc] the KYC the lookup form saves
  # @param submitted [ActionController::Parameters, Hash] the lookup form's values
  def self.locked_message(investor_kyc, submitted, user: nil)
    return unless investor_kyc&.persisted? && investor_kyc.verified? && submitted.respond_to?(:key?)

    pan_changed = submitted.key?(:PAN) && normalize_pan(submitted[:PAN]) != normalize_pan(investor_kyc.PAN)
    date_changed = submitted.key?(:birth_date) && cast_date(submitted[:birth_date]) != investor_kyc.birth_date&.to_date
    return unless pan_changed || date_changed

    Rails.logger.info("KycDataCorrection refused the lookup form: investor_kyc=#{investor_kyc.id} user=#{user&.id}")
    verified_message("its PAN and #{investor_kyc.non_individual? ? 'date of incorporation' : 'date of birth'}")
  end

  def self.normalize_pan(pan) = KycData.normalize_value_for(:PAN, pan)

  def self.cast_date(value) = ActiveModel::Type::Date.new.cast(value)

  private

  # 1: a company's CKYC row needs its date. 2: a date the lookup uses can't be in the future.
  def date_acceptable?
    if kyc_data.ckyc_business? && kyc_data.birth_date.blank?
      kyc_data.errors.add(:base, "Date of incorporation is required: CKYC checks it against the company's record.")
      return false
    end

    if date_used? && kyc_data.will_save_change_to_birth_date? && kyc_data.birth_date.present? && kyc_data.birth_date.to_date > Date.current
      kyc_data.errors.add(:base, "#{date_label} can't be in the future")
      return false
    end

    true
  end

  def investor_kyc = kyc_data.investor_kyc

  # 3: the PAN of existing data changes on a verified KYC. 4: the date of this KYC's own PAN would change.
  # A new row for another PAN, a mobile change and a re-fetch with the same values are not changes to the KYC.
  def verified_change?
    return false unless investor_kyc&.verified?
    return true if kyc_data.persisted? && kyc_data.will_save_change_to_PAN?

    own_pan_row? && date_used? && kyc_data.will_save_change_to_birth_date? && kyc_data.birth_date&.to_date != investor_kyc.birth_date&.to_date
  end

  def refuse_verified
    Rails.logger.info("KycDataCorrection refused the data form: kyc_data=#{kyc_data.id} investor_kyc=#{investor_kyc.id} user=#{@user&.id}")
    kyc_data.errors.add(:base, verified_message)
    false
  end

  # The row is for the KYC's own PAN (not one added by hand, or left from before the KYC's PAN was corrected)
  def own_pan_row?
    self.class.normalize_pan(investor_kyc.PAN) == kyc_data.PAN
  end

  # 5: row and KYC are saved together, or neither
  def persist
    pan_changed = kyc_data.persisted? && kyc_data.will_save_change_to_PAN?
    saved = false
    ActiveRecord::Base.transaction do
      saved = kyc_data.save && carry_to_kyc(pan_changed)
      raise ActiveRecord::Rollback unless saved
    end
    saved
  end

  # The KYC finds its CKYC/KRA data by its own PAN and seeds every new lookup with its own date, so a PAN or date
  # corrected here has to be the KYC's too (staging, KYC 2056: "No CKYC/KRA Data found" right after a good OTP;
  # a corrected date came back as the old one on the next lookup). Saved without the full form's checks, like the
  # lookup step's own save of the PAN. A verified KYC never gets here with a change (#verified_change?).
  def carry_to_kyc(pan_changed)
    return true if investor_kyc.nil? || investor_kyc.verified?

    investor_kyc.PAN = kyc_data.PAN if pan_changed && investor_kyc.PAN != kyc_data.PAN
    investor_kyc.birth_date = kyc_data.birth_date.to_date if carry_date?
    return true unless investor_kyc.changed?

    return true if investor_kyc.save(validate: false)

    kyc_data.errors.add(:base, "The KYC could not be updated with the corrected details.")
    false
  end

  # A person's CKYC row has no date input, and a row for another PAN is another person's date
  def carry_date?
    date_used? && kyc_data.birth_date.present? && own_pan_row? && kyc_data.birth_date.to_date != investor_kyc.birth_date&.to_date
  end
end
