class KycDocGenerator
  # Fixed-shape value objects for amounts/units passed to TemplateDecorator and Sablon templates.
  KycAmounts = Data.define(:committed_amount, :call_amount, :collected_amount, :distribution_amount,
                           :due_amount, :uncalled_amount, :face_value_for_redemption, :custom_uncalled_amount)
  KycFundUnitsContext = Data.define(:current, :before_end_date, :between_dates)
  # Mutable Struct because totals are accumulated with += across multiple fund_unit records.
  AggregatedFundUnit = Struct.new(:unit_type, :total_quantity, :before_end_date_quantity, :between_dates_quantity)
  include CurrencyHelper
  include DocumentGeneratorBase

  # The merge data a KYC template is filled with, images aside, for the Template Check's record check
  # (TemplateContextRegistry, add-sablon-template-check card ⑦). prepare_context reads no instance state,
  # so it runs on an instance that generates nothing.
  def self.context_for(investor_kyc, start_date, end_date, fund_id = nil)
    allocate.send(:prepare_context, investor_kyc, start_date, end_date, fund_id)
  end

  # Parse options to extract fund_id, capital_commitment_id, and file_name
  def parse_options(options)
    fund_id = options[:fund_id]
    capital_commitment_id = options[:capital_commitment_id]
    file_name = nil

    # If capital_commitment_id is present, find the capital commitment and generate a file name
    if capital_commitment_id.present?
      capital_commitment = CapitalCommitment.find(capital_commitment_id)
      file_name = generated_file_name(capital_commitment)
    end

    # Return the parsed values as an array
    [fund_id, capital_commitment_id, file_name]
  end

  # investor_kyc - we want to generate the document for this CapitalCommitment
  # fund document template - the document are we using as  template for generation
  def initialize(investor_kyc, doc_template, start_date, end_date, user_id, options: {})
    Rails.logger.debug { "KycDocGenerator #{investor_kyc.id}, #{doc_template.name}, #{start_date}, #{end_date}, #{user_id}, #{options} " }

    doc_template.file.download do |tempfile|
      # Save the document template to a temporary file
      doc_template_path = tempfile.path
      # Create a working directory for the document generation
      create_working_dir(investor_kyc)

      # Generate the document
      fund_id, capital_commitment_id, file_name = parse_options(options)
      generate(investor_kyc, start_date, end_date, doc_template, doc_template_path, fund_id, file_name:)

      # Use a regular expression to check if this is an Investor Statement template
      is_soa_template = doc_template.is_soa_template?

      if is_soa_template
        # Now in certain cases the doc is generated for a KYC and in certain cases for a commitment
        # 1. The normal case is when the doc is generated for a KYC, mostly for Angel funds. In this case, we want to attach it to the KYC
        # 2. The other case is when the doc is generated for a commitment, when we want to generate the Investor Statement at the Investing Entity level, but is triggered at the commitment level. In this case we need to attach it to the commitment
        if capital_commitment_id.present?
          # Attach the generated document to the capital commitment
          capital_commitment = CapitalCommitment.find(options[:capital_commitment_id])
          upload(doc_template, capital_commitment, Time.zone.parse(start_date).strftime("%d %B,%Y"), Time.zone.parse(end_date).strftime("%d %B,%Y"), capital_commitment.soa_folder,
                 user_id: user_id, as_of: Time.zone.parse(end_date).to_date, name_tokens: { start_date:, end_date: })
        else
          # Attach the generated document to the investor KYC
          upload(doc_template, investor_kyc, Time.zone.parse(start_date).strftime("%d %B,%Y"), Time.zone.parse(end_date).strftime("%d %B,%Y"),
                 as_of: Time.zone.parse(end_date).to_date, name_tokens: { start_date:, end_date: })
        end
      elsif options.present? && options[:capital_commitment_id].present?
        capital_commitment = CapitalCommitment.find(options[:capital_commitment_id])
        upload(doc_template, capital_commitment, user_id: user_id)
      # Attach the generated document to the capital commitment
      else
        upload(doc_template, investor_kyc, user_id: user_id)
      end
    ensure
      cleanup
    end
  end

  private

  def prepare_context(investor_kyc, start_date, end_date, fund_id)
    # Get the currency of the investor's entity
    currency = investor_kyc.entity.currency

    # Convert committed amount to words based on currency
    investor_kyc.entity.currency == "INR" ? investor_kyc.committed_amount.to_i.rupees.humanize : investor_kyc.committed_amount.to_i.to_words.humanize

    # Get all capital commitments for the investor, including associated fund and investor
    capital_commitments = investor_kyc.capital_commitments.includes(:fund, :investor).order(:commitment_date)
    # Filter capital commitments by fund_id if provided
    capital_commitments = capital_commitments.where(fund_id: fund_id) if fund_id

    # Get capital commitments between the start and end dates
    capital_commitments_between_dates = capital_commitments.where(commitment_date: start_date..).where(commitment_date: ..end_date)
    # Get capital commitments before the end date
    capital_commitments_before_end_date = capital_commitments.where(commitment_date: ..end_date)

    # Get all capital remittances for the investor, including associated capital commitment, capital call, and fund, ordered by remittance date
    remittances = investor_kyc.capital_remittances.includes(:capital_commitment, :capital_call, :fund).order(:remittance_date)
    # Filter remittances by fund_id if provided
    remittances = remittances.where(fund_id: fund_id) if fund_id
    remittances_payment_date_ordering = remittances.order(:payment_date)
    remittances = remittances.order(:remittance_date)
    # Get all capital distribution payments for the investor, including associated capital commitment, fund, and capital distribution
    distribution_payments = investor_kyc.capital_distribution_payments.includes(:capital_commitment, :fund, :capital_distribution).order(:payment_date)
    # Filter distribution payments by fund_id if provided
    distribution_payments = distribution_payments.where(fund_id: fund_id) if fund_id

    account_entries = investor_kyc.account_entries
    account_entries = account_entries.where(fund_id: fund_id) if fund_id

    capital_remittance_payments = investor_kyc.capital_remittance_payments.order(:payment_date)
    capital_remittance_payments = capital_remittance_payments.where(fund_id: fund_id) if fund_id

    context = {
      # Set the current date in the context
      date: Time.zone.today.strftime("%d %B %Y"),
      start_date:,
      format_start_date: Time.zone.parse(start_date).strftime("%d %B %Y"),
      end_date:,
      format_end_date: Time.zone.parse(end_date).strftime("%d %B %Y"),
      investor_kyc: TemplateDecorator.decorate(investor_kyc),
      entity: investor_kyc.entity,

      # Add account entries for the investor
      account_entries: TemplateDecorator.new(account_entries),
      account_entries_between_dates: TemplateDecorator.new(account_entries.where(reporting_date: start_date..).where(reporting_date: ..end_date)),
      account_entries_before_end_date: TemplateDecorator.new(account_entries.where(reporting_date: ..end_date)),

      agreement_unit_setting: TemplateDecorator.new(investor_kyc.agreement_unit_setting),

      capital_commitments: TemplateDecorator.decorate_collection(capital_commitments),
      fund_amounts: TemplateDecorator.decorate(amounts(investor_kyc, capital_commitments, currency, nil, nil, fund_id)),

      capital_commitments_between_dates: TemplateDecorator.decorate_collection(capital_commitments_between_dates),
      fund_amounts_between_dates: TemplateDecorator.decorate(amounts(investor_kyc, capital_commitments_between_dates, currency, start_date, end_date, fund_id)),

      capital_commitments_before_end_date: TemplateDecorator.decorate_collection(capital_commitments_before_end_date),
      fund_amounts_before_end_date: TemplateDecorator.decorate(amounts(investor_kyc, capital_commitments_before_end_date, currency, nil, end_date, fund_id)),

      capital_remittances: TemplateDecorator.decorate_collection(remittances),
      capital_remittances_between_dates: TemplateDecorator.decorate_collection(remittances.where(remittance_date: start_date..).where(remittance_date: ..end_date)),
      capital_remittances_before_end_date: TemplateDecorator.decorate_collection(remittances.where(remittance_date: ..end_date)),
      capital_remittances_before_end_date_by_payment_date: TemplateDecorator.decorate_collection(remittances_payment_date_ordering.where(payment_date: ..end_date)),
      remittance_fund_units_before_end_date: TemplateDecorator.decorate_collection(investor_kyc.fund_units.for_remittances.where(issue_date: ..end_date, owner_id: remittances.pluck(:id)).order(issue_date: :asc)),

      capital_remittance_payments: TemplateDecorator.decorate_collection(capital_remittance_payments),
      capital_remittance_payments_between_dates: TemplateDecorator.decorate_collection(capital_remittance_payments.where(payment_date: start_date..).where(payment_date: ..end_date)),
      capital_remittance_payments_before_end_date: TemplateDecorator.decorate_collection(capital_remittance_payments.where(payment_date: ..end_date)),

      capital_distribution_payments: TemplateDecorator.decorate_collection(distribution_payments),
      capital_distribution_payments_between_dates: TemplateDecorator.decorate_collection(distribution_payments.where(payment_date: start_date..).where(payment_date: ..end_date)),
      capital_distribution_payments_before_end_date: TemplateDecorator.decorate_collection(distribution_payments.where(payment_date: ..end_date)),
      portfolio_company_cumulative_folio_entries: TemplateDecorator.decorate_collection(portfolio_company_cumulative_folio_entries(investor_kyc, start_date, end_date, fund_id))
    }
    # The document period and today, in a chosen style (dates.date_as_legal_end_date). Built here so
    # the Template Check's record check sees the same dates. E10
    context.merge!(DocGeneratorHelper.top_level_dates_context(end_date: Time.zone.parse(end_date.to_s)&.to_date, start_date: Time.zone.parse(start_date.to_s)&.to_date))

    add_fund_units_context(investor_kyc, start_date, end_date, fund_id, context)
    add_fund_ratios_context(investor_kyc, start_date, end_date, fund_id, context)

    if fund_id.present?
      context[:fund] = TemplateDecorator.decorate(Fund.find(fund_id))
      fund_account_entries = AccountEntry.fund_entries.where(fund_id: fund_id)
      context[:fund_account_entries] = TemplateDecorator.new(fund_account_entries)
      context[:fund_account_entries_between_dates] = TemplateDecorator.new(fund_account_entries.where(reporting_date: start_date..).where(reporting_date: ..end_date))
      context[:fund_account_entries_before_end_date] = TemplateDecorator.new(fund_account_entries.where(reporting_date: ..end_date))
    end

    # This is only for dumping keys for debugging inside the template
    context.store :context, DocGenContext.new(context)
    context
  end

  # doc_template_path sample at "public/sample_uploads/Purchase-Agreement-1.odt"
  def generate(investor_kyc, start_date, end_date, doc_template, doc_template_path, fund_id, file_name: nil)
    template = Sablon.template(File.expand_path(doc_template_path))

    context = prepare_context(investor_kyc, start_date, end_date, fund_id)
    add_reporting_entries(context, investor_kyc, start_date, end_date, fund_id)

    add_image(context, :investor_signature, investor_kyc.signature)
    add_image(context, :profile_image, investor_kyc.documents.where(owner_tag: "Profile Image").first&.file)
    add_image(context, :profile_image_2, investor_kyc.documents.where(owner_tag: "Profile Image 2").first&.file) # rubocop:disable Naming/VariableNumber

    generate_custom_fields(context, investor_kyc)

    Rails.logger.debug { "Using context #{context.keys} to render template" }
    Rails.logger.debug "Rendering template"

    file_name ||= generated_file_name(investor_kyc)
    convert(template, context, file_name, template_name: doc_template.name, doc_template: doc_template)

    additional_footers = []
    if doc_template.template_docs_to_append.present?
      doc_names = doc_template.template_docs_to_append.downcase.split(",").map(&:strip)
      # Ensure the additional_footers are in the order specified in the append_to_commitment_agreement
      # Precompute a hash map for doc_names indices for O(1) lookup
      doc_name_indices = doc_names.each_with_index.to_h
      # Ensure the additional_footers are in the order specified in the append_to_commitment_agreement
      footer_docs = investor_kyc.documents.where(name: doc_names).to_a.sort_by { |doc| doc_name_indices[doc.name.downcase] || Float::INFINITY }
      Rails.logger.debug { "Appending #{footer_docs.map(&:name)} to the commitment agreement" }
      additional_footers += footer_docs
    end

    additional_footers += investor_kyc.documents.where(name: ["#{doc_template.name} Footer", "#{doc_template.name} Signature"])
    additional_headers = investor_kyc.documents.where(name: ["#{doc_template.name} Header", "#{doc_template.name} Stamp Paper"])

    add_header_footers(investor_kyc, file_name, additional_headers, additional_footers, nil, file_name: doc_template.name)
  end

  def amounts(investor_kyc, ccs, currency, start_date, end_date, fund_id)
    remittances = investor_kyc.capital_remittances.where(capital_commitment_id: ccs.pluck(:id))
    remittances = remittances.where(fund_id: fund_id) if fund_id
    remittances = remittances.where(remittance_date: start_date..) if start_date
    remittances = remittances.where(remittance_date: ..end_date) if end_date

    call_amount_cents = remittances.sum(:call_amount_cents)
    collected_amount_cents = remittances.sum(:collected_amount_cents)
    committed_amount_cents = ccs.sum(:committed_amount_cents)

    distributions = investor_kyc.capital_distribution_payments.where(capital_commitment_id: ccs.pluck(:id))
    distributions = distributions.where(fund_id: fund_id) if fund_id
    distributions = distributions.where(payment_date: start_date..) if start_date
    distributions = distributions.where(payment_date: ..end_date) if end_date

    distribution_amount_cents = distributions.sum(:gross_payable_cents)

    KycAmounts.new(
      committed_amount: Money.new(committed_amount_cents, currency),
      call_amount: Money.new(call_amount_cents, currency),
      collected_amount: Money.new(collected_amount_cents, currency),
      distribution_amount: Money.new(distribution_amount_cents, currency),
      due_amount: Money.new(call_amount_cents - collected_amount_cents, currency),
      uncalled_amount: Money.new(committed_amount_cents - call_amount_cents, currency),
      face_value_for_redemption: Money.new(investor_kyc.face_value_for_redemption(start_date:, end_date:).cents, currency),
      custom_uncalled_amount: Money.new(investor_kyc.custom_committed_amount.cents - call_amount_cents + investor_kyc.face_value_for_redemption(start_date:, end_date:).cents, currency)
    )
  end

  def add_fund_units_context(investor_kyc, start_date, end_date, fund_id, context)
    fund_units = investor_kyc.fund_units
    fund_units = fund_units.where(fund_id: fund_id).order(issue_date: :asc) if fund_id

    context[:fund_units] = TemplateDecorator.new(
      KycFundUnitsContext.new(
        current: fund_units.sum(:quantity),
        before_end_date: fund_units.where(issue_date: ..end_date).sum(:quantity),
        between_dates: fund_units.where(issue_date: ..end_date).where(issue_date: start_date..).sum(:quantity)
      )
    )

    start_date = Time.zone.parse(start_date) unless start_date.is_a?(Date)
    end_date = Time.zone.parse(end_date) unless end_date.is_a?(Date)
    fund_units_map = {}

    fund_units.each do |fu|
      key = fu.unit_type
      aggregated_entry = fund_units_map[key] || AggregatedFundUnit.new(fu.unit_type, 0, 0, 0) # mutable Struct — totals accumulated with +=
      aggregated_entry.total_quantity += fu.quantity
      aggregated_entry.before_end_date_quantity += fu.issue_date <= end_date ? fu.quantity : 0
      aggregated_entry.between_dates_quantity += fu.issue_date.between?(start_date, end_date) ? fu.quantity : 0
      fund_units_map[key] = aggregated_entry
    end

    context[:aggregated_fund_units] = TemplateDecorator.decorate_collection(fund_units_map.values)
  end

  # Exposes the latest fund-level and KYC-level FundRatio values (XIRR, DPI, TVPI, etc.) to the
  # template as `fund_lvl_ratios`/`kyc_ratios`, keyed by the ratio's parameterized name (e.g. an
  # "XIRR (USD)" ratio becomes `fund_lvl_ratios.xirr_usd`). Ratios are recomputed per end_date by
  # FundRatiosJob and stored as one row per (owner, name, end_date), so for each distinct ratio
  # name we need the most recent row at or before the requested end_date — hence the "(name,
  # end_date) IN (... GROUP BY name)" subquery rather than a plain where(end_date:).
  #
  # Requires fund_id because ratios (and the KYC's own folio-level ratios) only make sense scoped
  # to a single fund; a KYC spanning multiple funds has no single fund to look ratios up against.
  def add_fund_ratios_context(investor_kyc, _start_date, end_date, fund_id, context)
    return if fund_id.blank?

    fund_ratios = FundRatio.where(owner_type: "Fund", owner_id: fund_id, end_date: ..end_date)
                           .where("(name, end_date) IN (
                              SELECT name, MAX(end_date)
                              FROM fund_ratios
                              WHERE fund_id = ? AND owner_type = ? AND owner_id = ? AND end_date <= ?
                              GROUP BY name
                            )", fund_id, "Fund", fund_id, end_date).to_a

    fund_ratios_by_name = fund_ratios.index_by(&:name)
    fund_ratios_struct = OpenStruct.new

    fund_ratios_by_name.each do |name, ratio|
      fund_ratios_struct[name.parameterize.underscore] = ratio.value&.to_d # FP-G3: a NULL (Not defined) passes through as nil, not 0.0
    end

    # Single query with subquery to get latest ratio for each name
    kyc_ratios = FundRatio.where(fund_id: fund_id, owner: investor_kyc, end_date: ..end_date)
                          .where("(name, end_date) IN (
                        SELECT name, MAX(end_date)
                        FROM fund_ratios
                        WHERE fund_id = ? AND owner_type = ? AND owner_id = ? AND end_date <= ?
                        GROUP BY name
                      )", fund_id, "InvestorKyc", investor_kyc.id, end_date).to_a

    kyc_ratios_by_name = kyc_ratios.index_by(&:name)
    kyc_ratios_struct = OpenStruct.new

    kyc_ratios_by_name.each do |name, ratio|
      kyc_ratios_struct[name.parameterize.underscore] = ratio.value&.to_d # FP-G3: a NULL (Not defined) passes through as nil, not 0.0
    end

    context[:fund_lvl_ratios] = TemplateDecorator.decorate(fund_ratios_struct)
    context[:kyc_ratios] = TemplateDecorator.decorate(kyc_ratios_struct)
  end

  # Add the reporting entries for the investor kyc, note that since a KYC can be linked to multiple commitments, there could be multiple account entries with the same name (ex Setup Fees, one for each commitment), so sum them (Ex Sum of Setup Fees) before adding to the context
  def add_reporting_entries(context, investor_kyc, _start_date, end_date, fund_id)
    raes = investor_kyc.account_entries.where(reporting_date: end_date, rule_for: "Reporting")
    # Filter by fund id if provided
    raes = raes.where(fund_id: fund_id) if fund_id.present?

    first_commitment = investor_kyc.capital_commitments.first
    raes.group_by { |ae| [ae.name, ae.entry_type] }.each do |name_entry_type, aes|
      # Sum the amounts for the same name and entry type and create another dummy entry type
      total_amount_cents = aes.sum(&:amount_cents)
      ae = AccountEntry.new(name: name_entry_type[0], entry_type: name_entry_type[1], amount_cents: total_amount_cents, capital_commitment: first_commitment, fund: first_commitment&.fund, reporting_date: aes[0].reporting_date)
      context["reporting_#{ae.template_field_name}"] = TemplateDecorator.decorate(ae)
    end

    if fund_id.present?
      # make sure to filter by fund id
      fraes = AccountEntry.fund_entries.where(fund_id: fund_id, reporting_date: end_date, rule_for: "Reporting")
      fraes.group_by { |ae| [ae.name, ae.entry_type] }.each do |name_entry_type, aes|
        total_amount_cents = aes.sum(&:amount_cents)
        ae = AccountEntry.new(name: name_entry_type[0], entry_type: name_entry_type[1], amount_cents: total_amount_cents, fund_id: fund_id, reporting_date: aes[0].reporting_date)
        context["reporting_fund_#{ae.template_field_name}"] = TemplateDecorator.decorate(ae)
      end
    end
  end

  def portfolio_company_cumulative_folio_entries(investor_kyc, _start_date, end_date, fund_id, entry_types: ["Portfolio Allocation"])
    return [] if fund_id.blank? # result goes to decorate_collection — empty array is correct

    raes = investor_kyc.account_entries.for_portfolio_companies.where(reporting_date: end_date, rule_for: "Reporting", entry_type: entry_types, fund_id: fund_id).includes(:parent)

    first_commitment = investor_kyc.capital_commitments.where(fund_id: fund_id).first
    portfolio_company_entries_map = {}

    raes.group_by { |ae| [ae.name, ae.parent] }.each do |ae_name_investor_name, aes|
      ae_key = ae_name_investor_name[0].strip.parameterize.underscore
      portfolio_company = ae_name_investor_name[1]
      portfolio_company_name = portfolio_company.investor_name
      is_master_fund = portfolio_company.custom_fields.master_fund == "Yes" ? true : nil
      is_feeder_investment = portfolio_company.custom_fields.feeder_investment == "Yes" ? true : nil

      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      portfolio_company_entry ||= OpenStruct.new(portfolio_company: portfolio_company_name, master_fund: is_master_fund, feeder_investment: is_feeder_investment)

      total_amount_cents = aes.sum(&:amount_cents)
      portfolio_company_entry[ae_key] = Money.new(total_amount_cents, first_commitment&.fund&.currency)
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end

    fund_entries = first_commitment&.fund&.account_entries&.for_portfolio_companies&.cumulative
                                   &.where(entry_type: entry_types, reporting_date: end_date, capital_commitment_id: nil, folio_id: nil, fund_id: fund_id)
                                   &.includes(:parent) || []

    fund_entries.each do |entry|
      portfolio_company = entry.parent
      portfolio_company_name = portfolio_company.investor_name
      ae_key = "fund_#{entry.name.strip.parameterize.underscore}"
      is_master_fund = portfolio_company.custom_fields.master_fund == "Yes" ? true : nil
      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      portfolio_company_entry ||= OpenStruct.new(portfolio_company: portfolio_company_name, master_fund: is_master_fund)

      portfolio_company_entry[ae_key] = entry.amount
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end

    fund = first_commitment&.fund || Fund.find_by(id: fund_id)
    add_company_fund_ratios(portfolio_company_entries_map, fund, end_date) if fund.present?

    portfolio_company_entries_map.keys.sort.map { |k| portfolio_company_entries_map[k] }
  end

  # Adds each portfolio company's latest ratios (IRR, MOIC, etc. computed with owner_type
  # "Investor" - portfolio companies are modeled as Investor records) into the
  # portfolio_company_entries_map built by the caller, so templates can reference e.g.
  # `pcratio_irr` alongside the company's other account-entry fields. Mutates entries already
  # present in the map; companies with no existing entry are skipped since there's nothing to
  # attach the ratio to.
  def add_company_fund_ratios(portfolio_company_entries_map, fund, end_date)
    # Get the latest fund ratios for each unique ratio name from Investor owners
    fund_ratios = fund.fund_ratios
                      .where(owner_type: "Investor", end_date: ..end_date)
                      .where("(owner_id, name, end_date) IN (
                        SELECT owner_id, name, MAX(end_date)
                        FROM fund_ratios
                        WHERE fund_id = ? AND owner_type = ? AND end_date <= ?
                        GROUP BY owner_id, name
                      )", fund.id, "Investor", end_date)
                      .includes(:owner)
                      .to_a

    # Add ratios to matching portfolio company entries
    fund_ratios.each do |ratio|
      investor = ratio.owner
      next unless investor.is_a?(Investor)

      portfolio_company_name = investor.investor_name
      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      next unless portfolio_company_entry

      ratio_key = "pcratio_#{ratio.name.parameterize.underscore}"
      portfolio_company_entry[ratio_key] = ratio.value
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end
  end

  def generate_custom_fields(context, investor_kyc)
    investor_kyc.properties.each do |k, v|
      context.store "kyc_#{k}", v
    end
  end
end
