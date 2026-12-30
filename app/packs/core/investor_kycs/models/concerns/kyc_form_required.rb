# A KYC linked to a commitment, interest or deal investor must be on the form its fund, opportunity, deal or sale asks
# for (KycFormSettings). Asked only when the link changes, so what was linked before is left alone.
# The including model says where the setting is: `kyc_settings_from :fund`.
module KycFormRequired
  extend ActiveSupport::Concern

  included do
    class_attribute :kyc_settings_parent, instance_writer: false
    validate :kyc_is_on_the_right_form
  end

  class_methods do
    def kyc_settings_from(association)
      self.kyc_settings_parent = association
    end
  end

  def kyc_settings
    public_send(kyc_settings_parent)
  end

  def wrong_kyc_form?
    will_save_change_to_investor_kyc_id? && investor_kyc.present? && kyc_settings.present? && !kyc_settings.takes_kyc_form?(investor_kyc)
  end

  private

  def kyc_is_on_the_right_form
    return unless wrong_kyc_form?

    form = kyc_settings.kyc_form_type_for(investor_kyc.type || investor_kyc.type_from_kyc_type)
    errors.add(:investor_kyc, "must be on the KYC form \"#{form.tag.presence || 'Default'}\": #{kyc_settings.name} only takes that one")
  end
end
