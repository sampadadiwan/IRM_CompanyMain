module AllocationReview
  # Why a user's figure differs from a run's total: tries the usual reasons one by one and says which fit.
  #
  #   S = the run's total, U = the user's figure, gap = S - U
  #
  # Only natural groups of folios are tried (joined during the period, one unit type, through a feeder fund).
  # With enough folios some arbitrary set always adds up to the gap, which would explain nothing. Two reasons
  # are combined only when both are about folios, they do not overlap, and the figure was typed exactly.
  class GapMatcher
    Candidate = Struct.new(:reason, :explains, :folio_ids, :assumes, :kind, keyword_init: true)

    # How the user's sheet may divide the year differently from the run. The year is what the days are divided by,
    # so a shorter year gives a larger figure: fee × 90/360 is the run's fee × 90/365 times 365/360.
    DAY_COUNTS = { "a 360-day year, where the run uses 365 days" => Rational(365, 360), "a 365-day year, where the run uses 360 days" => Rational(360, 365),
                   "a 365-day year, where the run uses 366 days" => Rational(366, 365), "a 366-day year, where the run uses 365 days" => Rational(365, 366) }.freeze
    # The same rule over a different stretch of time, or with or without tax
    MULTIPLES = { "is four times the run's: a whole year, where the run has one quarter" => 4, "is a quarter of the run's: one quarter, where the run has a whole year" => Rational(1, 4),
                  "is twelve times the run's: a whole year, where the run has one month" => 12, "is a twelfth of the run's: one month, where the run has a whole year" => Rational(1, 12),
                  "is three times the run's: a quarter, where the run has one month" => 3, "is a third of the run's: one month, where the run has a quarter" => Rational(1, 3),
                  "is twice the run's: half a year against a quarter, or the amount counted twice" => 2, "is half the run's" => Rational(1, 2),
                  "includes 18% GST, which the run's does not" => Rational(118, 100), "leaves out 18% GST, which the run's includes" => Rational(100, 118),
                  "is ten times the run's: one zero more" => 10, "is a tenth of the run's: one zero fewer" => Rational(1, 10) }.freeze
    # The same amount, written in a larger unit
    UNITS = { "thousands" => 1_000, "lakhs" => 100_000, "millions" => 1_000_000, "crores" => 10_000_000 }.freeze
    # How far off the user's figure may be once both are in one unit
    SAME_AMOUNT = BigDecimal("0.005")
    # How many records of one amount are read (GapRecords)
    MANY = 50
    # A reason must account for nearly all of the gap. With a rounded figure, being within the rounding is not
    # enough: there almost any small reason brings the rest under it.
    MAX_LEFT = BigDecimal("0.1")
    # A folio is charged like the rest when its rate is this close to the usual one
    SAME_RATE = BigDecimal("0.01")

    # @param amounts [Hash] { commitment id => cents } behind the total
    # @param siblings [Hash] { "Quarterly Management Fees" => cents } the same figure over other windows
    def initialize(facts, name:, system_cents:, typed:, amounts: {}, siblings: {})
      @facts = facts
      @name = name
      @system = system_cents.to_d
      @typed = typed
      @amounts = amounts.slice(*facts.folios.keys)
      @siblings = siblings
    end

    def gap = @system - @typed.cents

    # The unit the user's figure is written in, when that is the whole difference; nil otherwise
    def written_in
      return nil if @typed.cents.zero?

      UNITS.find { |_, size| (((@system / size) - @typed.cents) / @typed.cents).abs <= SAME_AMOUNT }&.first
    end

    # @return [Array<Hash>] the reasons that fit, each with what is left unexplained; empty when none does
    def call
      return [] if gap.abs <= @typed.tolerance_cents

      single = candidates.map { |candidate| describe([candidate]) }.select { |found| found[:fits] }
      single.presence || pairs
    end

    private

    def candidates
      @candidates ||= [*whole_total, *folio_groups].reject { |candidate| candidate.explains.zero? }
    end

    def pairs
      return [] if @typed.rounded?

      groups = candidates.select { |candidate| candidate.kind == :folios }
      groups.combination(2).reject { |a, b| a.folio_ids.intersect?(b.folio_ids) }.map { |pair| describe(pair) }.select { |found| found[:fits] }
    end

    def describe(parts)
      left = gap - parts.sum(&:explains)
      { fits: left.abs <= @typed.tolerance_cents && left.abs <= gap.abs * MAX_LEFT, unexplained: @facts.amount(@name, left),
        reasons: parts.map do |part|
          { reason: part.reason, explains: @facts.amount(@name, part.explains), only_if: part.assumes,
            folios: part.folio_ids&.first(5)&.map { |id| @facts.folio_ref(id) }, folios_count: part.folio_ids&.size }.compact
        end }
    end

    # Reasons about the total as a whole
    def whole_total
      list = [Candidate.new(reason: "Your figure has the opposite sign", explains: @system * 2, kind: :total)]
      @siblings.each { |name, cents| list << Candidate.new(reason: "Your figure matches #{name}, which covers a different period", explains: @system - cents.to_d, kind: :total) }
      MULTIPLES.each { |words, ratio| list << Candidate.new(reason: "Your figure #{words}", explains: @system - (@system * ratio.to_r), kind: :total) }
      DAY_COUNTS.each do |words, ratio|
        list << Candidate.new(reason: "Your figure uses #{words}", explains: @system - (@system * ratio.to_r), assumes: "the rule charges by the day", kind: :total)
      end
      list
    end

    def folio_groups
      [*joined_in_period, *commitment_changed, *by_unit_type, *feeders]
    end

    def joined_in_period
      ids = @amounts.keys.select { |id| joined_late?(id) }
      return [] if ids.empty?

      full = ids.select { |id| charged_like_the_rest?(id) }
      list = [group("Your figure leaves out folios that joined during the period", ids)]
      if full.any?
        # What each would be if charged only from the day it joined
        saved = full.sum { |id| @amounts[id].to_d * (1 - share_of_period(@facts.folios[id].commitment_date)) }
        list << Candidate.new(reason: "Your figure charges folios that joined during the period only from their joining date; the run charges them for the whole period",
                              explains: saved, folio_ids: full, assumes: "the amount follows the committed amount and the days", kind: :folios)
      end
      list
    end

    # The run uses the commitment at the period end; a sheet may charge an increase only from its date
    def commitment_changed
      changes = CommitmentAdjustment.where(fund_id: @facts.fund.id, capital_commitment_id: @amounts.keys, as_of: (@facts.run.start_date + 1)..@facts.run.end_date,
                                           adjustment_type: CommitmentAdjustmentShared::ADJUST_COMMITMENT_TYPES)
                                    .pluck(:capital_commitment_id, :as_of, :amount_cents).group_by(&:first)
      changes.select! { |id, _| charged_like_the_rest?(id) && !joined_late?(id) }
      return [] if changes.empty?

      from_date = changes.sum { |id, rows| rows.sum { |_, as_of, cents| part_of(id, cents) * (1 - share_of_period(as_of)) } }
      ignored = changes.sum { |id, rows| rows.sum { |_, _, cents| part_of(id, cents) } }
      assumes = "the amount follows the committed amount and the days"
      [Candidate.new(reason: "Your figure charges a change in commitment only from its date; the run uses the commitment at the period end for the whole period",
                     explains: from_date, folio_ids: changes.keys, assumes:, kind: :folios),
       Candidate.new(reason: "Your figure leaves out changes in commitment made during the period", explains: ignored, folio_ids: changes.keys,
                     assumes: "the amount follows the committed amount", kind: :folios)]
    end

    def by_unit_type
      types = @amounts.keys.group_by { |id| @facts.folios[id].unit_type.presence }
      return [] if types.size < 2

      types.map { |type, ids| group("Your figure leaves out #{type || 'folios with no unit type'}", ids) }
    end

    def feeders
      ids = @amounts.keys.select { |id| @facts.folios[id].feeder_fund_id }
      ids.any? ? [group("Your figure leaves out folios that invest through a feeder fund", ids)] : []
    end

    def group(reason, ids)
      Candidate.new(reason:, explains: ids.sum { |id| @amounts[id].to_d }, folio_ids: ids, kind: :folios)
    end

    # The part of a folio's amount that comes from this much of its commitment
    def part_of(id, commitment_cents) = @amounts[id].to_d * commitment_cents.to_d / @facts.folios[id].committed_cents.to_d

    def joined_late?(id)
      joined = @facts.folios[id].commitment_date
      joined.present? && joined > @facts.run.start_date
    end

    # From that day to the period end, as a share of the period
    def share_of_period(date)
      days = (@facts.run.end_date - @facts.run.start_date).to_i + 1
      BigDecimal((@facts.run.end_date - date).to_i + 1) / days
    end

    def charged_like_the_rest?(id)
      rate = rates[id]
      rate.present? && usual_rate.present? && usual_rate.nonzero? && ((rate - usual_rate) / usual_rate).abs <= SAME_RATE
    end

    def rates
      @rates ||= @amounts.filter_map do |id, cents|
        committed = @facts.folios[id].committed_cents.to_d
        [id, cents.to_d / committed] if committed.positive?
      end.to_h
    end

    def usual_rate = @usual_rate ||= rates.values.sort[rates.size / 2]
  end
end
