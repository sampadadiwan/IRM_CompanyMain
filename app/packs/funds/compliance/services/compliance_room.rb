# ③ How much room is left before a limit, or how far over it is, read from one stored result. Nothing is recalculated
# and nothing is queried: the amounts are the ones the run worked out (ComplianceWorkingSteps' remedy), so this can
# never disagree with the result page, and it works for results of any age.
#
# Nila Foods ₹65.00 cr ÷ ₹270.00 cr = 24.07% of a 25% limit → passes, "₹2.50 cr left", close to the limit (H13)
# Acme Foods ₹72.00 cr → 26.67% → a breach, "₹4.50 cr over" (H14)
#
# Worked examples H13, H14, E28–E36, X11 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceRoom
  # A maximum is close when 90% of it is used. Minimums are normally met exactly, so they are never flagged (E31)
  CLOSE_AT = BigDecimal("0.9")

  def initialize(result, check)
    @result = result
    @check = check || {}
    @working = result&.working_hash || {}
  end

  # "₹2.50 cr left", "₹4.50 cr over", "₹0.00 cr above the minimum" or "₹3.00 cr short"; nil when there is no room to show
  def text
    return @text if defined?(@text)

    @text = measured? ? "#{amount} #{words}" : nil
  end

  # Passes, is a maximum above zero, and 90% of it or more is used (E28, E29, E30, E34)
  def close?
    measured? && maximum? && @result.outcome == "pass" && limit.positive? && @result.figure.to_d >= limit * CLOSE_AT
  end

  # Why there is no room, for the tooltip on the dash (E35, X11)
  def why_none
    return nil if text
    return I18n.t("compliance.room.missing", missing: @working["missing"].presence || I18n.t("compliance.room.something")) if @result&.outcome == "could_not_check"
    return I18n.t("compliance.room.per_name") if @check["each"]

    I18n.t("compliance.room.not_a_limit")
  end

  private

  # One figure against one limit: not a per-investor check, a document check, or one that could not be checked
  def measured?
    @result.present? && @check["kind"] == "limit" && !@check["each"] && @result.figure.present? && @result.limit_value.present? &&
      %w[pass breach warning].include?(@result.outcome)
  end

  def maximum? = %w[lte lt].include?(ComplianceCheckEvaluator.compare_direction(@check))

  def limit = @result.limit_value.to_d

  # Within the limit, including exactly on it
  def within? = maximum? ? @result.figure.to_d <= limit : @result.figure.to_d >= limit

  def words
    return within? ? "left" : "over" if maximum?

    within? ? "above the minimum" : "short"
  end

  # The run's own amount ("₹2.50 cr") when it stored one, else the difference between figure and limit in their unit
  def amount
    remedy = @working["remedy"] || {}
    stored = remedy["kind"] == "breach" ? remedy["reduce_by"] : remedy["amount"]
    return zero_as_crores if (@result.figure.to_d - limit).zero? && @working["unit"] != "count"

    stored.presence || difference
  end

  def difference
    gap = (@result.figure.to_d - limit).abs
    case @working["unit"]
    when "pct" then "#{format('%.2f', gap)}%"
    when "count" then ComplianceFormat.count(gap)
    else ComplianceFormat.amount_cr(gap, @working["currency"].presence || "INR")
    end
  end

  # E30, E31: exactly on the limit reads "₹0.00 cr", not "₹0"
  def zero_as_crores
    currency = @working["currency"].presence || "INR"
    currency == "INR" ? "₹0.00 cr" : "#{currency} 0"
  end
end
