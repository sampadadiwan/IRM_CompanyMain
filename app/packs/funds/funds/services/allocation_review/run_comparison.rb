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
      before = @facts.totals_between(dates)
      after = @facts.totals_between(now)
      if @name
        known = resolve_name(before, after)
        # Never "nothing moved" for a name that matched nothing
        return unavailable("No figure of this run has exactly that name").merge(which_figure: @facts.similar_names(@name)) unless known

        @name = known
        before, after = fund_level(dates, now) unless before.key?(known) || after.key?(known)
        return unavailable("Neither period has an entry named #{known}") if before.empty? && after.empty?
      end
      result(before, after, compared_with: { period: period(previous), run_id: previous.id }) do |name|
        [@facts.folio_amounts_between(dates, name), @facts.folio_amounts_between(now, name)]
      end
        .merge(days: { this_period: days(@run), prior_period: days(previous) })
    end

    private

    def unavailable(reason) = { available: false, reason: }

    # The name as it is written, whatever case it was asked in. One that only the period before had counts too.
    def resolve_name(before, after)
      asked = @name.strip
      (before.keys | after.keys).find { |name| name == asked } || (before.keys | after.keys).find { |name| name.casecmp?(asked) } || @facts.resolve(asked)
    end

    # A figure kept only for the fund, or only as a running total, has no folio totals to compare
    def fund_level(dates, now)
      [dates, now].map { |period| { @name => @facts.total_between(period, @name) }.compact }
    end

    # @yield [name] the folio amounts of a name, before and now
    def result(before, after, compared_with:)
      moved = (before.keys | after.keys).filter_map do |name|
        change = after[name].to_d - before[name].to_d
        [name, change] if change.abs >= @facts.rounding(name) && (@name.nil? || name == @name)
      end
      moved = moved.sort_by { |_, change| -change.abs }
      { available: true, period: period(@run), compared_with:, figures_compared: @name ? 1 : (before.keys | after.keys).size, figures_moved: moved.size,
        moved: moved.first(MAX_NAMES).map { |name, change| row(name, change, before, after, moved) },
        # Folio detail only when one figure was asked for: it is one read per name
        folios: (@name && moved.any? ? folios(moved.first.first, *yield(moved.first.first)) : nil),
        # One figure asked for that did not move: its amount, so that "no change" can be said with it
        unchanged: (@name && moved.empty? ? { name: @name, amount: @facts.amount(@name, after[@name] || before[@name]) } : nil) }.compact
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
