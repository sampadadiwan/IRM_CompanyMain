class StockConverterReverse < Trailblazer::Operation
  step :ensure_to_holding_untouched
  step :adjust_from_portfolio_investment
  step :reverse
  left :handle_errors, Output(:failure) => End(:failure)

  # Reversing deletes the converted holding. If part of it has since been sold or converted again,
  # deleting it would cascade away those attributions/conversions and corrupt the sell's cost -
  # so the later transaction has to be undone first.
  def ensure_to_holding_untouched(_ctx, stock_conversion:, **)
    to_pi = stock_conversion.to_portfolio_investment
    return true if to_pi.nil? || (to_pi.sold_quantity.to_d.zero? && to_pi.transfer_quantity.to_d.zero?)

    stock_conversion.errors.add(:base, "The converted holding has since been sold or converted. Reverse those first.")
    false
  end

  def adjust_from_portfolio_investment(_ctx, stock_conversion:, **)
    from_portfolio_investment = stock_conversion.from_portfolio_investment
    from_portfolio_investment.transfer_quantity -= stock_conversion.from_quantity
    from_portfolio_investment.notes = ""
  end

  def reverse(_ctx, stock_conversion:, **)
    from_saved = false
    PortfolioInvestment.transaction do
      to_pi = stock_conversion.to_portfolio_investment
      to_api = to_pi&.aggregate_portfolio_investment
      to_pi&.destroy
      stock_conversion.destroy
      from_saved = PortfolioInvestmentUpdate.call(portfolio_investment: stock_conversion.from_portfolio_investment).success?
      # For a merger the converted holding sat in XYZ's aggregate, which nothing else recomputes.
      to_api.reload.save if to_api && to_api.id != stock_conversion.from_portfolio_investment.aggregate_portfolio_investment_id
    end
    from_saved
  end

  def handle_errors(ctx, stock_conversion:, **)
    Rails.logger.debug { "handle_errors: #{stock_conversion.errors.full_messages}" }
    ctx[:errors] = stock_conversion.errors
  end
end
