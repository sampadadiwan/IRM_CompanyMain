module AllocationReview
  # What one figure is over time, for FigureTrace: whether it is added up since the start or read on one date, whether the user's own figure is
  # the running total kept beside it, and the hurdle that a carry rule compares with.
  #
  # A run keeps a running total beside a figure. Beside a balance (cash, value, carry) that total adds up old balances and means nothing:
  # one investor's cash of 2 crore had a running total of 38 (Dec 27, 2026).
  class FigureBasis
    RUNNING_TOTAL = "This is the running total kept beside the figure: it adds up the entry of every period since".freeze
    BALANCE = "The figure is a balance, which is read on one date and never added up. Give the amount of this run".freeze
    # The rule asks for the hurdle in its plain form. Any other form has choices that are not known here
    HURDLE = /\bcapital_commitment\.compute_hurdle\(\s*@end_date\s*\)/

    # @param facts [RunFacts]
    # @param name [String] the figure, as the run spells it
    # @param commitment_id [Integer, nil] one folio; nil for the fund
    def initialize(facts, name, commitment_id)
      @facts = facts
      @name = name
      @commitment_id = commitment_id
    end

    # The figure since the start, for one that is charged or earned period by period; nil for a balance and for one that may be a balance
    def total_since_start
      return unless adds_up?

      total = @facts.total_to(@facts.run.end_date, @name, folio_ids: @commitment_id && [@commitment_id])
      { total: @facts.amount(@name, total), up_to: @facts.date(@facts.run.end_date) } if total
    end

    # @param typed [TypedAmount] the user's own figure
    # @return [Hash, nil] when it is the running total and not the figure
    def running_total(typed)
      cents = entries.where(cumulative: true, reporting_date: @facts.run.end_date).pick(Arel.sql("SUM(amount_cents)"))
      return if cents.nil? || (cents.to_d - typed.cents).abs > typed.tolerance_cents

      since = entries.where(cumulative: false, reporting_date: ..@facts.run.end_date).minimum(:reporting_date)
      { running_total: @facts.amount(@name, cents), adds_up_since: @facts.date(since),
        say: "#{RUNNING_TOTAL} #{@facts.date(since)}. #{adds_up? ? 'The amount of this run is for its own period' : BALANCE}" }
    end

    # The hurdle by CapHive's own calculation, which the rule calls. It is not stored by the run, so it is worked out now
    def hurdle
      return unless @commitment_id && @facts.formula_for(@name)&.formula.to_s.match?(HURDLE)

      commitment = CapitalCommitment.find(@commitment_id)
      # The rate is a setting of the folio's class: without one there is no hurdle to work out
      return if commitment.fund_unit_setting&.json_fields.blank?

      cents = commitment.compute_hurdle(@facts.run.end_date)
      { amount: @facts.money(cents), note: "Worked out now from the payments and the class's hurdle rate, not stored by the run. The rule compares the profit with it" }
    end

    private

    def adds_up? = CapitalAccountNames.adds_up?(@name, @facts.formula_for(@name)&.entry_type)

    # Of the folio, or of all of them: never the fund's own entry, which has the same amount once more
    def entries
      rows = AccountEntry.where(fund_id: @facts.fund.id, name: @name, deleted_at: nil)
      @commitment_id ? rows.where(capital_commitment_id: @commitment_id) : rows.where.not(capital_commitment_id: nil)
    end
  end
end
