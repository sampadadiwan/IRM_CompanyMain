module AllocationReview
  # Two periods side by side: what each figure was in both, what was added in between, and which rules were edited
  # between their runs.
  class MoveWindow
    include EntryNames

    attr_reader :before, :after

    # @param before [Range<Date>] the earlier period
    # @param after [Range<Date>] the later one, not always the next: a period without the figure is passed over
    def initialize(facts, before:, after:)
      @facts = facts
      @before = before
      @after = after
    end

    # How much a name moved by one of the measures of MoveInputs
    def moved(name, measure)
      return added_totals[key(name)].to_d if measure == :added

      was, now = both(name, measure)
      now.to_d - was.to_d
    end

    # What a name was in both periods, its running total or its own figure
    def both(name, measure = :change)
      return [befores[key(name)], afters[key(name)]] unless measure == :running

      (@running ||= {})[key(name)] ||= [before, after].map { |dates| @facts.running_total(dates, name) }
    end

    def change(name) = moved(name, :change)

    # Days in each period, for a figure charged by the day
    def days = { before: (before.last - before.first).to_i + 1, after: (after.last - after.first).to_i + 1 }

    # The days a record must be dated in to count in the later period and not in the earlier one
    def dates = (before.last + 1)..after.last

    # The names of the entries of these kinds ("Expense") in the later period
    def names_of_types(types)
      return [] if types.empty?

      @names_of_types ||= {}
      @names_of_types[types.sort] ||= @facts.names_of_types(dates, types)
    end

    # Why a total that starts again fell: a new financial year, or a new quarter, began in between
    def restarted(name)
      year = @facts.fund.start_of_financial_year_date(after.last)
      return "This total starts again each financial year, and a new one began between the two periods" if name.start_with?("YTD ") && dates.cover?(year)

      "This total starts again each quarter, and a new one began between the two periods" if name.start_with?("Quarterly ") && dates.cover?(after.last.beginning_of_quarter)
    end

    # When the earlier period was last made; nil when no run says
    def before_run_at = @before_run_at ||= @facts.run_of(before)&.created_at
    def after_run_at = @after_run_at ||= @facts.run_of(after)&.created_at

    # "Added" or "edited" between the two runs, with the date
    def rule_change(formula)
      return nil unless before_run_at && after_run_at
      return "Added on #{@facts.date(formula.created_at)}, between the two runs" if formula.created_at.between?(before_run_at, after_run_at)

      edited = edits_between("FundFormula", [formula.id]).find { |audit| audit.audited_changes.to_h.keys.intersect?(RunFacts::RULE_COLUMNS) }
      edited && "Edited on #{@facts.date(edited.created_at)}, between the two runs"
    end

    # The change history of some records between the two runs, oldest first
    def edits_between(type, ids)
      return [] unless before_run_at && after_run_at

      Audited.audit_class.where(auditable_type: type, auditable_id: ids, action: "update", created_at: before_run_at..after_run_at)
             .reorder(:id).select(:id, :auditable_id, :audited_changes, :created_at).limit(200).to_a
    end

    private

    def befores = @befores ||= noted(@facts.totals_between(before))
    def afters = @afters ||= noted(@facts.totals_between(after))
    def added_totals = @added_totals ||= dates == after ? afters : noted(@facts.totals_between(dates))
    def read_names = [befores, afters, added_totals]
  end
end
