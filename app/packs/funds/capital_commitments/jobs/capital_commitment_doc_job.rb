class CapitalCommitmentDocJob < DocGenJob
  # The templates DocGenJob#generate renders. Two steps:
  #   1. resolve_templates - which templates this run may use at all (unchanged M9 rules, below)
  #   2. only_designated_template - per commitment, narrow that to the one template the commitment
  #      was given at onboarding (the "Commitment Template" column / wizard field), if any.
  # Called without a model (valid_inputs' "No templates found" check) only step 1 applies, so a
  # fund-wide run still starts and the narrowing happens commitment by commitment.
  def templates(model = nil)
    resolved = resolve_templates(model)
    model ? only_designated_template(model, resolved) : resolved
  end

  # A commitment that names its own template (CapitalCommitment#commitment_template_name, set at
  # onboarding) gets only that one, whether the run is for the whole fund or for it alone - so a
  # fund-wide run does not hand every investor every agreement. The exception is a template picked
  # by hand for this one commitment: that explicit choice wins.
  def only_designated_template(commitment, templates)
    names = commitment.commitment_template_names
    name = names.join(", ")
    return templates if names.empty? || (@capital_commitment_id.present? && @template_id.present?)

    kept, skipped = Array(templates).partition { |template| names.any? { |n| template.name.casecmp?(n) } }
    record_skip(commitment, name, skipped) if skipped.any?
    kept
  end

  # Why: without this, "Generate -> Class A Agreement" on the fund silently leaves out every folio
  # that was given Class B at onboarding, and the run's "N documents generated" reads as if some
  # folios were forgotten. What: each skip is noted here and reported once, at the end of the run
  # (completed), as one warning listing the folios - not one toast per folio, which would flood a
  # big fund, and not as an error, because the skip is intended (no error email is sent for it).
  def record_skip(commitment, designated_name, skipped_templates)
    @skipped_for_designated_template ||= {}
    @skipped_for_designated_template[commitment.id] ||= { label: commitment.to_s, designated: designated_name, skipped: [] }
    @skipped_for_designated_template[commitment.id][:skipped] |= skipped_templates.map(&:name)
  end

  SKIPPED_LIST_LIMIT = 10

  def completed(succeeded, failed, user_id)
    notify_designated_template_skips(user_id)
    super
  end

  # e.g. "Skipped Class A Agreement for 2 folios given a different commitment template at onboarding:
  #       Meridian - F-001 (Class B Agreement), Asha Rao - F-002 (Class B Agreement)"
  def notify_designated_template_skips(user_id)
    message = designated_template_skip_message
    send_notification(message, user_id, "warning") if message && user_id.present?
  end

  # The warning's text, or nil when nothing was skipped
  def designated_template_skip_message
    skips = @skipped_for_designated_template&.values
    return nil if skips.blank?

    template_names = skips.flat_map { |s| s[:skipped] }.uniq.to_sentence
    folios = skips.first(SKIPPED_LIST_LIMIT).map { |s| "#{s[:label]} (#{s[:designated]})" }
    folios << "and #{skips.size - SKIPPED_LIST_LIMIT} more" if skips.size > SKIPPED_LIST_LIMIT
    "Skipped #{template_names} for #{pluralize(skips.size, 'folio')} given a different commitment template at onboarding: #{folios.join(', ')}"
  end

  # M9 — a picked template_id is resolved only inside this fund's template set: the fund's Commitment
  # Templates, plus (for one commitment) that commitment's own template overrides. Another firm's or
  # another fund's document id finds nothing, so the run stops with "No templates found" and never
  # renders that template or deletes this commitment's same-named generated documents.
  # Tests M9-X1, M9-H1 — features/security/security_review_2026_10_funds.feature
  #
  # Override wins (docs/commitment_template_overrides.md): when the picked id is a fund template, each
  # commitment gets its own same-named template if it has one, else the fund's. The fund page's
  # "Generate <template>" always sends the fund template's id, so this used to give every folio the fund's
  # version and ignore its override (CO-H3). Tests CO-H3, CO-E2, CO-E4, CO-E5 — features/funds/commitments/commitment_template_override.feature
  def resolve_templates(model)
    if @template_id.present? && model.present?
      # The fund template picked: this commitment's same-named override, or that fund template (one resolver per
      # run - a few queries for the whole fund, not a few per commitment). Narrowed by id inside @fund, so another
      # fund's or firm's id finds nothing here (M9-H1, M9-X1)
      picked = (@template_resolver ||= CommitmentTemplateResolver.new(@fund)).templates(model, "Commitment Template", id: @template_id)
      # Not a fund template: this commitment's own override, picked by its id on the commitment page (M9-H2).
      # Read only when the id is no fund template, so a fund-wide run never asks per commitment
      picked.empty? ? model.documents.templates.where(id: @template_id).to_a : picked
    elsif @template_id.present?
      # The input check (no model yet): is the picked id one of the templates this run may use at all?
      # The commitment the job was started for, if it was started for one
      commitment = @capital_commitment_id.present? && models.first
      # The fund's own Commitment Template with this id (M9-H1)
      allowed = @fund.documents.templates.where(owner_tag: "Commitment Template", id: @template_id).to_a
      # ... or this commitment's own override template with this id, as offered on the commitment page (M9-H2)
      allowed += commitment.documents.templates.where(id: @template_id).to_a if commitment
      allowed
    elsif model.present?
      # Generate All: every fund Commitment Template, each swapped for this commitment's override where it has one
      model.templates("Commitment Template")
    else
      @fund.documents.templates.where(owner_tag: "Commitment Template")
    end
  end

  def models
    if @capital_commitment_id.present?
      # M9 — the commitment is looked up inside the job's fund, so the fund's templates are the ones that apply
      @fund.capital_commitments.where(id: @capital_commitment_id)
    else
      @fund.capital_commitments
    end
  end

  # template-kyc-verification-toggle: X1 no KYC is refused for every template; H2 an unticked template generates for an
  # unverified KYC; H3/X2 a ticked one skips it with "<name> is not verified"; E4 a commitment override uses its own setting
  def validate(capital_commitment, template = nil)
    return false, "No Capital Commitment found" if capital_commitment.blank?

    investor_kyc = capital_commitment.investor_kyc
    return false, "No Investor KYC found" if investor_kyc.blank?

    allowed = template ? template.allows_generation_for?(investor_kyc) : investor_kyc.verified
    [allowed, "#{investor_kyc.full_name} is not verified"]
  end

  def generator
    CapitalCommitmentDocGenerator
  end

  def cleanup_previous_docs(model, template)
    # Delete any existing signed documents
    # Do not delete signed documents
    docs_to_destroy = model.documents.not_templates.where(name: template.name)
    # .where.not translates to != in SQL. NULL is treated differently from other values, so != queries never match columns that are set to NULL
    docs_to_destroy.where.not(owner_tag: %w[Signed signed]).or(docs_to_destroy.where(owner_tag: nil)).find_each(&:destroy)
  end

  def generate_doc_name(model, template, _start_date, _end_date)
    "#{template.name} - #{model}"
  end

  # This is idempotent, we should be able to call it multiple times for the same CapitalCommitment
  def perform(fund_id, capital_commitment_id, user_id = nil, template_id: nil)
    @start_date = Time.zone.now
    @end_date = Time.zone.now

    @fund_id = fund_id
    @fund = Fund.find(fund_id)

    @capital_commitment_id = capital_commitment_id

    @user_id = user_id
    @template_id = template_id

    Chewy.strategy(:sidekiq) do
      generate(@start_date, @end_date, @user_id) if valid_inputs
    end
  end
end
