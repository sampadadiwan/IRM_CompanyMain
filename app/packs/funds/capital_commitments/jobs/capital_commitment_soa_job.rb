class CapitalCommitmentSoaJob < DocGenJob
  def templates(model = nil)
    if model.present?
      # One resolver per run (CommitmentTemplateResolver): same templates as model.templates(...), a few queries in all
      (@template_resolver ||= CommitmentTemplateResolver.new(@fund)).templates(model, ["SOA Template", "Investor Statement Template"], id: @template_id)
    else
      @fund.documents.templates.where(owner_tag: ["SOA Template", "Investor Statement Template"])
    end
  end

  def models
    if @capital_commitment_id.present?
      [CapitalCommitment.find(@capital_commitment_id)]
    else
      @fund.capital_commitments
    end
  end

  # template-kyc-verification-toggle E6: an unticked statement template generates for an unverified KYC
  def validate(capital_commitment, template = nil)
    return false, "No Capital Commitment found" if capital_commitment.blank?

    investor_kyc = capital_commitment.investor_kyc
    return false, "No Investor KYC found" if investor_kyc.blank?

    allowed = template ? template.allows_generation_for?(investor_kyc) : investor_kyc.verified
    [allowed, "#{investor_kyc.full_name} is not verified"]
  end

  def generator
    SoaGenerator
  end

  def cleanup_previous_docs(model, template)
    # Delete any existing signed documents
    # Do not delete signed documents
    docs_to_destroy = model.documents.not_templates.where(name: template.name)
    # .where.not translates to != in SQL. NULL is treated differently from other values, so != queries never match columns that are set to NULL
    docs_to_destroy.where.not(owner_tag: %w[Signed signed]).or(docs_to_destroy.where(owner_tag: nil)).find_each(&:destroy)
  end

  # This is idempotent, we should be able to call it multiple times for the same CapitalCommitment
  def perform(fund_id, capital_commitment_id, start_date, end_date, user_id, template_id: nil)
    @fund_id = fund_id
    @fund = Fund.find(fund_id)

    @capital_commitment_id = capital_commitment_id

    @start_date = start_date
    @end_date = end_date
    @user_id = user_id
    @template_id = template_id

    Chewy.strategy(:sidekiq) do
      generate(@start_date, @end_date, @user_id) if valid_inputs
    end
  end
end
