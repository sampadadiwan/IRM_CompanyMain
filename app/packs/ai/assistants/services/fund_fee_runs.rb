# frozen_string_literal: true

# A fund's allocation runs, as fund_fees needs them: which are locked, which cover only a part of a longer one, and which did not finish.
class FundFeeRuns
  # kind: what the run was limited to, [rule_for, tag_list]. Two runs of different kinds make different entries
  Run = Struct.new(:id, :fund_id, :from, :to, :locked, :kind, :status) do
    def finished? = status == "Success"
    def part_of?(other) = finished? && other.finished? && kind == other.kind && other.from <= from && to < other.to
  end

  # @param scope [ActiveRecord::Relation<AllocationRun>] the runs of the funds
  def initialize(scope)
    @scope = scope
  end

  # Runs that make entries. Making the financial statements is a run too, but charges nothing
  def all
    @all ||= @scope.where(run_allocations: true).unscope(:order).order(:id).pluck(:id, :fund_id, :start_date, :end_date, :locked, :rule_for, :tag_list, :status)
                   .reject { |row| row[2].nil? || row[3].nil? || row[6] == ::FundFormula::FINANCIAL_STATEMENTS_TAG }
                   .map { |id, fund, from, to, locked, rule_for, tags, status| Run.new(id, fund, from, to, locked, [rule_for.presence, tags.presence], status) }
  end

  # A period run again keeps its older runs: only the newest says whether it is locked and whether it finished
  def newest = @newest ||= all.group_by { |run| [run.fund_id, run.from, run.to, run.kind] }.values.map(&:last)

  def last_day(fund) = all.select { |run| run.fund_id == fund && run.finished? }.map(&:to).max

  # fund id => runs over a part of a longer one of the same kind: the longer run made their entries again
  def parts
    @parts ||= all.group_by(&:fund_id).transform_values { |own| own.select { |run| own.any? { |other| run.part_of?(other) } } }.compact_blank
  end

  # fund id => days on which nothing but such a part run ended
  def part_days
    @part_days ||= parts.to_h { |fund, runs| [fund, runs.map(&:to).uniq - all.select { |run| run.fund_id == fund && runs.exclude?(run) }.map(&:to)] }
  end

  # The newest runs that ended inside these dates and did not finish: some of the entries may be missing or old
  def unfinished(fund, dates) = newest.select { |run| run.fund_id == fund && !run.finished? && dates.cover?(run.to) }
end
