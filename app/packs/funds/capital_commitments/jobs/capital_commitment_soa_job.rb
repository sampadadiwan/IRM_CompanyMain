class CapitalCommitmentSoaJob < DocGenJob
  STATEMENT_TAGS = ["SOA Template", "Investor Statement Template"].freeze

  def templates(model = nil)
    if model.present?
      # One resolver per run (CommitmentTemplateResolver): same templates as model.templates(...), a few queries in all.
      # Narrowed to the picked FUND template, so each commitment gets its own same-named override if it has one (override wins)
      (@template_resolver ||= CommitmentTemplateResolver.new(@fund)).templates(model, STATEMENT_TAGS, id: picked_fund_template_id)
    else
      @fund.documents.templates.where(owner_tag: STATEMENT_TAGS)
    end
  end

  # The fund statement template the picked template stands for, worked out once per run.
  # Why: the commitment page's statement form lists the commitment's own templates, so for an overridden
  # template it sends the OVERRIDE's id - and the override is not one of the fund's templates, so narrowing
  # the fund templates by that id found nothing and the run generated nothing, with no error (CO-H1).
  #   - a fund statement template id is used as is (CO-E1)
  #   - an override of one of this fund's commitments is swapped for the fund template of the same name (the
  #     newest, as #templates dedupes); each commitment then gets its own override or that fund template
  #   - anything else (another fund's or firm's id) is kept, so it narrows to nothing as before (M9, CO-X1)
  def picked_fund_template_id
    return @picked_fund_template_id if defined?(@picked_fund_template_id)

    @picked_fund_template_id = fund_template_id_for(@template_id)
  end

  def fund_template_id_for(template_id)
    return template_id if template_id.blank?

    fund_side = @fund.documents.templates.where(owner_tag: STATEMENT_TAGS)
    # A fund template: as is
    return template_id if fund_side.exists?(id: template_id)

    # An override on one of this fund's commitments: the fund template it overrides, by name
    override_name = Document.templates.where(id: template_id, owner_type: "CapitalCommitment",
                                             owner_id: @fund.capital_commitments.select(:id)).pick(:name)
    (override_name && fund_side.where(name: override_name).maximum(:id)) || template_id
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

    # A run started by another job (an allocation) shares its cache: start from entries as they are now
    UnitOfWorkCache.clear(:fund_reporting_entries)
    Chewy.strategy(:sidekiq) do
      generate(@start_date, @end_date, @user_id) if valid_inputs
    end
  end
end
