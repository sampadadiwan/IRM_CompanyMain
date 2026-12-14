# Compact, storable form of the flows behind a FundScenarioResult (its `flows` JSON column), so the
# Cash flows tab never rebuilds the fund's actuals in a page request.
#
# Actual flows of one type on one date are combined ("Remittance" x 40 -> one row, count 40): XIRR
# depends only on the net amount on each date, so the IRR is unchanged and a fund with thousands of
# remittance payments stores a few hundred rows. Scenario and terminal-value flows are kept one by one.
module FundScenarioFlows
  module_function

  def compact(flows)
    actual, other = flows.partition { |f| f.source.to_sym == :actual }
    combined = actual.group_by { |f| [f.date, kind(f.label)] }.map do |(date, label), group|
      FundScenarioFlow.new(date:, amount: group.sum(&:amount), label:, source: :actual, group_size: group.size)
    end
    (combined + other).sort_by { |f| [f.date, f.source.to_s] }
  end

  # "Remittance 4512" -> "Remittance", "Buy Acme 1200.0" -> "Buy Acme"
  def kind(label)
    label.to_s.sub(/\s+-?[\d.,]+\z/, "")
  end

  def dump(flows)
    compact(flows).map { |f| { "d" => f.date.to_s, "a" => f.amount.to_f.round(2), "l" => f.label, "s" => f.source.to_s, "n" => f.group_size || 1 } }
  end

  def load(rows)
    Array(rows).map { |r| FundScenarioFlow.new(date: Date.parse(r["d"]), amount: r["a"], label: r["l"], source: r["s"].to_sym, group_size: r["n"]) }
  end
end
