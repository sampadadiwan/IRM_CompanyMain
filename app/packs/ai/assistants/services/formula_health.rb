# frozen_string_literal: true

# View health: what is wrong or worth a look in a fund's rules, worst first, and what was checked and found clean. Each check gives findings
# (FormulaFinding); the same fault in many rules is one finding.
class FormulaHealth
  # Checks in the order their findings are told when equally bad. What a run counts that nobody agreed to comes before how a rule is written
  CHECKS = [FormulaRunFaults, FormulaOrderFaults, FormulaDoubles, FormulaMoneyChecks, FormulaPeopleChecks, FormulaTextFaults, FormulaPastPeriods].freeze
  MAX_FINDINGS = 20
  # One fault in dozens of rules must not hide the others
  MAX_OF_ONE_KIND = 4
  MAX_LISTED = 40

  NOT_COVERED = [
    "whether a rule matches the fund's agreement, or a typed amount or rate is right",
    "whether a plus or minus sign is right"
  ].freeze

  # @param name [String, nil] one rule, or one entry's name
  def initialize(data, name: nil)
    @data = data
    @name = name
  end

  def call
    about = @name && FormulaAbout.new(@data, @name).call
    return about if about && about[:which_rule]

    checks = CHECKS.map { |check| check.new(@data) }
    findings = checks.flat_map(&:findings)
    findings = findings.select { |finding| finding.about?(about[:names]) } if about
    findings = findings.sort_by.with_index { |finding, index| [finding.rank, index] }
    shown = trimmed(findings)
    { overall: overall(findings, about), rules: about ? rule_counts.except(:read_others) : rule_counts, **(about ? { about: about.except(:names) } : { order: order }),
      rows: shown.map(&:row), findings_total: findings.size, limited: (true if shown.size < findings.size), left_out: left_out(findings - shown),
      checked: checks.flat_map(&:clean), not_checked: checks.flat_map(&:unsure) + not_checked, remember: FundFormulaChecks::REMEMBER }.compact
  end

  private

  attr_reader :data

  def book = data.book

  def trimmed(findings)
    findings.group_by(&:check).values.flat_map { |same| same.first(MAX_OF_ONE_KIND) }.sort_by { |finding| findings.index(finding) }.first(MAX_FINDINGS)
  end

  def left_out(rest) = rest.map(&:check).tally.map { |check, count| "#{count} more: #{check}" }.presence

  def overall(findings, about)
    subject = about ? "this rule" : "the rules"
    counts = findings.map(&:severity).tally
    said = { "problem" => %w[problem problems], "check" => ["thing to check", "things to check"], "note" => %w[note notes] }
           .filter_map { |key, (one, many)| "#{counts[key]} #{counts[key] == 1 ? one : many}" if counts[key] }.to_sentence
    return "problems found in #{subject}: #{said}" if counts["problem"]
    return "mostly sound: nothing broken was seen in #{subject}; #{said}" if findings.any?

    "nothing wrong was found in #{subject}; see checked for what was looked at, and not_checked for what was not"
  end

  def rule_counts
    { in_all: data.rules_in_all, **data.rules_by_kind, read: (book.rules.size if data.rules_in_all > book.rules.size), switched_on: book.rules.count(&:on?), switched_off: book.off.size,
      in_an_ordinary_run: book.running.size, checks_before_or_after_a_run: book.checks.size,
      run_only_with_the_statements: book.rules.count { |rule| rule.on? && rule.statements? }, read_others: book.reading_others.map(&:name).uniq.first(MAX_LISTED) }.compact
  end

  # Their names in run order, for a book a person can read; a long one is for the screen
  def order
    listed = book.rules.select(&:on?)
    return "#{listed.size} rules are on: open Fund Formulas for their order" if listed.size > MAX_LISTED

    listed.map { |rule| "#{rule.sequence}. #{rule.name}#{' (runs only when the financial statements are made)' if rule.statements?}#{' (a check, makes no entry)' if rule.check?}" }
  end

  def not_checked
    unread = book.running.sum { |rule| rule.text.not_followed }
    days = book.running.sum { |rule| rule.reads.count { |read| read.day == :unknown } }
    unmade = book.in_no_run.size
    [("#{unread} reads whose entry name or type could not be read from the rule's text" if unread.positive?),
     ("whether #{days} figures read for a day worked out in the rule are there by then" if days.positive?),
     ("the order of #{unmade} rules that none of the recent runs worked out: their tags were not run" if unmade.positive?),
     data.typed_before_words,
     ("#{book.off.size} switched-off rules, except where another rule needs one" if book.off.any?), *NOT_COVERED].compact
  end
end
