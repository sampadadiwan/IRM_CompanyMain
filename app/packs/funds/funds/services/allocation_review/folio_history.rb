# frozen_string_literal: true

module AllocationReview
  # What came before one folio's figure: the same figure in earlier periods, what changed the commitment between them, and, for a
  # commitment held in another currency, that amount and the rate used (part of FigureTrace, for one folio).
  #
  # A fee that rose because the investor committed more read as an error when only one period was shown. The reason a person typed on a
  # change is their own note and is never returned.
  class FolioHistory
    MAX_PERIODS = 12
    MAX_CHANGES = 10

    # @param facts [RunFacts]
    # @param commitment_id [Integer]
    # @param name [String] the figure, as the run spells it
    def initialize(facts, commitment_id, name)
      @facts = facts
      @commitment_id = commitment_id
      @name = name
    end

    # @return [Hash] only the parts there is something to say about
    def call = { earlier_periods:, commitment_changes:, commitment_in_its_own_currency: own_currency }.compact

    private

    # This period first, each with its change from the one before it
    def earlier_periods
      periods = @facts.recent_periods(MAX_PERIODS)
      return if periods.size < 2

      amounts = @facts.folio_amounts_in(periods, @name, @commitment_id)
      periods.each_with_index.map do |dates, index|
        change = amounts[index].to_d - amounts[index + 1].to_d if amounts[index] && amounts[index + 1]
        { period: "#{@facts.date(dates.first)} – #{@facts.date(dates.last)}", amount: shown(amounts[index]) || "no entry", change: (shown(change) if change&.nonzero?) }.compact
      end
    end

    # Top-ups, transfers and rate changes (an arrear changes no commitment), newest first, up to the end of the run's period
    def commitment_changes
      rows = CommitmentAdjustment.where(fund_id: @facts.fund.id, capital_commitment_id: @commitment_id, as_of: ..@facts.run.end_date, adjustment_type: CommitmentAdjustmentShared::ADJUST_COMMITMENT_TYPES).unscope(:order).order(as_of: :desc, id: :desc)
                                 .limit(MAX_CHANGES).pluck(:adjustment_type, :as_of, :amount_cents, :pre_adjustment_cents, :post_adjustment_cents)
      rows.map { |kind, day, cents, before, after| { kind:, date: @facts.date(day), amount: @facts.money(cents), commitment_before: @facts.money(before), commitment_after: @facts.money(after) } }.presence
    end

    def own_currency
      folio = CapitalCommitment.includes(:exchange_rate).find(@commitment_id)
      return if folio.folio_currency.blank? || folio.folio_currency == @facts.fund.currency

      rate = folio.exchange_rate
      { committed: Money.new(folio.folio_committed_amount_cents, folio.folio_currency).format, rate: rate&.rate&.to_d&.to_s("F"), rate_date: rate && @facts.date(rate.as_of) }.compact
    end

    def shown(cents) = @facts.amount(@name, cents)
  end
end
