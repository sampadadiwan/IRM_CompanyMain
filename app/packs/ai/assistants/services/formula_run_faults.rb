# frozen_string_literal: true

# What the fund's runs themselves say about its rules: the last one stopped and why, entries left by a rule that is off or gone, no checks around
# a run, and rules that take long.
class FormulaRunFaults < FormulaFinding::Check
  # The engine's own messages, and what each means. The message itself is not passed on: it quotes the rule's text
  CAUSES = [
    [/divided by 0|divide-by-zero|ZeroDivision|\bNaN\b|Infinity/i, "it divided by zero", "Find the figure that was zero for that investor, and ask CapHive support to make the rule handle zero"],
    [/No Account Entry found/i, "an entry it reads was not there, often an opening figure missing for an investor who joined later", "Run or type the missing entry first"],
    [/No exchange rate|exchange rate.*(?:not found|missing)|nil\.rate/i, "there was no exchange rate", "Add the exchange rate, then run again"],
    [/Duplicate Account Entry|Duplicate entry|RecordNotUnique|already been taken/i, "two rules, or one rule twice, made the same entry", "Keep one of the two rules"],
    [/valuation/i, "a valuation was missing", "Add the valuation, then run again"],
    [/Refusing to evaluate|unsafe/i, "the rule uses something rules may not use", "Ask CapHive support to rewrite the rule"],
    [/for nil|nil can't be coerced|NilClass/i, "a figure or setting it reads was empty: the rule that makes it runs later, is off, or it was never typed", "See the findings on empty figures below"],
    [/undefined local variable|undefined method|uninitialized/i, "it names something that does not exist, usually a misspelt name", "Ask CapHive support to correct the rule"]
  ].freeze
  # What the engine writes when a run never began, or when the fund's own checks refused it. Neither is a rule that stopped
  NOT_STARTED = /\ANot started/i
  CHECKS_FAILED = /\A(Pre|Post)\S* ?run checks? failed/i
  STOPPED_AT = /\AError in Formula (\d+): (.*?) : /m
  SLOW_MS = 60_000
  MAX_SLOW = 5

  private

  def find = [stopped, left_behind, run_checks, slow]

  # The last run that ended. An unfinished one is not a fault yet
  def stopped
    last = data.runs.find { |run| AllocationRun::UNFINISHED_STATUSES.exclude?(run.status) }
    return clean!("no run has been made yet") unless last
    return clean!("the last run finished (#{data.period_words(last.from..last.to)})") if last.status == "Success"

    return not_started(last) if last.status.match?(NOT_STARTED) || last.status.start_with?(AllocationRun::CRASHED_PREFIX)
    return checks_failed(last) if last.status.match?(CHECKS_FAILED)

    number, name = last.status.match(STOPPED_AT)&.captures
    rule = book.rules.find { |one| one.sequence == number.to_i && one.name == name } || book.rules.find { |one| one.name == name } if number
    _, why, todo = CAUSES.find { |pattern, *| last.status.match?(pattern) }
    finding("a run that stopped", "problem", "The last run, #{data.period_words(last.from..last.to)}, stopped#{" at #{name}" if name}: #{why || 'the reason is not one of the usual ones'}.",
            rules: [rule].compact, affects: "every rule after it: the period's figures are not complete",
            todo: todo || "Open the run, or ask diagnose_allocation_run about it", sure: why ? :likely : :certain, names: [name].compact)
  end

  def not_started(run)
    crashed = run.status.start_with?(AllocationRun::CRASHED_PREFIX)
    finding("a run that did not finish", "check", "The last run, #{data.period_words(run.from..run.to)}, #{crashed ? 'was marked as crashed by a person' : 'did not start: another run was under way on the fund'}.",
            affects: crashed ? "the period's figures may not be complete" : "nothing was changed", todo: "Run the period again")
  end

  # The names of the checks are said, their findings are for the run's own page
  def checks_failed(run)
    before = run.status.match(CHECKS_FAILED)[1].casecmp?("pre")
    named = book.checks.select { |rule| run.status.include?(rule.name.to_s) }
    finding("a run its own checks refused", "problem", "The fund's own checks #{before ? 'before' : 'after'} the last run, #{data.period_words(run.from..run.to)}, failed#{": #{listed(named.map(&:name))}" if named.any?}.", rules: named,
                                                                                                                                                                                                                              affects: before ? "no rule was run: the period has no new figures" : "the figures were made, and the check says something is wrong with them", todo: "Open the run, or ask diagnose_allocation_run what the check found")
  end

  # Entries of the last period made by a rule that is now off or deleted. A locked period keeps them on purpose
  def left_behind
    period = data.last_period
    return [] if period.nil? || period.locked

    rows = data.written.reject { |id, *| book.by_id[id]&.on? }
    return clean!("no entry of the last period is from a rule that is now off or deleted") if rows.empty?

    names = rows.filter_map(&:second)
    finding("entries left behind", "check", "#{count(rows.sum(&:third), 'entry')} of #{data.period_words(period.dates)} came from #{count(rows.map(&:first).uniq.size, 'rule')} now off or deleted: #{listed(names)}.",
            rules: rows.filter_map { |id, *| book.by_id[id] }, affects: "a new run does not remove them, so other rules still count them", names:,
            todo: "If the rule was replaced, ask for its old entries to be deleted; if not, switch it on")
  end

  def run_checks
    before, after = book.checks.partition { |rule| rule.record.pre_run_check? }
    only_warn = book.checks.select { |rule| rule.formula.to_s.match?(/severity:\s*:warning/) }
    said = []
    said << "no check runs before a run" if before.empty?
    said << "no check runs after a run, so a cost nobody was charged is not noticed" if after.empty?
    said << "#{listed(only_warn.map(&:name))} only #{only_warn.one? ? 'warns' : 'warn'}: the run goes on" if only_warn.any?
    return clean!("checks run before and after each run") if said.empty?

    finding("checks around a run", "note", "#{said.join('; ').upcase_first}.", rules: only_warn, affects: "every run",
                                                                               todo: "Ask CapHive support to add them from Suggest run checks")
  end

  def slow
    timed = book.running.select { |rule| rule.execution_time.to_i >= SLOW_MS }.sort_by { |rule| -rule.execution_time }
    return clean!("no rule took more than a minute in its last run") if timed.empty?

    finding("slow rules", "note", "#{count(timed.size, 'rule')} took more than a minute in the last run: #{timed.first(MAX_SLOW).map { |rule| "#{rule.name}, #{(rule.execution_time / 60_000.0).round(1)} minutes" }.join('; ')}.",
            rules: timed, affects: "how long a run takes, not its figures", todo: "Ask CapHive support to look at the slowest first")
  end
end
