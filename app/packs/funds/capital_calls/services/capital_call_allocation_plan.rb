# The result of CapitalCallAllocation for one call: a row per commitment in the call (excluded ones too)
# and the call's totals. Value object — no queries.
#
# design.md cards ④ ⑥ (D10). The json the remittance and the call store comes from #breakdown_for and
# #summary, so the screens show exactly what was called and never recalculate.
class CapitalCallAllocationPlan
  # All *_cents are BigDecimal cents. Fund currency unless named *_folio_*.
  Row = Struct.new(:commitment_id, :investor_name, :folio_id, :folio_currency, :folio_committed_cents, :excluded,
                   :base_cents, :base_folio_cents, :room_cents, :room_folio_cents, :to_fund_rate,
                   :final_cents, :final_folio_cents, :excluded_share_cents, :cap_cut_cents,
                   :capped_share_cents, :rounding_cents, :capped, keyword_init: true) do
    def excluded? = excluded
    def capped? = capped

    # A row the plan changed. Anything else keeps today's per-remittance amount untouched (D2).
    def adjusted?
      !excluded && (excluded_share_cents.nonzero? || cap_cut_cents.nonzero? ||
                    capped_share_cents.any?(&:nonzero?) || rounding_cents.nonzero?)
    end

    def capped_share_total = capped_share_cents.sum(BigDecimal(0))
  end

  NAME_LIMIT = 5

  attr_reader :rows, :passes, :target_cents, :shortfall

  def initialize(rows:, passes:, target_cents:, shortfall:, capped_names_by_pass:)
    @rows = rows
    @by_id = rows.index_by(&:commitment_id)
    @passes = passes
    @target_cents = target_cents
    @shortfall = shortfall
    @capped_names_by_pass = capped_names_by_pass
  end

  def row(commitment_id) = @by_id[commitment_id]

  def adjusted?(commitment_id)
    row(commitment_id)&.adjusted? || false
  end

  def participants = rows.reject(&:excluded?)
  def excluded_rows = rows.select(&:excluded?)

  def called_cents = participants.sum(BigDecimal(0), &:final_cents)
  def shortfall_cents = shortfall.values.sum(BigDecimal(0))

  # The checkbox only matters when something can't be collected from someone (E17)
  def shortfall_possible?
    excluded_rows.any? { |r| r.base_cents.positive? } || rows.any?(&:capped?)
  end

  # Anything for the Allocation tab to show (design ⑦)
  def any_adjustment?
    excluded_rows.any? || rows.any?(&:adjusted?)
  end

  # Largest final amounts first, for the 50-row preview (E19)
  def top(limit)
    participants.sort_by { |r| [-r.final_cents, r.commitment_id] }.first(limit)
  end

  def excluded_names = names(excluded_rows.map(&:investor_name))

  # What capital_remittances.allocation_breakdown stores for an adjusted row (H9)
  def breakdown_for(row, basis:, base_pct:)
    {
      "v" => 1, "basis" => basis, "base_pct" => base_pct&.to_f,
      "base_cents" => row.base_cents.to_f, "base_of_cents" => row.folio_committed_cents.to_f,
      "excluded_share_cents" => row.excluded_share_cents.to_f, "excluded_names" => excluded_names,
      "cap_cut_cents" => row.cap_cut_cents.to_f, "room_cents" => (row.cap_cut_cents.nonzero? ? row.room_cents.to_f : nil),
      "capped_share_cents" => row.capped_share_cents.map(&:to_f),
      "capped_names" => @capped_names_by_pass.map { |list| names(list) },
      "rounding_cents" => row.rounding_cents.to_f, "capital_cents" => row.final_cents.to_f
    }
  end

  # What capital_calls.allocation_summary stores (E13)
  def summary
    {
      "v" => 1, "target_cents" => target_cents.to_f, "called_cents" => called_cents.to_f, "passes" => passes,
      "excluded" => excluded_rows.map do |r|
        { "commitment_id" => r.commitment_id, "investor_name" => r.investor_name, "folio_id" => r.folio_id,
          "folio_committed_cents" => r.folio_committed_cents.to_f, "base_cents" => r.base_cents.to_f }
      end,
      "shortfall" => shortfall.transform_keys(&:to_s).transform_values(&:to_f),
      # Column totals for the Allocation tab's totals row (H11)
      "totals" => {
        "base_cents" => target_cents.to_f,
        "excluded_share_cents" => (participants.sum(BigDecimal(0), &:excluded_share_cents) - excluded_rows.sum(BigDecimal(0), &:base_cents)).to_f,
        "cap_cut_cents" => rows.sum(BigDecimal(0), &:cap_cut_cents).to_f,
        "capped_share_cents" => rows.sum(BigDecimal(0), &:capped_share_total).to_f,
        "rounding_cents" => rows.sum(BigDecimal(0), &:rounding_cents).to_f
      }
    }
  end

  private

  # At most NAME_LIMIT names, then "and N more"
  def names(list)
    list = list.compact
    return list if list.size <= NAME_LIMIT

    list.first(NAME_LIMIT) + ["and #{list.size - NAME_LIMIT} more"]
  end
end
