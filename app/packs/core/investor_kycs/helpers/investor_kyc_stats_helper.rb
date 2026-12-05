# The KYC list's stat cards (investor_kycs/_stats): all six counts in one query instead of one per card.
module InvestorKycStatsHelper
  # Each card's test, the same column test as the InvestorKyc scope of that name (verified, unverified,
  # completed, expired, and the kyc_type enum's individual / non_individual). Built in Arel so each
  # database quotes the values its own way (MySQL in production, SQLite in tests).
  # Keep these in step with the scopes in investor_kyc.rb.
  def kyc_stat_conditions
    table = InvestorKyc.arel_table
    {
      verified: table[:verified].eq(true),
      unverified: table[:verified].eq(false),
      completed: table[:completed_by_investor].eq(true),
      # :expired is expiry_date < today (exclusive: a KYC is valid through its expiry date)
      expired: table[:expiry_date].lt(Time.zone.today),
      individual: table[:kyc_type].eq(InvestorKyc.kyc_types[:individual]),
      non_individual: table[:kyc_type].eq(InvestorKyc.kyc_types[:non_individual])
    }
  end

  # { verified: n, unverified: n, ... } for the KYCs in records (the list's relation, filters included).
  def kyc_stat_counts(records)
    conditions = kyc_stat_conditions
    # One SUM(CASE WHEN test THEN 1 ELSE 0 END) per card. A NULL column fails its test, as in the scopes.
    sums = conditions.values.map { |condition| Arel::Nodes::Case.new.when(condition).then(1).else(0).sum }
    # Each KYC counted once: the list's joins (entity, access rights) can repeat a row, which the
    # per-card COUNT(DISTINCT id) used to skip. Ordering has no meaning inside the id subquery.
    ids = records.unscope(:order).select(InvestorKyc.arel_table[:id])
    values = InvestorKyc.where(id: ids).pick(*sums) || []
    # No KYCs at all: SUM gives NULL, shown as 0 like the old count (nil.to_i)
    conditions.keys.zip(values).to_h.transform_values(&:to_i)
  end
end
