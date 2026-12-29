# frozen_string_literal: true

# The records and rules behind a ratio's components, for one rebuild: what "paid in", "distributions", "Cash In Hand"
# and the rest are made of, read the way the engine's calculator reads them (fund, folio, or the investor's folios
# together).
#
# FP-G8: the calculators expose the scopes they sum (collected_remittances, completed_distribution_payments,
# value_entry_scope / value_entries, committed_commitments, formula_entries), the paid-in date column
# (paid_in_date_column) and the distribution basis (distribution_amount_sql / distribution_cents_of), and the relations
# below are those, not copies. So for paid in, distributions, entries and commitments the records' total and the
# calculator's figure read the same scope and a tie check against it cannot catch a drift on its own. What can drift is
# the left-out sets, which this class still builds itself (the opposite conditions of the same rule). The closure
# check (paid_in_closure, distributions_closure) guards them: the figure plus every left-out set must add up to every
# remittance (or distribution payment) of the level, and a gap shows as `ties: false` (R9, E36).
#
# Read-only: nothing here writes. Callers run it inside RatioRebuild.read_only.
#
# Worked examples H17, H19, E28, E29 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class RatioParts
    # Columns of an account entry a line needs, for the many-row reads (the investor's folios at KYC level); the table
    # has wide columns (json_fields, notes, explanation) that dominate per-row memory (CLAUDE.md: large-table rules)
    ENTRY_COLUMNS = %i[id name reporting_date amount_cents capital_commitment_id folio_id].freeze

    attr_reader :result, :calc, :fund, :commitment, :end_date, :level

    # @param result [RatioRebuild::Result] a rebuilt result (it carries the calculator)
    def initialize(result)
      @result = result
      @calc = result.calc
      @fund = result.fund
      @commitment = result.commitment
      @end_date = result.end_date.to_date
      @level = result.level
    end

    def fund_level? = level == :fund

    def kyc_level? = level == :kyc

    # Multiples are worked out from the fund's currency sums (G5); only an IRR uses tracking amounts
    def tracking? = result.tracking_currency.present?

    # The currency the ratio's flows are in
    def flow_currency = tracking? ? fund.tracking_currency : fund.currency

    # The date column paid in is cut on: the fund counts a remittance by the date it was paid, a folio by the call's
    # remittance date (plan §1 key concepts). FP-G8 / review finding 1: read from the calculator, not repeated here
    delegate :paid_in_date_column, to: :calc

    # All of an investor's folios in the fund, when the ratio is at KYC level
    def kyc_commitment_ids
      fund.capital_commitments.where(investor_kyc_id: commitment.investor_kyc_id).select(:id)
    end

    # --- paid in (collected_cents) --------------------------------------------------------------------------

    # FP-G8: the calculator's own scope for collected_cents: verified remittances, dated on or before the ratio date
    # @return [ActiveRecord::Relation<CapitalRemittance>]
    def paid_in
      calc.collected_remittances.unscope(:order)
    end

    # What looks like paid in but the rule leaves out (E28): unverified remittances with a collected amount, and
    # verified ones dated after the ratio date
    # @return [Hash{Symbol => ActiveRecord::Relation}]
    def paid_in_left_out
      column = paid_in_date_column
      base = paid_in_base.unscope(:order).where.not(collected_amount_cents: 0)
      # Round-2 finding 6: a NULL verified flag counts as not verified (the scope's `verified = true` leaves it out), so
      # it falls in this bucket rather than in neither
      { not_verified: base.where(not_verified_sql).where(column => ..end_date),
        after_date: base.verified.where(column => (end_date + 1)..) }
    end

    # Count and collected cents of BOTH left-out sets in one grouped query (the same rows as paid_in_left_out's two
    # relations), where each used to cost a query of its own
    # @return [Hash{Symbol => Array(Integer, Numeric)}] { not_verified: [count, cents], after_date: [count, cents] }
    def paid_in_left_out_stats
      @paid_in_left_out_stats ||= begin
        column = "capital_remittances.#{paid_in_date_column}"
        unverified = "#{not_verified_sql} AND #{column} <= #{quote(end_date)}"
        later = "capital_remittances.verified = #{quote(true)} AND #{column} > #{quote(end_date)}"
        row = paid_in_base.unscope(:order).where.not(collected_amount_cents: 0).where("(#{unverified}) OR (#{later})")
                          .pick(*conditional_stats(unverified, later, "capital_remittances.collected_amount_cents"))
        { not_verified: row.first(2), after_date: row.last(2) }
      end
    end

    # Review finding 1: the closure check for paid in. The figure, plus the two left-out sets, plus the remittances no left-out
    # line names on purpose (no date at all, or unverified and dated after the ratio date), must add up to every
    # remittance of the level with a collected amount. A gap means the left-out rule has drifted from the calculator's
    # (a date column or a verified rule one side changed): the records between them are neither counted nor listed.
    # @return [Numeric] the gap in cents (0 when it closes)
    def paid_in_closure_gap
      @paid_in_closure_gap ||= begin
        column = "capital_remittances.#{paid_in_date_column}"
        unnamed = "#{column} IS NULL OR (#{not_verified_sql} AND #{column} > #{quote(end_date)})"
        everything, unlisted = paid_in_base.unscope(:order).where.not(collected_amount_cents: 0)
                                           .pick(Arel.sql("COALESCE(SUM(capital_remittances.collected_amount_cents), 0)"),
                                                 Arel.sql("COALESCE(SUM(CASE WHEN #{unnamed} THEN capital_remittances.collected_amount_cents ELSE 0 END), 0)"))
        stats = paid_in_left_out_stats
        everything - unlisted - collected_cents - stats[:not_verified].last - stats[:after_date].last
      end
    end

    # Round-2 finding 6 — NULL flag = false, so the closure checks never lose a row with an unset flag
    def not_verified_sql = "COALESCE(capital_remittances.verified, #{quote(false)}) = #{quote(false)}"

    def not_completed_sql = "COALESCE(capital_distribution_payments.completed, #{quote(false)}) = #{quote(false)}"

    # --- distributions (distribution_cents) -----------------------------------------------------------------

    # FP-G8: the calculator's own scope for distribution_cents: payments marked completed, dated on or before the ratio date
    # @return [ActiveRecord::Relation<CapitalDistributionPayment>]
    def distributions
      calc.completed_distribution_payments.unscope(:order)
    end

    # E29 — payments not marked completed (dated on or before), and completed ones dated after
    def distributions_left_out
      base = distribution_base.unscope(:order)
      # Round-2 finding 6: a NULL completed flag counts as not completed
      { not_completed: base.where(not_completed_sql).where(payment_date: ..end_date),
        after_date: base.completed.where(payment_date: (end_date + 1)..) }
    end

    # The earliest payment not marked completed (dated on or before the ratio date): the one to open first (E2)
    # @return [Integer, nil] its id
    def distribution_base_pending_first
      distributions_left_out.fetch(:not_completed).order(:payment_date, :id).pick(:id)
    end

    # Review finding 1: the closure check for distributions: the figure, plus the two left-out sets, plus the payments no
    # left-out line names on purpose (no payment date, or not completed and dated after), must add up to every payment
    # of the level, on the calculator's own basis.
    # @return [Numeric] the gap in cents (0 when it closes)
    def distributions_closure_gap
      @distributions_closure_gap ||= begin
        unnamed = "capital_distribution_payments.payment_date IS NULL OR (#{not_completed_sql} AND capital_distribution_payments.payment_date > #{quote(end_date)})"
        amount = calc.distribution_amount_sql
        everything, unlisted = distribution_base.unscope(:order)
                                                .pick(Arel.sql("COALESCE(SUM(#{amount}), 0)"), Arel.sql("COALESCE(SUM(CASE WHEN #{unnamed} THEN #{amount} ELSE 0 END), 0)"))
        stats = distribution_left_out_stats
        everything - unlisted - distribution_cents - stats[:not_completed].last - stats[:after_date].last
      end
    end

    # Count and cents (this level's basis) of BOTH left-out sets of distribution payments in one grouped query
    # @return [Hash{Symbol => Array(Integer, Numeric)}] { not_completed: [count, cents], after_date: [count, cents] }
    def distribution_left_out_stats
      @distribution_left_out_stats ||= begin
        pending = "#{not_completed_sql} AND capital_distribution_payments.payment_date <= #{quote(end_date)}"
        later = "capital_distribution_payments.completed = #{quote(true)} AND capital_distribution_payments.payment_date > #{quote(end_date)}"
        row = distribution_base.unscope(:order).where("(#{pending}) OR (#{later})").pick(*conditional_stats(pending, later, calc.distribution_amount_sql))
        { not_completed: row.first(2), after_date: row.last(2) }
      end
    end

    # The cents a set of distribution payments counts for: the fund's DPI and TVPI take gross less reinvested, a folio's
    # take net payable (fund_portfolio_calcs.rb:35-38, capital_commitment_calcs.rb:51-54)
    # @return [Integer]
    def distribution_cents_of(relation)
      if fund_level?
        gross, reinvested = relation.pick(Arel.sql("COALESCE(SUM(gross_payable_cents), 0)"), Arel.sql("COALESCE(SUM(reinvestment_with_fees_cents), 0)"))
        gross - reinvested
      else
        relation.sum(:net_payable_cents)
      end
    end

    # Count and the collected cents of a set of remittances (for a left_out line)
    # @return [Array(Integer, Numeric)]
    def remittance_stats(relation)
      relation.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(collected_amount_cents), 0)"))
    end

    # Count and the cents (this level's basis) of a set of distribution payments
    # @return [Array(Integer, Numeric)]
    def distribution_stats(relation)
      if fund_level?
        count, gross, reinvested = relation.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(gross_payable_cents), 0)"), Arel.sql("COALESCE(SUM(reinvestment_with_fees_cents), 0)"))
        [count, gross - reinvested]
      else
        relation.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(net_payable_cents), 0)"))
      end
    end

    # --- the entries that make up a value (Cash In Hand, Net Current Assets, Portfolio FMV) -----------------

    # The entries the calculator picks for one name: the latest on or before the date (the fund's, the folio's, or one
    # per folio of the investor). FP-G8: read through the calculator's own value_entry / value_entries.
    # @return [Array<AccountEntry>]
    def entry_picks(name)
      case level
      when :fund, :folio
        [calc.value_entry(name)]
      else
        calc.value_entries(name).select(*ENTRY_COLUMNS).to_a
      end.compact
    end

    # Later-dated entries of the same name, which the rule leaves out (count and cents), by the indexed
    # fund_id + name + reporting_date (CLAUDE.md: account_entries)
    # @return [Array(Integer, Numeric)] count and cents
    def entries_after_date(name)
      scope = AccountEntry.where(fund_id: fund.id, name:, reporting_date: (end_date + 1)..).unscope(:order)
      scope = case level
              when :fund then scope.where(capital_commitment_id: nil)
              when :folio then scope.where(capital_commitment_id: commitment.id, cumulative: false)
              else scope.where(capital_commitment_id: kyc_commitment_ids, cumulative: false)
              end
      scope.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(amount_cents), 0)"))
    end

    # E22 — the words that mark a fund formula as probably meant to be this entry (the calculators read the exact names
    # only: "Portfolio FMV", "Cash In Hand", "Net Current Assets"; capital_commitment_calcs.rb:15-37).
    # Each entry is a list of alternatives; an alternative is a list of LIKE patterns that must all match. A lone
    # "%Portfolio%" or "%Cash%" is left out on purpose: it drags in "Portfolio Bought/Sold" and "non cash" formulas
    SIMILAR_NAME_LIKE = {
      "Portfolio FMV" => [["%FMV%"], ["%Fair Market Value%"], ["%Portfolio%", "%Value%"], ["%Portfolio%", "%Valuation%"]],
      # B5c review 5: plus the bare name "Cash" (no wildcards = an exact, case-insensitive match; "Cash master" is not it)
      "Cash In Hand" => [["%Cash In Hand%"], ["%Cash Balance%"], ["%Cash At Bank%"], ["%Cash And Bank%"], ["Cash"]],
      "Net Current Assets" => [["%Current Asset%"], ["%NCA%"]]
    }.freeze

    # The fund's formulas (their names are the entries they write) that look like `entry_name` but are not it. One
    # method for the assistant (#similar_names) and the Compute Ratios warning (FundsController), so they cannot drift.
    # @param fund [Fund]
    # @param entry_name [String] one of SIMILAR_NAME_LIKE's keys
    # @return [Array<String>]
    def self.similar_names_for(fund, entry_name)
      alternatives = SIMILAR_NAME_LIKE.fetch(entry_name, [])
      return [] if alternatives.empty?

      # (a AND b) OR (c) ..., values bound
      clause = alternatives.map { |all| "(#{all.map { 'fund_formulas.name LIKE ?' }.join(' AND ')})" }.join(" OR ")
      fund.fund_formulas.unscope(:order).where(clause, *alternatives.flatten).where.not(name: entry_name).distinct.order(:name).limit(10).pluck(:name)
    end

    # The fund's formulas that look like `entry_name` but are not it
    # @param entry_name [String] one of SIMILAR_NAME_LIKE's keys
    # @return [Array<String>]
    def similar_names(entry_name)
      self.class.similar_names_for(fund, entry_name)
    end

    # --- committed (committed_cents, fund only) -------------------------------------------------------------

    # FP-G8: the commitments FundPortfolioCalcs#committed_cents adds up
    def commitments
      calc.committed_commitments.unscope(:order)
    end

    # --- the engine's own figures, read from the calculator -------------------------------------------------

    delegate :collected_cents, to: :calc

    delegate :distribution_cents, to: :calc

    delegate :fmv_cents, to: :calc

    delegate :cash_in_hand_cents, to: :calc

    delegate :net_current_assets_cents, to: :calc

    # The part of net_current_assets_cents that comes from the fund's loans, not from an entry: 0 for a folio or an
    # investor, and for a fund without a closed loan period (debt funds, H69)
    def loan_interest_cents = calc.respond_to?(:loan_interest_cents) ? calc.loan_interest_cents : 0

    delegate :committed_cents, to: :calc

    # --- ratio formulas -------------------------------------------------------------------------------------

    # RatioFormula#ratio code each base ratio is adjusted under (Paid In to Committed Capital is "PIC")
    FORMULA_CODES = {
      xirr: "XIRR", gross_irr: "Gross Portfolio IRR", moic: "MOIC", rvpi: "RVPI", dpi: "DPI", tvpi: "TVPI",
      pic: "PIC", value_to_cost: "Portfolio Value to Cost"
    }.freeze

    CASH_FLOW_ACTIONS = %w[add_cashflow reduce_cashflow].freeze
    STATIC_ACTIONS = %w[add_numerator reduce_numerator add_denominator reduce_denominator].freeze

    # The formulas the engine applies to this ratio (fund_ratio_calcs.rb apply_formula_cashflows and
    # apply_static_formulas): same ratio code, action family, label and level
    # @return [Array<RatioFormula>]
    def formulas
      base = result.base
      actions = %i[xirr gross_irr].include?(base) ? CASH_FLOW_ACTIONS : STATIC_ACTIONS
      # Built exactly as the engine builds it (same SQL), so its own read of the formulas answers this one
      @formulas ||= begin
        scope = calc.ratio_formulas.where(action: actions, ratio: FORMULA_CODES[base], label: result.label)
        # gross_portfolio_irr always asks for the Fund level; the others for the calculator's own level
        formula_level = base == :gross_irr ? "Fund" : calc.ratio_formula_level
        scope = scope.where(level: formula_level) if formula_level.present?
        scope.to_a.sort_by(&:id)
      end
    end

    # The account entries a formula sums, exactly as the engine reads them (FP-G8: the calculator's public formula_entries)
    # @return [Array<AccountEntry>]
    delegate :formula_entries, to: :calc

    # The sign a formula's entries carry in the ratio (+1 adds, -1 reduces)
    def formula_sign(formula)
      %w[add_cashflow add_numerator add_denominator].include?(formula.action) ? 1 : -1
    end

    # Which side of a multiple a formula changes
    def formula_side(formula)
      return :cash_flow if CASH_FLOW_ACTIONS.include?(formula.action)

      formula.action.end_with?("numerator") ? :numerator : :denominator
    end

    # The folio's (or fund's, or investor's) remittances before any rule is applied: what the left-out sets and
    # FolioVsFund's straddling check start from
    def paid_in_base
      case level
      when :fund then fund.capital_remittances
      when :folio then commitment.capital_remittances
      else fund.capital_remittances.where(capital_commitment_id: kyc_commitment_ids)
      end
    end

    private

    def quote(value) = ActiveRecord::Base.connection.quote(value)

    # COUNT and SUM of two conditions in one pass: [count_a, sum_a, count_b, sum_b]
    def conditional_stats(first, second, amount)
      [first, second].flat_map do |condition|
        [Arel.sql("COUNT(CASE WHEN #{condition} THEN 1 END)"), Arel.sql("COALESCE(SUM(CASE WHEN #{condition} THEN #{amount} ELSE 0 END), 0)")]
      end
    end

    def distribution_base
      case level
      when :fund then fund.capital_distribution_payments
      when :folio then commitment.capital_distribution_payments
      else fund.capital_distribution_payments.where(capital_commitment_id: kyc_commitment_ids)
      end
    end
  end
end
