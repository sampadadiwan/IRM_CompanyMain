class ImportPortfolioInvestment < ImportUtil
  STANDARD_HEADERS = ["Fund", "Portfolio Company Name",	"Investment Date",	"Amount (Excluding Expenses)", "Quantity",	"Instrument", "Currency", "Investment Domicile", "Notes", "Excused Folio Ids", "Proforma"].freeze

  def standard_headers
    STANDARD_HEADERS
  end

  def post_process(_ctx, import_upload:, **)
    ImportFixCountsJob.perform_now(import_upload.id)
    # This ensures all the counters for this funds API are fixed
    # PortfolioInvestment.counter_culture_fix_counts only: :aggregate_portfolio_investment, where: { fund_id: import_upload.owner_id }
    # This will cause the compute_avg_cost to be called
    AggregatePortfolioInvestment.where(fund_id: import_upload.owner_id).find_each(&:save)
    true
  end

  def save_row(user_data, import_upload, custom_field_headers, _ctx)
    portfolio_company_name, investment_date, ex_expenses_base_amount_cents, quantity, instrument, investment_domicile, fund, ref_id, proforma = inputs(user_data, import_upload)

    portfolio_company = import_upload.entity.investors.portfolio_companies.where(investor_name: portfolio_company_name).first

    raise "Portfolio Company not found: #{user_data['Portfolio Company']}" if portfolio_company.nil?

    investment_instrument = portfolio_company.investment_instruments.find_or_initialize_by(name: instrument, entity_id: import_upload.entity_id, currency: user_data["Currency"])

    # add the sebi reporting fields in invesment instrument in json_fields (merge with any existing)
    investment_instrument.json_fields = (investment_instrument.json_fields || {}).merge(user_data.slice(*InvestmentInstrument::REPORTING_FIELDS.values.map(&:keys).flatten.map { |x| x.to_s.titleize })&.transform_keys { |key| key.downcase.tr(' ', '_') })

    InvestmentInstrument::REPORTING_FIELDS.values.map(&:keys).flatten.map { |x| x.to_s.titleize }.each do |field|
      custom_field_headers.delete(field)
    end

    if investment_instrument.valid?
      investment_instrument.investment_domicile ||= investment_domicile
      investment_instrument.save!
    else
      raise "Investment Instrument is not valid #{investment_instrument.errors.full_messages.join(',')}"
    end

    # As on the form: only Record draw and Record receipt on the loan may buy or sell a loan's holding (X20 — debt-fund-management)
    raise(quantity.to_d.negative? ? LoanMadeRows::SALE_REFUSED : LoanMadeRows::PURCHASE_REFUSED) if !proforma && loan_instrument_ids(fund).include?(investment_instrument.id)

    portfolio_investment = PortfolioInvestment.find_or_initialize_by(
      portfolio_company_name:, investment_date:, ex_expenses_base_amount_cents:, quantity:, investment_instrument:, fund:, entity_id: fund.entity_id, ref_id:
    )

    if portfolio_investment.new_record?

      Rails.logger.debug user_data

      custom_field_headers.delete("Ref Id")
      # Save the PortfolioInvestment
      setup_custom_fields(user_data, portfolio_investment, custom_field_headers)
      portfolio_investment.notes = user_data["Notes"]
      portfolio_investment.created_by_import = true
      portfolio_investment.proforma = proforma
      portfolio_investment.import_upload_id = import_upload.id
      portfolio_investment.portfolio_company = portfolio_company
      portfolio_investment.excused_folio_ids = if user_data["Excused Folio Ids"].present?
                                                 folio_ids(fund, user_data)
                                               else
                                                 []
                                               end

      # skip_aggregate_save: post_process re-saves every aggregate once all rows are in (D4, E10)
      result = PortfolioInvestmentCreate.call(portfolio_investment:, skip_aggregate_save: true)

      raise result[:errors] unless result.success?

      result.success?
    else
      raise "A portfolio investment in #{portfolio_company.investor_name} on #{user_data['Investment Date']} already exists"
    end
  end

  # Asked once per fund, not once per row
  def loan_instrument_ids(fund)
    @loan_instrument_ids ||= {}
    @loan_instrument_ids[fund.id] ||= Loan.where(fund_id: fund.id).pluck(:investment_instrument_id).to_set
  end

  def folio_ids(fund, user_data)
    folio_ids = user_data["Excused Folio Ids"].to_s.split(",").map(&:strip).compact_blank
    fund.capital_commitments.where(folio_id: folio_ids).pluck(:id)
  end

  def create_custom_fields(ctx, import_upload:, custom_field_headers:, **)
    ["Type Of Investee Company", "Type Of Security", "Isin", "Sebi Registration Number", "Is Associate", "Is Managed Or Sponsored By Aif"].each do |field|
      custom_field_headers.delete(field)
    end
    super(ctx, import_upload:, custom_field_headers:)
  end

  def inputs(user_data, import_upload)
    portfolio_company_name = user_data['Portfolio Company Name']
    investment_date = user_data["Investment Date"]
    ex_expenses_base_amount_cents = user_data["Amount (Excluding Expenses)"].to_d * 100
    quantity = user_data["Quantity"].to_d
    instrument = user_data["Instrument"]
    investment_domicile = user_data["Investment Domicile"]
    fund = import_upload.entity.funds.where(name: user_data["Fund"]).last
    ref_id = user_data["Ref Id"].to_i
    proforma = user_data["Proforma"]&.downcase == "yes"

    [portfolio_company_name, investment_date, ex_expenses_base_amount_cents, quantity, instrument, investment_domicile, fund, ref_id, proforma]
  end

  def defer_counter_culture_updates
    true
  end

  # Stop the import at the first failed row: later rows may be Sell transactions
  # based on a Buy row that just failed, so importing them would corrupt positions
  def fail_fast
    true
  end
end
