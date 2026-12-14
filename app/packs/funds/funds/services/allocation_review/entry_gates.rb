module AllocationReview
  # Why a folio (or the fund) has no entry of a given name for a period. Walks the conditions an entry must
  # meet, in the order the engine meets them, and stops at the first that fails.
  class EntryGates
    # What each kind of rule needs to have something to write
    NEEDS = { /MasterFund/ => "the master fund has no matching entry or investment in the period",
              /LedgerAccount/ => "the ledger has no balance on that account in the period",
              /Portfolio/ => "the fund has no matching portfolio investment for the period",
              /\AAllocateAccountEntry/ => "there was no fund-level entry left to split" }.freeze

    # Runs of one period looked at
    MAX_RUNS = 40

    def initialize(fund, name:, period_end:, folio_id: nil)
      @fund = fund
      @name = name.to_s.strip
      @period_end = period_end
      @folio_id = folio_id.presence
      @passed = []
    end

    # @return [Hash] { found: } when there is an entry after all, else { reason:, what_to_do: … }
    def call
      @commitment = @folio_id && CapitalCommitment.where(fund_id: @fund.id).find_by(folio_id: @folio_id)
      return { error: "No folio #{@folio_id} in this fund" } if @folio_id && @commitment.nil?

      run_gates || formula_gates || folio_gates || rule_gates || unknown
    end

    private

    def stop(reason, what_to_do, **more) = { reason:, what_to_do:, already_checked: @passed }.merge(more.compact)
    def pass(words) = (@passed << words) && nil

    # ── Was there a run, and did it finish? ──────────────────────────────────

    def run_gates
      pick_run
      return stop("No allocation run ends on this date", "Run the allocation for the period", view_link: "/funds/#{@fund.id}/allocate_form") unless @run

      pass("a run covered the period")
      return existing_entry if named_entries.exists?
      return pass("the run finished") if @run.status == "Success"

      stop("The run for this period did not finish", "Fix what stopped it, then run the period again", run: { id: @run.id, view_link: "/allocation_runs/#{@run.id}" })
    end

    # The latest run of the period that picks a rule writing this name. A period may be built from several runs
    # limited by tag, and the latest one may have nothing to do with it; with none that does, the latest is used.
    def pick_run
      runs = AllocationRun.where(fund_id: @fund.id, run_allocations: true, end_date: @period_end).order(id: :desc).limit(MAX_RUNS).to_a
      # Runs with the same limits pick the same rules: only the latest of each is looked at
      facts = runs.uniq { |run| [run.rule_for.presence, run.tag_list.presence] }.map { |run| RunFacts.new(run) }
      @facts = facts.find { |candidate| candidate.resolve(@name) || candidate.formula_for(@name) } || facts.first
      @run = @facts&.run
      # As the run spells it, so the exact look-ups below find it
      @name = @facts.resolve(@name) || @name if @facts
    end

    def entries_named(name) = AccountEntry.where(fund_id: @fund.id, name: name, reporting_date: @run.start_date..@run.end_date, deleted_at: nil)

    # Without a folio the question is about the fund's own entry
    def named_entries = entries_named(@name).where(capital_commitment_id: @commitment&.id)

    def existing_entry
      period = named_entries.not_cumulative
      unless period.exists?
        # Kept only as a running total: the amount as it stood last
        last_date = named_entries.maximum(:reporting_date)
        return { found: true, amount: @facts.amount(@name, named_entries.where(reporting_date: last_date).sum(:amount_cents)),
                 message: "There is an entry, kept as a running total", run: { id: @run.id, view_link: "/allocation_runs/#{@run.id}" } }
      end

      cents = period.sum(:amount_cents)
      zero = cents.zero?
      { found: true, amount: @facts.amount(@name, cents),
        message: zero ? "There is an entry, and its amount is zero. Use trace_allocation_figure for its working" : "There is an entry. Use trace_allocation_figure for its working",
        run: { id: @run.id, view_link: "/allocation_runs/#{@run.id}" } }
    end

    # ── Was the rule picked? ─────────────────────────────────────────────────

    def formula_gates
      @formula = @facts.formula_for(@name)
      return known_formula_gates if @formula

      # Not among this run's rules: switched off, or outside the run's "For" and tags?
      other = FundFormula.where(fund_id: @fund.id, name: @name).order(enabled: :desc).first
      # In this run after all, but its entries have other names than its own (other_names says which)
      @formula = other && @facts.formulas.find { |formula| formula.id == other.id }
      return known_formula_gates if @formula
      return stop("No formula of this fund writes an entry with this name", "Check the name, or add a formula", view_link: "/funds/#{@fund.id}") unless other
      return stop("The formula is switched off", "Enable it, then run the period again", formula: @facts.formula_ref(other)) unless other.enabled?

      stop("The run did not include this formula: it was limited to #{[@run.rule_for, @run.tag_list].compact_blank.join(', ')}",
           "Run the period again without that limit, or tag the formula", formula: @facts.formula_ref(other))
    end

    def known_formula_gates
      return stop("The formula was added after this run", "Run the period again", formula: ref, run: { id: @run.id, view_link: "/allocation_runs/#{@run.id}" }) if @formula.created_at > @facts.finished_at
      return stop("This formula fills in a field on the folio; it does not write an account entry", "Open the folio to see the value", formula: ref, folio: @commitment && folio_link) if @formula.rule_type == "GenerateCustomField"

      pass("the formula is enabled and was picked")
      return pass("its rule type is in use") if FundFormula::TYPES.include?(@formula.rule_type)

      stop("The formula's rule type is no longer in use, so it writes nothing", "Change it to a current rule type", formula: @facts.formula_ref(@formula))
    end

    # ── Was the folio in the run? ────────────────────────────────────────────

    def folio_gates
      return unless @commitment

      joined = @commitment.commitment_date
      return stop("The folio has no commitment date, so no run includes it", "Set the commitment date, then run the period again", folio: folio_link) if joined.blank?
      return stop("The folio's commitment date, #{@facts.date(joined)}, is after the period end", "Nothing to fix, unless the date is wrong", folio: folio_link) if joined > @run.end_date
      return stop("The fund is set to calculate only a test list of folios, and this one is not on it", "Clear the test list on the fund, then run the period again", folio: folio_link) unless @facts.folios.key?(@commitment.id)

      pass("the folio was in the run")
    end

    def folio_link = { folio: @commitment.folio_id, view_link: "/capital_commitments/#{@commitment.id}" }

    # ── What did the rule do? ────────────────────────────────────────────────

    def rule_gates
      other_names || folio_level_only || skipped || no_source || upstream_missing || wrote_nothing
    end

    # A rule that splits entries by type gives each split the name of the entry it split, not its own
    def other_names
      names = @facts.written_names.fetch(@formula.id) { @facts.names_of(@formula) }
      return if names.include?(@name) || !@name.casecmp?(@formula.name)

      stop("#{@name} is the name of the formula. Its entries carry the names of what it splits", "Ask about one of these names instead",
           formula: ref, entry_names: names.first(10))
    end

    # Asked about the fund's own entry, and only folios have one: the rule writes per folio, and a fund-level
    # total is made only when its roll-up is on
    def folio_level_only
      return if @commitment || !entries_named(@name).where.not(capital_commitment_id: nil).exists?
      return pass("the formula rolls up to the fund") if @formula.roll_up

      stop("This figure is written for each folio, and the formula does not roll it up into a fund-level entry",
           "Turn on roll up on the formula and run the period again, or use the total of the folios", formula: ref,
                                                                                                      total_of_folios: @facts.amount(@name, @facts.total_between(@run.start_date..@run.end_date, @name)))
    end

    # The formula ran and nobody got an entry: it found nothing to work on, so no folio is to blame
    def wrote_nothing
      return if @facts.written_names.key?(@formula.id)

      needs = NEEDS.find { |pattern, _| @formula.rule_type.match?(pattern) }&.last
      stop("The formula ran and wrote no entry for anyone#{". The usual cause: #{needs}" if needs}",
           "Check that what the formula works on is dated in the period, then run the period again", formula: ref)
    end

    # The reasons are read from the rule's own messages to the reader; which of them applied is not stored
    def skipped
      return unless @formula.formula.to_s.include?("SkipRule")

      reasons = @formula.formula.scan(/SkipRule,\s*(["'])(.+?)\1/).map(&:last).reject { |text| text.include?('#{') }.uniq
      stop("The rule leaves some folios out on purpose, and which of its reasons applied here is not recorded",
           "Compare this folio with one that has an entry: trace_allocation_figure with that folio shows what the rule reads",
           formula: ref, its_reasons: reasons.first(10).presence)
    end

    # A rule that splits a fund-level entry writes nothing when there is none to split
    def no_source
      return unless @formula.rule_type.to_s.match?(/\AAllocateAccountEntry(?:Individual)?-/)

      column = @formula.rule_type.end_with?("EntryType") ? :entry_type : :name
      source = AccountEntry.where(fund_id: @fund.id, reporting_date: @run.start_date..@run.end_date, capital_commitment_id: nil, deleted_at: nil, cumulative: false)
                           .where(column => @formula.name)
      return pass("there is a fund-level entry to split") if source.exists?

      stop("This rule splits a fund-level entry across folios, and the fund has no #{@formula.name} entry dated in the period",
           "Add or upload the fund-level entry, then run the period again", formula: ref)
    end

    # A figure the rule reads that this folio has no entry for
    def upstream_missing
      ids = RootCauses.producers(@facts)[@formula.id]
      # A rule that fills in a field never has an entry, so its absence says nothing
      read = @facts.formulas.select { |formula| ids.include?(formula.id) && formula.rule_type != "GenerateCustomField" }
      missing = read.find do |formula|
        scope = entries_named(@facts.written_names[formula.id] || @facts.names_of(formula))
        # The folio's own, or a fund-level one that every folio reads
        scope = scope.where(capital_commitment_id: [@commitment.id, nil]) if @commitment
        !scope.exists?
      end
      return pass("what the rule reads was there") unless missing

      stop("The rule reads #{missing.name}, which has no entry here either", "Start there: ask why #{missing.name} is missing", formula: ref, reads: @facts.formula_ref(missing))
    end

    def unknown
      stop("None of the usual reasons applies", "Pass this to CapHive support with the run and the folio", formula: ref, run: { id: @run.id, view_link: "/allocation_runs/#{@run.id}" })
    end

    def ref = @facts.formula_ref(@formula)
  end
end
