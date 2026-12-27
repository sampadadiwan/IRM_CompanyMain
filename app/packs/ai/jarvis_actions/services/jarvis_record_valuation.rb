# frozen_string_literal: true

# A new price per unit of a portfolio company's instrument, as its New Valuation form saves one
class JarvisRecordValuation < JarvisHoldingAction
  KEY = "record_valuation"
  LABEL = "Record a valuation"
  ABOUT = "the price of ONE unit of a company's instrument on a date, not the value of the company or the holding. If the user gives a total value, ask for the price per unit."
  FIELDS = [
    COMPANY, INSTRUMENT,
    Field.new(name: "price_per_unit", type: "number", label: "Price per unit", about: "in the instrument's currency", required: true),
    Field.new(name: "valuation_date", type: "date", label: "Valuation date", about: "YYYY-MM-DD. Ask, never assume one", required: true)
  ].freeze

  def problem
    return company_problem if company_problem
    # Its value follows what is owed, and is changed by a credit decision
    return "#{instrument.name} is a loan, so its value is changed on the loan's page." if LoanMadeRows.used_by_loan?(instrument)
    return "You can't record valuations for #{company.investor_name}." unless policy_allows?(valuation, :create?)
    return "The valuation date is in the future." if valuation.valuation_date > Time.zone.today

    step = earlier_entry("record_valuation") || earlier_entry("record_portfolio_investment") { |action| holdings.where(fund_id: action.inputs["fund_id"]).none? }
    return "Step #{step} changes the holdings or the price of #{instrument.name}. Record this price in a second plan, once that is saved." if step

    errors_of(valuation)
  end

  def preview
    { "icon" => "chart-line", "tone" => "blue", "title" => "Value #{company.investor_name} at #{per_unit(inputs['price_per_unit'])} a unit",
      "desc" => "#{instrument.name}, as of #{day(valuation.valuation_date)}.", "changes" => changes, "notes" => notes, "sources" => [*holding_sources, source("Price and date", HEARD)] }
  end

  # The holdings are valued again as it is saved (Valuation#update_owner)
  def apply = save!(valuation)

  def figures = { "last" => last&.id, "price" => last&.per_share_value_cents.to_s, "holdings" => holdings.pluck(:id).sort }

  def subject = "Valuation:#{inputs.values_at('portfolio_company_id', 'instrument', 'valuation_date').join(':')}"

  private

  def valuation
    @valuation ||= Valuation.new(owner: company, entity_id: company.entity_id, investment_instrument: instrument, valuation_date: inputs["valuation_date"],
                                 per_share_value_cents: inputs["price_per_unit"].to_d * 100, form_type: FormType.where(entity_id: company.entity_id, name: "Valuation").last)
  end

  def last = defined?(@last) ? @last : (@last = instrument.valuations.where(owner: company, source: "manual").order(valuation_date: :desc, id: :desc).first)

  def holdings = AggregatePortfolioInvestment.where(entity_id: company.entity_id, portfolio_company_id: company.id, investment_instrument_id: instrument.id)

  def changes
    return [] unless last

    [{ "label" => "Price per unit", "before" => "#{per_unit(last.per_share_value_cents.to_d / 100)} on #{day(last.valuation_date)}", "after" => per_unit(inputs["price_per_unit"]) }]
  end

  def notes
    warnings = ValidationRuleEvaluator.call(record: valuation, entity: user.entity).select(&:warning?).map { |rule| rule.message.to_s.truncate(300) }
    return ["A newer price exists, so today's value of the holdings doesn't change.", *warnings] if last && last.valuation_date > valuation.valuation_date

    count = holdings.count
    ["#{count_of(count, 'holding')} of it #{count == 1 ? 'is' : 'are'} valued again, in every fund that uses manual prices.", *warnings]
  end
end
