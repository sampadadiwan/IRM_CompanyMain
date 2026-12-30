# "Ask for KYC" on an opportunity, deal or secondary sale: an investor onboarded into it gets a blank KYC to fill in, and
# cannot move forward until the firm has verified it (WaitsForKyc).
module AsksForKyc
  extend ActiveSupport::Concern
  include KycFormSettings

  included do
    # Declared, not only a column, so the screens work before its migration has run
    attribute :ask_for_kyc, :boolean, default: false
  end

  # Not for a firm without KYCs: nobody there could verify one, so nothing would ever move
  def asks_for_kyc?
    ask_for_kyc && entity.permissions.enable_kycs?
  end

  # The form chosen counts only while a KYC is asked for: turning that off hides the choice, so it must not go on refusing KYCs
  def kyc_form_type_for(kyc_class_name)
    super if asks_for_kyc?
  end
end
