# ⑤ The limit a covenant had on one date, and how a figure compares with it. The only place that decides pass, early
# warning or breach, and how a figure is written ("4.3x", "42%").
# Worked examples H47, H48, H50, E43, E46 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCovenantLimit
  COMPARES = { "at_most" => "At most", "at_least" => "At least" }.freeze
  UNITS = { "x" => "Times (x)", "%" => "Percent (%)", "amount" => "Amount of money", "number" => "Number" }.freeze
  # What the columns keep. More decimals would be rounded, and rounding could turn a breach into a pass
  DECIMALS = 4

  # room: how far inside the limit; below zero is how far outside
  Verdict = Struct.new(:result, :limit, :warning, :room, keyword_init: true)

  attr_reader :limit, :warning

  def self.on(covenant, date) = new(covenant, date)

  # "4.3x", "4.0x", "42%", "₹5,00,00,000.00"
  def self.text(value, unit, currency)
    return "–" if value.nil?

    plain = value.to_d.to_s("F")
    case unit
    when "x" then "#{plain}x"
    when "%" then "#{plain.delete_suffix('.0')}%"
    when "amount" then FundLedgerFormat.money(value.to_d * 100, currency)
    else ActiveSupport::NumberHelper.number_to_delimited(plain.delete_suffix(".0"))
    end
  end

  def initialize(covenant, date)
    @covenant = covenant
    # E43: the last change that had started by that date, or else the first limit. A change brings its own warning level:
    # the old one could lie outside the new limit
    step = self.class.steps(covenant).rfind { |s| s[:from] <= date }
    @limit = step ? step[:limit] : covenant.limit_value
    @warning = step ? step[:warning] : covenant.warning_value
  end

  # Dated changes of the limit as [{ from:, limit:, warning: }], earliest first
  def self.steps(covenant)
    Array(covenant.limit_steps).map { |s| { from: LoanTerms.date(s["from"]), limit: LoanTerms.number(s["limit"]), warning: LoanTerms.number(s["warning"]) } }
                               .select { |s| s[:from] && s[:limit] }.sort_by { |s| s[:from] }
  end

  def judge(value)
    room = most? ? limit - value : value - limit
    # E46: exactly at the limit is inside it
    result = if room.negative? then "breach"
             elsif near?(value) then "warning"
             else "pass"
             end
    Verdict.new(result:, limit:, warning:, room:)
  end

  private

  def most? = @covenant.compare == "at_most"

  # "Warn from 3.6x" counts 3.6x itself; "Warn below 1.40x" doesn't count 1.40x
  def near?(value)
    return false if warning.nil?

    most? ? value >= warning : value < warning
  end
end
