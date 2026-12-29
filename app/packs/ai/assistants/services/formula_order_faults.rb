# frozen_string_literal: true

# A figure that is empty when a rule reads it: the rule that makes it runs later, is switched off, is gone or never was, or makes it as another
# type; and opening figures that are not there. The commonest cause of a stopped run, or of a figure that is quietly too low.
class FormulaOrderFaults < FormulaFinding::Check
  CHECK = "a figure read before it is there"
  # What is wrong with one figure, with several, how bad it is, and what to do about it
  FAULTS = {
    later: ["is worked out later in the run", "are worked out later in the run", "problem", "Move the rule that makes it before the rules that read it"],
    off: ["is made only by a rule that is switched off", "are made only by rules that are switched off", "problem", "Switch that rule on, or take the figure out of the rules that read it"],
    gone: ["was made by a rule that no longer exists", "were made by rules that no longer exist", "problem", "Add the rule again, or take the figure out of the rules that read it"],
    never: ["is made by no rule and is not in the fund's ledger", "are made by no rule and are not in the fund's ledger", "check", "Look for a misspelt name, or type the figure"],
    value_only: ["is a value other rules use, and is never written as an entry", "are values other rules use, and are never written as entries", "problem", "Read it as a value (with @), not as an entry"],
    other_type: ["is made as another type of entry than the one asked for", "are made as another type of entry than the one asked for", "check", "Use the type the maker gives it"],
    other_run: ["is set by a rule that this run leaves out", "are set by rules that this run leaves out", "check", "Give both rules the same tag, or read the figure as an entry"],
    skips: ["is set only for the investors its rule works out, and that rule leaves some out", "are set only for the investors their rules work out, and those rules leave some out", "note", "Check that this rule leaves out the same investors, or says what an empty figure counts as"],
    same_number: ["is made by a rule with the same number, so which one runs first is not certain", "are made by rules with the same number, so which one runs first is not certain", "check", "Give the rule that makes it a lower number"]
  }.freeze
  OPENING = "opening figures"

  private

  def find = [empty_figures, opening_figures]

  # One finding for each set of rules that read the same missing figures: a rule that adds up thirty names is one thing to look at
  def empty_figures
    faults = book.faults(data.method(:known))
    unsure!("whether #{count(data.unlooked, 'more figure')} no rule makes were typed, or left by a rule that is gone") if data.unlooked.positive?
    outside = book.made_in_other_runs.size
    unsure!("whether #{count(outside, 'figure')} made only by rules of other runs (their tags) #{outside == 1 ? 'is' : 'are'} there when read") if outside.positive?
    return clean!(clean_words) if faults.empty?

    faults.group_by { |fault| [fault.fault, fault.read.kind, fault.read.name.to_s.downcase] }.values
          .group_by { |same| [same.first.fault, same.first.read.kind, same.map { |fault| fault.reader.id }.uniq.sort, same.any? { |fault| stops?(fault) }] }.values
          .map { |alike| empty_figure(alike.map(&:first), alike.flatten) }.sort_by { |found| [found.rank, -found.rules.size] }
  end

  # What could not be followed is told beside it (FormulaHealth#not_checked)
  def clean_words
    readers = book.reading_others.size
    return "no rule was seen to read another rule's figure" if readers.zero?

    "of the figures whose name and day could be read from the text, each is there before it is read: #{readers} of #{count(book.running.size, 'rule')} read others"
  end

  # @param figures [Array<FormulaRuleBook::Fault>] one for each figure; all: every fault they stand for
  def empty_figure(figures, all)
    fault = figures.first
    one, many, severity, todo = FAULTS.fetch(fault.fault)
    makers = all.flat_map(&:makers).uniq
    finding(CHECK, severity_of(all, severity), "#{subject(figures)} #{figures.one? && fault.read.kind != :type ? one : many}#{" (#{listed(makers.map(&:label), 3)})" if makers.any?}#{lane_words(all)}.", rules: all.map(&:reader).uniq, sure: :likely,
                                                                                                                                                                                                          affects: effect(fault, all), todo:, names: [*figures.map { |item| item.read.name }, *makers.map(&:name)])
  end

  def lane_words(all)
    lanes = all.map(&:lane).uniq
    # True of every kind of run the fund makes: nothing to say
    ", in runs #{listed(lanes.map { |lane| lane ? "limited to #{lane}" : 'without a limit' }, 3)}" if lanes.size < book.lanes.size
  end

  def severity_of(all, severity)
    return "problem" if all.any? { |fault| stops?(fault) } && %w[problem check].include?(severity) && all.none? { |fault| %i[same_number other_run].include?(fault.fault) }

    # A read of the newest entry may take the last period's on purpose, and entries of a type may be left out on purpose
    severity == "problem" && all.any? { |fault| fault.read.kind == :type || fault.read.newest? || !fault.read.now? } ? "check" : severity
  end

  def subject(figures)
    names = figures.map { |fault| fault.read.kind == :field ? fault.read.name.tr("_", " ") : fault.read.name }
    kind = figures.first.read.kind
    return "#{kind == :type ? 'Entries of the types' : (kind == :field ? 'The values' : 'The figures')} #{listed(names)}" if names.many? # rubocop:disable Style/NestedTernaryOperator
    return "#{'Some ' unless figures.first.fault == :never}entries of type #{names.first}".upcase_first if kind == :type

    "The #{kind == :field ? 'value' : 'figure'} #{names.first}"
  end

  # A value that is empty stops the sum it is in. A read that insists on an entry stops only when there is none up to that day at all
  def stops?(fault) = fault.fault != :skips && (fault.read.kind == :field ? !fault.read.guarded : fault.read.stops && fault.fault == :never)

  def effect(fault, all)
    return "a value set earlier in the same run is needed: for an investor without it the rule stops, or counts nil" if fault.fault == :skips
    return "the run is likely to stop there" if all.any? { |item| stops?(item) }
    return "those entries are left out of the total, with no warning" if fault.read.kind == :type
    return "the newest older entry is used if there is one, with no warning; #{fault.read.stops ? 'for an investor with none, as in a first period, the run stops' : 'otherwise nil'}" if all.all? { |item| item.read.newest? }

    insists = "; a rule that insists on the entry uses the newest older one, and stops for an investor with none" if all.any? { |item| item.read.stops }
    "it counts as nil, with no warning, and so do the figures built on it#{insists}"
  end

  # ---- Opening figures ---------------------------------------------------------------------------------------------------------------------

  # Figures read for the day before a period, or its first day. A rule that makes them later in the run is in its right place: it makes the next
  # period's. What matters is that last period's are there
  def opening_figures
    readers = book.running.flat_map { |rule| rule.reads.select { |read| read.kind == :name && opening?(read) }.map { |read| [rule, read] } }
    # One that nothing makes and the ledger does not hold is told among the empty figures
    readers = readers.select { |_, read| book.makers.key?(read.name.downcase) || data.ledger(:name).key?(read.name.downcase) }
    return [] if readers.empty?
    return first_period(readers) unless data.last_period

    period = data.next_period
    return [] unless period.from == data.last_period.to + 1

    short = readers.group_by { |_, read| [read.name.downcase, read.newest?, read.day] }.filter_map { |_, reading| opening_figure(reading, period) }
    short.any? ? short : clean!("the opening figures the rules read are there (#{count(readers.map { |_, read| read.name.downcase }.uniq.size, 'figure')})")
  end

  def opening?(read) = %i[eve first].include?(read.day) && (read.newest? || read.helper.to_s.end_with?("on_date"))

  def first_period(readers)
    strict = readers.select { |_, read| read.stops }
    finding(OPENING, strict.any? ? "check" : "note", "No run has finished yet, and #{count(readers.map(&:first).uniq.size, 'rule')} #{readers.map(&:first).uniq.one? ? 'reads' : 'read'} opening figures: #{listed(readers.map { |_, read| read.name })}.",
            rules: (strict.presence || readers).map(&:first), sure: :likely, affects: strict.any? ? "a first run stops where a rule insists on one" : "they count as nil in a first run, which is right for a new fund",
            todo: "For a fund that moved to CapHive with a history, type or upload its opening figures first", names: readers.map { |_, read| read.name })
  end

  def opening_figure(reading, period)
    _, read = reading.first
    have = holders.fetch([read.newest? ? :up_to : read.day, read.name.downcase], 0)
    due = data.folios_in(period).size
    strict = reading.any? { |_, one| one.stops }
    # Nil is right for an investor who has just joined, unless the rule insists on an entry
    return if have >= due || (have.positive? && !strict)

    finding(OPENING, "check", "#{have.zero? ? 'No investor has' : "#{have} of #{due} investors have"} the figure #{read.name} #{read.newest? ? "in the periods up to #{data.date(data.last_period.to)}" : "on #{data.date(day_for(read))}"}, which #{reading.map(&:first).uniq.one? ? 'a rule reads' : 'rules read'} as its opening figure.",
            rules: reading.map(&:first), affects: strict ? "the next run is likely to stop at the first investor without it" : "it counts as nil, with no warning",
            todo: strict ? "Usually investors who joined since: type an opening entry of nil for them, or ask for the rule to allow it" : "Check the day the rule reads: closing figures are dated the last day of a period", names: [read.name])
  end

  # A total for one day reads that very day. The first day of the next period is still to come: the last one's shows whether anything is dated so
  def day_for(read) = read.day == :first ? data.last_period.from : data.last_period.to

  # { [:up_to, :eve or :first, small letters] => investors with an entry }. The newest-entry reads look back as far as "typed" does
  def holders
    @holders ||= begin
      reads = book.running.flat_map(&:reads).select { |read| read.kind == :name && opening?(read) }
      { up_to: data.typed_from..data.last_period.to, eve: data.last_period.to, first: data.last_period.from }.each_with_object({}) do |(day, dates), found|
        names = reads.select { |read| day == :up_to ? read.newest? : (!read.newest? && read.day == day) }.map(&:name).uniq
        next if names.empty?

        data.entries(dates).where(name: names).where.not(capital_commitment_id: nil).group(:name).distinct.count(:capital_commitment_id).each { |name, number| found[[day, name.downcase]] = number }
      end
    end
  end
end
