# frozen_string_literal: true

# A purchase or sale of a portfolio company's instrument, as the New Portfolio Investment form saves one (PortfolioInvestmentCreate)
class JarvisRecordPortfolioInvestment < JarvisHoldingAction
  KEY = "record_portfolio_investment"
  LABEL = "Record a portfolio investment"
  ABOUT = "a fund's purchase or sale of units of a company. For expenses, excused investors or a what-if entry, name the New Portfolio Investment form."
  FIELDS = [
    FUND, COMPANY, INSTRUMENT,
    Field.new(name: "deal", type: "list", label: "Bought or sold", about: "buy or sell. Ask if it is not clear", required: true, in: %w[buy sell]),
    Field.new(name: "quantity", type: "number", label: "Units", about: "how many units, always a positive number", required: true),
    Field.new(name: "amount", type: "number", label: "Amount", about: "the total paid or received, in the instrument's currency, in full (2 crore is 20000000)", required: true),
    Field.new(name: "investment_date", type: "date", label: "Date", about: "YYYY-MM-DD. Ask, never assume one", required: true)
  ].freeze

  def problem
    return fund_problem || company_problem if fund_problem || company_problem

    entry = build
    return "#{instrument.name} is a loan of #{fund.name}. Use Record draw or Record receipt on the loan's page." if PortfolioInvestmentPolicy.new(user, entry).loan_entry?
    return "You can't record investments in #{fund.name}." unless policy_allows?(entry, :create?)
    return "The number of units and the amount must be more than 0." unless inputs["quantity"].to_d.positive? && inputs["amount"].to_d.positive?
    return "The date is in the future." if entry.investment_date > Time.zone.today

    if (step = earlier_entry("record_portfolio_investment") { |action| action.inputs["fund_id"] == inputs["fund_id"] })
      return "Step #{step} already records a purchase or sale of #{instrument.name} for #{fund.name}. Record this one in a second plan, once that is saved."
    end

    # The only true check is the save itself: it also works out the holding, the exchange rate and what can be sold
    trial { record(build) }
  end

  def preview
    { "icon" => "briefcase", "tone" => "blue", "title" => "#{sale? ? 'Sell' : 'Buy'} #{units} of #{company.investor_name} for #{fund.name}",
      "desc" => "#{money(inputs['amount'].to_d * 100, instrument.currency)}, #{per_unit(inputs['amount'].to_d / inputs['quantity'].to_d)} a unit, #{instrument.name}, on #{day(build.investment_date)}.",
      "notes" => notes, "sources" => [source(fund.name, LOOKED_UP), *holding_sources, source("Units, amount and date", HEARD)] }
  end

  def apply
    entry = build
    reason = record(entry)
    raise Failed, reason if reason

    entry
  end

  def figures = { "held" => held.to_s }

  def subject = "Investment:#{inputs.values_at('fund_id', 'portfolio_company_id', 'instrument', 'deal', 'quantity', 'investment_date').join(':')}"

  private

  def sale? = inputs["deal"] == "sell"

  def units = "#{ApplicationController.helpers.number_with_delimiter(inputs['quantity'])} units"

  # A new one each time: a trial leaves its marks on the record it tried
  def build
    PortfolioInvestment.new(fund:, entity_id: fund.entity_id, portfolio_company: company, portfolio_company_name: company.investor_name, investment_instrument: instrument, investment_date: inputs["investment_date"],
                            quantity: inputs["quantity"].to_d * (sale? ? -1 : 1), ex_expenses_base_amount_cents: inputs["amount"].to_d * 100,
                            form_type: FormType.where(entity_id: fund.entity_id, name: "PortfolioInvestment").last)
  end

  # @return [String, nil] why it can't be saved
  def record(entry)
    result = PortfolioInvestmentCreate.call(portfolio_investment: entry)
    "#{Array(result[:errors].presence || entry.errors.full_messages).join(', ')}." unless result.success?
  end

  def held = @held ||= PortfolioInvestment.where(fund_id: fund.id, portfolio_company_id: company.id, investment_instrument_id: instrument.id).sum(:quantity)

  def notes
    delimited = ->(number) { ApplicationController.helpers.number_with_delimiter(number.to_d.to_s("F").sub(/\.0+\z/, "")) }
    after = held + build.quantity
    ["#{fund.name} holds #{delimited.call(held)} units now, and #{delimited.call(after)} afterwards.",
     sale? ? "The gain is worked out in the background, against the oldest purchases first." : "It also records the price paid as a cost price for that date.",
     "It records what happened. It does not pay anyone."]
  end
end
