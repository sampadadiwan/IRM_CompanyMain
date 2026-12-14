# frozen_string_literal: true

# Finds the allocation run (or fund) a tool was asked about. The same rule as list_allocation_runs: the
# user must be able to run allocations on the fund (McpRecordLookup.allocation_runs_for), so an investor
# never reaches a fund's workings. A run that is missing and one the user may not see read the same.
module AllocationRunLookup
  # @param name [String, nil] an entry name: the fund's latest run that wrote it is preferred. A period is often
  #   built from several runs limited by tag, so the latest one may hold none of the figure asked about.
  # @return [Array(AllocationRun, nil), Array(nil, String)] the run, or why there is none
  def find_run(user, allocation_run_id:, fund_id:, period_end:, name: nil)
    runs = McpRecordLookup.allocation_runs_for(user)
    if allocation_run_id.present?
      run = runs.find_by(id: allocation_run_id.to_i)
      return run ? [run, nil] : [nil, "AllocationRun #{allocation_run_id} #{McpRecordLookup::NOT_FOUND}"]
    end
    return [nil, "Pass allocation_run_id, or fund_id"] if fund_id.blank?

    # The fund's latest run that ran formulas; statement-only runs have no figures
    runs = runs.where(fund_id: fund_id.to_i, run_allocations: true)
    runs = runs.where(end_date: Date.iso8601(period_end.to_s)) if period_end.present?
    # Making the financial statements stores a run too. It is the answer only to a question about a statement
    # figure, or when the fund has no other.
    run = run_that_wrote(runs, name) || AllocationReview::RunFacts.without_statements(runs).order(id: :desc).first || runs.order(id: :desc).first
    run ? [run, nil] : [nil, "No allocation run found for that fund and period, or no access"]
  rescue Date::Error
    [nil, "period_end must be a date as YYYY-MM-DD"]
  end

  # How many of the fund's latest runs are looked at for the name
  RECENT_RUNS = 40

  # Each look-up is one read of the (fund, name, date) index
  def run_that_wrote(runs, name)
    return if name.blank?

    runs.order(id: :desc).limit(RECENT_RUNS).find do |run|
      AccountEntry.exists?(fund_id: run.fund_id, name: name.strip, reporting_date: run.start_date..run.end_date, allocation_run_id: run.id, deleted_at: nil)
    end
  end

  # @return [Fund, nil] a fund whose allocations this user may run
  def find_fund(user, fund_id)
    return if user.curr_role_investor?

    fund = Pundit.policy_scope(user, Fund).find_by(id: fund_id.to_i)
    fund if fund && Pundit.policy(user, fund).update?
  end
end
