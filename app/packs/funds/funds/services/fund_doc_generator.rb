class FundDocGenerator
  # Fixed-shape amounts object passed to TemplateDecorator and Sablon fund-level templates.
  FundAmounts = Data.define(:committed_amount, :call_amount, :collected_amount,
                            :distribution_amount, :due_amount, :uncalled_amount)
  include CurrencyHelper
  include DocumentGeneratorBase

  attr_accessor :working_dir, :fund_doc_template_name

  # fund - we want to generate the document for this CapitalCommitment
  # fund document template - the document are we using as  template for generation
  def initialize(fund, fund_doc_template, start_date = nil, end_date = nil, user_id = nil, options: nil)
    Rails.logger.debug { "FundDocGenerator: #{fund}, #{fund_doc_template.name}, #{start_date}, #{end_date}, #{user_id}, #{options}" }
    @fund_doc_template_name = fund_doc_template.name

    fund_doc_template.file.download do |tempfile|
      fund_doc_template_path = tempfile.path
      create_working_dir(fund)
      generate(fund, start_date, end_date, fund_doc_template_path, fund_doc_template)
      upload(fund_doc_template, fund, user_id: user_id, as_of: end_date&.to_date, name_tokens: { start_date:, end_date: })
    ensure
      cleanup
    end
  end

  # The merge data a fund template is filled with, for the Template Check's record check
  # (TemplateContextRegistry, add-sablon-template-check card ⑦). prepare_context reads no instance state,
  # so it runs on an instance that generates nothing.
  def self.context_for(fund, start_date, end_date)
    allocate.prepare_context(fund, start_date, end_date)
  end

  def prepare_context(fund, start_date, end_date)
    currency = fund.currency
    capital_commitments_between_dates = in_period(fund.capital_commitments, :commitment_date, start_date, end_date)
    capital_commitments_before_end_date = in_period(fund.capital_commitments, :commitment_date, nil, end_date)

    context = {
      date: Time.zone.today.strftime("%d %B %Y"),
      entity: fund.entity,
      fund: TemplateDecorator.decorate(fund),
      fund_unit_settings: TemplateDecorator.decorate(fund.fund_unit_settings),
      fund_account_entries: TemplateDecorator.new(fund.fund_account_entries),

      account_entries: TemplateDecorator.new(fund.account_entries),
      account_entries_between_dates: TemplateDecorator.new(fund.account_entries.where(reporting_date: start_date..).where(reporting_date: ..end_date)),
      account_entries_before_end_date: TemplateDecorator.new(fund.account_entries.where(reporting_date: ..end_date)),

      fund_units: TemplateDecorator.new(fund.fund_units),
      fund_units_between_dates: TemplateDecorator.new(fund.fund_units.where(issue_date: start_date..).where(issue_date: ..end_date)),
      fund_units_before_end_date: TemplateDecorator.new(fund.fund_units.where(issue_date: ..end_date)),

      capital_commitments: TemplateDecorator.decorate_collection(fund.capital_commitments),
      amounts: TemplateDecorator.decorate(amounts(fund, currency, nil, nil)),

      capital_commitments_between_dates: TemplateDecorator.decorate_collection(capital_commitments_between_dates),
      amounts_between_dates: TemplateDecorator.decorate(amounts(fund, currency, start_date, end_date)),

      capital_commitments_before_end_date: TemplateDecorator.decorate_collection(capital_commitments_before_end_date),
      amounts_before_end_date: TemplateDecorator.decorate(amounts(fund, currency, nil, end_date)),

      capital_remittances: TemplateDecorator.decorate_collection(fund.capital_remittances),
      capital_remittances_between_dates: TemplateDecorator.decorate_collection(fund.capital_remittances.where(remittance_date: start_date..).where(remittance_date: ..end_date)),
      capital_remittances_before_end_date: TemplateDecorator.decorate_collection(fund.capital_remittances.where(remittance_date: ..end_date)),

      capital_remittance_payments: TemplateDecorator.decorate_collection(fund.capital_remittance_payments),
      capital_remittance_payments_between_dates: TemplateDecorator.decorate_collection(fund.capital_remittance_payments.where(payment_date: start_date..).where(payment_date: ..end_date)),
      capital_remittance_payments_before_end_date: TemplateDecorator.decorate_collection(fund.capital_remittance_payments.where(payment_date: ..end_date)),

      capital_distribution_payments: TemplateDecorator.decorate_collection(fund.capital_distribution_payments),
      capital_distribution_payments_between_dates: TemplateDecorator.decorate_collection(fund.capital_distribution_payments.where(payment_date: start_date..).where(payment_date: ..end_date)),
      capital_distribution_payments_before_end_date: TemplateDecorator.decorate_collection(fund.capital_distribution_payments.where(payment_date: ..end_date))

    }
    # The document period and today, in a chosen style (dates.date_as_legal_end_date); either date may
    # be blank. Built here so the Template Check's record check sees the same dates. E11, E12
    context.merge!(DocGeneratorHelper.top_level_dates_context(end_date: end_date&.to_date, start_date: start_date&.to_date))

    # This is only for dumping keys for debugging inside the template
    context.store :context, DocGenContext.new(context)
    context
  end

  private

  def generate(fund, start_date, end_date, fund_doc_template_path, fund_doc_template)
    template = Sablon.template(File.expand_path(fund_doc_template_path))
    context = prepare_context(fund, start_date, end_date)
    Rails.logger.debug { "Using context #{context} to render template" }

    file_name = generated_file_name(fund)
    convert(template, context, file_name, template_name: @fund_doc_template_name, doc_template: fund_doc_template)

    additional_footers = fund.documents.where(name: ["#{@fund_doc_template_name} Footer", "#{@fund_doc_template_name} Signature"])
    additional_headers = fund.documents.where(name: ["#{@fund_doc_template_name} Header", "#{@fund_doc_template_name} Stamp Paper"])
    add_header_footers(fund, file_name, additional_headers, additional_footers, nil, file_name: @fund_doc_template_name)
  end

  # scope narrowed to column between start_date and end_date, either end left open when nil
  def in_period(scope, column, start_date, end_date)
    scope = scope.where(column => start_date..) if start_date.present?
    scope = scope.where(column => ..end_date) if end_date.present?
    scope
  end

  def amounts(fund, currency, start_date, end_date)
    remittances = fund.capital_remittances
    remittances = remittances.where(remittance_date: start_date..) if start_date
    remittances = remittances.where(remittance_date: ..end_date) if end_date
    call_amount_cents = remittances.sum(:call_amount_cents)
    collected_amount_cents = remittances.sum(:collected_amount_cents)

    committed_amount_cents = in_period(fund.capital_commitments, :commitment_date, start_date, end_date).sum(:committed_amount_cents)

    distributions = fund.capital_distribution_payments
    distributions = distributions.where(payment_date: start_date..) if start_date
    distributions = distributions.where(payment_date: ..end_date) if end_date
    distribution_amount_cents = distributions.sum(:net_payable_cents)

    FundAmounts.new(
      committed_amount: Money.new(committed_amount_cents, currency),
      call_amount: Money.new(call_amount_cents, currency),
      collected_amount: Money.new(collected_amount_cents, currency),
      distribution_amount: Money.new(distribution_amount_cents, currency),
      due_amount: Money.new(call_amount_cents - collected_amount_cents, currency),
      uncalled_amount: Money.new(committed_amount_cents - call_amount_cents, currency)
    )
  end
end
