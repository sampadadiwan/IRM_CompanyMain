module AllocationReview
  # What the review of one allocation run reads, in one place: its formulas, its folios, its figures by
  # entry name, the period before it, and how amounts and names are written for a reader.
  #
  # "Figure" here means a folio-level entry of the period, not a running total: the same amount is stored
  # again in cumulative rows, so adding those in would count it twice. A name that exists only at fund level
  # falls back to its fund-level entries.
  #
  # Every read of account_entries names the fund, the dates and (but for the two grouped totals) one entry
  # name, so it stays on an index; only narrow columns are read.
  class RunFacts
    # Prefixes of the running totals the engine adds beside a figure
    RUNNING_TOTALS = ["Quarterly", "YTD", "Since Inception"].freeze
    # The columns of a rule that decide its figures; a new description changes nothing
    RULE_COLUMNS = %w[formula rule_type entry_type meta_data sequence enabled roll_up generate_ytd_qtly tag_list rule_for].freeze
    MAX_SIMILAR = 8
    # Left to itself MySQL may read every entry of the fund's period for these
    BY_TYPE = "INDEX(account_entries idx_fund_id_and_entry_type_and_reporting_date)".freeze
    # What an investment's entries hang on
    INVESTMENT_PARENTS = %w[PortfolioInvestment AggregatePortfolioInvestment Investor].freeze
    Folio = Struct.new(:id, :folio_id, :committed_cents, :unit_type, :commitment_date, :feeder_fund_id, keyword_init: true)

    attr_reader :run, :fund

    def initialize(run)
      @run = run
      @fund = run.fund
    end

    # The formulas this run picked, in the order it ran them
    def formulas
      @formulas ||= AllocationFormulaScope.call(fund, rule_for: run.rule_for, tag_list: run.tag_list).without_run_checks.to_a
    end

    # { entry name => the formula that writes it }; the first in sequence when several do. What the run wrote
    # comes first: a rule that splits fund-level entries gives each split the name of the entry it split,
    # which the rule itself does not say.
    def formula_by_name
      @formula_by_name ||= begin
        map = {}
        formulas.each { |formula| written_names.fetch(formula.id, []).each { |name| map[name] ||= formula } }
        formulas.each { |formula| names_of(formula).each { |name| map[name] ||= formula } }
        map
      end
    end

    # { formula id => [names it wrote in this run] }
    def written_names
      @written_names ||= entries.group(:fund_formula_id, :name).pluck(:fund_formula_id, :name).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end

    # The entry name as this run spells it, whatever case it was asked in; nil when it has none like it
    def resolve(name)
      asked = name.to_s.strip
      return asked if formula_by_name.key?(asked)

      same = formula_by_name.keys.select { |known| known.casecmp?(asked) }
      same.first if same.one?
    end

    # Names of this run that share a word with the one asked for, the closest first
    def similar_names(name)
      words = name.to_s.downcase.scan(/[[:alnum:]]{3,}/).map { |word| word.delete_suffix("s") }
      known_names.map { |known| [known, words.count { |word| known.downcase.include?(word) }] }.select { |_, hits| hits.positive? }
                 .sort_by { |known, hits| [-hits, known.size] }.first(MAX_SIMILAR).map(&:first)
    end

    # What this run wrote, and the names its rules give that it did not write
    def known_names = @known_names ||= written_names.values.flatten.union(formula_by_name.keys)

    # The running totals ("Quarterly …") belong to the rule of the figure they total
    def formula_for(name)
      formula_by_name[name] || formula_by_name[self.class.without_prefix(name)]
    end

    # "Quarterly Management Fees" → "Management Fees"
    def self.without_prefix(name) = name.to_s.sub(/\A(?:#{RUNNING_TOTALS.join('|')}) /o, "")

    # { formula id => [its columns changed since the run] }, from the change history; only columns that decide the
    # figure count. A change made afterwards means today's rule is not the one the run followed.
    def changed_columns
      @changed_columns ||= Audited.audit_class.where(auditable_type: "FundFormula", auditable_id: formulas.map(&:id), action: "update")
                                  .where("created_at > ?", finished_at).select(:id, :auditable_id, :audited_changes)
                                  .each_with_object({}) do |audit, changed|
        columns = audit.audited_changes.to_h.keys & RULE_COLUMNS
        changed[audit.auditable_id] = changed.fetch(audit.auditable_id, []) | columns if columns.any?
      end
    end

    def names_of(formula)
      return formula.multiple_entry_prefixed_names if formula.rule_type == "GenerateAccountEntryMultiple"

      listed = formula.meta_data_hash["account_entry_names"].to_s.split(",").map(&:strip).compact_blank if formula.meta_data_hash.present?
      listed.presence || [formula.name]
    end

    # Every folio the engine would load for this run, by id, with the commitment it had at the period end
    def folios
      @folios ||= begin
        scope = CapitalCommitment.where(fund_id: fund.id)
        scope = test_folio_ids ? scope.where(id: test_folio_ids) : scope.where(commitment_date: ..run.end_date)
        scope.pluck(:id, :folio_id, :committed_amount_cents, :unit_type, :commitment_date, :feeder_fund_id)
             .to_h { |values| [values[0], Folio.new(**Folio.members.zip(values).to_h)] }
             .each_value { |folio| folio.committed_cents = folio.committed_cents.to_d - changed_later.fetch(folio.id, 0) }
      end
    end

    # The fund's setting that limits runs to a few test folios, when this run followed it. The setting is today's:
    # a run that wrote for any other folio was made without it.
    def test_folio_ids
      return @test_folio_ids if defined?(@test_folio_ids)

      ids = fund.custom_fields[:sample_commitment_ids_for_allocation].to_s.split(",").map { |id| id.strip.to_i }.reject(&:zero?)
      limited = ids.any? && !entries.where.not(capital_commitment_id: [nil, *ids]).exists?
      @test_folio_ids = limited ? ids : nil
    end

    def entries = period_entries(run.start_date..run.end_date).where(allocation_run_id: run.id)

    # { commitment id => cents } of one name in this run
    def folio_amounts(name)
      entries.not_cumulative.where(name: name).where.not(capital_commitment_id: nil).group(:capital_commitment_id).sum(:amount_cents)
    end

    # { date => cents } of one name's folio-level entries in this run
    def folio_amounts_by_date(name)
      entries.not_cumulative.where(name: name).where.not(capital_commitment_id: nil).group(:reporting_date).sum(:amount_cents)
    end

    # One name's total in this run, or nil when the run wrote no such entry
    def total(name) = total_of(entries.where(name: name))

    # The same over all the runs of a period
    def total_between(dates, name) = total_of(period_entries(dates).where(name: name))

    # { name => cents } of this run's own folio-level figures
    def totals = entries.not_cumulative.where.not(capital_commitment_id: nil).group(:name).sum(:amount_cents)

    # { name => cents } of every folio-level figure dated in a period. Covered by
    # idx_ae_report_fund_cumulative_date, so no account_entries row is read: the period's plain sum, less what a
    # shorter run left on the day it ended (the rows period_entries leaves out), which reads those few days only.
    # @param folio_ids [Array<Integer>, nil] only these commitments, else every folio
    def totals_between(dates, folio_ids: nil)
      (@totals_between ||= {})[[dates, folio_ids]] ||= begin
        plain = AccountEntry.where(fund_id: fund.id, reporting_date: dates, deleted_at: nil).not_cumulative
        totals = of_folios(plain, folio_ids).group(:name).sum(:amount_cents)
        ends = nested_ends(dates)
        if ends.any?
          # Made by a run, on a day a shorter run ended, and not by one of this period's own runs (a NULL run id
          # is not one of them either)
          nested = of_folios(plain.where(reporting_date: ends, generated: true), folio_ids)
          shorter = nested.where(allocation_run_id: nil).or(nested.where.not(allocation_run_id: same_period_runs(dates).select(:id)))
          shorter.group(:name).sum(:amount_cents).each { |name, cents| totals[name] -= cents }
        end
        totals
      end
    end

    def folio_amounts_between(dates, name)
      period_entries(dates).not_cumulative.where(name: name).where.not(capital_commitment_id: nil).group(:capital_commitment_id).sum(:amount_cents)
    end

    # The last finished run before this one's period, of the same kind. "Both" is stored as blank by the Allocate
    # screen and as nothing by a template, so the two are the same kind.
    def previous_run
      return @previous_run if defined?(@previous_run)

      @previous_run = same_kind_runs.where(end_date: ...run.start_date).order(end_date: :desc, id: :desc).first
    end

    # This run's period and the ones before it, newest first, each once however often it was run. A period that
    # overlaps a later one is left out, so no entry is counted in two.
    # @return [Array<Range<Date>>]
    def recent_periods(count)
      earlier = same_kind_runs.where(end_date: ...run.start_date).group(:start_date, :end_date).order(end_date: :desc, start_date: :desc).limit(count * 5).pluck(:start_date, :end_date)
      earlier.each_with_object([run.start_date..run.end_date]) { |(from, to), periods| periods << (from..to) if periods.size < count && to < periods.last.first }
    end

    # The periods that end after this run's, newest first
    # @return [Array<Range<Date>>]
    def later_periods(count)
      same_kind_runs.where("end_date > ?", run.end_date).group(:start_date, :end_date).order(end_date: :desc, start_date: :desc).limit(count)
                    .pluck(:start_date, :end_date).map { |from, to| from..to }
    end

    # { portfolio company id => cents } of one name's folio-level entries; empty when the name is not kept for each
    # investment or company
    def amounts_by_company(dates, name, running: false, folio_ids: nil)
      rows = running ? running_entries(dates, name, folio_ids) : of_folios(period_entries(dates).not_cumulative.where(name: name), folio_ids)
      sums = rows.where(parent_type: INVESTMENT_PARENTS).group(:parent_type, :parent_id).sum(:amount_cents)
      sums.each_with_object({}) do |((type, id), cents), totals|
        # "Investor" is the portfolio company itself
        company = type == "Investor" ? id : companies_of(type)[id]
        totals[company] = totals[company].to_d + cents if company
      end
    end

    # The run that last made a period; nil when none finished
    def run_of(dates) = same_kind_runs.where(start_date: dates.first, end_date: dates.last).order(id: :desc).first

    # The names of the folio-level entries of these kinds in a period
    def names_of_types(dates, types)
      period_entries(dates).optimizer_hints(BY_TYPE).not_cumulative.where(entry_type: types).where.not(capital_commitment_id: nil).unscope(:order).distinct.pluck(:name)
    end

    # [cents or nil] of one name in each of some periods, newest first: its folio-level entries, else its fund-level ones
    def amounts_in(periods, name)
      return [] if periods.empty?

      rows = AccountEntry.where(fund_id: fund.id, reporting_date: periods.map(&:first).min..periods.first.last, deleted_at: nil).not_cumulative.where(name: name)
      folio_by_date = rows.where.not(capital_commitment_id: nil).group(:reporting_date).sum(:amount_cents)
      fund_by_date = rows.where(capital_commitment_id: nil).group(:reporting_date).sum(:amount_cents)
      periods.map do |dates|
        # Two reads for all the periods, and one more only for a period with a shorter run inside it
        next total_between(dates, name) if nested_ends(dates).any? { |day| folio_by_date.key?(day) || fund_by_date.key?(day) }

        # Folio-level, else fund-level, chosen for each period as total_of does: a period kept only at fund level
        # still has its figure when the periods beside it have folios
        amounts = folio_by_date.select { |date, _| dates.cover?(date) }.values.presence || fund_by_date.select { |date, _| dates.cover?(date) }.values
        amounts.sum if amounts.any?
      end
    end

    # [cents or nil] of one folio's entries of a name in each of some periods, newest first. One read for all of them, and one
    # more only for a period with a shorter run inside it
    def folio_amounts_in(periods, name, commitment_id)
      return [] if periods.empty?

      by_date = AccountEntry.where(fund_id: fund.id, capital_commitment_id: commitment_id, reporting_date: periods.map(&:first).min..periods.first.last, deleted_at: nil)
                            .not_cumulative.where(name: name).group(:reporting_date).sum(:amount_cents)
      periods.map do |dates|
        next folio_amounts_between(dates, name)[commitment_id] if nested_ends(dates).any? { |day| by_date.key?(day) }

        amounts = by_date.select { |date, _| dates.cover?(date) }.values
        amounts.sum if amounts.any?
      end
    end

    # The folios' running total of one name as it stood at a period's end, kept for each portfolio company; nil when
    # there is none
    def running_total(dates, name, folio_ids: nil) = running_entries(dates, name, folio_ids).pick(Arel.sql("SUM(amount_cents)"))

    # { commitment id => cents } of the same
    def running_total_by_folio(dates, name) = running_entries(dates, name).group(:capital_commitment_id).sum(:amount_cents)

    # Everything of one name up to a day, over the folios; nil when there is none
    def total_to(day, name, folio_ids: nil)
      of_folios(period_entries(..day).not_cumulative.where(name: name), folio_ids).pick(Arel.sql("SUM(amount_cents)"))
    end

    # Making the financial statements also stores a run, dated on the last day only. It is not a period's allocation.
    def self.without_statements(runs)
      runs.where("allocation_runs.tag_list IS NULL OR allocation_runs.tag_list <> ?", FundFormula::FINANCIAL_STATEMENTS_TAG)
    end

    def statements_run? = run.tag_list == FundFormula::FINANCIAL_STATEMENTS_TAG

    # When the run wrote its last entry: the nearest thing to when it ended, and later than its start when the same
    # run was repeated. A run that wrote nothing counts from when it was started.
    # Never earlier than its start: the entries' time is written by MySQL's own clock, and where that keeps another time zone
    # than the app (5h30 on a developer's machine) every run looked finished before it began, and its rules as changed since.
    def finished_at
      @finished_at ||= [AccountEntry.where(fund_id: fund.id, allocation_run_id: run.id).reorder(id: :desc).limit(1).pick(:created_at), run.created_at].compact.max
    end

    # ── Units ────────────────────────────────────────────────────────────────

    # A percentage rule stores the percentage itself, not cents
    def percentage?(name) = formula_for(name)&.rule_type == "Percentage"

    # How many stored units make one of the currency's: 100 paise to a rupee, 1 for yen
    def subunit = @subunit ||= Money::Currency.new(fund.currency).subunit_to_unit

    # A change smaller than this is rounding: one unit of currency, or a thousandth of a percentage point
    def rounding(name) = percentage?(name) ? BigDecimal("0.001") : subunit

    # ── Words ────────────────────────────────────────────────────────────────

    def money(cents) = cents.nil? ? nil : Money.new(cents.to_d.round, fund.currency).format

    # An entry's amount in its own kind: a percentage rule stores the percentage itself
    def amount(name, cents)
      return nil if cents.nil?
      return self.class.percent(cents) if percentage?(name)

      money(cents)
    end

    def self.percent(number) = "#{number.to_d.round(6).to_s('F').sub(/\.?0+\z/, '')}%"

    # A technical name as a reader would say it: "fee_rate_pct" → "Fee rate pct"
    def self.words(text) = text.to_s.delete("@`").tr("_", " ").squish.upcase_first

    def formula_ref(formula)
      formula && { sequence: formula.sequence, name: formula.name, view_link: "/fund_formulas/#{formula.id}" }
    end

    def folio_ref(commitment_id)
      folio = folios[commitment_id]
      { folio: folio&.folio_id || commitment_id.to_s, view_link: "/capital_commitments/#{commitment_id}" }
    end

    def date(value) = value && I18n.l(value.to_date)

    private

    def running_entries(dates, name, folio_ids = nil)
      of_folios(period_entries(dates.last..dates.last).where(cumulative: true, name: name, parent_type: "Investor"), folio_ids)
    end

    def of_folios(rows, folio_ids) = folio_ids ? rows.where(capital_commitment_id: folio_ids) : rows.where.not(capital_commitment_id: nil)

    # { investment id => portfolio company id }
    def companies_of(type)
      (@companies_of ||= {})[type] ||= type.constantize.where(fund_id: fund.id).unscope(:order).pluck(:id, :portfolio_company_id).to_h
    end

    # The fund's finished runs of this run's kind
    def same_kind_runs
      runs = AllocationRun.where(fund_id: fund.id, run_allocations: true, rule_for: run.rule_for.presence || [nil, ""]).successful
      statements_run? ? runs.where(tag_list: FundFormula::FINANCIAL_STATEMENTS_TAG) : self.class.without_statements(runs)
    end

    # { commitment id => cents } added to the commitment after the period end (top-ups, transfers, exchange rates):
    # the folio did not have them yet, so a past period is never measured against them
    def changed_later
      @changed_later ||= CommitmentAdjustment.where(fund_id: fund.id, adjustment_type: CommitmentAdjustmentShared::ADJUST_COMMITMENT_TYPES)
                                             .where("as_of > ?", run.end_date).group(:capital_commitment_id).sum(:amount_cents)
    end

    # Folio-level entries, else fund-level ones, else a running total as it stood last. Never two of them: the
    # same amount is stored again at each level.
    def total_of(scope)
      folio = scope.not_cumulative.where.not(capital_commitment_id: nil)
      fund_level = scope.not_cumulative.where(capital_commitment_id: nil)
      [folio, fund_level].each { |rows| return rows.sum(:amount_cents) if rows.exists? }

      last_date = scope.where(capital_commitment_id: nil).maximum(:reporting_date)
      last_date && scope.where(capital_commitment_id: nil, reporting_date: last_date).sum(:amount_cents)
    end

    def period_entries(dates)
      entries = AccountEntry.where(fund_id: fund.id, reporting_date: dates, deleted_at: nil)
      ends = nested_ends(dates)
      return entries if ends.empty?

      # A run to 8 June leaves its balances inside the period of the run to 30 June. Adding both up would double
      # them, so on the day a shorter run ended only this period's own runs and people's entries count.
      own = same_period_runs(dates).select(:id)
      # generated is NULL on some uploaded rows: those are people's entries too
      entries.where.not(reporting_date: ends).or(entries.where(allocation_run_id: own)).or(entries.where(generated: [false, nil]))
    end

    # The days inside a period on which a shorter run ended
    def nested_ends(dates)
      return [] unless dates.begin && dates.end

      (@nested_ends ||= {})[dates] ||= run_ends.select { |day| day >= dates.begin && day < dates.end }
    end

    def run_ends = @run_ends ||= AllocationRun.where(fund_id: fund.id, run_allocations: true).successful.distinct.pluck(:end_date)
    def same_period_runs(dates) = AllocationRun.where(fund_id: fund.id, start_date: dates.begin, end_date: dates.end)
  end
end
