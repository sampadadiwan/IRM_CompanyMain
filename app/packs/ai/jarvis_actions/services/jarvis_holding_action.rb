# frozen_string_literal: true

# What the portfolio actions share: the company, and which of its instruments is meant. An instrument is named, not numbered: no lookup gives
# its id, and a company usually has one.
class JarvisHoldingAction < JarvisAction
  FUND = Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true)
  COMPANY = Field.new(name: "portfolio_company_id", type: "id", label: "Portfolio company", about: "the company's id from a lookup", required: true)
  INSTRUMENT = Field.new(name: "instrument", type: "line", label: "Instrument", about: "its name, only if the company has more than one")

  def instrument_id = instrument&.id

  private

  # A trade or a price of the same instrument earlier in the plan changes the holding this card describes
  def earlier_entry(*keys) = earlier_change(*keys) { |action| action.instrument_id == instrument.id && (!block_given? || yield(action)) }

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))
  def company = defined?(@company) ? @company : (@company = find_record("portfolio_company_id", Investor))

  def instruments = @instruments ||= InvestmentInstrument.where(portfolio_company_id: company.id, entity_id: company.entity_id).order(:name).to_a

  def instrument
    return instruments.first if inputs["instrument"].nil? && instruments.one?

    instruments.find { |known| known.name.casecmp?(inputs["instrument"].to_s) }
  end

  def company_problem
    return "That portfolio company was not found, or you can't open it." unless company
    return "#{company.investor_name} is not a portfolio company." unless company.category == "Portfolio Company"
    return "#{company.investor_name} has no instrument yet. Add one on its page." if instruments.empty?

    "Which instrument of #{company.investor_name}? It has: #{instruments.map(&:name).join(', ')}." unless instrument
  end

  def fund_problem
    return "That fund was not found, or you can't open it." unless fund

    "#{fund} is a snapshot. Changes are made on the live fund." if fund.snapshot
  end

  def holding_name = "#{company.investor_name} · #{instrument.name}"

  def holding_sources = [source(company.investor_name, LOOKED_UP), source(instrument.name, inputs["instrument"] ? HEARD : "its only instrument")]

  # Per unit, to as many places as were said: money would round 1,250.375 to 1,250.38
  def per_unit(amount) = "#{instrument.currency} #{ApplicationController.helpers.number_with_delimiter(amount.to_d.round(8).to_s('F').sub(/\.?0+\z/, ''))}"
end
