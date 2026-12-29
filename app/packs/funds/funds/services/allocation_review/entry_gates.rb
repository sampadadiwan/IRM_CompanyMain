module AllocationReview
  # Why a folio (or the fund) has no entry of a given name for a period. Walks the conditions an entry must
  # meet, in the order the engine meets them, and stops at the first that fails.
  class EntryGates
    # What each kind of rule needs to have something to write
    NEEDS = { /MasterFund/ => "the master fund has no matching entry or investment in the period",
              /LedgerAccount/ => "the ledger has no balance on that account in the period",
              /Portfolio/ => "the fund has no matching portfolio investment for the period",
              /\AAllocateAccountEntry/ => "there was no fund-level entry left to split" }.freeze

    # Rules whose entries are running totals by design
    RUNNING_RULES = %w[CumulateAccountEntry GeneratePortfolioNumbersForFund].freeze
    # The only rules for which the engine also writes the folios' total as an entry of the fund. The formula's
    # "roll up" is something else: a since-inception total for each folio.
    FUND_TOTAL_RULES = %w[GenerateAccountEntry GenerateAccountEntryMultiple].freeze
    # A change to one of these decides whether a run picks the formula at all
    PICKED_BY = %w[enabled tag_list rule_for rule_type].freeze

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

      answer = run_gates || formula_gates || folio_gates || rule_gates || unknown
      # Beside the reason, so the reader who sees that row on the folio's page knows what it is
      @running_total ? answer.merge(running_total: @running_total) : answer
    end

    private

    def stop(reason, what_to_do, **more) = { reason:, what_to_do:, already_checked: @passed }.merge(more.compact)
    def pass(words) = (@passed << words) && nil

    # ── Was there a run, and did it finish? ──────────────────────────────────

    def run_gates
      pick_run
      return stop("No allocation run ends on this date", "Run the allocation for the period", view_link: "/funds/#{@fund.id}/allocate_form") unless @run

      pass("a run covered the period")
      if named_entries.exists?
        # Asked about the fund, and only what was typed is there: a cost no investor has a share of is not "found"
        return typed_and_not_shared if @commitment.nil? && folio_entries.none? && typed_types.any? && formula_of_fund.nil?
        return existing_entry unless only_a_total?

        @running_total = "Only a since-inception total is there, #{latest_total}: it is written for every folio, whether or not the period has an entry" if @commitment
      end
      return pass("the run finished") if @run.status == "Success"
      return stop("The run for this period has not finished yet", "Wait for it to finish, then look again", run: run_ref) if @run.unfinished? && !@run.crashed?

      stop("The run for this period did not finish", "Fix what stopped it, then run the period again", run: run_ref)
    end

    def run_ref = { id: @run.id, view_link: "/allocation_runs/#{@run.id}" }

    # With "roll up" on, the engine writes a since-inception total for every folio, also for one the rule left out,
    # and a fund total of zero when no folio has an entry. Neither is the entry asked about.
    def only_a_total?
      return false if named_entries.not_cumulative.exists?

      formula = @facts.formula_for(@name)
      return false if formula.nil? || RUNNING_RULES.include?(formula.rule_type)
      # A total kept under another name than the rule's entries (its entry type) is an entry in its own right
      return false unless @facts.names_of(formula).include?(@name) || folio_entries.exists?

      # The fund's own total stands for the entry as long as some folio has one
      @commitment.present? || folio_entries.none?
    end

    # Entries of this name that folios have for the period itself
    def folio_entries = entries_named(@name).not_cumulative.where.not(capital_commitment_id: nil)

    # The latest run of the period that picks a rule writing this name. A period may be built from several runs
    # limited by tag, and the latest one may have nothing to do with it; with none that does, the latest is used.
    def pick_run
      runs = AllocationRun.where(fund_id: @fund.id, run_allocations: true, end_date: @period_end).order(id: :desc).limit(MAX_RUNS).to_a
      # Runs with the same limits pick the same rules: only the latest of each is looked at
      facts = runs.uniq { |run| [run.rule_for.presence, run.tag_list.presence] }.map { |run| RunFacts.new(run) }
      # The run stored when the financial statements were made is looked at last: it picks only their formulas
      facts = facts.partition { |candidate| !candidate.statements_run? }.flatten
      @facts = facts.find { |candidate| candidate.resolve(@name) || candidate.formula_for(@name) } || facts.first
      @run = @facts&.run
      # As the run spells it, so the exact look-ups below find it
      @name = @facts.resolve(@name) || @name if @facts
    end

    def entries_named(name) = AccountEntry.where(fund_id: @fund.id, name: name, reporting_date: @run.start_date..@run.end_date, deleted_at: nil)

    # Without a folio the question is about the fund's own entry
    def named_entries = entries_named(@name).where(capital_commitment_id: @commitment&.id)

    # Kept only as a running total: the amount as it stood last
    def latest_total = @facts.amount(@name, named_entries.where(reporting_date: named_entries.maximum(:reporting_date)).sum(:amount_cents))

    def existing_entry
      period = named_entries.not_cumulative
      unless period.exists?
        return { found: true, amount: latest_total,
                 message: @commitment ? "There is an entry, kept as a running total" : "There is a fund-level entry: the total of what it adds up", run: run_ref }
      end

      cents = period.sum(:amount_cents)
      zero = cents.zero?
      { found: true, amount: @facts.amount(@name, cents),
        message: zero ? "There is an entry, and its amount is zero. Use trace_allocation_figure for its working" : "There is an entry. Use trace_allocation_figure for its working",
        run: run_ref }
    end

    # ── Was the rule picked? ─────────────────────────────────────────────────

    def formula_gates
      @formula = @facts.formula_for(@name)
      return known_formula_gates if @formula

      # Not among this run's rules: switched off, or outside the run's "For" and tags?
      other = formula_of_fund
      # In this run after all, but its entries have other names than its own (other_names says which)
      @formula = other && @facts.formulas.find { |formula| formula.id == other.id }
      return known_formula_gates if @formula
      return typed_and_not_shared if !other && typed_types.any?
      return stop("No formula of this fund writes an entry with this name", "Check the name, or add a formula", view_link: "/funds/#{@fund.id}") unless other
      return stop("The formula is switched off", "Enable it, then run the period again", formula: @facts.formula_ref(other)) unless other.enabled?

      stop("The run did not include this formula: it was limited to #{[@run.rule_for, @run.tag_list].compact_blank.join(', ')}",
           "Run the period again without that limit, or tag the formula", formula: @facts.formula_ref(other))
    end

    # The types of what was typed for the fund itself in the period under this name
    def typed_types
      @typed_types ||= entries_named(@name).not_cumulative.where(capital_commitment_id: nil, generated: [false, nil]).unscope(:order).distinct.pluck(:entry_type).compact_blank
    end

    # The name is right: it is its type that no rule shares out, or the run came before the entry
    def typed_and_not_shared
      sharers = @facts.formulas.select { |formula| formula.rule_type.to_s.match?(/\AAllocateAccountEntry(?:Individual)?-EntryType\z/) }
      typed = "#{@name} was typed for the fund as #{typed_types.to_sentence}"
      if (sharer = sharers.find { |formula| typed_types.any? { |type| type.casecmp?(formula.name) } })
        return stop("#{typed}, which a formula shares out, and this run gave nobody a share. It was probably typed after the run", "Run the period again", formula: @facts.formula_ref(sharer), run: run_ref)
      end

      types = sharers.map(&:name).uniq
      add = "ask CapHive support for a formula that shares out its type"
      stop("#{typed}, and no formula shares out entries of that type. The name is right",
           "#{types.any? ? "Type it as #{types.to_sentence(two_words_connector: ' or ', last_word_connector: ' or ')}, which a formula does share out, or #{add}" : add.upcase_first}; then run the period again",
           types_shared_out: types.presence, view_link: "/funds/#{@fund.id}")
    end

    # The fund's formula that writes this name, picked by this run or not: by its own name, by a name inside it, or
    # for "Quarterly …" by the figure that totals
    def formula_of_fund
      formulas = FundFormula.where(fund_id: @fund.id).order(enabled: :desc, sequence: :asc).to_a.reject(&:run_check?)
      [@name, RunFacts.without_prefix(@name)].uniq.each do |name|
        found = formulas.find { |formula| formula.name.casecmp?(name) || @facts.names_of(formula).any? { |written| written.to_s.casecmp?(name) } }
        return found if found
      end
      nil
    end

    # Today's formulas are all that is stored. When this one wrote nothing in the run and was switched on, tagged or
    # given another rule type since, the run most likely never picked it.
    def switched_on_later?
      @facts.changed_columns.fetch(@formula.id, []).intersect?(PICKED_BY) && !@facts.written_names.key?(@formula.id)
    end

    def value_for_other_rules
      readers = RootCauses.producers(@facts).filter_map { |id, read| id if read.include?(@formula.id) }
      names = @facts.formulas.select { |formula| readers.include?(formula.id) }.map(&:name)
      stop("This formula works out a value that other formulas use during the run. It does not write an account entry",
           names.any? ? "Ask about a figure that uses it: its working shows the value" : "Nothing to fix", formula: ref, used_by: names.first(10).presence)
    end

    # "Quarterly …" beside a figure is written only when the formula is set to keep those totals
    def no_running_totals?
      base = RunFacts.without_prefix(@name)
      base != @name && !@formula.generate_ytd_qtly && @facts.names_of(@formula).exclude?(@name) && @facts.names_of(@formula).include?(base)
    end

    def known_formula_gates
      return stop("The formula was added after this run", "Run the period again", formula: ref, run: run_ref) if @formula.created_at > @facts.finished_at
      return stop("The formula was switched on, or its tags or rule type changed, after this run", "Run the period again", formula: ref, run: run_ref) if switched_on_later?
      return value_for_other_rules if @formula.rule_type == "GenerateCustomField"
      return stop("The formula does not keep quarterly, year-to-date and since-inception totals", "Turn them on in the formula, then run the period again", formula: ref) if no_running_totals?

      pass("the formula is enabled and was picked")
      return pass("its rule type is in use") if FundFormula::TYPES.include?(@formula.rule_type)

      stop("The formula's rule type is no longer in use, so it writes nothing", "Change it to a current rule type", formula: @facts.formula_ref(@formula))
    end

    # ── Was the folio in the run? ────────────────────────────────────────────

    def folio_gates
      return unless @commitment

      joined = @commitment.commitment_date
      return stop("The folio was added after this run", "Run the period again", folio: folio_link, run: run_ref) if @commitment.created_at > @facts.finished_at && (joined.nil? || joined <= @run.end_date)
      return stop("The folio has no commitment date, so no run includes it", "Set the commitment date, then run the period again", folio: folio_link) if joined.blank?
      return stop("The folio's commitment date, #{@facts.date(joined)}, is after the period end", "Nothing to fix, unless the date is wrong", folio: folio_link) if joined > @run.end_date
      return stop("The folio's commitment date was changed after this run", "Run the period again", folio: folio_link, run: run_ref) if date_changed_later?
      return stop("The fund is set to calculate only a test list of folios, and this one is not on it", "Clear the test list on the fund, then run the period again", folio: folio_link) unless @facts.folios.key?(@commitment.id)

      pass("the folio was in the run")
    end

    # The date the run saw was after the period end, or blank, so it left the folio out. Read from the first change
    # since the run, whose old value is the one the run saw.
    def date_changed_later?
      audit = Audited.audit_class.where(auditable_type: "CapitalCommitment", auditable_id: @commitment.id, action: "update")
                     .where("created_at > ?", @facts.finished_at).order(:id).find { |change| change.audited_changes.to_h.key?("commitment_date") }
      return false unless audit

      seen = Array(audit.audited_changes["commitment_date"]).first
      seen.blank? || seen.to_date > @run.end_date
    end

    def folio_link = { folio: @commitment.folio_id, view_link: "/capital_commitments/#{@commitment.id}" }

    # ── What did the rule do? ────────────────────────────────────────────────

    # What is certain comes first. That the rule leaves folios out on purpose explains one folio's gap, never one
    # that everybody has.
    def rule_gates
      other_names || folio_level_only || no_source || rule_changed || (wrote_for_someone? ? (skipped || upstream_missing) : (upstream_missing || wrote_nothing))
    end

    # The reasons below are read from the rule as it is today, which is not the one the run followed
    def rule_changed
      return unless @facts.changed_columns.fetch(@formula.id, []).intersect?(%w[formula meta_data])

      stop("The formula was changed after this run, so why it wrote nothing here can no longer be read from it", "Run the period again, then look again", formula: ref, run: run_ref)
    end

    # An entry for the period itself: the totals are written whether or not the rule gave anyone an amount
    def wrote_for_someone?
      return @wrote_for_someone if defined?(@wrote_for_someone)

      written = @facts.entries.where(fund_formula_id: @formula.id)
      written = written.not_cumulative unless RUNNING_RULES.include?(@formula.rule_type)
      @wrote_for_someone = written.exists?
    end

    # A rule that splits entries by type gives each split the name of the entry it split, not its own
    def other_names
      names = @facts.written_names.fetch(@formula.id) { @facts.names_of(@formula) }
      return if names.include?(@name) || !@name.casecmp?(@formula.name)

      stop("#{@name} is the name of the formula. Its entries carry the names of what it splits", "Ask about one of these names instead",
           formula: ref, entry_names: names.first(10))
    end

    # Asked about the fund's own entry, and only folios have one
    def folio_level_only
      return if @commitment || folio_entries.none?
      return pass("this kind of rule also writes the fund's total") if FUND_TOTAL_RULES.include?(@formula.rule_type)

      stop("This figure is written for each folio only. This kind of rule never writes an entry for the fund", "Nothing to fix: use the total of the folios",
           formula: ref, total_of_folios: @facts.amount(@name, folio_entries.sum(:amount_cents)))
    end

    # The formula ran and nobody got an entry: it found nothing to work on, so no folio is to blame
    def wrote_nothing
      needs = NEEDS.find { |pattern, _| @formula.rule_type.match?(pattern) }&.last
      stop("The formula ran and wrote no entry for anyone#{". The usual cause: #{needs}" if needs}",
           "Check that what the formula works on is dated in the period, then run the period again", formula: ref, its_reasons_to_skip: skip_reasons.presence)
    end

    # The rule's own messages to the reader
    def skip_reasons = @formula.formula.to_s.scan(/SkipRule,\s*(["'])(.+?)\1/).map(&:last).reject { |text| text.include?('#{') }.uniq.first(10)

    # The reasons are read from the rule's own messages to the reader; which of them applied is not stored
    def skipped
      return unless @formula.formula.to_s.include?("SkipRule")

      stop("The rule leaves some folios out on purpose, and which of its reasons applied here is not recorded",
           "Compare this folio with one that has an entry: trace_allocation_figure with that folio shows what the rule reads",
           formula: ref, its_reasons: skip_reasons.presence)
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
      stop("None of the usual reasons applies", "Pass this to CapHive support with the run and the folio", formula: ref, run: run_ref)
    end

    def ref = @facts.formula_ref(@formula)
  end
end
