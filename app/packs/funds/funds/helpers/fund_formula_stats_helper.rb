# The fund formulas list's stat cards (fund_formulas/_stats): all five counts in one query instead of one per card.
module FundFormulaStatsHelper
  # { all:, accounting:, reporting:, enabled:, disabled: } for the formulas in records (the list's relation,
  # filters included). Each test is the column test of the FundFormula scope of that name (accounting /
  # reporting: rule_for, enabled / disabled: enabled), in Arel so each database quotes its own values.
  # Keep these in step with the scopes in fund_formula.rb.
  def fund_formula_stat_counts(records)
    table = FundFormula.arel_table
    conditions = {
      accounting: table[:rule_for].eq("Accounting"),
      reporting: table[:rule_for].eq("Reporting"),
      enabled: table[:enabled].eq(true),
      disabled: table[:enabled].eq(false)
    }
    # COUNT(*) for All, then one SUM(CASE WHEN test THEN 1 ELSE 0 END) per card (a NULL fails its test, as in the scopes)
    sums = conditions.values.map { |condition| Arel::Nodes::Case.new.when(condition).then(1).else(0).sum }
    # Each formula once: the list's joins can repeat a row, which the per-card COUNT(DISTINCT id) skipped.
    # Ordering has no meaning inside the id subquery.
    ids = records.unscope(:order).select(table[:id])
    values = FundFormula.where(id: ids).pick(Arel.sql("COUNT(*)"), *sums) || []
    # No formulas at all: the SUMs give NULL, shown as 0 like the old counts (nil.to_i)
    %i[all accounting reporting enabled disabled].zip(values).to_h.transform_values(&:to_i)
  end
end
