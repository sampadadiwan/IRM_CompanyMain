module AllocationReview
  # Where a figure broke. Looks at its last periods, takes the jump that the figure still stands on, and follows it
  # down: at each rule, to the entry it reads that brought the most of it in, until a rule reads none that did. What
  # that last figure was built from is then shown (MoveSource).
  #
  # The period before is not enough on its own: a mistake made in August is carried into September, and the two look
  # alike. Nothing here knows a fund, a figure or a kind of mistake: the trail is read from the fund's own formulas.
  #
  # Reads only what the runs stored; nothing is worked out again.
  class MoveTrail
    # Three years of quarters, or a year of months
    PERIODS = 12
    MAX_STEPS = 10
    MAX_OTHERS = 3
    # An input that brought in less than this share of the figure's own move does not explain it
    EXPLAINS = BigDecimal("0.25")
    # A jump this many times the figure's usual move is called unusual
    UNUSUAL = 5
    # measure: how the figure was reached (MoveInputs::Input)
    Step = Struct.new(:name, :cents, :measure, :others, keyword_init: true)

    # @param user [User] entries and records are read through their own access
    # @param facts [RunFacts]
    # @param name [String] a figure of the run, as the run spells it
    def initialize(user, facts, name)
      @user = user
      @facts = facts
      @name = name
    end

    # @return [Hash] empty when the figure has fewer than two periods
    def call
      return {} if totals.size < 2

      { recent_periods: totals.map { |period| { period: words(period[:dates]), total: shown(@name, period[:cents]), change: shown(@name, period[:change]) }.compact },
        biggest_move: biggest_move }.compact
    end

    private

    # Newest first: [{ dates:, cents:, change: }], without the periods that have no entry of this name
    def totals
      @totals ||= begin
        shown_periods = periods.first(PERIODS)
        rows = shown_periods.zip(@facts.amounts_in(shown_periods, @name)).filter_map { |dates, cents| { dates:, cents: } if cents }
        rows.each_cons(2) { |now, before| now[:change] = now[:cents] - before[:cents] }
        rows
      end
    end

    # A few more than are shown, for an opening balance that leads to an earlier period
    def periods = @periods ||= @facts.recent_periods(PERIODS + 3)

    def biggest_move
      after, lasting = jump
      return nil if after[:change].abs < @facts.rounding(@name)

      before = totals[totals.index(after) + 1]
      @window = MoveWindow.new(@facts, before: before[:dates], after: after[:dates])
      steps = [Step.new(name: @name, cents: after[:change], measure: :change)]
      shown_steps = [described(steps.first)]
      while steps.size < MAX_STEPS && (following = next_step(steps))
        steps << following
        shown_steps << described(following)
      end
      { between: "#{words(before[:dates])} and #{words(after[:dates])}", change: shown(@name, after[:change]), unusual: unusual?(after),
        came_back: lasting ? nil : "The figure has since gone back, so this jump does not explain where it stands now",
        followed_down: shown_steps, source: MoveSource.new(@user, @facts, steps.last, @window).call }.compact
    end

    # The jump the figure still stands on: the one after which it stayed furthest from where it was. A spike that
    # went away again explains nothing about the figure now, and is taken only when there is no other.
    # @return [Array(Hash, Boolean)] the period of the jump, and whether it lasted
    def jump
      moves = totals.select { |period| period[:change] }
      lasted = moves.index_with do |period|
        at = totals.index(period)
        from = totals[at + 1][:cents]
        totals[0..at].map { |later| (later[:cents] - from) * (period[:change].negative? ? -1 : 1) }.min
      end
      best = lasted.max_by(&:last)
      # The period asked about comes first when its own jump is of the same order
      best = lasted.first if lasted.first.last * 2 >= best.last
      best.last >= @facts.rounding(@name) ? [best.first, true] : [moves.max_by { |period| period[:change].abs }, false]
    end

    # Far larger than this figure usually moves; nil when there are too few periods to say
    def unusual?(after)
      others = totals.filter_map { |period| period[:change]&.abs if period != after }.sort
      return nil if others.size < 2

      after[:change].abs > others[others.size / 2] * UNUSUAL
    end

    # ── Following it down ────────────────────────────────────────────────────

    def next_step(steps)
      last = steps.last
      inputs = reader.call(last.name, measure: last.measure).reject { |input| steps.any? { |step| step.name == input.name } }
      cause = inputs.first
      return Step.new(name: cause.name, cents: cause.cents, measure: cause.measure, others: inputs.drop(1)) if cause && cause.cents.abs >= last.cents.abs * EXPLAINS

      earlier_period(last)
    end

    # An opening balance moved because the closing balance did, one period earlier
    def earlier_period(last)
      closing = reader.carried_from(last.name)
      at = periods.index(@window.before)
      return nil unless closing && at && periods[at + 1]

      @window = MoveWindow.new(@facts, before: periods[at + 1], after: @window.before)
      change = @window.change(closing)
      Step.new(name: closing, cents: change, measure: :change) if change.abs >= @facts.rounding(closing)
    end

    def reader = (@readers ||= {}.compare_by_identity)[@window] ||= MoveInputs.new(@facts, @window)

    def described(step)
      formula = @facts.formula_for(step.name)
      amounts = if step.measure == :added then { added_between_the_periods: shown(step.name, step.cents) }
                else
                  before, after = @window.both(step.name, step.measure)
                  { before: shown(step.name, before) || "no entry", after: shown(step.name, after) || "no entry", change: shown(step.name, step.cents) }
                end
      { figure: step.name, rule_in_words: reader.in_words(step.name), running_total: step.measure == :running || nil, between: "#{@facts.date(@window.before.last)} and #{@facts.date(@window.after.last)}", **amounts,
        view_link: formula && "/fund_formulas/#{formula.id}", formula_changed: formula && @window.rule_change(formula), note: @window.restarted(step.name),
        # The other figures the rule above reads that moved, so that a second cause is not missed
        others_that_moved: step.others&.first(MAX_OTHERS)&.map { |other| { figure: other.name, (other.measure == :added ? :added : :change) => shown(other.name, other.cents) } }.presence }.compact
    end

    def shown(name, cents) = @facts.amount(name, cents)
    def words(dates) = "#{@facts.date(dates.first)} – #{@facts.date(dates.last)}"
  end
end
