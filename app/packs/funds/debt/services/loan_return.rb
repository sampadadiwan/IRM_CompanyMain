# ② The yearly return of a loan's dated amounts (XIRR), worked out here so a preview needs no outside service.
module LoanReturn
  module_function

  # [[date, cents], …]: money lent is negative (at the issue price), money due back positive
  def flows(terms, draws, lines)
    price = (LoanTerms.number(terms.dig("principal", "issue_price_pct")) || 100) / 100
    draws.map { |on, amount| [on, -(amount * price)] } + lines.map { |l| [l.due_on, l.total] }
  end

  # @return [Float, nil] percent a year, nil when the amounts have no return (all one sign)
  def pct(flows)
    return if flows.none? { |_, a| a.positive? } || flows.none? { |_, a| a.negative? }

    start = flows.map(&:first).min
    points = flows.map { |on, a| [(on - start).to_i / 365.0, a.to_f] }
    value = ->(r) { points.sum { |years, a| a / ((1 + r)**years) } }
    # Value falls as the rate rises for lend-then-collect amounts, so halving the range finds the one answer
    low = -0.99
    high = 10.0
    return if value.call(low).negative? || value.call(high).positive?

    100.times do
      mid = (low + high) / 2
      value.call(mid).positive? ? low = mid : high = mid
    end
    (low * 100).round(2)
  end
end
