# Which KYC form a fund, opportunity, deal or secondary sale takes: one setting per KYC type, because individuals and
# companies fill in different forms. Blank: any of the firm's forms, as before the setting existed.
# The rule itself is KycFormRequired, on what a KYC is linked to.
module KycFormSettings
  extend ActiveSupport::Concern

  SETTINGS = { "IndividualKyc" => :individual_kyc_form_type, "NonIndividualKyc" => :non_individual_kyc_form_type }.freeze
  PARAMS = SETTINGS.values.map { |name| :"#{name}_id" }.freeze

  included do
    SETTINGS.each_value { |name| belongs_to name, class_name: "FormType", optional: true }
    validate :kyc_forms_are_ours
  end

  # The form set for a KYC class ("IndividualKyc" / "NonIndividualKyc"), or nil for any
  def kyc_form_type_for(kyc_class_name)
    setting = SETTINGS[kyc_class_name.to_s]
    setting && public_send(setting)
  end

  # Whether a KYC may be linked here
  def takes_kyc_form?(kyc)
    form = kyc_form_type_for(kyc.type || kyc.type_from_kyc_type)
    form.nil? || kyc.form_type_id == form.id
  end

  # The KYCs of a list that may be linked here, for the forms' selects: all of them where no form is set.
  # keep: the id of the KYC a record already has, listed whatever its form, or saving its edit form would unlink it
  def kycs_on_our_form(kycs, keep: nil)
    ours = SETTINGS.keys.reduce(kycs) do |scope, kyc_class_name|
      form_type_id = kyc_form_type_for(kyc_class_name)&.id
      form_type_id ? scope.where("COALESCE(investor_kycs.type, '') <> ? OR investor_kycs.form_type_id = ?", kyc_class_name, form_type_id) : scope
    end
    keep ? ours.or(kycs.where(id: keep)) : ours
  end

  private

  # The id comes from the request: it must be a form of this firm, for that KYC type
  def kyc_forms_are_ours
    SETTINGS.each do |kyc_class_name, setting|
      next unless will_save_change_to_attribute?(:"#{setting}_id")

      form = public_send(setting)
      next if public_send(:"#{setting}_id").nil?

      errors.add(setting, "is not one of your KYC forms") unless form && form.entity_id == entity_id && form.name == kyc_class_name
    end
  end
end
