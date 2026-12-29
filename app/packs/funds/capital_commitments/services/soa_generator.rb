class SoaGenerator
  # Fixed-shape value objects for amounts passed to TemplateDecorator and then into Sablon
  # Word templates. Data.define is used instead of OpenStruct — keys are known at definition
  # time, no singleton-class method churn, and immutability fits these read-only contexts.
  CommittedAmounts = Data.define(:before_start_date, :before_end_date, :between_dates)
  RemittanceAmounts = Data.define(:committed_amount, :call_amount, :collected_amount, :uncalled_amount)
  RemittancePaymentsAmounts = Data.define(:amount, :folio_amount)
  DistributionAmounts = Data.define(:amount, :income, :income_with_fees, :cost_of_investment, :cost_of_investment_with_fees, :reinvestment, :reinvestment_with_fees, :net_payable, :gross_payable)
  # transfer_* fields are only present for the soa fund_units context, not the kyc variant
  SoaFundUnits = Data.define(:current, :before_end_date, :between_dates,
                             :transfer_in_amount, :transfer_out_amount, :transfer_amount)
  include CurrencyHelper
  include DocumentGeneratorBase

  # capital_commitment - we want to generate the document for this CapitalCommitment
  # fund document template - the document are we using as template for generation
  def initialize(capital_commitment, fund_doc_template, start_date, end_date, user_id = nil, options: nil)
    Rails.logger.debug { "SoaGenerator #{capital_commitment.id}, #{fund_doc_template.name}, #{start_date}, #{end_date}, #{user_id}, #{options} " }

    @fund_doc_template_name = fund_doc_template.name

    if capital_commitment.investor_kyc
      # Download the fund document template file
      fund_doc_template.file.download do |tempfile|
        fund_doc_template_path = tempfile.path

        # Create a working directory for the capital commitment
        create_working_dir(capital_commitment)

        # Generate the Investor Statement document
        generate(capital_commitment, start_date, end_date, fund_doc_template_path, fund_doc_template)

        # Upload the generated document
        upload(fund_doc_template, capital_commitment, Time.zone.parse(start_date).strftime("%d %B,%Y"), Time.zone.parse(end_date).strftime("%d %B,%Y"), capital_commitment.soa_folder,
               user_id: user_id, as_of: Time.zone.parse(end_date).to_date, name_tokens: { start_date:, end_date: })
      ensure
        # Cleanup temporary files and directories
        cleanup
      end
    else
      msg = "Investor Statement generation failed. KYC not found for #{capital_commitment.investor_name}."
      send_notification(msg, user_id) if user_id
      Rails.logger.error msg
    end
  end

  private

  def prepare_context(capital_commitment, start_date, end_date)
    capital_commitment.start_date = Time.zone.parse(start_date)
    capital_commitment.end_date = Time.zone.parse(end_date)

    amount_in_words = capital_commitment.fund.currency == "INR" ? capital_commitment.committed_amount.to_i.rupees.humanize : capital_commitment.committed_amount.to_i.to_words.humanize
    remittances = capital_commitment.capital_remittances.includes(:capital_commitment, :capital_call, :fund)
    remittances_payment_date_ordering = remittances.order(:payment_date)
    remittances = remittances.order(:remittance_date)
    remittance_payments = capital_commitment.capital_remittance_payments.includes(:capital_remittance, :fund).order(:payment_date)

    distribution_payments = capital_commitment.capital_distribution_payments.includes(:capital_commitment, :fund, :capital_distribution).order(:payment_date)
    account_entries = capital_commitment.account_entries.includes(:capital_commitment, :fund)
    fund_account_entries = capital_commitment.fund.account_entries.fund_entries.includes(:capital_commitment, :fund)
    fund_ratios = capital_commitment.fund_ratios.includes(:capital_commitment, :fund)
    adjustments = capital_commitment.commitment_adjustments.includes(:capital_commitment, :fund)

    fund_currency = capital_commitment.fund.currency
    folio_currency = capital_commitment.folio_currency

    committed_amounts_before_start_date = Money.new(capital_commitment.committed_amount_cents_before(start_date), fund_currency)
    committed_amounts_before_end_date = Money.new(capital_commitment.committed_amount_cents_before(end_date), fund_currency)
    committed_amounts_between_dates = committed_amounts_before_end_date - committed_amounts_before_start_date

    committed_folio_amounts_before_start_date = Money.new(capital_commitment.committed_amount_cents_before(start_date), folio_currency)
    committed_folio_amounts_before_end_date = Money.new(capital_commitment.committed_amount_cents_before(end_date), folio_currency)
    committed_folio_amounts_between_dates = committed_folio_amounts_before_end_date - committed_folio_amounts_before_start_date

    @context = {
      date: Time.zone.today.strftime("%d %B %Y"),
      start_date:,
      format_start_date: Time.zone.parse(start_date).strftime("%d %B %Y"),
      end_date:,
      format_end_date: Time.zone.parse(end_date).strftime("%d %B %Y"),
      capital_commitment: CapitalCommitmentTemplateDecorator.decorate(capital_commitment),
      # Sometimes we need committed_amounts before start and end date
      committed_amounts: TemplateDecorator.decorate(CommittedAmounts.new(
                                                      before_start_date: committed_amounts_before_start_date,
                                                      before_end_date: committed_amounts_before_end_date,
                                                      between_dates: committed_amounts_between_dates
                                                    )),
      committed_folio_amounts: TemplateDecorator.decorate(CommittedAmounts.new(
                                                            before_start_date: committed_folio_amounts_before_start_date,
                                                            before_end_date: committed_folio_amounts_before_end_date,
                                                            between_dates: committed_folio_amounts_between_dates
                                                          )),
      entity: capital_commitment.entity,
      fund: TemplateDecorator.decorate(capital_commitment.fund),
      fund_units: TemplateDecorator.decorate(fund_units(capital_commitment, start_date, end_date)),
      remittance_fund_units_before_end_date: TemplateDecorator.decorate_collection(capital_commitment.fund_units.for_remittances.where(issue_date: ..end_date).order(issue_date: :asc)),

      commitment_adjustments: TemplateDecorator.decorate_collection(adjustments),
      commitment_adjustments_between_dates: TemplateDecorator.decorate_collection(adjustments.where(as_of: start_date..end_date)),
      commitment_adjustments_before_end_date: TemplateDecorator.decorate_collection(adjustments.where(as_of: ..end_date)),

      capital_remittances: TemplateDecorator.decorate_collection(remittances),
      capital_remittances_between_dates: TemplateDecorator.decorate_collection(remittances.where(remittance_date: start_date..end_date)),
      capital_remittances_before_end_date: TemplateDecorator.decorate_collection(remittances.where(remittance_date: ..end_date)),
      capital_remittances_before_end_date_by_payment_date: TemplateDecorator.decorate_collection(remittances_payment_date_ordering.where(payment_date: ..end_date)),

      capital_remittance_payments: TemplateDecorator.decorate_collection(remittance_payments),
      capital_remittance_payments_between_dates: TemplateDecorator.decorate_collection(remittance_payments.where(payment_date: start_date..end_date)),
      capital_remittance_payments_before_end_date: TemplateDecorator.decorate_collection(remittance_payments.where(payment_date: ..end_date)),

      remittance_amounts: TemplateDecorator.decorate(remittance_amounts(remittances, fund_currency)),
      remittance_amounts_between_dates: TemplateDecorator.decorate(remittance_amounts(remittances.where(remittance_date: start_date..end_date), fund_currency)),
      remittance_amounts_before_end_date: TemplateDecorator.decorate(remittance_amounts(remittances.where(remittance_date: ..end_date), fund_currency)),

      remittance_folio_amounts: TemplateDecorator.decorate(remittance_amounts(remittances, folio_currency)),
      remittance_folio_amounts_between_dates: TemplateDecorator.decorate(remittance_amounts(remittances.where(remittance_date: start_date..end_date), folio_currency)),
      remittance_folio_amounts_before_end_date: TemplateDecorator.decorate(remittance_amounts(remittances.where(remittance_date: ..end_date), folio_currency)),

      remittance_payments_amounts: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments, fund_currency)),
      remittance_payments_amounts_between_dates: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments.where(payment_date: start_date..end_date), fund_currency)),
      remittance_payments_amounts_before_end_date: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments.where(payment_date: ..end_date), fund_currency)),

      remittance_payments_folio_amounts: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments, folio_currency)),
      remittance_payments_folio_amounts_between_dates: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments.where(payment_date: start_date..).where(payment_date: ..end_date), folio_currency)),
      remittance_payments_folio_amounts_before_end_date: TemplateDecorator.decorate(remittance_payments_amounts(remittance_payments.where(payment_date: ..end_date), folio_currency)),

      capital_distribution_payments: TemplateDecorator.decorate_collection(distribution_payments),
      capital_distribution_payments_between_dates: TemplateDecorator.decorate_collection(distribution_payments.where(payment_date: start_date..end_date)),
      capital_distribution_payments_before_end_date: TemplateDecorator.decorate_collection(distribution_payments.where(payment_date: ..end_date)),

      distribution_amounts: TemplateDecorator.decorate(distribution_amounts(distribution_payments, fund_currency)),
      distribution_amounts_between_dates: TemplateDecorator.decorate(distribution_amounts(distribution_payments.where(payment_date: start_date..end_date), fund_currency)),
      distribution_amounts_before_end_date: TemplateDecorator.decorate(distribution_amounts(distribution_payments.where(payment_date: ..end_date), fund_currency)),

      distribution_folio_amounts: TemplateDecorator.decorate(distribution_amounts(distribution_payments, folio_currency)),
      distribution_folio_amounts_between_dates: TemplateDecorator.decorate(distribution_amounts(distribution_payments.where(payment_date: start_date..).where(payment_date: ..end_date), folio_currency)),
      distribution_folio_amounts_before_end_date: TemplateDecorator.decorate(distribution_amounts(distribution_payments.where(payment_date: ..end_date), folio_currency)),

      account_entries: TemplateDecorator.new(account_entries),
      account_entries_between_dates: TemplateDecorator.new(account_entries.where(reporting_date: start_date..end_date)),
      account_entries_before_end_date: TemplateDecorator.new(account_entries.where(reporting_date: ..end_date)),

      fund_account_entries: TemplateDecorator.new(fund_account_entries),
      fund_account_entries_between_dates: TemplateDecorator.new(fund_account_entries.where(reporting_date: start_date..end_date)),
      fund_account_entries_before_end_date: TemplateDecorator.new(fund_account_entries.where(reporting_date: ..end_date)),

      fund_ratios: TemplateDecorator.decorate_collection(fund_ratios),
      fund_ratios_between_dates: TemplateDecorator.decorate_collection(fund_ratios.where(end_date: start_date..end_date)),
      fund_ratios_before_end_date: TemplateDecorator.decorate_collection(fund_ratios.where(end_date: ..end_date)),

      investor_kyc: TemplateDecorator.decorate(capital_commitment.investor_kyc),
      commitment_amount_words: amount_in_words,
      portfolio_company_allocations: TemplateDecorator.decorate_collection(portfolio_company_allocations(capital_commitment, start_date, end_date)),
      portfolio_company_cumulative_folio_entries: TemplateDecorator.decorate_collection(portfolio_company_cumulative_folio_entries(capital_commitment, start_date, end_date))
    }
    # The statement period and today, in a chosen style (dates.date_as_legal_end_date). E9
    @context.merge!(DocGeneratorHelper.top_level_dates_context(end_date: Time.zone.parse(end_date).to_date, start_date: Time.zone.parse(start_date).to_date))

    add_fund_ratios_context(@context, capital_commitment, start_date, end_date)
    # Evergreen funds: units, NAV and order activity for the period (open-ended-funds B8)
    # Decorated, so templates can format them: format_4_closing_units, money_closing_value (evergreen-folio-soa ⑤)
    @context[:evergreen] = EvergreenStatement.new(capital_commitment, start_date, end_date).template_context if capital_commitment.fund.evergreen?

    # This is only for dumping keys for debugging inside the template
    @context.store :context, DocGenContext.new(@context)
    @context
  end

  # fund_doc_template_path sample at "public/sample_uploads/Purchase-Agreement-1.odt"
  def generate(capital_commitment, start_date, end_date, fund_doc_template_path, fund_doc_template)
    template = Sablon.template(File.expand_path(fund_doc_template_path))
    context = prepare_context(capital_commitment, start_date, end_date)

    # add_account_entries(context, capital_commitment, start_date, end_date)
    add_reporting_entries(context, capital_commitment, start_date, end_date)

    generate_custom_fields(context, capital_commitment)

    Rails.logger.debug { "Using context #{context.keys} to render template" }
    Rails.logger.debug "Rendering template"

    file_name = generated_file_name(capital_commitment)
    convert(template, context, file_name, template_name: @fund_doc_template_name, doc_template: fund_doc_template)
  end

  # This method is used to generate the portfolio allocation related data by portfolio company
  def portfolio_company_allocations(capital_commitment, _start_date, end_date, entry_types: ["Portfolio Allocation"])
    fund = capital_commitment.fund
    # :fund - each entry's amount reads its fund for the currency (one reload per entry without it)
    entries = capital_commitment.account_entries
                                .where(parent_type: %w[AggregatePortfolioInvestment PortfolioInvestment],
                                       entry_type: entry_types, reporting_date: end_date)
                                .includes(:fund, parent: :portfolio_company)

    # This is used to group the entries by portfolio company
    # The entry.name is in the format "#{orig_api.portfolio_company_name}-#{orig_api.investment_instrument}: #{fund_formula.name}" see AllocateAggregatePortfolios. Extract the formula name from the ae name, as we want to group by that
    grouped = entries.group_by { |entry| [entry.parent.portfolio_company.investor_name, entry.name.strip, entry.entry_type] }

    # Now we need to calculate the total amount allocated to each portfolio company
    result = grouped.transform_values do |group|
      group.sum(Money.new(0, fund.currency), &:amount)
    end

    # Now we need to convert the result to a hash of portfolio company entries
    portfolio_company_entries_map = {}
    result.map do |(portfolio_company_name, ae_name, _ae_entry_type), amount|
      # Each portfolio_company_entry is an OpenStruct with the fields that are the camelized version of the account entry name
      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      portfolio_company_entry ||= OpenStruct.new(portfolio_company: portfolio_company_name)
      # The ae_name is in the format "#{orig_api.portfolio_company_name}-#{orig_api.investment_instrument}: #{fund_formula.name}" see AllocateAggregatePortfolios. Extract the formula name from the ae_name
      portfolio_company_entry[ae_name.parameterize.underscore] = amount
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end

    portfolio_company_entries_map.values
  end

  def portfolio_company_cumulative_folio_entries(capital_commitment, _start_date, end_date, entry_types: ["Portfolio Allocation"])
    entries = capital_commitment.account_entries.cumulative
                                .where(parent_type: %w[Investor],
                                       entry_type: entry_types,
                                       reporting_date: end_date)
                                .includes(:fund, parent: :portfolio_company)

    portfolio_company_entries_map = {}

    entries.each do |entry|
      portfolio_company_name = entry.parent.investor_name
      ae_key = entry.name.strip.parameterize.underscore

      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      portfolio_company_entry ||= OpenStruct.new(portfolio_company: portfolio_company_name)

      portfolio_company_entry[ae_key] = entry.amount
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end

    fund_entries = capital_commitment.fund.account_entries.cumulative
                                     .where(parent_type: %w[Investor],
                                            entry_type: entry_types,
                                            reporting_date: end_date, capital_commitment_id: nil, folio_id: nil)
                                     .includes(:fund, parent: :portfolio_company)

    fund_entries.each do |entry|
      portfolio_company_name = entry.parent.investor_name
      ae_key = "fund_#{entry.name.strip.parameterize.underscore}"

      portfolio_company_entry = portfolio_company_entries_map[portfolio_company_name]
      portfolio_company_entry ||= OpenStruct.new(portfolio_company: portfolio_company_name)

      portfolio_company_entry[ae_key] = entry.amount
      portfolio_company_entries_map[portfolio_company_name] = portfolio_company_entry
    end

    add_company_fund_ratios(portfolio_company_entries_map, capital_commitment.fund, end_date)

    portfolio_company_entries_map.values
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

  def remittance_amounts(remittances, currency)
    call_amount_cents = remittances.sum(:call_amount_cents)
    collected_amount_cents = remittances.sum(:collected_amount_cents)
    committed_amount_cents = remittances.last&.committed_amount_cents || 0
    RemittanceAmounts.new(
      committed_amount: Money.new(remittances.sum(:committed_amount_cents), currency),
      call_amount: Money.new(call_amount_cents, currency),
      collected_amount: Money.new(collected_amount_cents, currency),
      uncalled_amount: Money.new(committed_amount_cents - call_amount_cents, currency)
    )
  end

  def remittance_payments_amounts(remittance_payments, currency)
    amount_cents = remittance_payments.sum(:amount_cents)
    folio_amount_cents = remittance_payments.sum(:folio_amount_cents)
    RemittancePaymentsAmounts.new(
      amount: Money.new(amount_cents, currency),
      folio_amount: Money.new(folio_amount_cents, currency)
    )
  end

  def distribution_amounts(capital_distribution_payments, currency)
    amount_cents = capital_distribution_payments.sum(:net_payable_cents)
    income_cents = capital_distribution_payments.sum(:income_cents)
    income_with_fees_cents = capital_distribution_payments.sum(:income_with_fees_cents)
    cost_of_investment_cents = capital_distribution_payments.sum(:cost_of_investment_cents)
    cost_of_investment_with_fees_cents = capital_distribution_payments.sum(:cost_of_investment_with_fees_cents)
    reinvestment_cents = capital_distribution_payments.sum(:reinvestment_cents)
    reinvestment_with_fees_cents = capital_distribution_payments.sum(:reinvestment_with_fees_cents)
    gross_payable_cents = capital_distribution_payments.sum(:gross_payable_cents)

    DistributionAmounts.new(
      amount: Money.new(amount_cents, currency),
      income: Money.new(income_cents, currency),
      income_with_fees: Money.new(income_with_fees_cents, currency),
      cost_of_investment: Money.new(cost_of_investment_cents, currency),
      cost_of_investment_with_fees: Money.new(cost_of_investment_with_fees_cents, currency),
      reinvestment: Money.new(reinvestment_cents, currency),
      reinvestment_with_fees: Money.new(reinvestment_with_fees_cents, currency),
      net_payable: Money.new(amount_cents, currency),
      gross_payable: Money.new(gross_payable_cents, currency)
    )
  end

  def fund_units(capital_commitment, start_date, end_date)
    # Start in the fund's currency: a bare Money.new(0) is in the server's default currency, and
    # adding another currency's unit amounts to it raises Money::Bank::UnknownRate
    fund_currency = capital_commitment.fund.currency
    transfer_in_amount = Money.new(0, fund_currency)
    transfer_amount = Money.new(0, fund_currency)
    transfer_out_amount = Money.new(0, fund_currency)
    capital_commitment.fund_units.where(issue_date: ..end_date, transfer: %w[out in]).order(issue_date: :asc).find_each do |fu|
      transfer_amount += fu.amount
      if fu.transfer == "in"
        transfer_in_amount += fu.amount
      else
        transfer_out_amount += fu.amount
      end
    end
    SoaFundUnits.new(
      current: capital_commitment.fund_units.sum(:quantity),
      before_end_date: capital_commitment.fund_units.where(issue_date: ..end_date).sum(:quantity),
      between_dates: capital_commitment.fund_units.where(issue_date: ..end_date).where(issue_date: start_date..).sum(:quantity),
      transfer_in_amount:,
      transfer_out_amount:,
      transfer_amount:
    )
  end

  def add_reporting_entries(context, capital_commitment, _start_date, end_date)
    # :fund - each entry's amount reads its fund for the currency
    raes = capital_commitment.account_entries.where(reporting_date: end_date, rule_for: "Reporting").includes(:fund)
    raes.each do |ae|
      context["reporting_#{ae.template_field_name}"] = TemplateDecorator.decorate(ae)
    end
    raes = fund_reporting_entries(capital_commitment.fund_id, end_date) do
      capital_commitment.fund.account_entries.where(reporting_date: end_date, rule_for: "Reporting", folio_id: nil).to_a
    end
    raes.each do |ae|
      # Kept entries belong to this document's fund object, not to the one of the document that read them
      ae.association(:fund).target = capital_commitment.fund
      context["reporting_fund_#{ae.template_field_name}"] = TemplateDecorator.decorate(ae)
    end
  end

  def add_account_entries(context, capital_commitment, start_date, end_date)
    context["cumulative_account_entry"] = {}
    # distinct.pluck dedups in SQL — plain pluck loaded one value per entry row for the
    # commitment (and this runs once per commitment during SOA generation)
    capital_commitment.account_entries.distinct.pluck(:entry_type).each do |entry_type|
      context["cumulative_account_entry"][entry_type.delete(' ').underscore] = capital_commitment.cumulative_account_entry(nil, entry_type, start_date, end_date).decorate
    end

    capital_commitment.account_entries.distinct.pluck(:name).each do |name|
      context["cumulative_account_entry"][name.delete(' ').underscore] = capital_commitment.cumulative_account_entry(name, nil, start_date, end_date).decorate
    end
  end

  # Exposes the latest fund-level and folio-level (this capital_commitment's) FundRatio values
  # (XIRR, DPI, TVPI, etc.) to the template as `fund_lvl_ratios`/`folio_ratios`, keyed by the
  # ratio's parameterized name (e.g. an "XIRR (USD)" ratio becomes `fund_lvl_ratios.xirr_usd`).
  # Ratios are recomputed per end_date by FundRatiosJob and stored as one row per (owner, name,
  # end_date), so for each distinct ratio name we need the most recent row at or before the
  # requested end_date - hence the "(name, end_date) IN (... GROUP BY name)" subquery rather than
  # a plain where(end_date:).
  def add_fund_ratios_context(context, capital_commitment, _start_date, end_date)
    fund_id = capital_commitment.fund_id

    fund_ratios = FundRatio.where(fund_id: fund_id, owner_type: "Fund", end_date: ..end_date)
                           .where("(name, end_date) IN (
                              SELECT name, MAX(end_date)
                              FROM fund_ratios
                              WHERE fund_id = ? AND owner_type = ? AND owner_id = ? AND end_date <= ?
                                AND (label IS NULL OR label <> ?)
                              GROUP BY name
                            )", fund_id, "Fund", fund_id, end_date, DebtRatioDefinitions::LABEL)
    # X37: loan ratios never reach an investor's document. Left out of the newest date above too, so another ratio with
    # the same name still comes out
    fund_ratios = DebtRatioDefinitions.without_loan_ratios(fund_ratios).to_a

    fund_ratios_by_name = fund_ratios.index_by(&:name)
    fund_ratios_struct = OpenStruct.new

    fund_ratios_by_name.each do |name, ratio|
      fund_ratios_struct[name.parameterize.underscore] = ratio.value&.to_d # FP-G3: a NULL (Not defined) passes through as nil, not 0.0
    end

    folio_ratios = capital_commitment.fund_ratios
                                     .where(owner: capital_commitment, end_date: ..end_date)
                                     .where("(name, end_date) IN (
                                        SELECT name, MAX(end_date)
                                        FROM fund_ratios
                                        WHERE fund_id = ? AND owner_type = ? AND owner_id = ? AND end_date <= ?
                                        GROUP BY name
                                      )", fund_id, "CapitalCommitment", capital_commitment.id, end_date)
                                     .to_a

    folio_ratios_by_name = folio_ratios.index_by(&:name)
    folio_ratios_struct = OpenStruct.new

    folio_ratios_by_name.each do |name, ratio|
      folio_ratios_struct[name.parameterize.underscore] = ratio.value&.to_d # FP-G3: a NULL (Not defined) passes through as nil, not 0.0
    end

    context[:fund_lvl_ratios] = TemplateDecorator.decorate(fund_ratios_struct)
    context[:folio_ratios] = TemplateDecorator.decorate(folio_ratios_struct)
  end

  def generate_custom_fields(context, capital_commitment)
    capital_commitment.properties.each do |k, v|
      context["commitment_#{k}"] = v
    end

    capital_commitment.fund.properties.each do |k, v|
      context["fund_#{k}"] = v
    end

    capital_commitment.investor_kyc.properties.each do |k, v|
      context.store "kyc_#{k}", v
    end
  end
end
