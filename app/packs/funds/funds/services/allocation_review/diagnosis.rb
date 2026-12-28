module AllocationReview
  # Whether one allocation run can be relied on, and if not, what to fix first. Joins the run checker's stored
  # result (checks and root causes) with what can be read cheaply now: did it finish, was a rule or an input
  # changed afterwards, does a rule read something nobody produces, was it replaced by a later run.
  #
  # Reads only. It never starts a run or a check: when no check is stored it says so.
  class Diagnosis
    MAX_FINDINGS = 20
    MAX_ROWS = 5
    # How old a valuation may be at the period end before it is worth mentioning: one quarter
    VALUATION_DAYS = 92
    MAX_LATER_RUNS = 40
    MAX_TYPED = 15
    STOPPED = "Do not use the period's figures yet: this rule and those after it are not complete for anybody. Open the rule, and check what it reads for the " \
              "folio, such as a missing percentage, unit class, exchange rate or earlier entry. Correct that, run the same period again, and check that it says Success".freeze
    # A run that reached less than this share of the folios is worth mentioning
    FEW = 0.5
    # Run-wide findings that put a figure in doubt although the run itself has no fault
    INCOMPLETE = %w[running replaced].freeze
    # Folios short of an amount: enough to explain a total that is too low
    GAPS = %w[zero missing].freeze

    # Results of the run checker that need no mention
    NOTHING_TO_SAY = %w[pass skipped].freeze
    WHAT_IS_ODD = { "zero" => "is zero", "missing" => "has no entry", "outlier" => "is out of line with the other folios" }.freeze

    def initialize(run)
      @run = run
      @facts = RunFacts.new(run)
      report = run.allocation_run_report
      # A check made before the run was repeated describes entries that are gone
      @report = report unless report&.checked_at && report.checked_at < @facts.finished_at
    end

    def call
      findings = live_findings + stored_findings
      # A problem first, then what to look at, then background
      findings = findings.sort_by.with_index { |finding, index| [%w[problem check note].index(finding[:severity]), index] }
      { run: run_summary, overall: overall(findings), full_check: full_check,
        findings: findings.first(MAX_FINDINGS).map { |finding| finding.except(:formula_id, :formula_ids) }, more_findings: [findings.size - MAX_FINDINGS, 0].max,
        checks: checks, entries_not_from_a_rule: typed_entries, not_checked: not_checked }.compact
    end

    # Findings that put the figures of one formula in doubt: what it reports itself, and everything run-wide
    # @return [Array<Hash>]
    def problems_for(formula_ids)
      (live_findings + stored_findings).select do |finding|
        about = finding[:formula_ids] || [finding[:formula_id]].compact
        next about.intersect?(formula_ids) if GAPS.include?(finding[:kind])

        (finding[:severity] == "problem" || INCOMPLETE.include?(finding[:kind])) && (about.empty? || about.intersect?(formula_ids))
      end
    end

    def full_check
      return { done: false, how: "Open the run and press Check", view_link: allocate_link } if @report.nil? || !@report.finished?

      { done: !@report.errored?, result: @report.status, checked_at: @report.checked_at&.iso8601, view_link: "/allocation_run_reports/#{@report.id}",
        # A check from before root causes were looked for, or of a run that had nothing to look at
        root_causes_looked_for: stored.key?("causes") }
    end

    private

    def allocate_link = "/funds/#{@run.fund_id}/allocate_form"

    def stored = @report&.json_fields.to_h["diagnosis"].to_h

    def run_summary
      { id: @run.id, fund: @run.fund.name, period: "#{@facts.date(@run.start_date)} – #{@facts.date(@run.end_date)}",
        status: status_words, locked: @run.locked?, formulas: @facts.formulas.size, folios: @facts.folios.size,
        entries_made: entries_made,
        covers: [@run.rule_for.presence && "#{@run.rule_for} formulas", @run.tag_list.presence && "tagged #{@run.tag_list}"].compact.join(", ").presence || "all enabled formulas",
        started_at: @run.created_at.iso8601, view_link: "/allocation_runs/#{@run.id}" }
    end

    # How many entries the run wrote, the investors' apart from the fund's own
    def entries_made
      for_fund, for_investors = @facts.entries.unscope(:order).group(Arel.sql("account_entries.capital_commitment_id IS NOT NULL")).count
                                      .then { |counts| [0, 1].map { |side| counts.sum { |key, count| [1, true].include?(key) == (side == 1) ? count : 0 } } }
      { total: for_fund + for_investors, for_investors:, for_the_fund_itself: for_fund }
    end

    def status_words
      return "Success" if @run.status == "Success"
      return "Did not run formulas" unless @run.run_allocations?
      return "Stopped" unless @run.unfinished? || AllocationRun::UNFINISHED_STATUSES.include?(@run.status)

      @run.unfinished? && !@run.crashed? ? "Still running" : "Stopped without reporting"
    end

    # The run checker's own result counts as much as what is found here: a failed check is never "nothing wrong"
    def overall(findings)
      severities = findings.pluck(:severity)
      return "problems found" if severities.include?("problem") || @report&.failed?
      return "something to check" if severities.include?("check") || @report&.warned?
      return "nothing wrong found so far; the full check stopped with an error" if @report&.errored?

      full_check[:done] ? "nothing wrong found" : "nothing wrong found so far; the full check has not been run"
    end

    # The run checker's own checks that did not pass, with the first rows of each
    def checks
      return [] unless @report

      @report.findings.reject { |finding| NOTHING_TO_SAY.include?(finding["severity"]) }.first(MAX_FINDINGS).map do |finding|
        { check: finding["title"], result: finding["severity"], summary: finding["summary"].to_s.truncate(300),
          rows: Array(finding["rows"]).first(MAX_ROWS).map { |row| Array(finding["columns"]).zip(row).to_h } }
      end
    end

    def not_checked
      notes = []
      notes << "folio-by-folio checks: the full check has not been run" unless stored.key?("causes")
      notes
    end

    # ── Found now ────────────────────────────────────────────────────────────

    def live_findings
      return [] unless @run.run_allocations?

      @live_findings ||= [*unfinished, *replaced, *partial, *unknown_rules, *broken_reads, *rules_changed, *rule_set_changed, *inputs_changed, *market_data]
    end

    def finding(severity, kind, what, **more) = { severity:, kind:, what: }.merge(more.compact)

    def unfinished
      return [] if @run.status == "Success"
      return [finding("check", "running", "The run has not finished, so its entries are incomplete")] if @run.unfinished? && !@run.crashed?

      # "Error in Formula 120: Carry Provision : …" — the rest is program text, so only the formula is named
      sequence = @run.status.to_s[/\AError in Formula (\d+):/, 1]
      formula = sequence && @facts.formulas.find { |candidate| candidate.sequence == sequence.to_i }
      what = formula ? "The run stopped at formula #{formula.sequence}, #{formula.name}. Later formulas wrote nothing, so the period is incomplete" : "The run stopped before it finished, so the period is incomplete"
      [finding("problem", "stopped", what, formula: @facts.formula_ref(formula), folio: stopped_folio, message: StopReason.new(@run.status).words(200).presence, what_to_do: STOPPED)]
    end

    # The engine names the investor it was working on as "… for <name> - <folio>: …" or "… Folio: <folio>: …". Taken only when it is one of the fund's folios
    def stopped_folio
      said = @run.status.to_s
      found = @facts.folios.values.select { |folio| folio.folio_id.present? && said.match?(/(?: - |Folio: )#{Regexp.escape(folio.folio_id)}(?=[\s:,]|\z)/) }
      return unless found.one?

      { investor: CapitalCommitment.where(id: found.first.id).pick(:investor_name), **@facts.folio_ref(found.first.id) }
    end

    # The fund's bills and income of the period that people typed or uploaded: a run shares them out and never makes them
    def typed_entries
      return if @facts.statements_run?

      rows = AccountEntry.where(fund_id: @run.fund_id, reporting_date: @run.start_date..@run.end_date, allocation_run_id: nil, generated: [false, nil], deleted_at: nil)
                         .unscope(:order).group(:name, :entry_type, :cumulative).order(:cumulative, Arel.sql("SUM(amount_cents) DESC"))
                         .pluck(:name, :entry_type, :cumulative, Arel.sql("COUNT(*)"), Arel.sql("SUM(amount_cents)"), Arel.sql("COUNT(import_upload_id)"), Arel.sql("COUNT(capital_commitment_id)"))
      return if rows.empty?

      { note: "Typed or uploaded by people, dated in this period", names: rows.size,
        largest: rows.first(MAX_TYPED).map { |row| typed_entry(*row) } }
    end

    # A balance somebody typed, such as the bank statement's, is an amount as at its day: several of them are never added up
    def typed_entry(name, type, balance, count, cents, uploaded, folios)
      { name:, entry_type: type, entries: count, uploaded: uploaded.nonzero?, for_one_investor: folios.nonzero?, a_balance: balance || nil, amount: (@facts.amount(name, cents) unless balance && count > 1) }.compact
    end

    # A later run of the same dates deletes this run's entries for the formulas it picked. Only when it did: runs
    # limited to other tags build the same period side by side, and one stopped by a check deletes nothing.
    def replaced
      later_ids = AllocationRun.where(fund_id: @run.fund_id, run_allocations: true).where("id > ?", @run.id)
                               .overlapping(@run.start_date, @run.end_date).order(id: :desc).limit(MAX_LATER_RUNS).pluck(:id)
      return [] if later_ids.empty?

      taken_by = AccountEntry.where(fund_id: @run.fund_id, reporting_date: @run.start_date..@run.end_date, allocation_run_id: later_ids,
                                    fund_formula_id: @facts.formulas.map(&:id), deleted_at: nil).maximum(:allocation_run_id)
      return [] unless taken_by

      [finding("check", "replaced", "A later run worked out some or all of the same formulas again, so this run's entries for them were replaced",
               later_run: { id: taken_by, view_link: "/allocation_runs/#{taken_by}" })]
    end

    def partial
      notes = []
      notes << finding("problem", "test_folios", "The fund is set to calculate only a test list of folios, so the others get no entries") if @facts.test_folio_ids
      notes << finding("note", "partial", "Only part of the fund's formulas were picked for this run") if @run.tag_list.present?
      notes << few_folios unless @facts.test_folio_ids
      notes.compact
    end

    # A sample run calculates three folios, and nothing on the run says that it was one
    def few_folios
      reached = @facts.entries.where.not(capital_commitment_id: nil).unscope(:order).distinct.count(:capital_commitment_id)
      return unless reached.between?(1, (@facts.folios.size * FEW) - 1)

      finding("check", "few_folios", "Only #{reached} of #{@facts.folios.size} folios have entries from this run. It may have been a sample run")
    end

    def unknown_rules
      @facts.formulas.reject { |formula| FundFormula::TYPES.include?(formula.rule_type) }.map do |formula|
        finding("problem", "unknown_rule_type", "#{formula.name} has a rule type that is no longer in use, so it produces nothing",
                formula: @facts.formula_ref(formula), formula_id: formula.id)
      end
    end

    def broken_reads
      # Reading something nobody produces may be deliberate (an optional custom field), so it is to be checked
      FundFormulaDependencyGraph.new(@facts.formulas).broken_references.map do |broken|
        field = RunFacts.words(broken.field_name)
        what = broken.reason == :no_producer ? "reads #{field}, which no formula of this run produces" : "reads #{field} before the formula that produces it has run"
        finding(broken.reason == :no_producer ? "note" : "check", "broken_read", "#{broken.formula.name} #{what}",
                formula: @facts.formula_ref(broken.formula), formula_id: broken.formula.id)
      end
    end

    # One finding for all of them: after a tidy-up of the rules there may be fifty
    def rules_changed
      changed = changed_formulas
      return [] if changed.empty?

      [finding("problem", "rule_changed", "#{changed.size} #{'formula'.pluralize(changed.size)} changed after this run, so the figures follow the old rules",
               formulas: changed.first(MAX_ROWS).map { |formula| @facts.formula_ref(formula) }, formula_ids: changed.map(&:id))]
    end

    def changed_formulas = @facts.formulas.select { |formula| @facts.changed_columns.key?(formula.id) }

    # Formulas added since, and formulas that wrote entries in this run and would not be picked today: switched
    # off, deleted, or tagged differently
    def rule_set_changed
      added = @facts.formulas.select { |formula| formula.created_at > @facts.finished_at }
      gone = @facts.written_names.except(nil, *@facts.formulas.map(&:id))
      return [] if added.empty? && gone.empty?

      [finding("check", "formulas_differ", "The fund's formulas are not the ones this run used, so running the period again would give a different set of figures",
               added_since: added.first(MAX_ROWS).map { |formula| @facts.formula_ref(formula) }.presence, added_count: added.size.nonzero?,
               no_longer_picked: gone.values.map(&:first).first(MAX_ROWS).presence, no_longer_picked_count: gone.size.nonzero?)]
    end

    # An edit is not always to a value a rule reads, so this is something to check, not a fault
    def inputs_changed
      edited = EditsSince.new(@run.fund, start_date: @run.start_date, end_date: @run.end_date, since: @facts.finished_at, rules: @facts.formulas.map(&:formula)).call
      return [] if edited.empty?

      [finding("check", "input_changed", "Some of the fund's data was edited after this run. An edit alone doesn't show that a figure would change: which past periods would come out different, and why, is in the check of the fund's formulas (health). If an edit changed a value a formula uses, run the period again", edited:)]
    end

    def market_data
      ready = AllocationRunReadiness.new(fund: @run.fund, entity_id: @run.entity_id, end_date: @run.end_date, n_days: VALUATION_DAYS)
      notes = []
      companies = ready.missing_valuation_companies.to_a
      notes << finding("check", "valuation_missing", "#{companies.size} portfolio companies have no valuation in the #{VALUATION_DAYS} days before the period end", examples: companies.first(MAX_ROWS).map(&:last)) if companies.any?
      rates = ready.missing_fx_rates.to_h.keys
      notes << finding("check", "exchange_rate_missing", "No exchange rate in the #{VALUATION_DAYS} days before the period end", examples: rates.first(MAX_ROWS).map { |from, to| "#{from} to #{to}" }) if rates.any?
      notes
    end

    # ── Found by the stored check ────────────────────────────────────────────

    def stored_findings
      @stored_findings ||= stored.fetch("causes", []).map { |cause| stored_cause(cause) } + possible_duplicates + standing
    end

    def stored_cause(cause)
      folios = cause["folios_affected"].to_i
      common = cause["in_common"]
      why = common && "#{common['what']} is #{common['theirs']} on them#{", and #{common['others']} on most others" if common['others'].present?}"
      finding("check", cause["kind"], "#{cause['formula']} #{WHAT_IS_ODD.fetch(cause['kind'])} for #{folios} #{'folio'.pluralize(folios)}",
              same_at: cause["also_at"].presence, same_at_count: cause["also_at_count"].to_i.nonzero?, compared_with_before: against_before(cause["normal_before"], folios),
              what_they_have_in_common: why, formula_id: cause["formula_id"],
              formula: { sequence: cause["sequence"], name: cause["formula"], view_link: "/fund_formulas/#{cause['formula_id']}" },
              folios: cause["folio_ids"].map { |id| @facts.folio_ref(id) }, folios_affected: folios,
              about: @facts.money(cause["cents"]),
              also_moves: cause["knock_on"].presence, also_moves_count: cause["knock_on_count"])
    end

    # How many of the folios had a normal figure the period before. The rest joined since, or the figure is new,
    # so nothing is known of how they were.
    def against_before(normal, folios)
      return if normal.nil?
      return "there is no earlier figure to compare with" if normal.zero?

      normal == folios ? "this was different in the period before" : "this was different in the period before for #{normal} of them; the others have no earlier figure"
    end

    # Said once, as background: it was so in the period before too
    def standing
      kept = stored["standing"].to_h
      return [] if kept["figures"].to_i.zero?

      [finding("note", "same_as_before", "#{kept['figures']} #{'figure'.pluralize(kept['figures'])} zero, missing or out of line for #{kept['folios']} #{'folio'.pluralize(kept['folios'])}, as in the period before",
               folios: kept["folio_ids"].to_a.map { |id| @facts.folio_ref(id) })]
    end

    def possible_duplicates
      kept = stored["duplicates"].to_h
      examples = kept["examples"].to_a
      return [] if examples.empty?

      [finding("check", "possible_duplicate", "#{kept['count']} possible #{'duplicate'.pluralize(kept['count'])}: the same folio has the same amount more than once from the same source",
               examples: examples.map { |row| @facts.folio_ref(row["commitment_id"]).merge(figure: row["name"], times: row["times"], about: @facts.money(row["cents"])) })]
    end
  end
end
