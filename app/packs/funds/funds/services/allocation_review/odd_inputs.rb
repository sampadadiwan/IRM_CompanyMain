module AllocationReview
  # The figures behind a disputed one that were far from their own usual size in one period. The largest move of the
  # disputed figure may be a genuine one, and hide a smaller mistake made in the same period: a call that brings in
  # 21 million covers an expense that is 10 million too high. Each figure is therefore held against itself.
  class OddInputs
    # Fewer periods do not show what is usual
    MIN_PERIODS = 4
    MAX_FOUND = 4
    # Out of line: this many times the usual spread, and more than half the usual amount
    SPREADS = 5
    SHARE_OF_USUAL = BigDecimal("0.5")
    # Too small to matter to the disputed figure
    MATTERS = BigDecimal("0.05")

    # @param name [String] the disputed figure
    # @param upstream [Hash{String => Array<String>}] each figure behind it => the figures its rule reads
    def initialize(facts, name, upstream:)
      @facts = facts
      @name = name
      @upstream = upstream.except(name)
    end

    # @return [Array<Hash>, nil] the largest first
    def call
      return nil if @upstream.empty? || periods.size < MIN_PERIODS

      odd = @upstream.keys.flat_map { |name| spikes(name) }
      # Where it starts: a total is out of line only because the figure it reads is
      odd = odd.reject { |spike| odd.any? { |other| other[:dates] == spike[:dates] && @upstream[spike[:name]].include?(other[:name]) } }
      odd.sort_by { |spike| -spike[:by].abs }.first(MAX_FOUND).map { |spike| described(spike) }.presence
    end

    private

    # Periods of about this run's length, newest first: a run of one week is no measure for a quarter
    def periods
      @periods ||= begin
        length = days(@facts.run.start_date..@facts.run.end_date)
        @facts.recent_periods(MoveTrail::PERIODS).select { |dates| days(dates).between?(length / 2.0, length * 2.0) }
      end
    end

    # The periods in which a figure stood alone, away from its usual size. A balance that steps up and stays there has
    # neighbours like it, and the first period of a fund is never like the rest.
    def spikes(name)
      return [] if name.match?(MoveInputs::RUNNING_PREFIX) || @facts.percentage?(name)

      series = periods.filter_map { |dates| (cents = @facts.totals_between(dates)[name]) && [dates, cents.to_d] }
      return [] if series.size < MIN_PERIODS

      usual = middle(series.map(&:last))
      return [] if usual.zero?

      limit = [middle(series.map { |_, cents| (cents - usual).abs }) * SPREADS, usual.abs * SHARE_OF_USUAL, matters].max
      out = series.map { |_, cents| (cents - usual).abs > limit }
      series[0..-2].each_with_index.filter_map do |(dates, cents), at|
        { name:, dates:, cents:, usual:, by: cents - usual } if out[at] && !out[at + 1] && (at.zero? || !out[at - 1])
      end
    end

    def described(spike)
      formula = @facts.formula_for(spike[:name])
      { figure: spike[:name], period: "#{@facts.date(spike[:dates].first)} – #{@facts.date(spike[:dates].last)}", period_end: spike[:dates].last.iso8601,
        amount: shown(spike, :cents), usual_amount: shown(spike, :usual), out_by: shown(spike, :by), view_link: formula && "/fund_formulas/#{formula.id}" }.compact
    end

    def matters = @matters ||= [@facts.total(@name).to_d.abs * MATTERS, @facts.rounding(@name)].max
    def middle(numbers) = numbers.sort[numbers.size / 2]
    def days(dates) = (dates.last - dates.first).to_i + 1
    def shown(spike, part) = @facts.amount(spike[:name], spike[part])
  end
end
