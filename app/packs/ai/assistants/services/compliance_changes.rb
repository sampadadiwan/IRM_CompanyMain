# frozen_string_literal: true

# What changed in a fund's compliance results between two days, which breaches opened and closed, and which nights did not run?
# (compare_compliance_results). Two stored runs are compared: nothing is tested again.
class ComplianceChanges
  NAMED = 8
  # A result is worse the further down it is; "could not check" is neither better nor worse than a pass
  FAILS = %w[breach warning needs_review].freeze

  # @param days [Range<Date>]
  def initialize(user:, fund_id:, days:)
    @funds = ComplianceFunds.new(user, fund_id)
    @days = days
    @user = user
  end

  def call
    return { error: @funds.error } if @funds.error

    @fund = @funds.list.first
    runs = ComplianceRun.where(entity_id: @fund.entity_id, fund_id: @fund.id)
    done = runs.succeeded.reorder(:run_date, :id).to_a
    return { fund: @fund.name, message: "No run has finished for this fund, so there is nothing to compare.", **failed_runs(runs) } if done.empty?

    # The state on the first day is what the last run before it found; a fund first run later is compared from its first run
    first = done.rfind { |run| run.run_date <= @days.begin } || done.first
    last = done.rfind { |run| run.run_date <= @days.end }
    return { fund: @fund.name, message: "The first run was after these dates.", first_run_ever: done.first.run_date } unless last

    { fund: @fund.name, compared_from: first.run_date, compared_to: last.run_date, note: note(first, done), **checks(first, last), **items, runs: run_facts(done, runs),
      reminder: McpComplianceSupport::REMINDER, view_link: "/funds/#{@fund.id}" }.compact
  end

  private

  def note(first, done)
    return "compared_from is the first run ever: a problem it found may be older." if first == done.first && first.run_date > @days.begin

    "Only one run is in these dates, so nothing can have changed." if done.one? { |run| run.run_date.between?(first.run_date, @days.end) }
  end

  def run_facts(done, runs)
    inside = done.select { |run| @days.cover?(run.run_date) }
    { finished: inside.size, first_run_ever: done.first.run_date, latest: done.last.run_date, days_since_latest: (Time.zone.today - done.last.run_date).to_i,
      days_without_a_run: ([@days.begin, done.first.run_date].max..[@days.end, Time.zone.yesterday].min).count - inside.map(&:run_date).uniq.count { |day| day < Time.zone.today }, **failed_runs(runs) }
  end

  def failed_runs(runs)
    { failed_on: runs.where(status: "failed", run_date: @days).unscope(:order).distinct.pluck(:run_date).sort.presence }.compact
  end

  def checks(first, last)
    before, after = [first, last].map { |run| results(run) }
    same, moved = (after.keys | before.keys).map { |key| row(before[key], after[key]) }.sort_by { |line| line[:check] }.partition { |line| line[:change] == "no change" }
    # What stood still is said once, with where it stands
    { changed: moved, unchanged: same.map { |line| { check: line[:check], **line[:after] } } }
  end

  # A check made once for each new record has a result for the record, not for the night: it is not a state to compare
  def results(run)
    ComplianceResult.where(compliance_run_id: run.id, fund_compliance_pack_id: @funds.packs.map(&:id), subject_id: nil, superseded_reason: nil).includes(:compliance_pack_version).index_by { |result| [result.fund_compliance_pack_id, result.check_key] }
  end

  def row(before, after)
    now = after || before
    names = { newly_failing: names_of(after) - names_of(before), no_longer_failing: names_of(before) - names_of(after) }
    # A list cut short can't say who left it
    names = {} if before.nil? || after.nil? || [before, after].any? { |result| failures(result).cut? }
    { check: now.working_hash["check_name"] || now.check_key.humanize, check_key: now.check_key, change: change(before, after), before: side(before), after: side(after),
      **names.transform_values { |list| named(list) } }.compact
  end

  def named(list)
    [*list.first(NAMED), ("and #{list.size - NAMED} more" if list.size > NAMED)].compact.join(", ").presence
  end

  def side(result)
    return "not checked" unless result

    working = result.working_hash
    { result: result.outcome.humanize(capitalize: false), in_words: working["verdict"].presence || working["message"], limit: result.limit_value&.then { |limit| ComplianceFormat.limit(limit, working["unit"], working["currency"].presence || "INR") } }.compact
  end

  def change(before, after)
    return "new check" unless before
    return "no longer checked" unless after
    return "result was #{before.outcome.humanize(capitalize: false)}, now #{after.outcome.humanize(capitalize: false)}" if before.outcome != after.outcome

    was, now = [before, after].map { |result| measure(result) }
    return "no change" if was == now || was.nil? || now.nil?

    direction = counted?(after) ? "lte" : ComplianceCheckEvaluator.compare_direction(after.compliance_pack_version.check(after.check_key) || {})
    ComplianceCheckEvaluator.worse?(now, was, direction) ? "worse" : "better"
  end

  # For papers, and for a check of every investor, what counts is how many fail
  def counted?(result) = result.working_hash.key?("checked") || result.working_hash.key?("failing_groups")
  # Results stored before failing_count existed are counted from their names (ComplianceFailures#total)
  def measure(result) = counted?(result) ? failures(result).total : result.figure
  def failures(result) = ComplianceFailures.new(result, result.compliance_pack_version.check(result.check_key))
  def names_of(result) = result && FAILS.include?(result.outcome) ? failures(result).rows.map { |row| row.label.to_s }.uniq : []

  def items
    rows = Pundit.policy_scope!(@user, ComplianceRegisterItem).where(fund_id: @fund.id).includes(:first_result, :last_result, fund_compliance_pack: :compliance_pack_version)
    { breaches_opened: rows.where(opened_on: @days).order(:opened_on).map { |item| { check: item.check_name, on: item.opened_on, status: item.status.humanize(capitalize: false), id: item.id } }.presence,
      breaches_closed: rows.where(closed_on: @days).order(:closed_on).map { |item| { check: item.check_name, on: item.closed_on, why: item.closed_label, id: item.id } }.presence }.compact
  end
end
