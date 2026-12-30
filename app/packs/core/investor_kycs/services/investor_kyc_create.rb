class InvestorKycCreate < InvestorKycAction
  # L14 — the records a new KYC can be attached to (the KYC form's hidden owner_type)
  KYC_OWNER_TYPES = %w[CapitalCommitment ExpressionOfInterest].freeze

  step :check_required_file_custom_fields # validate required File custom fields before save bypasses model validations
  step :save
  step :associate_with_owner
  left :handle_errors, Output(:failure) => End(:failure)
  step :fix_folder_paths
  step :send_kyc_form_on_create
  step :enable_kyc
  step :validate_bank
  step :validate_pan_card
  step :updated_notification
  step :journey_hook

  # Checks required File-type custom fields BEFORE save because company admins use save(validate:false),
  # which bypasses model validations. File fields store docs as Documents (not json_fields), so we
  # check the in-memory documents association rather than json_fields.
  # Skipped entirely when this is an interim/draft save (validate: false) — that flag exists precisely
  # so investors and fund employees can save partial KYCs and complete them later.
  def check_required_file_custom_fields(ctx, investor_kyc:, **)
    validate = ctx[:validate].nil? ? ctx[:investor_user] : ctx[:validate]
    return true unless validate

    # Use type_from_kyc_type to resolve the STI subclass name; class.name may still be InvestorKyc here
    # because setup_form_type / set_investor_name run in before_save, not before_validation.
    type_name = investor_kyc.respond_to?(:type_from_kyc_type) ? (investor_kyc.type_from_kyc_type || investor_kyc.class.name) : investor_kyc.class.name
    ft = investor_kyc.form_type || investor_kyc.entity&.form_types&.where(name: type_name)&.last
    return true if ft.blank?

    missing = ft.form_custom_fields.where(field_type: "File", required: true, internal: [false, nil], read_only: [false, nil]).reject do |fcf|
      document_name = fcf.label.presence || fcf.name.humanize
      investor_kyc.documents.any? { |d| d.name == document_name }
    end

    missing.each do |fcf|
      investor_kyc.errors.add(:base, "#{fcf.label.presence || fcf.name.humanize} can't be blank")
    end
    missing.empty?
  end

  # This method is used to generate the AML report for the investor_kyc
  def generate_aml_report(ctx, investor_kyc:, **)
    investor_kyc.generate_aml_report(ctx[:user_id]) if investor_kyc.full_name.present? && ctx[:user_id].present? && investor_kyc.entity.entity_setting.aml_enabled
    true
  end

  # This method is used to save the investor_kyc to the associated owner like capital_commitment or expression_of_interest
  def associate_with_owner(ctx, investor_kyc:, **)
    if ctx[:owner_id].present? && ctx[:owner_type].present?
      # L14 — the owner type comes from the request (investor_kycs#create / #update); only a commitment
      # or an EOI carries a KYC, anything else is a 404 (L14-15)
      owner_class = ApplicationRecord.model_class_from_param(ctx[:owner_type], allowed: KYC_OWNER_TYPES)
      raise ActiveRecord::RecordNotFound, "Unknown owner type" unless owner_class

      # The owner must be in the KYC's own firm: the id comes from the request, so a bare find could
      # attach this KYC to another firm's commitment / EOI
      owner = owner_class.find_by!(id: ctx[:owner_id], entity_id: investor_kyc.entity_id)
      owner.update_columns(investor_kyc_id: investor_kyc.id) if may_attach?(ctx, owner, investor_kyc)
    end
    true
  end

  # X31 — the owner's id comes from the request: a KYC of another investor is never attached to it. The KYC itself is
  # saved either way
  def may_attach?(ctx, owner, investor_kyc)
    allowed = if owner.is_a?(ExpressionOfInterest)
                may_attach_to_interest?(ctx, owner, investor_kyc)
              else
                # A commitment takes only its own investor's KYC, on the fund's form if it has one
                owner.investor_id == investor_kyc.investor_id && owner.fund.takes_kyc_form?(investor_kyc)
              end
    Rails.logger.warn { "InvestorKycCreate: KYC #{investor_kyc.id} not attached to #{owner.class.name} #{owner.id}" } unless allowed
    allowed
  end

  # Nor is a KYC attached to a withdrawn interest or, by an investor, one they already use on another interest there
  def may_attach_to_interest?(ctx, interest, investor_kyc)
    !interest.withdrawn? && interest.linkable_kycs.exists?(id: investor_kyc.id) &&
      !(ctx[:investor_user] && interest.other_interests.exists?(investor_kyc_id: investor_kyc.id))
  end
  # rubocop:enable Rails/SkipsModelValidations
end
