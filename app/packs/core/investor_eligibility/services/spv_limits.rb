# How close a US SPV is to its two investor limits (us-spv-investor-onboarding, design card ⑥). Warns only; nothing is
# refused on it.
#   Investor count — 3(c)(1) funds only: each investor once, by the number of people it counts as
#   ERISA share    — retirement-plan money as a part of all money not from the manager's side; 25% is the line
class SpvLimits
  DEFAULT_COUNT_LIMIT = 100

  Result = Struct.new(:investor_count, :count_limit, :count_level, :benefit_cents, :total_cents, :erisa_level,
                      :exemption_missing, keyword_init: true) do
    # Exact to one decimal: 20.0, and 0.0 when there is no money yet (E22)
    def erisa_percent
      total_cents.zero? ? 0.0 : (benefit_cents * 100.0 / total_cents).round(1)
    end

    # { "investor_count" => "near", … } without the ones that are fine
    def warnings
      { "investor_count" => count_level, "erisa" => erisa_level }.reject { |_, level| level == "ok" }
    end
  end

  def self.for(fund)
    new(fund).result
  end

  def initialize(fund)
    @fund = fund
    @commitments = fund.capital_commitments.select(:id, :investor_id, :investor_kyc_id, :committed_amount_cents).to_a
    @declarations = counting_declarations(@commitments.filter_map(&:investor_kyc_id).uniq)
  end

  def result
    exemption = @fund.spv_setting&.ic_exemption
    # No exemption recorded is treated as the stricter one, and the tab says so
    limit = @fund.spv_setting&.max_investors || DEFAULT_COUNT_LIMIT unless exemption == "3c7"
    count = investor_count
    benefit, total = erisa_cents
    Result.new(investor_count: count, count_limit: limit, count_level: count_level(count, limit),
               benefit_cents: benefit, total_cents: total, erisa_level: erisa_level(benefit, total), exemption_missing: exemption.blank?)
  end

  private

  # The answers to count with, per KYC: the newest accepted declaration, else the newest one. Those given on this SPV's
  # own words come first; another SPV's still say better than nothing how many owners to count (E34)
  def counting_declarations(kyc_ids)
    rule = SpvDeclarationRule.new(@fund)
    InvestorEligibilityDeclaration.where(investor_kyc_id: kyc_ids).order(:id).group_by(&:investor_kyc_id).transform_values do |rows|
      rows = rows.select { |row| rule.covers?(row) }.presence || rows
      rows.rfind(&:accepted?) || rows.last
    end
  end

  # E18, E19 — an investor with two commitments counts once, by its newest declaration
  def investor_count
    @commitments.group_by(&:investor_id).sum do |_, rows|
      declaration = rows.filter_map { |row| @declarations[row.investor_kyc_id] }.max_by(&:id)
      next 0 if declaration&.excluded_from_headcount

      declaration&.look_through_count || 1
    end
  end

  # E21 — the manager's own side is left out of both figures
  def erisa_cents
    counted = @commitments.reject { |row| @declarations[row.investor_kyc_id]&.gp_affiliate }
    benefit = counted.select { |row| @declarations[row.investor_kyc_id]&.benefit_plan }
    [benefit.sum { |row| row.committed_amount_cents.to_i }, counted.sum { |row| row.committed_amount_cents.to_i }]
  end

  # H13, E17 — whole numbers, so exactly 90% is near and exactly the limit is not over
  def count_level(count, limit)
    return "ok" if limit.nil?
    return "over" if count > limit

    count * 10 >= limit * 9 ? "near" : "ok"
  end

  # H14, E20 — 20% is near, 25% is over
  def erisa_level(benefit, total)
    return "ok" if total.zero?
    return "over" if benefit * 4 >= total

    benefit * 5 >= total ? "near" : "ok"
  end
end
