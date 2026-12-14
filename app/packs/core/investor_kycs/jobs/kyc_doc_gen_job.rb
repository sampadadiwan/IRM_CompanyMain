class KycDocGenJob < DocGenJob
  # Returns all the templates from which documents will be generated.
  # M9 — the picked ids are resolved only among template documents of the KYC's own firm (the KYC
  # Templates folder, or the fund / commitment statement templates of that firm). Another firm's
  # document id finds nothing, so the run stops with "No templates found" and never renders that
  # template or deletes this KYC's same-named generated documents.
  # Tests M9-X2, M9-H3 — features/security/security_review_2026_10_funds.feature
  #
  # KYC-level override wins (docs/commitment_template_overrides.md, CO-H6, CO-E6): a template uploaded on the KYC
  # with the SAME NAME as a picked template replaces it for that KYC. This is how one investing entity gets its
  # own combined statement (allocate screen / commitment page "Investing Entity") or its own KYC document.
  def templates(model = nil)
    # The KYC being generated for, or (during the input check) the first KYC of the run
    firm_id = model ? model.entity_id : models&.first&.entity_id
    picked = Document.templates.where(id: @document_template_ids, entity_id: firm_id)
    # The input check only asks whether the picked ids are usable at all
    return picked unless model

    with_kyc_overrides(model, picked.to_a)
  end

  # Each picked template, swapped for this KYC's own template of the same name if it has one (the newest, as
  # CommitmentDocuments#dedupe_templates_by_name). The tag on the KYC's template does not matter - name only
  def with_kyc_overrides(kyc, picked)
    return picked if picked.empty?

    own_by_name = (kyc_override_templates(picked.map(&:name))[kyc.id] || []).group_by(&:name).transform_values { |same| same.max_by(&:id) }
    picked.map do |template|
      own = own_by_name[template.name]
      next template unless own

      # Generated as the picked template would be (a statement stays a statement), whatever the KYC template's tag
      own.stands_in_for = template
      own
    end.uniq
  end

  # The KYC templates of these names, for every KYC of the run, read once per run (a bulk KYC run asks per KYC)
  def kyc_override_templates(names)
    @kyc_override_templates ||= {}
    @kyc_override_templates[names.map(&:to_s).sort] ||=
      Document.templates.where(owner_type: "InvestorKyc", owner_id: models.select(:id), name: names).order(:id).to_a.group_by(&:owner_id)
  end

  # Returns all the KYCs for which documents will be generated
  def models
    # M9 — an explicit id list (even an empty one, when the caller's scoped search matched nothing) is
    # authoritative; only a run started with no ids at all falls back to the whole entity (M9-E1)
    if @investor_kyc_id.nil?
      # No ids at all: every KYC of the entity the caller named
      InvestorKyc.where("entity_id=?", @entity_id) if @entity_id.present?
    else
      InvestorKyc.where(id: @investor_kyc_id)
    end
  end

  # Validates the KYC before generating the document
  # template-kyc-verification-toggle H6: an unticked KYC template generates for an unverified KYC
  def validate(investor_kyc, template = nil)
    allowed = template ? template.allows_generation_for?(investor_kyc) : investor_kyc.verified
    [allowed, "#{investor_kyc.full_name} is not verified"]
  end

  def generator
    KycDocGenerator
  end

  # Validates the inputs before generating the document
  def valid_inputs
    return false unless super

    if @start_date > @end_date
      send_notification("Invalid Dates", @user_id, "danger")
      false
    end
    if @document_template_ids.blank?
      send_notification("Invalid Document Template", @user_id, "danger")
      false
    end
    true
  end

  def cleanup_previous_docs(model, template)
    model.documents.not_templates.where(name: template.name).find_each(&:destroy)
  end

  def generate_doc_name(model, template, start_date, end_date)
    is_soa_doc = template.is_soa_template?

    if is_soa_doc && start_date && end_date
      "#{template.name} #{start_date} to #{end_date} - #{model}"
    else
      "#{template.name} - #{model}"
    end
  end

  def perform(investor_kyc_id, document_template_ids, start_date, end_date,
              user_id, entity_id: nil, options: {})
    @document_template_ids = document_template_ids
    @investor_kyc_id = investor_kyc_id
    @entity_id = entity_id
    @start_date = start_date
    @end_date = end_date
    @user_id = user_id

    Chewy.strategy(:sidekiq) do
      generate(@start_date, @end_date, @user_id, options:) if valid_inputs
    end
  end
end
