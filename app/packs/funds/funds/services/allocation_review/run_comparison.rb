module AllocationReview
  # What moved between this run's period and the one before. Names are ordered by how much they moved, and a name
  # that only moved because one it reads moved is marked as following it.
  class RunComparison
    MAX_NAMES = 25
    MAX_FOLIOS = 5

    def initialize(run, name: nil)
      @run = run
      @facts = RunFacts.new(run)
      @name = name.presence
    end

    def call
      previous = @facts.previous_run
      return unavailable("This fund has no earlier finished run to compare with") unless previous

      dates = previous.start_date..previous.end_date
      # Whole period against whole period, whichever runs built them
      now = @run.start_date..@run.end_date
      result(@facts.totals_between(dates), @facts.totals_between(now), compared_with: { period: period(previous), run_id: previous.id }) do |name|
        [@facts.folio_amounts_between(dates, name), @facts.folio_amounts_between(now, name)]
      end
        .merge(days: { this_period: days(@run), prior_period: days(previous) })
    end

    private

    def unavailable(reason) = { available: false, reason: }

    # @yield [name] the folio amounts of a name, before and now
    def result(before, after, compared_with:)
      moved = (before.keys | after.keys).filter_map do |name|
        change = after[name].to_d - before[name].to_d
        [name, change] if change.abs >= @facts.rounding(name) && (@name.nil? || name.casecmp?(@name))
      end
      moved = moved.sort_by { |_, change| -change.abs }
      { available: true, period: period(@run), compared_with:, figures_compared: (before.keys | after.keys).size, figures_moved: moved.size,
        moved: moved.first(MAX_NAMES).map { |name, change| row(name, change, before, after, moved) },
        # Folio detail only when one figure was asked for: it is one read per name
        folios: (@name && moved.any? ? folios(moved.first.first, *yield(moved.first.first)) : nil) }.compact
    end

    def row(name, change, before, after, moved)
      { name:, before: before.key?(name) ? @facts.amount(name, before[name]) : "no entry", now: after.key?(name) ? @facts.amount(name, after[name]) : "no entry",
        change: @facts.amount(name, change), follows: follows(name, moved.map(&:first)).presence }.compact
    end

    # The figures this one reads that moved too
    def follows(name, moved)
      @producers ||= RootCauses.producers(@facts)
      formula = @facts.formula_for(name)
      return [] unless formula

      @name_by_id ||= @facts.formulas.to_h { |candidate| [candidate.id, candidate.name] }
      (@producers[formula.id].filter_map { |id| @name_by_id[id] } & moved).first(5)
    end

    def folios(name, before, after)
      changes = (before.keys | after.keys).index_with { |id| after[id].to_d - before[id].to_d }.reject { |_, change| change.abs < @facts.rounding(name) }
      { changed: changes.size, new: (after.keys - before.keys).size, gone: (before.keys - after.keys).size,
        largest: changes.sort_by { |_, change| -change.abs }.first(MAX_FOLIOS).map do |id, change|
          @facts.folio_ref(id).merge(before: @facts.amount(name, before[id]) || "no entry", now: @facts.amount(name, after[id]) || "no entry", change: @facts.amount(name, change))
        end }
    end

    def period(run) = "#{@facts.date(run.start_date)} – #{@facts.date(run.end_date)}"
    def days(run) = (run.end_date - run.start_date).to_i + 1
  end
end
