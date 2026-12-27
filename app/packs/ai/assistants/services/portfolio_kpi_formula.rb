# frozen_string_literal: true

# Reads what a KPI question asks for, in the words an analyst uses, and says which reported KPIs it is made of
# (compare_portfolio_kpis). It holds no figures: PortfolioKpiComparison fetches and divides.
#
#   "Revenue"                       the KPI itself
#   "EBITDA margin"                 EBITDA as a percentage of Revenue
#   "Gross margin"                  Gross Profit, or Revenue less COGS, as a percentage of Revenue
#   "Return on equity" / "ROE"      PAT as a percentage of equity
#   "PAT % of Total Equity"         any KPI as a percentage of another
#   "Revenue / Store Count"         one divided by the other
#   "Total Assets - Total Equity"   KPIs added or subtracted, spaces around the sign
#   "Rule of 40"                    revenue growth on a year ago plus EBITDA margin, in percentage points
#   "Cash runway"                   months until the cash is gone at the rate it has been falling
#
# A name the firm reports is always taken first, so a firm that reports its own "Gross margin" gets that figure and not ours.
class PortfolioKpiFormula
  COST_NAMES = ["COGS", "Cost of Goods Sold", "Variable cost of sales"].freeze
  EQUITY_NAMES = ["Total Equity", "Equity", "Net Worth", "Shareholders Equity"].freeze
  # What firms call the top line when nothing is called Revenue
  REVENUE_NAMES = ["Revenue", "Total Revenue", "Net Revenue", "Revenue from Operations", "Net Sales", "Turnover"].freeze
  SIGNS = { "-" => -1, "+" => 1 }.freeze
  CASH_NAMES = ["Cash Balance", "Cash and Bank", "Cash & Bank", "Cash and Bank Balance", "Cash and Cash Equivalents", "Closing Cash", "Cash"].freeze
  RUNWAY = /\A(cash )?runway( in months)?\z/i
  RULE_OF_40 = /\Arule of (40|forty)\z/i

  # top and bottom are lists of [sign, name]; bottom is empty when nothing is divided
  attr_reader :top, :bottom, :percent, :label, :asked

  # @param asked [String] the words of the question
  # @param known [Proc] name => the firm's own spelling of it, or nil when nobody reports it
  # @param without [Array<String>] names to leave out: how the KPI is worked out for a company that does not report them
  def initialize(asked, known, without = [])
    @asked = asked
    @all_known = known
    @without = without
    @known = ->(name) { known.call(name) unless without.any? { |left_out| left_out.casecmp?(name.to_s) } }
    @top = @bottom = []
    @percent = false
    read
  end

  def growth_plus_margin? = @growth_plus_margin == true
  def runway? = @runway == true
  def ratio? = @bottom.any?
  def names = (@top + @bottom).map(&:last).uniq

  # @return [String, nil] the first name nobody reports
  def unknown = names.find { |name| @known.call(name).nil? }

  # The same KPI worked out another way, for the companies that do not report it as it was asked for: EBITDA over Revenue where only one company
  # reports "EBITDA margin", COGS under another name, "Total Revenue" for "Revenue".
  # @return [PortfolioKpiFormula, nil]
  def fallback
    return @fallback if defined?(@fallback)

    # The first name that can be done without
    @fallback = names.select { |name| replaceable?(name) }.lazy.map { |name| self.class.new(@asked, @all_known, @without + [name]) }
                     .find { |other| other.unknown.nil? && !same_names?(other) }
  end

  # Every KPI that has to be read, whichever way it is worked out
  def every_name = (names + fallback&.every_name.to_a).uniq

  # "Reported as Total Revenue.", said when another name stands in for the one asked for
  def reported_as = ("Reported as #{names.first}." if names.one? && @without.any?)

  private

  def same_names?(other) = other.names.map(&:downcase).sort == names.map(&:downcase).sort

  def replaceable?(name)
    return true if @top == [[1, name]] && @bottom.empty?

    ["Gross Profit", *REVENUE_NAMES, *COST_NAMES, *EQUITY_NAMES].any? { |one| one.casecmp?(name) }
  end

  def read
    return single(@asked) if @known.call(@asked)
    return growth_plus_margin if @asked.match?(RULE_OF_40)
    return runway if @asked.match?(RUNWAY)

    named_ratio || percent_of || margin || divided || sum_only
  end

  def single(name)
    @label = @known.call(name)
    @top = [[1, @label]]
  end

  def growth_plus_margin
    @growth_plus_margin = true
    @percent = true
    @label = "Rule of 40"
    @top = [[1, "EBITDA"]]
    @bottom = [[1, proper("Revenue")]]
  end

  # Worked out from the cash figures alone, over time (PortfolioKpiComparison#runway)
  def runway
    @runway = true
    @label = "Cash runway"
    @top = [[1, first_known(CASH_NAMES)]]
  end

  # Ratios with a name of their own
  def named_ratio
    case @asked
    when /\Agross (profit )?margin( %)?\z/i then ratio(gross_profit, "Revenue", "Gross margin")
    when /\Agross profit\z/i
      @label = "Gross profit"
      @top = gross_profit
    when /\A(roe|return on equity)\z/i then ratio("PAT", first_known(EQUITY_NAMES), "Return on equity")
    end
  end

  def percent_of
    match = @asked.match(/\A(.+?)\s+(?:as\s+)?(?:a\s+)?(?:%|percent(?:age)?)\s+of\s+(.+)\z/i)
    ratio(match[1], match[2], nil) if match
  end

  def margin
    match = @asked.match(/\A(.+?)\s+margin( %)?\z/i)
    ratio(match[1], "Revenue", "#{proper(match[1])} margin") if match
  end

  def divided
    return unless @asked.include?("/")

    top, bottom = @asked.split("/", 2).map(&:squish)
    ratio(top, bottom, nil)
    @percent = false
    @label = "#{words(@top)} / #{words(@bottom)}"
  end

  def sum_only
    @top = terms(@asked)
    @label = words(@top)
  end

  def ratio(top, bottom, label)
    @top = terms(top)
    @bottom = terms(bottom)
    @percent = true
    @label = label || "#{words(@top)} as % of #{words(@bottom)}"
  end

  # Revenue less its cost when nobody reports the gross profit itself
  def gross_profit
    return [[1, "Gross Profit"]] if @known.call("Gross Profit")

    [[1, proper("Revenue")], [-1, first_known(COST_NAMES)]]
  end

  def first_known(names) = names.find { |name| @known.call(name) } || names.first

  # "Revenue - COGS" → [[1, "Revenue"], [-1, "COGS"]]. A reported name may hold a dash itself ("Revenue - West"), so the whole is tried first
  def terms(text)
    return text if text.is_a?(Array)

    text = text.squish
    return [[1, proper(text)]] if @known.call(text)

    parts = text.split(/\s+([+-])\s+/)
    signs = [1] + parts.each_slice(2).filter_map { |_name, sign| SIGNS[sign] }
    signs.zip(parts.each_slice(2).map(&:first)).map { |sign, name| [sign, proper(name.to_s)] }
  end

  def proper(name)
    known = @known.call(name)
    return known if known

    # Only the plain word: "Net Sales" asked for by name means that one
    (REVENUE_NAMES.filter_map { |other| @known.call(other) }.first if name.to_s.strip.casecmp?("revenue")) || name
  end

  def words(list)
    list.each_with_index.map do |(sign, name), at|
      if at.zero?
        name
      else
        "#{sign.negative? ? '-' : '+'} #{name}"
      end
    end.join(" ")
  end
end
