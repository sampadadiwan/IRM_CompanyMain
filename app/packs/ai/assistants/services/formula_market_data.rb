# frozen_string_literal: true

# The valuations and exchange rates a run of a period would use, and which are old by the fund's own check (AllocationRunReadiness has the rules).
class FormulaMarketData
  Company = Struct.new(:id, :name, :last)
  Pair = Struct.new(:from, :to, :rate, :last, :old, :needed_by, :said) do
    def words = said
  end

  # Without a check of its own: the days AllocationReview::Diagnosis allows
  DEFAULT_DAYS = AllocationReview::Diagnosis::VALUATION_DAYS
  MAX_PAIRS = 10

  def initialize(data, period)
    @data = data
    @period = period
  end

  # Companies the fund holds on the last day, with their last valuation up to it
  def held
    @held ||= begin
      names = @data.visible(PortfolioInvestment).where(fund_id: fund.id, investment_date: ..@period.to).unscope(:order).group(:portfolio_company_id, :portfolio_company_name)
                   .having("SUM(quantity) > 0").pluck(:portfolio_company_id, :portfolio_company_name).to_h
      last = readiness.latest_valuation_dates(names.keys)
      names.map { |id, name| Company.new(id, name, last[id]&.to_date) }.sort_by { |company| [company.last || Date.new(1900), company.name] }
    end
  end

  def old_valuations = held.select { |company| company.last.nil? || company.last < @period.to - valuation_days }
  # None since the last period ended: the run would use the older ones
  def valued_in_period = held.select { |company| company.last && company.last >= @period.from }

  def valuation_words(companies)
    said = companies.first(FormulaFinding::MAX_NAMED).map { |company| company.last ? "#{company.name} was last valued on #{@data.date(company.last)}" : "#{company.name} has never been valued" }
    [*said, ("and #{companies.size - said.size} more" if companies.size > said.size)].compact.join("; ")
  end

  # The days the fund's own check allows
  def valuation_days = own_days || DEFAULT_DAYS

  def day_limit_words
    return "The fund has no valuation check of its own; #{DEFAULT_DAYS} days is about one quarter." unless own_days

    "#{own_days} days is what the fund's own check allows#{', and that check only warns' if own_check.formula.match?(/severity:\s*:warning/)}."
  end

  # Every currency the fund needs a rate for, with the one a run would use
  def pairs
    @pairs ||= readiness.fx_rate_sources.first(MAX_PAIRS).map do |(from, to), needed_by|
      rate, last = readiness.accepted_rates(from, to).where(as_of: ..@period.to).order(as_of: :desc).limit(1).pick(:rate, :as_of)
      old = last && last < @period.to - DEFAULT_DAYS
      said = last ? "#{from} to #{to} is #{rate.to_d.round(4).to_s('F').sub(/\.?0+\z/, '')} on #{@data.date(last)}#{', which is old' if old}" : "There is no #{from} to #{to} rate, needed by #{needed_by.first(3).to_sentence}"
      Pair.new(from, to, rate, last, old, needed_by, said)
    end
  end

  private

  def fund = @data.fund
  def readiness = @readiness ||= AllocationRunReadiness.new(fund:, entity_id: fund.entity_id, end_date: @period.to, n_days: 0)
  def own_check = @own_check ||= @data.book.checks.find { |rule| rule.formula.to_s.include?("valuations_present") }

  def own_days
    return @own_days if defined?(@own_days)

    days, months = own_check&.formula.to_s.match(/valuations_present\([^)]*?within_(?:days:\s*(\d+)|months:\s*(\d+))/)&.captures
    # The helper's own default is 30 days
    @own_days = days&.to_i || (months && (@period.to - (@period.to << months.to_i)).to_i) || (own_check && 30)
  end
end
