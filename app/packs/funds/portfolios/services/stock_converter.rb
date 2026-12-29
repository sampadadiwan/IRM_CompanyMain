class StockConverter < Trailblazer::Operation
  step :validate_currency
  step :create_stock_conversion
  step :adjust_from_portfolio_investment
  step :create_to_portfolio_investment
  step :update_data
  left :handle_errors, Output(:failure) => End(:failure)

  def validate_currency(_ctx, stock_conversion:, **)
    from_currency = stock_conversion.from_instrument.currency
    to_currency = stock_conversion.to_instrument.currency
    from_portfolio_investment = stock_conversion.from_portfolio_investment
    if from_currency != to_currency
      # The rate the fund accepts (FxRateResolver) — fund-market-data
      fund = from_portfolio_investment.fund
      exchange_rate = FxRateResolver.lookup(entity_id: fund.entity_id, from: from_currency, to: to_currency,
                                            as_of: from_portfolio_investment.investment_date, policy: SourcePolicy.for(fund))
      if exchange_rate.present?
        true
      else
        stock_conversion.errors.add(:base, "No exchange rate found for #{from_currency} to #{to_currency} before #{stock_conversion.conversion_date}")
        return false
      end
    end
    true
  end

  def create_stock_conversion(ctx, stock_conversion:, **)
    ctx[:from_portfolio_investment] = stock_conversion.from_portfolio_investment
    stock_conversion.save
  end

  def adjust_from_portfolio_investment(_ctx, stock_conversion:, from_portfolio_investment:, **)
    from_portfolio_investment.transfer_quantity += stock_conversion.from_quantity
    from_portfolio_investment.notes = stock_conversion.notes
  end

  def create_to_portfolio_investment(ctx, stock_conversion:, **)
    from_portfolio_investment = stock_conversion.from_portfolio_investment
    # The new holding belongs to the to_instrument's company. For an ordinary conversion that is
    # ABC itself; for a merger it is XYZ. The name is set too: update_name only fills a blank one,
    # so copying ABC's name would leave XYZ's row labelled "ABC".
    to_company = stock_conversion.to_portfolio_company
    to_portfolio_investment = PortfolioInvestment.new(entity_id: from_portfolio_investment.entity_id,
                                                      fund_id: from_portfolio_investment.fund_id,
                                                      form_type_id: from_portfolio_investment.form_type_id,
                                                      portfolio_company_id: to_company.id,
                                                      portfolio_company_name: to_company.investor_name,
                                                      investment_date: from_portfolio_investment.investment_date,
                                                      quantity: stock_conversion.to_quantity,
                                                      folio_id: from_portfolio_investment.folio_id,
                                                      capital_commitment_id: from_portfolio_investment.capital_commitment_id,
                                                      investment_instrument_id: stock_conversion.to_instrument_id,
                                                      exchange_rate_id: from_portfolio_investment.exchange_rate_id,
                                                      json_fields: from_portfolio_investment.json_fields,
                                                      notes: stock_conversion.notes, conversion_date: stock_conversion.conversion_date)

    # Skip WithCustomField validations — json_fields are copied verbatim from a valid source record,
    # so re-validating required fields and formats would be redundant and causes a HasManyThrough error.
    to_portfolio_investment.skip_cf_before_save = true

    from_currency = from_portfolio_investment.investment_instrument.currency
    to_currency = to_portfolio_investment.investment_instrument.currency

    ex_expenses_base_amount_cents = to_portfolio_investment.convert_currency(from_currency, to_currency, from_portfolio_investment.base_cost_cents, from_portfolio_investment.investment_date) * stock_conversion.from_quantity
    to_portfolio_investment.ex_expenses_base_amount_cents = ex_expenses_base_amount_cents
    ctx[:to_portfolio_investment] = to_portfolio_investment
  end

  def update_data(_ctx, stock_conversion:, from_portfolio_investment:, to_portfolio_investment:, **)
    from_saved = false
    to_saved = false

    PortfolioInvestment.transaction do
      from_saved = PortfolioInvestmentUpdate.call(portfolio_investment: from_portfolio_investment).success?
      from_portfolio_investment.aggregate_portfolio_investment.reload.save

      # A merger must not write a "cost" price into XYZ's valuation history. The new lot is dated
      # at ABC's original investment date and priced at ABC's cost, so the price PortfolioInvestmentCreate
      # records for every buy would overwrite XYZ's own cost price on that date and reprice the
      # fund's existing XYZ holdings for historic as-of dates (and reverse would never remove it).
      # XYZ's FMV comes from XYZ's own valuations, which StockConversion requires to exist.
      to_saved = PortfolioInvestmentCreate.call(portfolio_investment: to_portfolio_investment,
                                                skip_cost_valuation: stock_conversion.cross_company?).success?
      if to_saved
        # XYZ's aggregate is a different row from ABC's; recompute it like ABC's above.
        to_portfolio_investment.aggregate_portfolio_investment&.reload&.save if stock_conversion.cross_company?
        stock_conversion.to_portfolio_investment = to_portfolio_investment
        stock_conversion.save
      else
        Rails.logger.debug { "create_to_portfolio_investment: #{to_portfolio_investment.errors.full_messages}" }
      end
    end

    from_saved && to_saved
  end

  def handle_errors(ctx, stock_conversion:, **)
    Rails.logger.debug { "handle_errors: #{stock_conversion.errors.full_messages}" }
    ctx[:errors] = stock_conversion.errors
  end
end
