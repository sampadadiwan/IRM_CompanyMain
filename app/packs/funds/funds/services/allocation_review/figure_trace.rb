module AllocationReview
  # Follows one disputed figure of a run: the total, the folios behind it, one folio's working, the period
  # before, and the user's own figure when they gave one. Says what explains the difference, what is still
  # unexplained, and which conclusion the evidence supports. All arithmetic is done here.
  class FigureTrace
    # A fund of this many folios or fewer is listed whole: "who paid what" left out two of twelve investors at ten
    MAX_FOLIOS = 25
    NOTHING_DUE = "Every folio's amount is zero in this run, so no folio shows the rule at work. Read the formula".freeze
    MAX_ENTRIES = 5
    MAX_FEEDS = 12
    MAX_LATER = 3
    EVERY_COMPANY = "Kept for each company. For every one of them at cost and at value use investor_positions, view capital_account, split_by company".freeze

    # @param user [User] entries are read through their own access
    def initialize(user, run, name:, folio_id: nil, compare_folio_id: nil, user_figure: nil)
      @user = user
      @run = run
      @facts = RunFacts.new(run)
      @asked_name = name.to_s.strip
      @folio_id = folio_id.presence
      @compare_folio_id = compare_folio_id.presence
      @user_figure = user_figure.presence
    end

    # @return [Hash] the trace, or { error: } / { which_figure: [...] } when the question is not clear yet
    def call
      @name = resolve_name
      return no_such_figure unless @name

      @typed = @user_figure && TypedAmount.parse(@user_figure, subunit: @facts.percentage?(@name) ? 1 : @facts.subunit, percentage: @facts.percentage?(@name))
      return { error: "user_figure is not one clear amount" } if @user_figure && !@typed
      return { error: "No folio #{@folio_id} in this run" } if @folio_id && !commitment_id(@folio_id)
      return { error: "No folio #{@compare_folio_id} in this run" } if @compare_folio_id && !commitment_id(@compare_folio_id)

      { run: run_read, later_periods: }.merge(@folio_id ? folio_trace : total_trace).compact
    end

    private

    # ── The name ─────────────────────────────────────────────────────────────

    def resolve_name = @facts.resolve(@asked_name)

    # Said in full, or a name the fund never had is answered with the nearest one's figure
    def no_such_figure
      near = @facts.similar_names(@asked_name)
      { which_figure: near, message: "This run has no figure of that name. #{near.any? ? 'If none in which_figure is what the user means, say' : 'Nothing is near it either: say'} that the fund records no such figure" }
    end

    # ── The run ──────────────────────────────────────────────────────────────

    def run_read = { period: spell_period(@run.start_date..@run.end_date), view_link: "/allocation_runs/#{@run.id}" }

    # An older period run again is the fund's latest run, though the user may mean a later period
    def later_periods
      periods = @facts.later_periods(MAX_LATER)
      periods.zip(@facts.amounts_in(periods, @name)).map { |dates, cents| { period: spell_period(dates), total: shown(cents) || "no entry" } }.presence
    end

    def spell_period(dates) = "#{@facts.date(dates.first)} – #{@facts.date(dates.last)}"

    # ── The fund's total ─────────────────────────────────────────────────────

    def total_trace
      amounts = @facts.folio_amounts(@name)
      total = amounts.any? ? amounts.values.sum : @facts.total(@name)
      return { name: @name, message: "This run wrote no entry with this name. Use why_no_allocation_entry.", formula: formula_ref }.compact unless total

      gap = compare_with_typed(total, amounts)
      { name: @name, run_total: shown(total), folios_count: amounts.size, rule: rule_example(amounts), formula: formula_ref,
        prior_period: prior_total(total), total_since_start: basis.total_since_start, dated_on_other_days: dated_on_other_days, **MoveTrail.new(@user, @facts, @name).call, odd_inputs:, largest_folios: largest(amounts), folios_not_listed: not_listed(amounts), reads: reads, also_moves: downstream }.merge(gap).compact
    end

    def largest(amounts)
      amounts.sort_by { |_, cents| -cents.to_d.abs }.first(MAX_FOLIOS).map { |id, cents| folio_ref(id).merge(amount: shown(cents)) }
    end

    # Said, or the folios listed would be read as all of them
    def not_listed(amounts) = [amounts.size - MAX_FOLIOS, 0].max.nonzero?

    # The folio with its investor's name: nobody asks for "BR1-010"
    def folio_ref(id)
      @investors ||= CapitalCommitment.where(fund_id: @run.fund_id).unscope(:order).pluck(:id, :investor_name).to_h
      { investor: @investors[id], **@facts.folio_ref(id) }.compact
    end

    # The rule in words, read off one folio's working
    def rule_example(amounts)
      id, cents = amounts.max_by { |_, amount| amount.to_d.abs }
      # The working of a folio with nothing due is "0", which reads as if the rule were zero
      return NOTHING_DUE if id && cents.to_d.zero?

      tree = id && tree_for(id)
      tree&.rule_in_words
    end

    def prior_total(total)
      previous = @facts.previous_run
      return nil unless previous

      before = @facts.total_between(previous.start_date..previous.end_date, @name)
      { period: spell_period(previous.start_date..previous.end_date), total: shown(before) || "no entry",
        change: before && shown(total.to_d - before.to_d) }.compact
    end

    # Part of a figure may carry an earlier day than the period's end: what a feeder fund copies keeps the master
    # fund's date. Someone who looks at the last day only then sees a fraction of it, and thinks the rest is gone.
    def dated_on_other_days
      by_date = @facts.folio_amounts_by_date(@name)
      elsewhere = by_date.except(@run.end_date)
      # A figure that is wholly on another day is dated like the entry it was shared out from, as it should be
      return nil if elsewhere.empty? || !by_date.key?(@run.end_date)

      { on_the_last_day: shown(by_date[@run.end_date]),
        on_other_days: elsewhere.sort.last(MAX_ENTRIES).map { |day, cents| { date: @facts.date(day), amount: shown(cents) } },
        note: "run_total counts every day of the period. A list or report of the last day only shows on_the_last_day" }
    end

    # ── One folio ────────────────────────────────────────────────────────────

    def folio_trace
      id = commitment_id(@folio_id)
      amounts = @facts.folio_amounts(@name)
      return { name: @name, message: "This folio has no entry with this name. Use why_no_allocation_entry.", folio: folio_ref(id), formula: formula_ref } unless amounts.key?(id)

      { name: @name, folio: folio_ref(id), amount: shown(amounts[id]), share_of_commitment: rate(id, amounts), usual_share_of_commitment: usual_rate(amounts),
        working: tree_for(id)&.call, hurdle: basis(id).hurdle, total_since_start: basis(id).total_since_start, **entries_behind(id), **FolioHistory.new(@facts, id, @name).call, formula: formula_ref, compared_with: comparison(id, amounts), also_moves: downstream }
        .merge(compare_with_typed(amounts[id], { id => amounts[id] })).compact
    end

    # One folio may have several entries of a name, one for each investment or company. The amount is all of them
    # and a working is one entry's, so the reader is told which it is.
    def entries_behind(id)
      return {} if entries_count(id) < 2

      rows = entries_of(id).reorder(Arel.sql("ABS(amount_cents) DESC")).limit(MAX_ENTRIES).pluck(:id, :parent_name, :amount_cents, :parent_type)
      { every_company: (EVERY_COMPANY if rows.any? { |row| RunFacts::INVESTMENT_PARENTS.include?(row.last) }), working_covers: "only the largest of the #{entries_count(id)} entries that make up this amount", entries_count: entries_count(id),
        largest_entries: rows.map { |entry_id, parent, cents, _| { for: parent.presence, amount: shown(cents), view_link: "/account_entries/#{entry_id}" }.compact } }.compact
    end

    def entries_count(id) = (@entries_count ||= {})[id] ||= entries_of(id).count

    # The folio's entries of this name, through the user's own access
    def entries_of(commitment_id)
      Pundit.policy_scope(@user, AccountEntry)
            .where(fund_id: @run.fund_id, capital_commitment_id: commitment_id, name: @name, allocation_run_id: @run.id,
                   reporting_date: @run.start_date..@run.end_date, cumulative: false)
    end

    # The second folio beside the first: the terms whose values differ
    def comparison(id, amounts)
      return nil unless @compare_folio_id

      other = commitment_id(@compare_folio_id)
      # With several entries each, the two workings may be of different investments and say nothing side by side
      if [id, other].any? { |folio| entries_count(folio) > 1 }
        return { folio: folio_ref(other), amount: shown(amounts[other]), share_of_commitment: rate(other, amounts),
                 note: "The amounts are each made up of several entries, so the workings are not compared term by term" }.compact
      end

      mine = tree_for(id)&.terms.to_a.index_by { |term| term[:term] }
      theirs = tree_for(other)&.terms.to_a.index_by { |term| term[:term] }
      { folio: folio_ref(other), amount: shown(amounts[other]), share_of_commitment: rate(other, amounts),
        differences: (mine.keys | theirs.keys).filter_map do |term|
          a = mine.dig(term, :value)
          b = theirs.dig(term, :value)
          { term:, first_folio: a || "not in its working", second_folio: b || "not in its working" } if a != b
        end }.compact
    end

    # Amount as a percentage of the committed amount: what makes two folios of different size comparable
    def rate(id, amounts)
      committed = @facts.folios[id]&.committed_cents.to_d
      "#{(amounts[id].to_d / committed * 100).round(4).to_s('F')}%" if committed.positive? && amounts[id]
    end

    def usual_rate(amounts)
      rates = amounts.filter_map { |id, cents| cents.to_d / @facts.folios[id].committed_cents if @facts.folios[id]&.committed_cents.to_d.positive? }.sort
      "#{(rates[rates.size / 2] * 100).round(4).to_s('F')}%" if rates.size >= DeepChecks::MIN_PEERS
    end

    # ── The user's figure ────────────────────────────────────────────────────

    def compare_with_typed(system_cents, amounts)
      return {} unless @typed

      # Off by far more than rounding, and exactly the total kept beside the figure
      running = basis(@folio_id && commitment_id(@folio_id)).running_total(@typed) if (system_cents.to_d - @typed.cents).abs > @typed.tolerance_cents
      return { your_figure: shown(@typed.cents), your_figure_is: running, conclusion: { verdict: "basis_differs", say: running[:say] } } if running

      matcher = GapMatcher.new(@facts, name: @name, system_cents:, typed: @typed, amounts: @folio_id ? {} : amounts, siblings: sibling_totals)
      # A figure typed too roughly for this gap is asked for again; reasons for a gap that may not exist would mislead
      rough = @typed.too_rough_for?(matcher.gap)
      unit = matcher.written_in unless rough
      # The same amount in another unit: there is no difference to explain
      return { your_figure: shown(@typed.cents), conclusion: { verdict: "same_figure", say: "The two are the same amount: the user's figure is written in #{unit}" } } if unit

      found = rough ? [] : matcher.call
      records = rough || @typed.rounded? ? [] : records_of_the_gap(matcher.gap)
      { your_figure: shown(@typed.cents), difference: shown(matcher.gap), explanations: found, records_of_this_amount: records.presence, conclusion: conclusion(matcher.gap, found, records) }
    end

    # Records of exactly the difference; not for a percentage, which no record adds to
    def records_of_the_gap(gap)
      return [] if @facts.percentage?(@name)

      rules = upstream_ids.to_set
      GapRecords.new(@user, @facts, rules: @facts.formulas.select { |rule| rules.include?(rule.id) }, folio_id: @folio_id && commitment_id(@folio_id)).call(gap)
    end

    # The one conclusion the evidence supports. The assistant may word it, not change it.
    def conclusion(gap, found, records)
      if gap.abs <= @typed.tolerance_cents
        exact = gap.abs < @facts.rounding(@name)
        return { verdict: "same_figure", say: exact ? "The two figures agree" : "The two figures agree to the rounding of the user's figure; the difference is shown" }
      end
      return { verdict: "cannot_tell", say: "The user's figure is rounded so much that it may or may not be the run's figure", needed: "The user's figure in full" } if @typed.too_rough_for?(gap)

      problems = Diagnosis.new(@run).problems_for(upstream_ids)
      return { verdict: "run_needs_attention", say: "The run has a problem that can change this figure", problems: problems.first(5).pluck(:what) } if problems.any?

      # A record that is odd in itself comes before a group of folios that happens to add up to the same
      return { verdict: "check_record", say: "One record is exactly the difference. The user must check whether it is right", needed: "Whether that record is in the user's own papers" } if records.any? && (found.empty? || records.any? { |record| record[:odd] })

      case found.size + (records.any? ? 1 : 0)
      when 0 then { verdict: "cannot_tell", say: "None of the usual reasons explains the difference", needed: "The figure for each folio, or the period and rate behind the user's own figure" }
      when 1 then { verdict: "basis_differs", say: "The run follows the fund's rule, and the user's figure uses a different basis. The fund's documents decide which is right" }
      else { verdict: "cannot_tell", say: "More than one reason would explain the difference exactly", needed: "Which of these matches how the user's figure was worked out" }
      end
    end

    # The same figure over the other windows the engine totals
    def sibling_totals
      base = RunFacts.without_prefix(@name)
      siblings = ([base] + RunFacts::RUNNING_TOTALS.map { |prefix| "#{prefix} #{base}" }) & @facts.known_names
      (siblings - [@name]).index_with { |name| @folio_id ? @facts.folio_amounts(name)[commitment_id(@folio_id)] : @facts.total(name) }.compact
    end

    # ── Around the figure ────────────────────────────────────────────────────

    def basis(id = nil) = (@basis ||= {})[id] ||= FigureBasis.new(@facts, @name, id)
    def formula = @formula ||= @facts.formula_for(@name)
    def formula_ref = @facts.formula_ref(formula)
    def producers = @producers ||= RootCauses.producers(@facts)

    # This rule and everything it is built from, however far back
    def upstream_ids = formula ? walk(formula.id) { |id| producers[id] } : []

    # Figures behind this one that were far from their usual size in some period
    def odd_inputs
      names = @facts.formulas.to_h { |candidate| [candidate.id, candidate.name] }
      upstream = upstream_ids.to_h { |id| [names[id], producers[id].filter_map { |read| names[read] }] }
      OddInputs.new(@facts, @name, upstream:).call
    end

    # The figures that change when this one does
    def downstream
      return nil unless formula

      names = (walk(formula.id) { |id| producers.filter_map { |consumer, read| consumer if read.include?(id) } } - [formula.id])
              .filter_map { |id| @facts.formulas.find { |candidate| candidate.id == id }&.name }
      names.any? ? { count: names.size, names: names.first(MAX_FEEDS) } : nil
    end

    # What this rule reads of the same run
    def reads
      return nil unless formula

      read = producers[formula.id].filter_map { |id| @facts.formulas.find { |candidate| candidate.id == id }&.name }
      read.first(MAX_FEEDS).map { |name| { name:, total: @facts.amount(name, @facts.total(name)) }.compact }.presence
    end

    def walk(start)
      seen = [start].to_set
      queue = [start]
      while (id = queue.shift)
        yield(id).each { |found| queue << found if seen.add?(found) }
      end
      seen.to_a
    end

    def shown(cents) = @facts.amount(@name, cents)

    def commitment_id(folio_id)
      @ids_by_folio ||= @facts.folios.values.to_h { |folio| [folio.folio_id.to_s.downcase, folio.id] }
      @ids_by_folio[folio_id.to_s.strip.downcase]
    end

    # The folio's largest entry of this name, through the user's own access to entries and to their working
    def tree_for(commitment_id)
      @trees ||= {}
      @trees[commitment_id] ||= begin
        entry = entries_of(commitment_id).select(*EntryTree::COLUMNS).reorder(Arel.sql("ABS(amount_cents) DESC")).first
        EntryTree.new(@facts, entry) if entry && Pundit.policy(@user, entry).explanation_node?
      end
    end
  end
end
