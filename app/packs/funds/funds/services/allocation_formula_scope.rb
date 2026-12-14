# The fund formulas an allocation run picks by its "For" (rule_for) and tags — the formulas it evaluates,
# and whose generated account entries for the period it deletes first.
#
# One definition, used by both:
#   - the engine (AccountEntryAllocation::RunFormulas#formulas_in_scope), and
#   - the Allocate screen's "replace the existing entries?" popup (AllocationRunReplacement),
# so the number of entries the user confirms is exactly what the engine deletes.
#
#   AllocationFormulaScope.call(fund, rule_for: "Accounting", tag_list: "Quarterly,Fees")
class AllocationFormulaScope
  # @param fund [Fund]
  # @param rule_for [String, nil] "Accounting" / "Reporting"; blank means both
  # @param tag_list [String, nil] comma-separated formula tags; blank means every tag
  # @return [ActiveRecord::Relation<FundFormula>] in sequence order (run checks included; callers narrow it)
  def self.call(fund, rule_for:, tag_list:)
    # The fund's enabled formulas, in the order the engine runs them
    formulas = FundFormula.enabled.where(fund_id: fund.id).order(sequence: :asc).includes(:fund, :entity)
    # "For": only the chosen kind of formula
    formulas = formulas.where(rule_for: rule_for) if rule_for.present?
    # Tags: only formulas carrying one of them
    formulas = formulas.with_tags(tag_list.split(",")) if tag_list.present?
    # Statement formulas only run when the run asks for them by tag: an untagged accounting run must
    # neither regenerate nor delete statement lines (worked example E12 —
    # openspec/changes/fund-financial-statements/design.md#worked-examples)
    unless tag_list.to_s.split(",").map(&:strip).include?(FundFormula::FINANCIAL_STATEMENTS_TAG)
      # Explicit NULL branch: NOT IN / <> is never true for a legacy formula with no rule_type
      formulas = formulas.where("fund_formulas.rule_type IS NULL OR fund_formulas.rule_type <> ?", "GenerateFinancialStatementLines")
    end
    formulas
  end
end
