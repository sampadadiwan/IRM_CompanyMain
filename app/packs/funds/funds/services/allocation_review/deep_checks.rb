module AllocationReview
  # The heavy part of reviewing a run: reads each figure folio by folio to find zeros, gaps and folios out of
  # line with the rest, then traces them to where they start (RootCauses). Run inside the run checker's job
  # (AllocationRunReportBuild) and stored on the report; never in a web request.
  #
  # What was already so in the period before is kept apart (standing): the sponsor's folio that never pays the
  # fee is zero every quarter, and listing it each time would bury the folio that is zero for the first time.
  #
  # One name at a time, so a fund with thousands of folios never has its whole ledger in memory.
  class DeepChecks
    # Figures compared folio by folio: the largest by money
    MAX_OUTLIER_NAMES = 30
    # Fewer folios than this say nothing about what is usual
    MIN_PEERS = 5
    MAX_DUPLICATES = 5
    MAX_DOUBLED = 2_000
    MAX_CAUSES = 20
    # A gap in more folios than this share is how the rule is meant to work, not a gap
    MAX_SHARE = 0.5

    def initialize(run) = @facts = RunFacts.new(run)

    # @return [Hash] plain data for the report's json_fields
    def call
      @symptoms = Hash.new { |hash, formula_id| hash[formula_id] = {} }
      # { entry name => [commitment ids] } odd now and just as odd the period before
      @standing = Hash.new { |hash, name| hash[name] = [] }
      figures = figures_by_name
      figures.each { |name, figure| find_gaps(name, figure) }
      find_outliers(figures)
      { "causes" => RootCauses.new(@facts, @symptoms).call.first(MAX_CAUSES), "duplicates" => duplicates, "standing" => standing, "previous_run_id" => @facts.previous_run&.id,
        "folios" => @facts.folios.size, "figures" => figures.size }
    end

    private

    # { name => { formula_ids:, folios:, zero:, cents: } } in one grouped read of this run. By name, not by rule:
    # two rules may write the same name for different classes of folio, and only together do they cover the fund.
    def figures_by_name
      writers = Hash.new { |hash, name| hash[name] = [] }
      @facts.written_names.each { |formula_id, names| names.each { |name| writers[name] << formula_id } }
      @facts.entries.not_cumulative.where.not(capital_commitment_id: nil).group(:name)
            .pluck(:name, Arel.sql("COUNT(DISTINCT capital_commitment_id)"),
                   Arel.sql("SUM(CASE WHEN amount_cents = 0 THEN 1 ELSE 0 END)"), Arel.sql("SUM(ABS(amount_cents))"))
            .each_with_object({}) do |(name, folios, zero, cents), result|
        # The running totals follow the figure they total; checking both would report everything twice
        next if RunFacts::RUNNING_TOTALS.any? { |prefix| name.to_s.start_with?("#{prefix} ") }

        result[name] = { formula_ids: writers[name], folios: folios.to_i, zero: zero.to_i, cents: cents.to_d }
      end
    end

    # Folios with no entry, or a zero, where most have an amount
    def find_gaps(name, figure)
      expected = @facts.folios.size
      return if expected == figure[:folios] && figure[:zero].zero?

      amounts = @facts.folio_amounts(name)
      odd = @facts.folios.keys.group_by { |id| gap_kind(amounts, id) }.except(nil)
      # A rule can pay out to few folios and leave the rest at zero: only the smaller side is odd
      odd.select! { |_, ids| ids.size <= expected * MAX_SHARE }
      rate = median(rates(amounts).values)
      odd.each do |kind, ids|
        ids.each do |id|
          next @standing[name] << id if gap_before?(name, id)

          add_symptom(name, figure, id, kind, rate ? rate * @facts.folios[id].committed_cents.to_d : 0)
        end
      end
    end

    def gap_kind(amounts, id)
      return :missing unless amounts.key?(id)

      :zero if amounts[id].zero?
    end

    # Was the folio already in the fund the period before, and without an amount then too? One that joined since
    # had no entry because it was not there, which says nothing about this period.
    def gap_before?(name, id)
      return false if before(name).empty? || before(name)[id].to_d.nonzero?

      joined = @facts.folios[id].commitment_date
      joined.present? && joined <= @facts.previous_run.end_date
    end

    # What was as odd the period before never gets here (standing), so a folio with an amount then was normal then
    def add_symptom(name, figure, id, kind, cents)
      @symptoms[formula_id_for(name, figure, id)][id] ||= { kind:, cents:, normal_before: before(name)[id].to_d.nonzero?.present? }
    end

    # The rule behind a folio's figure. When several write the name: the one that wrote this folio's entry, else
    # the one that wrote most of those of its unit type.
    def formula_id_for(name, figure, id)
      return figure[:formula_ids].first if figure[:formula_ids].one?

      unless @writers_name == name
        @writers_name = name
        @writers = @facts.entries.not_cumulative.where(name: name).where.not(capital_commitment_id: nil).pluck(:capital_commitment_id, :fund_formula_id).to_h
      end
      peers = @writers.select { |other, _| @facts.folios[other]&.unit_type == @facts.folios[id].unit_type }
      @writers[id] || peers.values.tally.max_by(&:last)&.first || figure[:formula_ids].first
    end

    # Folios whose amount per unit of commitment is far from that of folios of the same unit type
    def find_outliers(figures)
      largest = figures.sort_by { |_, figure| -figure[:cents] }.first(MAX_OUTLIER_NAMES)
      largest.each do |name, figure|
        rates(@facts.folio_amounts(name)).group_by { |id, _| @facts.folios[id].unit_type }.each_value do |group|
          next if group.size < MIN_PEERS

          usual = median(group.map(&:last))
          spread = median(group.map { |_, rate| (rate - usual).abs })
          allowed = [spread * 3, usual.abs * BigDecimal("0.005")].max
          odd = group.select { |_, rate| !rate.zero? && (rate - usual).abs > allowed }
          # When many are "odd" the amount does not follow the commitment at all, so this test does not apply
          next if odd.size > group.size * 0.2

          odd.each do |id, rate|
            next @standing[name] << id if out_of_line_before?(name, id, rate, usual)

            out_by = (rate - usual) * @facts.folios[id].committed_cents.to_d
            add_symptom(name, figure, id, :outlier, out_by) if out_by.abs >= @facts.rounding(name)
          end
        end
      end
    end

    # { commitment id => cents } of the name in the period before; empty when there is none to compare with
    def before(name)
      return @before if @before_name == name

      previous = @facts.previous_run
      # Kept for one name only: names are gone through one at a time
      @before_name = name
      @before = previous ? @facts.folio_amounts_between(previous.start_date..previous.end_date, name) : {}
    end

    # Was the folio as far from the usual rate in the period before?
    def out_of_line_before?(name, id, rate, usual_now)
      earlier = rates(before(name))
      group = earlier.select { |other, _| @facts.folios[other].unit_type == @facts.folios[id].unit_type }
      usual = median(group.values)
      return false if earlier[id].nil? || usual.nil?
      # Most folios have nothing, in both periods, and this one has an amount: a charge only a few ever pay
      return earlier[id].nonzero?.present? if usual.zero? && usual_now.zero?
      return false if usual.zero? || usual_now.zero?

      ((earlier[id] / usual) - (rate / usual_now)).abs <= BigDecimal("0.02")
    end

    def standing
      folios = @standing.values.flatten.tally.sort_by { |_, count| -count }.map(&:first)
      { "figures" => @standing.size, "folios" => folios.size, "folio_ids" => folios.first(RootCauses::MAX_FOLIOS) }
    end

    # { commitment id => amount ÷ committed amount }
    def rates(amounts)
      amounts.filter_map do |id, cents|
        committed = @facts.folios[id]&.committed_cents.to_d
        [id, cents.to_d / committed] if committed.positive?
      end.to_h
    end

    def median(values)
      return nil if values.empty?

      sorted = values.sort
      middle = sorted.size / 2
      sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    end

    # Same rule, folio, source and amount more than once. The source's name counts too: two investments that
    # share a source record are told apart only by it. "Individual" rules may write such rows on purpose,
    # so these are called possible duplicates.
    #
    # A name that was doubled in the period before as well is how its rule works, so it is left out.
    def duplicates
      rows = doubled(@facts.run.start_date..@facts.run.end_date, @facts.run.id)
      previous = @facts.previous_run
      usual = rows.any? && previous ? doubled(previous.start_date..previous.end_date, nil).to_set(&:first) : []
      rows = rows.reject { |name, *| usual.include?(name) }
      { "count" => rows.size,
        "examples" => rows.first(MAX_DUPLICATES).map { |name, id, cents, times| { "name" => name, "commitment_id" => id, "cents" => cents.to_s, "times" => times } } }
    end

    # @return [Array] [name, commitment id, cents, times] of every group of equal rows, at most MAX_DOUBLED
    def doubled(dates, run_id)
      scope = AccountEntry.where(fund_id: @facts.fund.id, reporting_date: dates, deleted_at: nil, cumulative: false, generated: true)
      scope = scope.where(allocation_run_id: run_id) if run_id
      scope.where.not(capital_commitment_id: nil).where.not(amount_cents: 0)
           .group(:fund_formula_id, :name, :capital_commitment_id, :parent_type, :parent_id, :parent_name, :reporting_date, :amount_cents)
           .having("COUNT(*) > 1").limit(MAX_DOUBLED)
           .pluck(:name, :capital_commitment_id, :amount_cents, Arel.sql("COUNT(*)"))
    end
  end
end
