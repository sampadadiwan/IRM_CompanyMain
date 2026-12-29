# frozen_string_literal: true

# A fund's rules together: which rule makes the figure another one reads, and what is wrong when none does at that point of the run.
#
# Rules are looked at in the sets that run together ("lanes"). A run limited to a tag, or to accounting, picks some of the rules only: another
# rule's place in the order says nothing about it.
#
# Why it does not use FundFormulaDependencyGraph: that reads "@name" references only. A rule that reads by name (`on_date('Management Fee', …)`)
# has no link there: for Demo Capital 1's Fund I it draws none, although seven of its rules read others (Dec 27, 2026).
class FormulaRuleBook
  # A fund with more rules than this is read up to here, and that is said
  MAX_RULES = 1_000
  # A rule that leaves investors out by raising SkipRule
  SKIPS = /\bSkipRule\b/

  # fault: :later, :same_number, :off, :value_only, :other_type, :other_run, :skips, :gone or :never. makers: the rules that make it, if any.
  # lane: the limits of the runs it is about, nil when runs are not limited
  Fault = Struct.new(:reader, :read, :fault, :makers, :lane)
  Lane = Struct.new(:words, :rules)

  attr_reader :rules

  # @param records [Array<FundFormula>] in run order, switched-off ones too
  # @param written [Hash{Integer => Array<String>}] rule id => names it wrote in the last period: a rule that shares out by type does not say them
  # @param limits [Array<Array(String, String)>] how the recent runs were limited: [accounting or reporting, tags]
  def initialize(records, written: {}, limits: [])
    @rules = records.map { |record| FormulaRule.new(record) }
    @written = written
    @limits = limits.presence || [[nil, nil]]
  end

  # What ordinary runs work out, in order
  def running = @running ||= rules.select(&:in_ordinary_runs?)
  def checks = rules.select { |rule| rule.on? && rule.check? }
  def off = rules.reject(&:on?)
  def by_id = @by_id ||= rules.index_by(&:id)

  # The sets of rules that recent runs worked out together, one for each way they were limited
  def lanes
    @lanes ||= @limits.map { |run_for, run_tags| Lane.new([run_for, run_tags].compact.join(", ").presence, picked(run_for, run_tags)) }.reject { |lane| lane.rules.empty? }.uniq { |lane| lane.rules.map(&:id) }
  end

  def picked(run_for, run_tags) = running.select { |rule| rule.picked_by?(run_for, run_tags) }

  # Switched on, and in none of the recent runs
  def in_no_run = running - lanes.flat_map(&:rules)

  # Is there a run that works out both?
  def together?(one, other) = lanes.any? { |lane| ids_in(lane).include?(one.id) && ids_in(lane).include?(other.id) }

  def names_of(rule) = (rule.makes + @written.fetch(rule.id, [])).uniq

  # { small letters => [rules] }: MySQL and the run's own copy both take "Cash flow" for "Cash Flow"
  def makers = @makers ||= index(makers_at_all) { |rule| names_of(rule).map(&:downcase) }
  def makers_by_field = @makers_by_field ||= index(makers_at_all) { |rule| names_of(rule).map { |name| FundFormula.to_varable_name(name) } }
  def makers_by_type = @makers_by_type ||= index(makers_at_all.reject { |rule| rule.value_only? || rule.running? }) { |rule| [rule.entry_type.to_s.downcase] }

  # Rule id => ids of the running rules whose figures of the same period it reads
  def links
    @links ||= running.to_h { |rule| [rule.id, rule.reads.select(&:now?).flat_map { |read| makers_of(read) }.select(&:in_ordinary_runs?).map(&:id).uniq - [rule.id]] }
  end

  def readers_of(rule) = running.select { |other| links[other.id].include?(rule.id) }
  def reading_others = running.select { |rule| links[rule.id].any? }

  # Every read that finds nothing at its point of the run
  # @param stored [#call] which of these names and types the ledger holds at all: { [kind, small letters] => FormulaCheckData::Known }
  def faults(stored)
    open = lanes.flat_map { |lane| lane.rules.flat_map { |rule| rule.reads.filter_map { |read| fault(rule, read, lane) } } }
    # An entry can be there without a rule: typed, uploaded, or left by one that is gone. A value (@…) is only ever set by a rule of the same run
    asked = open.select { |fault| %i[never off].include?(fault.fault) && fault.read.kind != :field }
    known = asked.any? ? stored.call(asked.map(&:read)) : {}
    open.reject { |fault| asked.include?(fault) && there?(fault, known) }
  end

  # [rule id, figure] read by name in a run that leaves out every rule that makes it. Filled in by `faults`
  def made_in_other_runs = @made_in_other_runs ||= Set.new

  private

  def makers_at_all = rules.reject { |rule| rule.check? || rule.statements? }
  def ids_in(lane) = (@ids_in ||= {})[lane.words] ||= lane.rules.to_set(&:id)

  def index(list)
    list.each_with_object(Hash.new { |hash, key| hash[key] = [] }) { |rule, found| yield(rule).uniq.each { |key| found[key] << rule } }.tap { |found| found.default_proc = nil }
  end

  def makers_of(read)
    case read.kind
    when :field then makers_by_field.fetch(read.name, [])
    when :type then makers_by_type.fetch(read.name.to_s.downcase, [])
    else makers.fetch(read.name.to_s.downcase, [])
    end
  end

  def fault(rule, read, lane)
    all = makers_of(read)
    # Its own running total adds the period's figure to the ones before it
    others = all - [rule]
    return if others.empty? && all.any?
    # A figure of an earlier day is there or not whatever the order: only that nothing makes it matters
    return absent(rule, read, others, lane) unless read.now?

    usable = others.reject { |maker| read.kind == :name && (maker.value_only? || (maker.running? && !read.newest?)) }
    return Fault.new(rule, read, :value_only, others, lane.words) if usable.empty? && others.any?(&:value_only?)

    state = state_of(rule, read, usable, lane)
    state && Fault.new(rule, read, *state, lane.words)
  end

  def absent(rule, read, makers, lane)
    return if makers.any?(&:in_ordinary_runs?)

    Fault.new(rule, read, makers.any? ? :off : :never, makers, lane.words)
  end

  def state_of(rule, read, makers, lane)
    on = makers.select(&:in_ordinary_runs?)
    return (makers.any? ? [:off, makers] : [:never, []]) if on.empty?

    here = on.select { |maker| ids_in(lane).include?(maker.id) }
    # An entry another run made stays in the ledger; a value (@…) does not outlive its run
    return elsewhere(rule, read, on) if here.empty?

    fitting = read.type ? here.select { |maker| maker.entry_type.to_s.casecmp?(read.type) || maker.rule_type == "Percentage" } : here
    return (on == here ? [:other_type, on] : nil) if fitting.empty?

    order_of(rule, read, fitting)
  end

  def elsewhere(rule, read, makers)
    return [:other_run, makers] if read.kind == :field

    made_in_other_runs << [rule.id, read.name.to_s.downcase]
    nil
  end

  def order_of(rule, read, makers)
    late = makers.reject { |maker| rule.after?(maker) }
    # By type, every maker counts: the ones after it are left out. By name, one before it is enough
    return skipping(rule, read, makers) if read.kind == :type ? late.empty? : late.size < makers.size

    late.all? { |maker| rule.beside?(maker) } ? [:same_number, late] : [:later, late]
  end

  # A value is set for an investor only when the rule made something for them. A reader with the same conditions leaves the same ones out
  def skipping(rule, read, makers)
    return if read.kind != :field || read.guarded || !makers.all? { |maker| maker.text.mentions?(SKIPS) }

    [:skips, makers] if makers.none? { |maker| (maker.conditions - rule.conditions).empty? }
  end

  # Typed or uploaded figures are there without a rule; one that a rule made once and none makes now is gone
  def there?(fault, known)
    entry = known[[fault.read.kind, fault.read.name.to_s.downcase]]
    return false unless entry
    return true if entry.typed

    fault.fault = :gone if fault.fault == :never
    false
  end
end
