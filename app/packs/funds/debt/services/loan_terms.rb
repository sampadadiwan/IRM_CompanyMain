# ② The shape of a loan's terms: the lists the form offers, and one way to turn form text into stored blocks.
# Stored as JSON with amounts in major units as strings, so a saved version reads the same whatever changes later.
# Worked examples H2–H5, X3 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
module LoanTerms
  # Months between payments; at_maturity has a single period
  FREQUENCIES = { "monthly" => 1, "quarterly" => 3, "half_yearly" => 6, "yearly" => 12, "at_maturity" => nil }.freeze
  FREQUENCY_LABELS = { "monthly" => "Every month", "quarterly" => "Every three months", "half_yearly" => "Every six months",
                       "yearly" => "Every year", "at_maturity" => "At maturity" }.freeze
  METHODS = { "equal" => "Equal instalments", "act365" => "Actual days ÷ 365", "act360" => "Actual days ÷ 360",
              "30_360" => "30-day months ÷ 360" }.freeze
  REPAYMENTS = { "bullet" => "All at maturity", "equal" => "Equal parts, with each interest payment", "custom" => "On dates I choose" }.freeze
  RATE_TYPES = { "fixed" => "Fixed", "floating" => "Floating" }.freeze
  PREMIUM_TYPES = { "amount" => "Amount", "pct" => "% of the loan", "irr" => "To reach a yearly return of" }.freeze
  # Agreed in the document but not calculated: shown on the loan, and marks it "partly modelled"
  RECORDED_ONLY = { "call" => "Borrower can repay early (call)", "put" => "Fund can ask for early repayment (put)",
                    "conversion" => "Converts into shares", "revenue_share" => "Share of revenue",
                    "rate_trigger" => "Rate changes on an event", "cash_sweep" => "Extra cash repays the loan" }.freeze

  # What the form may send. Nothing else is ever stored (security item 4)
  PERMITTED = [
    :issue_on, :maturity_on, :penal_rate_pct, :grace_days, :weekend_rule,
    { principal: %i[face_value issue_price_pct],
      interest: [:type, :rate_pct, :benchmark, :spread_pct, :floor_pct, :cap_pct, :pik_rate_pct, :frequency, :method, :charged_on,
                 { steps: %i[from rate_pct pik_rate_pct] }],
      moratorium: %i[until treatment],
      repayment: [:type, { dates: %i[on amount] }],
      fees: %i[upfront exit],
      redemption_premium: %i[type value],
      recorded_only: [] }
  ].freeze

  module_function

  # Form text → stored blocks: blanks dropped, dates ISO, numbers plain decimals. Text that isn't a number or date is
  # kept as typed, so the validator can name it.
  def normalize(raw)
    t = raw.to_h.deep_stringify_keys.slice("issue_on", "maturity_on", "principal", "interest", "moratorium", "repayment", "fees",
                                           "penal_rate_pct", "redemption_premium", "grace_days", "weekend_rule", "recorded_only")
    clean(t)
  end

  def date(value)
    return value if value.is_a?(Date)

    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  # A decimal, or nil when blank, not a number, or too large to store
  def number(value)
    return if value.blank?

    n = BigDecimal(value.to_s.delete(","))
    n if n.finite? && n.exponent <= 15
  rescue ArgumentError
    nil
  end

  def cents(value) = ((number(value) || 0) * 100).round

  # The PIK rate on a day: the last change that names one, else the rate agreed at the start (H45)
  def pik_rate_on(interest, day)
    step = Array(interest["steps"]).rfind { |s| s["pik_rate_pct"].present? && date(s["from"]) <= day }
    number(step ? step["pik_rate_pct"] : interest["pik_rate_pct"])
  end

  def partly_modelled?(terms) = terms.to_h["recorded_only"].present?

  def clean(value)
    case value
    when Hash
      # Rows from the form arrive as {"0" => {...}, "1" => {...}}
      return clean(value.values) if value.keys.any? && value.keys.all? { |k| k.to_s.match?(/\A\d+\z/) }

      value.transform_values { |v| clean(v) }.compact_blank
    when Array then value.map { |v| clean(v) }.compact_blank
    when String then value.strip.presence
    when Date then value.iso8601
    when Numeric then value.to_s
    else value
    end
  end
end
