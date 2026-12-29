# ② The payments of one terms version, whether built from the terms or uploaded as a list, with what they need from
# the database (benchmark rates). The one place that knows which of the two a version is.
module LoanSchedule
  module_function

  # @return [Array<LoanScheduleBuilder::Line>]
  def lines(version, draws: [], repayments: [], history: [], effective: nil, kept: [], from: nil)
    return uploaded_lines(version.terms["lines"], from) if version.uploaded?

    LoanScheduleBuilder.call(terms: version.terms, draws:, repayments:, history:, effective:, kept:, from:, rates: rates_for(version, history))
  end

  # Earlier terms may follow another benchmark, and their unpaid payments still need its rates
  def rates_for(version, history = [])
    interests = [version.terms, *history.map(&:last)].map { |terms| terms["interest"].to_h }
    interests.select { |i| i["type"] == "floating" }.pluck("benchmark").uniq.index_with { |benchmark| BenchmarkRate.series(version.entity_id, benchmark) }
  end

  # H10, H13: the list as uploaded. A new list replaces payments due on or after the date it applies from
  def uploaded_lines(rows, from = nil)
    lines = Array(rows).map do |r|
      due = LoanTerms.date(r["due_on"])
      LoanScheduleBuilder::Line.new(period_from: LoanTerms.date(r["period_from"]), period_to: due, due_on: due, interest: LoanTerms.cents(r["interest"]).to_d,
                                    principal: LoanTerms.cents(r["principal"]).to_d, fee: LoanTerms.cents(r["fees"]).to_d, pik: 0.to_d,
                                    estimated: false, waiting: false)
    end
    from ? lines.select { |l| l.due_on >= from } : lines
  end

  # Kept on the first approved version and never changed (H11)
  def snapshot(lines)
    lines.map { |l| { "due_on" => l.due_on.iso8601, "period_to" => l.period_to.iso8601, "total_cents" => l.total.to_i } }
  end
end
