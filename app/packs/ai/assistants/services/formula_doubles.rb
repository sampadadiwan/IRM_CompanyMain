# frozen_string_literal: true

# The same entry made by two rules. Certain when the last period holds both; likely when two rules read the same and one run would make both.
#
# Firms keep one rule for each quarter, class, tag or set of books under one name (one real fund has 760 rules and many such names), so a name used
# twice is not a fault by itself. A double is the same name AND the same entry type, made by one run (FormulaRuleBook#lanes) on the same footing
# (FormulaRule#footing). A tag keeps two rules apart only when the fund's runs are limited by tag: a run without a limit makes both.
class FormulaDoubles < FormulaFinding::Check
  CHECK = "the same entry made twice"

  private

  def find
    named_alike = by_entry.select { |_, rules| rules.size > 1 }
    stored = stored_doubles(named_alike)
    likely = named_alike.except(*stored.keys).transform_values { |rules| alike(rules) }.compact_blank
    rest = named_alike.except(*stored.keys, *likely.keys)
    found = stored.map { |entry, times| double(entry, named_alike[entry], times) } + likely.map { |entry, rules| likely_double(entry, rules) }
    told_apart(rest)
    clean!("no two rules were seen to make the same entry; running totals beside a figure have its name and are not doubles") if found.empty?
    found + [name_of_two_types].compact
  end

  # { [name, entry type] in small letters => the running rules that make it }; what shares out by type counts by what it wrote
  def by_entry
    @by_entry ||= book.running.reject { |rule| rule.running? || rule.value_only? }.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |rule, found|
      book.names_of(rule).map { |name| [name.downcase, rule.entry_type.to_s.downcase] }.uniq.each { |entry| found[entry] << rule }
    end
  end

  # The first set of rules that nothing seen keeps apart, or nil
  def alike(rules)
    rules.group_by { |rule| [rule.footing, rule.conditions] }.values
         .flat_map { |same| same.select { |rule| same.any? { |other| other != rule && book.together?(rule, other) } } }
         .then { |same| same if same.size > 1 && same.any? { |rule| untried?(rule) } }
  end

  # The last period is the best witness: rules that all wrote for it, and left no double, do not double each other. One that wrote nothing has
  # not been seen beside the others: it may have been switched on since (Enable All leaves no date)
  def untried?(rule) = (@writers ||= data.written.to_set(&:first)).exclude?(rule.id)

  # Which of the names several rules make are known to be no doubles, and which are only not decided
  def told_apart(rest)
    seen, others = rest.partition { |_, rules| rules.none? { |rule| untried?(rule) } }
    apart, unsure = others.partition { |_, rules| rules.combination(2).none? { |one, other| book.together?(one, other) } }
    clean!("#{names_words(seen)} made by several rules in the last period, and left no double") if seen.any?
    clean!("#{names_words(apart)} made by several rules that no recent run worked out together: their tags, or accounting against reporting, keep them apart") if apart.any?
    unsure!("whether #{count(unsure.size, 'entry name')} made by several rules with different conditions, or of different kinds, can come out twice for one investor") if unsure.any?
  end

  def names_words(entries) = "#{count(entries.size, 'entry name')} #{entries.size == 1 ? 'was' : 'were'}"

  # { entry => how many entries two rules made }: one investor, name, type, day and holding, for one set of books
  def stored_doubles(named_alike)
    period = data.last_period
    return {} if period.nil? || named_alike.empty?

    rules = named_alike.values.flatten.uniq
    twice = data.entries(period.dates).not_cumulative.where.not(amount_cents: 0).where(fund_formula_id: rules.map(&:id), name: rules.flat_map { |rule| book.names_of(rule) }.uniq)
                .where.not(capital_commitment_id: nil).group(:name, :entry_type, :rule_for, :capital_commitment_id, :reporting_date, :parent_type, :parent_id)
                .having("COUNT(DISTINCT fund_formula_id) > 1").select(:name, :entry_type)
    AccountEntry.unscoped.from(twice, :twice).group("twice.name", "twice.entry_type").count.transform_keys { |entry| entry.map { |word| word.to_s.downcase } }.slice(*named_alike.keys)
  end

  def double(entry, rules, times)
    finding(CHECK, "problem", "#{spelt(rules, entry)} (#{rules.first.entry_type}) was made by more than one rule in #{data.period_words(data.last_period.dates)}: #{count(times, 'entry')} made twice.",
            rules:, affects: "the figure is counted twice for those investors, and in every total built on it", todo: "Keep one of the rules, then run the period again", names: [entry.first])
  end

  def likely_double(entry, rules)
    # Unchanged since the last run, which left no double: something in them may keep them apart after all
    seen = data.last_period && rules.all? { |rule| rule.updated_at <= data.last_period.touched_at }
    todo = "Switch one off, or have each limited to its own class or period"
    todo = "Tags keep them apart only if each run is limited to a tag, and the recent ones were not. #{todo}" if rules.map(&:tags).uniq.many?
    finding(CHECK, seen ? "check" : "problem", "#{spelt(rules, entry)} is made by #{count(rules.size, 'rule')} that run together, with nothing seen in them to keep them apart.", rules:, sure: :likely,
                                                                                                                                                                                  affects: "every investor gets it twice, or the run stops on the second", todo:, names: [entry.first])
  end

  # A figure repeated under another type for a report is a usual pattern, and not a double
  def name_of_two_types
    two = by_entry.keys.group_by(&:first).select { |_, entries| entries.many? }.keys
    return if two.empty?

    rules = two.flat_map { |name| by_entry.select { |entry, _| entry.first == name }.values.flatten }.uniq
    finding("one name, two types of entry", "note", "#{listed(two.map { |name| spelt(rules, [name]) })} #{two.one? ? 'is' : 'are'} made by different rules as different types of entry, often to repeat a figure for a report.", rules:, sure: :likely,
                                                                                                                                                                                                                                 affects: "not a double: only a total by name alone would count it twice", todo: "Nothing, if totals and reports ask for the type too", names: two)
  end

  def spelt(rules, entry) = rules.flat_map { |rule| book.names_of(rule) }.find { |made| made.casecmp?(entry.first) } || entry.first
end
