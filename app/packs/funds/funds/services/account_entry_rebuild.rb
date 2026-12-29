# frozen_string_literal: true

# Works one account entry's amount out again from the values its allocation run recorded for it (add-jarvis-slow-brain D40).
#
# Pure arithmetic on STORED values, never the formula run again: allocation formulas can have effects and are heavy, and "what did
# it do then" is exactly what the stored breakdown answers. The formula is read through AccountEntryExplanation (the entry page's own
# reading, so this and the screen never disagree on what a term is), and two shapes are recognised:
#
#   sum      a ± b ± c ...      each term is its recorded value; a term that is itself a product (rate × base × days ÷ 365) is
#                               multiplied out from its recorded factors, so a wrong stored result shows up as a difference
#   product  a × b ÷ c ...      the factors are multiplied out
#
# Anything else (a condition, a lookup of other entries, a factor with no recorded number) is "can't rebuild this entry": the
# breakdown is returned and no recomputed amount is claimed. Amounts are in the entry's own currency.
class AccountEntryRebuild
  CANNOT = "can't rebuild this entry"
  MAX_BREAKDOWN = 40

  # @param entry [AccountEntry] loaded with the columns AccountEntryExplanation reads (RecomputeAccountEntryTool::COLUMNS)
  # @param explanation [AccountEntryExplanation]
  def initialize(entry, explanation: AccountEntryExplanation.new(entry))
    @entry = entry
    @explanation = explanation
    @currency = entry.amount.currency
  end

  # @return [Hash] the lookup's answer (symbol keys)
  def call
    return cannot("the run recorded no values for this entry (Explain Formulas was off)") unless @explanation.formula && @explanation.breakdown_recorded?

    terms = @explanation.root.children
    return cannot("the formula has no terms that could be read") if terms.empty?

    if @explanation.additive?
      rebuild_sum(terms)
    elsif terms.size > 1 && terms.drop(1).all?(&:op)
      rebuild_product(terms)
    else
      cannot("the formula is not a plain sum or product of recorded values")
    end
  end

  private

  # a ± b: every term must have a recorded number (whether the explanation calls a named local money is not the test: the whole is a sum)
  def rebuild_sum(terms)
    return cannot("a term has no recorded amount") unless terms.all?(&:numeric_value)

    lines = terms.map { |term| sum_line(term) }
    answer(lines, lines.sum { |line| line[:value] })
  end

  def sum_line(term)
    recorded = term.sign * term.numeric_value
    factors = factors_of(term)
    worked = factors && product_value(factors)
    value = worked ? (term.sign * worked.round(0, half: :up)) : recorded
    line = { label: term.label, amount: money(value), value: value }
    if worked
      line[:working] = "#{working_text(factors)} = #{money(term.sign * worked.round(0, half: :up))}"
      # The stored result of the term itself, when the run's own figure is not what its factors give
      line[:recorded_amount] = money(recorded) unless recorded == value
    end
    line
  end

  # The factors of a term that is a product, or a named local whose value is one (fee = rate * base * days / 365)
  def factors_of(term)
    return term.children if term.kind == :product

    kids = term.children
    kids if term.kind == :local && kids.size > 1 && kids.first.op.nil? && kids.drop(1).all?(&:op)
  end

  def rebuild_product(factors)
    worked = product_value(factors)
    return cannot("a factor has no recorded number") unless worked

    value = worked.round(0, half: :up)
    line = { label: @entry.name, working: "#{working_text(factors)} = #{money(value)}", amount: money(value), value: value }
    answer([line], value)
  end

  # @return [BigDecimal, nil] the factors multiplied (and divided) in order; nil when one has no number or a divisor is zero
  def product_value(factors)
    return nil unless factors.all?(&:numeric_value)

    factors.each_with_index.reduce(nil) do |total, (factor, index)|
      number = factor.numeric_value
      next number if index.zero?
      return nil if factor.divisor? && number.zero?

      factor.divisor? ? total / number : total * number
    end
  end

  # "0.0225 × ₹56,00,00,000.00 × 92 ÷ 365": money factors as money, the rest as plain numbers
  def working_text(factors)
    factors.each_with_index.map do |factor, index|
      # A rate is flagged money by the explanation but is a fraction: only a figure of one or more is shown as an amount
      shown = factor.money? && factor.numeric_value.abs >= 1 ? money(factor.numeric_value) : plain(factor.numeric_value)
      next shown if index.zero?

      operator = factor.divisor? ? "÷" : "×"
      "#{operator} #{shown}"
    end.join(" ")
  end

  def answer(lines, recomputed)
    recorded = @entry.amount_cents.to_d
    {
      name: @entry.name, reporting_date: @entry.reporting_date, rebuilt: true,
      lines: lines.map { |line| line.except(:value) },
      recomputed: money(recomputed), recorded: money(recorded), difference: money(recomputed - recorded)
    }
  end

  def cannot(reason)
    {
      name: @entry.name, reporting_date: @entry.reporting_date, rebuilt: false, message: CANNOT, cannot_rebuild_because: reason,
      recorded: money(@entry.amount_cents.to_d),
      breakdown: ExplainAccountEntryTool.explanation_parts(@entry)[:breakdown].first(MAX_BREAKDOWN).to_h
    }
  end

  def money(cents) = Money.new(cents, @currency).format
  def plain(number) = number.to_d.to_s("F").delete_suffix(".0")
end
