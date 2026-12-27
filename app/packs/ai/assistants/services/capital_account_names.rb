# frozen_string_literal: true

# What the name of an account entry says it is (investor_positions, view capital_account; trace_allocation_figure).
#
# Firms name their own entries, so they are known by their words. Three things matter more than the rest:
#   "Quarterly X", "YTD X", "Since Inception X"    one figure over three periods. One is read; they are never added together
#   "X as on date", "Opening X", "Closing X"       a figure on one date. Never added up over quarters
#   everything else of a cost, income or gain      an entry for its period, which may be added up
module CapitalAccountNames
  extend FundFeeNames

  BASES = { "quarterly" => :quarter, "ytd" => :year, "since inception" => :start }.freeze
  PREFIX = /\A(quarterly|ytd|since inception)\s+/i
  OPENING = /\bopening\b.*\bcapital\b|\bcapital\b.*\bopening\b/i
  CLOSING = /\bclosing\b.*\bcapital\b|\bcapital\b.*\bclosing\b/i
  # Read on one date
  ON_A_DATE = /\bas (?:on|at|of)\b|\bto date\b|\b(?:opening|closing|balance|percentage|units|cash in hand|net current assets|nav|fmv|undrawn|unfunded|uncalled)\b|\b(?:company|portfolio|investments?|aggregate)\b.*\bcost\b|\bcost of (?:investments?|remaining)\b|\bcarry\b|%/i
  # The statements' own lines ("FS · Bank") belong to the ledger lookups
  STATEMENT_TYPE = "Financial Statement"
  STATEMENT = /\AFS\s*·/
  # What a kind of entry is by its words, the first that fits. Fees and their tax are FundFeeNames'
  KINDS = {
    unfunded: /\b(?:undrawn|unfunded|uncalled)\b/i,
    called: /\bcapital\b.*\bcalled\b|\bdrawdowns?\b|\bcalled capital\b/i,
    collected: /\bcapital\b.*\b(?:collected|contributed|contributions?|paid in)\b|\bpaid.in capital\b/i,
    distributed: /\bdistributions?\b|\bdistributed\b/i,
    unrealised: /\bunreali[sz]ed\b/i,
    realised: /\breali[sz]ed\b/i,
    carry: /\bcarry\b|\bcarried interest\b/i
  }.freeze
  COST_TYPE = /expense|\bfees?\b|\btax/i
  INCOME_TYPE = /income|dividend|interest/i
  COST = /\bexpenses?\b|\bopex\b|\bcosts?\b|\bcharges\b|\bfees?\b|\b(?:stamp )?dut(?:y|ies)\b|\blev(?:y|ies)\b/i
  INCOME = /\bincome\b|\bdividends?\b|\binterest\b/i
  # Of a balance, but no amount of money: "Closing Capital %", "Closing Capital Units"
  NOT_MONEY = /\bpercent(?:age)?\b|%|\bunits?\b/i
  # A movement of its period, whatever else its name holds
  CHANGE = /\bchange in\b/i

  module_function

  # [the period it covers or nil, the name without it]: "YTD Other Income" => [:year, "Other Income"]
  def split(name)
    prefix = name.to_s[PREFIX, 1]
    prefix ? [BASES[prefix.downcase], name.sub(PREFIX, "").strip] : [nil, name.to_s]
  end

  def statement?(name) = name.to_s.match?(STATEMENT)

  # @param type [String, nil] the entry's own type, which decides when the words do not
  # @return [Symbol, nil] :opening, :closing, a key of KINDS, :fee, :tax, :cost, :income; nil when it is none of them
  def kind(name, type = nil)
    base = split(name).last
    return (base.match?(NOT_MONEY) ? nil : :opening) if base.match?(OPENING)
    return (base.match?(NOT_MONEY) ? nil : :closing) if base.match?(CLOSING)
    return :fee if fee?(base)
    return :tax if tax?(base)

    KINDS.find { |_, words| base.match?(words) }&.first || by_type(base, type)
  end

  def by_type(base, type)
    return :cost if type.to_s.match?(COST_TYPE)
    return :income if type.to_s.match?(INCOME_TYPE)
    return if type.present? && !type.casecmp?("reporting")

    if base.match?(COST) then :cost
    elsif base.match?(INCOME) then :income
    end
  end

  # What a figure stored for the three periods is, by its words and then by its type. A cost of investments on a date is no cost of the period
  def period_kind(base, type)
    found = kind(base) || kind(base, type)
    %i[cost income].include?(found) && (base.match?(NOT_MONEY) || on_a_date?(base)) ? nil : found
  end

  # Read on one date only: adding up its quarters would count the same money again and again
  def on_a_date?(name) = !name.to_s.match?(CHANGE) && name.to_s.match?(ON_A_DATE)

  # An entry that is for its period alone, so its quarters may be added up. Doubtful ones are not: they are given as they stand
  def adds_up?(name, type = nil)
    return false if split(name).first || on_a_date?(name) || statement?(name)
    return true if name.match?(CHANGE)

    %i[fee tax cost income].include?(kind(name, type)) && !name.match?(FundFeeNames::NOT_A_CHARGE)
  end
end
