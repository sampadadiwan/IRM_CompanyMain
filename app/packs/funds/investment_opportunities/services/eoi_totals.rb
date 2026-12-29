# The figures above and under a list of interests, from one query: how many of each kind, and the totals of its Asked
# and Allocated columns. A withdrawn interest is only counted as withdrawn. Amounts are in cents, so only add them up for the interests of one opportunity.
class EoiTotals
  FIELDS = %i[count waiting approved allocated manual asked_cents approved_cents allocated_cents manual_cents withdrawn].freeze
  Result = Struct.new(*FIELDS)

  def self.for(scope)
    # By id: the access joins of a policy scope can repeat a row, which would be counted twice
    eois = ExpressionOfInterest.where(id: scope.except(:order, :includes, :preload, :select).select(:id))
    approved = "expression_of_interests.approved = #{ExpressionOfInterest.connection.quoted_true}"
    # As the manually_allocated scope: nothing is hand-set until the column's migration has run
    manual = ExpressionOfInterest.column_names.include?("allocation_manual") ? "expression_of_interests.allocation_manual = #{ExpressionOfInterest.connection.quoted_true}" : "1 = 0"
    asked = "expression_of_interests.amount_cents"
    allocated = "expression_of_interests.allocation_amount_cents"

    active = "NOT (#{ExpressionOfInterest::WITHDRAWN_SQL})"
    # Approved, allocated and hand-set ones are never withdrawn (ExpressionOfInterest#withdraw!)
    row = eois.pick(sum_when(active, 1),
                    sum_when("NOT (#{approved}) AND #{active}", 1), sum_when(approved, 1), sum_when("#{allocated} > 0", 1), sum_when(manual, 1),
                    sum_when(active, asked), sum_when(approved, asked), Arel.sql("SUM(#{allocated})"), sum_when(manual, allocated),
                    sum_when(ExpressionOfInterest::WITHDRAWN_SQL, 1))
    # SUM over no rows is NULL
    Result.new(*row.map { |value| value || 0 })
  end

  def self.sum_when(condition, value)
    Arel.sql("SUM(CASE WHEN #{condition} THEN #{value} ELSE 0 END)")
  end
  private_class_method :sum_when
end
