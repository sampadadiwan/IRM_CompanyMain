module AllocationReview
  # Follows one disputed figure of a run: the total, the folios behind it, one folio's working, the period
  # before, and the user's own figure when they gave one. Says what explains the difference, what is still
  # unexplained, and which conclusion the evidence supports. All arithmetic is done here.
  class FigureTrace
    MAX_FOLIOS = 10
    MAX_ENTRIES = 5
    MAX_FEEDS = 12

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
      return { which_figure: @facts.similar_names(@asked_name), message: "No figure of this run has exactly that name" } unless @name

      @typed = @user_figure && TypedAmount.parse(@user_figure, subunit: @facts.percentage?(@name) ? 1 : @facts.subunit, percentage: @facts.percentage?(@name))
      return { error: "user_figure is not one clear amount" } if @user_figure && !@typed
      return { error: "No folio #{@folio_id} in this run" } if @folio_id && !commitment_id(@folio_id)
      return { error: "No folio #{@compare_folio_id} in this run" } if @compare_folio_id && !commitment_id(@compare_folio_id)

      @folio_id ? folio_trace : total_trace
    end

    private

    # ── The name ─────────────────────────────────────────────────────────────

    def resolve_name = @facts.resolve(@asked_name)

    # ── The fund's total ─────────────────────────────────────────────────────

    def total_trace
      amounts = @facts.folio_amounts(@name)
      total = amounts.any? ? amounts.values.sum : @facts.total(@name)
      return { name: @name, message: "This run wrote no entry with this name. Use why_no_allocation_entry.", formula: formula_ref }.compact unless total

      gap = compare_with_typed(total, amounts)
      { name: @name, run_total: shown(total), folios_count: amounts.size, rule: rule_example(amounts), formula: formula_ref,
        prior_period: prior_total(total), largest_folios: largest(amounts), reads: reads, also_moves: downstream }.merge(gap).compact
    end

    def largest(amounts)
      amounts.sort_by { |_, cents| -cents.to_d.abs }.first(MAX_FOLIOS).map { |id, cents| @facts.folio_ref(id).merge(amount: shown(cents)) }
    end

    # The rule in words, read off one folio's working
    def rule_example(amounts)
      id, = amounts.max_by { |_, cents| cents.to_d.abs }
      tree = id && tree_for(id)
      tree&.rule_in_words
    end

    def prior_total(total)
      previous = @facts.previous_run
      return nil unless previous

      before = @facts.total_between(previous.start_date..previous.end_date, @name)
      { period: "#{@facts.date(previous.start_date)} – #{@facts.date(previous.end_date)}", total: shown(before) || "no entry",
        change: before && shown(total.to_d - before.to_d) }.compact
    end

    # ── One folio ────────────────────────────────────────────────────────────

    def folio_trace
      id = commitment_id(@folio_id)
      amounts = @facts.folio_amounts(@name)
      return { name: @name, message: "This folio has no entry with this name. Use why_no_allocation_entry.", folio: @facts.folio_ref(id), formula: formula_ref } unless amounts.key?(id)

      { name: @name, folio: @facts.folio_ref(id), amount: shown(amounts[id]), share_of_commitment: rate(id, amounts), usual_share_of_commitment: usual_rate(amounts),
        working: tree_for(id)&.call, **entries_behind(id), formula: formula_ref, compared_with: comparison(id, amounts), also_moves: downstream }
        .merge(compare_with_typed(amounts[id], { id => amounts[id] })).compact
    end

    # One folio may have several entries of a name, one for each investment or company. The amount is all of them
    # and a working is one entry's, so the reader is told which it is.
    def entries_behind(id)
      return {} if entries_count(id) < 2

      rows = entries_of(id).reorder(Arel.sql("ABS(amount_cents) DESC")).limit(MAX_ENTRIES).pluck(:id, :parent_name, :amount_cents)
      { working_covers: "only the largest of the #{entries_count(id)} entries that make up this amount", entries_count: entries_count(id),
        largest_entries: rows.map { |entry_id, parent, cents| { for: parent.presence, amount: shown(cents), view_link: "/account_entries/#{entry_id}" }.compact } }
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
        return { folio: @facts.folio_ref(other), amount: shown(amounts[other]), share_of_commitment: rate(other, amounts),
                 note: "The amounts are each made up of several entries, so the workings are not compared term by term" }.compact
      end

      mine = tree_for(id)&.terms.to_a.index_by { |term| term[:term] }
      theirs = tree_for(other)&.terms.to_a.index_by { |term| term[:term] }
      { folio: @facts.folio_ref(other), amount: shown(amounts[other]), share_of_commitment: rate(other, amounts),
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

      matcher = GapMatcher.new(@facts, name: @name, system_cents:, typed: @typed, amounts: @folio_id ? {} : amounts, siblings: sibling_totals)
      # A figure typed too roughly for this gap is asked for again; reasons for a gap that may not exist would mislead
      found = @typed.too_rough_for?(matcher.gap) ? [] : matcher.call
      { your_figure: shown(@typed.cents), difference: shown(matcher.gap), explanations: found, conclusion: conclusion(matcher.gap, found) }
    end

    # The one conclusion the evidence supports. The assistant may word it, not change it.
    def conclusion(gap, found)
      if gap.abs <= @typed.tolerance_cents
        exact = gap.abs < @facts.rounding(@name)
        return { verdict: "same_figure", say: exact ? "The two figures agree" : "The two figures agree to the rounding of the user's figure; the difference is shown" }
      end
      return { verdict: "cannot_tell", say: "The user's figure is rounded so much that it may or may not be the run's figure", needed: "The user's figure in full" } if @typed.too_rough_for?(gap)

      problems = Diagnosis.new(@run).problems_for(upstream_ids)
      return { verdict: "run_needs_attention", say: "The run has a problem that can change this figure", problems: problems.first(5).pluck(:what) } if problems.any?

      case found.size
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

    def formula = @formula ||= @facts.formula_for(@name)
    def formula_ref = @facts.formula_ref(formula)
    def producers = @producers ||= RootCauses.producers(@facts)

    # This rule and everything it is built from, however far back
    def upstream_ids = formula ? walk(formula.id) { |id| producers[id] } : []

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
