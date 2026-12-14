# What starting an allocation run would delete: the account entries already generated for the period by the
# formulas the run picks. The engine deletes exactly these before it creates new ones
# (AccountEntryAllocation::RunFormulas#delete_existing_primary_entries: fund + reporting_date in the period +
# fund_formula_id among the run's formulas, run checks excluded). The Allocate screen asks the user to confirm
# this before the run starts (FundsController#allocate, funds/_allocation_replace_modal).
#
#   replacement = AllocationRunReplacement.new(fund:, start_date: Date.new(2026, 1, 1), end_date: Date.new(2026, 3, 31),
#                                              rule_for: "Accounting", tag_list: nil)
#   replacement.entry_count   # => 12480
#   replacement.last_run      # => the latest successful run over these dates, or nil
class AllocationRunReplacement
  attr_reader :fund, :start_date, :end_date, :rule_for, :tag_list

  def initialize(fund:, start_date:, end_date:, rule_for:, tag_list:)
    @fund = fund
    @start_date = start_date
    @end_date = end_date
    @rule_for = rule_for
    @tag_list = tag_list
  end

  # Ids of the formulas whose entries the run deletes: the same list the engine uses (RunFormulas#get_formulas)
  def formula_ids
    @formula_ids ||= AllocationFormulaScope.call(fund, rule_for:, tag_list:).without_run_checks.pluck(:id)
  end

  # How many generated entries the run would delete. A COUNT on the idx_ae_fund_date_formula_deleted index
  # (fund_id, reporting_date, fund_formula_id, deleted_at), so no account_entries row is read
  def entry_count
    @entry_count ||= if formula_ids.empty?
                       0
                     else
                       AccountEntry.where(fund_id: fund.id, reporting_date: start_date..end_date,
                                          fund_formula_id: formula_ids, deleted_at: nil).count
                     end
  end

  # True when the run would delete entries, so the user must confirm first
  def replaces?
    entry_count.positive?
  end

  # The latest successful run whose dates overlap the period: who last produced these figures, and when
  def last_run
    return @last_run if defined?(@last_run)

    @last_run = AllocationRun.where(fund_id: fund.id).overlapping(start_date, end_date).successful
                             .includes(:user).order(created_at: :desc).first
  end
end
