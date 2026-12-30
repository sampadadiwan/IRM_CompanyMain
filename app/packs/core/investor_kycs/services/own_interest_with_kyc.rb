# An investor sends their own interest in an opportunity or sale that asks for a KYC. They pick one of their KYCs; with
# none, a blank one is made and linked as the interest is saved, and its link is emailed to them as for a fund.
#
#   result = OwnInterestWithKyc.new(interest, user:, kyc_type:).call { InterestCreate.call(interest:) }
#   result.success?
#
# Everyone else (the firm's staff, a relationship manager) and every record that asks for no KYC goes straight through.
class OwnInterestWithKyc
  Refused = Struct.new(:success?)

  attr_reader :new_kyc

  def initialize(interest, user:, kyc_type: nil)
    @interest = interest
    @user = user
    @kyc_type = InvestorKyc.kyc_types.value?(kyc_type) ? kyc_type : InvestorKyc.kyc_types[:individual]
  end

  # The KYCs they may pick: their own, on the form asked for
  def self.choices(interest)
    interest.kyc_settings.kycs_on_our_form(InvestorKyc.where(entity_id: interest.kyc_settings.entity_id, investor_id: interest.investor_id),
                                           keep: interest.investor_kyc_id_in_database)
  end

  def self.applies?(interest, user)
    user.curr_role_investor? && !user.has_cached_role?(:rm) && interest.kyc_settings.asks_for_kyc?
  end

  def call(&)
    return yield unless self.class.applies?(@interest, @user) && @interest.investor_kyc.nil? && @interest.investor
    return refuse(:investor_kyc, "must be chosen: #{@interest.kyc_settings.name} asks for one") if self.class.choices(@interest).exists?

    save_with_new_kyc(&)
  end

  private

  # Both or neither, and nothing is queued until both are saved (as in InvestorOnboard)
  def save_with_new_kyc
    result = nil
    DeferJobsToCommit.during do
      ActiveRecord::Base.transaction(requires_new: true) do
        result = create_kyc ? yield : refuse(:investor_kyc, "could not be created: #{@new_kyc.errors.full_messages.to_sentence}")
        raise ActiveRecord::Rollback unless result.success?
      end
    end

    result.success? ? email_link : forget_kyc
    result
  end

  def create_kyc
    kyc_class_name = @kyc_type == InvestorKyc.kyc_types[:individual] ? "IndividualKyc" : "NonIndividualKyc"
    @new_kyc = InvestorKyc.new(entity_id: @interest.kyc_settings.entity_id, investor: @interest.investor, kyc_type: @kyc_type,
                               full_name: @interest.investor.investor_name)
    # Left to the firm's default form when none is set (InvestorKyc#setup_form_type)
    @new_kyc.form_type = @interest.kyc_settings.kyc_form_type_for(kyc_class_name)
    # A blank form, for them to fill in next
    return false unless InvestorKycCreate.call(investor_kyc: @new_kyc, investor_user: false, user_id: @user.id).success?

    # Read again: saving made it an Individual or Non Individual KYC
    @interest.investor_kyc = @new_kyc = InvestorKyc.find(@new_kyc.id)
    true
  end

  def email_link
    @new_kyc.update_column(:send_kyc_form_to_user, true)
    SendKycFormJob.perform_later(@new_kyc.id)
  end

  # Rolled back: the form shows again without it
  def forget_kyc
    @interest.investor_kyc = nil
    @new_kyc = nil
  end

  def refuse(attribute, message)
    # Their other mistakes too, so all are shown at once
    @interest.valid?
    @interest.errors.add(attribute, message)
    Refused.new(false)
  end
end
