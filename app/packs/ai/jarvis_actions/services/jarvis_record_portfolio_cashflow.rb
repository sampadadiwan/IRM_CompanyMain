# frozen_string_literal: true

# Income a fund received from a holding (a dividend, interest), as the holding's New Portfolio Income form saves it
class JarvisRecordPortfolioCashflow < JarvisHoldingAction
  KEY = "record_portfolio_cashflow"
  LABEL = "Record portfolio income"
  ABOUT = "income a fund received from a company it holds, such as a dividend. Money from selling units is record_portfolio_investment."
  FIELDS = [
    FUND, COMPANY, INSTRUMENT,
    Field.new(name: "amount", type: "number", label: "Amount", about: "in the fund's currency, in full", required: true),
    Field.new(name: "payment_date", type: "date", label: "Date received", about: "YYYY-MM-DD. Ask, never assume one", required: true),
    Field.new(name: "notes", type: "text", label: "Notes", about: "only if said")
  ].freeze

  def problem
    return fund_problem || company_problem if fund_problem || company_problem
    return "#{fund.name} does not hold #{holding_name}." unless holding
    # Interest typed here as well as on the loan would count twice
    return "#{instrument.name} is a loan of #{fund.name}. Use Record receipt on the loan's page." if LoanMadeRows.loan_for(cashflow)
    return "You can't record income in #{fund.name}." unless policy_allows?(cashflow, :create?)
    return "The amount must be more than 0." unless inputs["amount"].to_d.positive?
    return "The date is in the future." if cashflow.payment_date > Time.zone.today

    errors_of(cashflow)
  end

  def preview
    same = PortfolioCashflow.exists?(aggregate_portfolio_investment_id: holding.id, payment_date: cashflow.payment_date, amount_cents: cashflow.amount_cents)
    { "icon" => "coin", "tone" => "blue", "title" => "Record income of #{money(cashflow.amount_cents, fund.currency)} from #{company.investor_name}",
      "desc" => "#{fund.name}, #{instrument.name}, received on #{day(cashflow.payment_date)}.",
      "notes" => [("The same amount is already recorded for that day. Check that this is another payment." if same), "It counts as actual income of the holding."].compact,
      "sources" => [source(fund.name, LOOKED_UP), *holding_sources, source("Amount and date", HEARD)] }
  end

  def apply = save!(cashflow)

  def subject = "Income:#{inputs.values_at('fund_id', 'portfolio_company_id', 'instrument', 'amount', 'payment_date').join(':')}"

  private

  def holding
    return @holding if defined?(@holding)

    @holding = AggregatePortfolioInvestment.find_by(fund_id: fund.id, portfolio_company_id: company.id, investment_instrument_id: instrument.id)
  end

  def cashflow
    @cashflow ||= PortfolioCashflow.new(fund:, entity_id: fund.entity_id, portfolio_company: company, investment_instrument: instrument, aggregate_portfolio_investment: holding,
                                        amount_cents: inputs["amount"].to_d * 100, payment_date: inputs["payment_date"], notes: inputs["notes"],
                                        form_type: FormType.where(entity_id: fund.entity_id, name: "PortfolioCashflow").last)
  end
end
