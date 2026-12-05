class Audit < Audited::Audit
  # Rows of models since removed from the code (on production: Holding, FundingRound, OptionPool,
  # AggregateInvestment) name a class that no longer exists, and their records are long gone. Reading the
  # record gives nil, as for a deleted record, instead of raising NameError, so the Audit Trail list and its
  # Excel download still render once those rows have an owner (openspec/changes/fix-audit-trail-client-scope, E7).
  def auditable
    auditable_type.to_s.safe_constantize ? super : nil
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[action associated_id associated_type auditable_id auditable_type audited_changes comment created_at user_id username]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end
end
