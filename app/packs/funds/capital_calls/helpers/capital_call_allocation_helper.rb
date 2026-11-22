# Display helpers for the call-level allocation: the new-call preview, the call's Allocation tab and the
# remittance's "How this amount was worked out" card.
# openspec/changes/capital-call-excluded-investors design ① ⑦. Messages: proposal › Behavior Rules.
module CapitalCallAllocationHelper
  # One row of the allocation table, from a live plan row (preview) or a stored remittance (tab)
  AllocationLine = Struct.new(:name, :folio_id, :commitment_cents, :room_cents, :base_cents, :excluded_share_cents,
                              :cap_cut_cents, :capped_share_cents, :rounding_cents, :final_cents, :own_pct, :excluded,
                              keyword_init: true)

  # Exact amounts by default (the remittance card). The tables set compact units for the call's size with
  # #allocation_units!, so eight money columns fit beside each other.
  def allocation_money(cents, currency)
    return money_to_currency(Money.new(cents.to_d, currency), params) unless @allocation_units

    money_to_currency(Money.new(cents.to_d, currency), { force_units: @allocation_units }, short_units: true)
  end

  # Crores / lakhs for INR, millions otherwise, from the call's target; nil (exact amounts) for small calls
  def allocation_units!(target_cents, currency)
    rupees = target_cents.to_d / 100
    @allocation_units = if currency == "INR"
                          if rupees >= 10_000_000 then "Crores"
                          elsif rupees >= 100_000 then "Lakhs"
                          end
                        elsif rupees >= 1_000_000
                          "Million"
                        end
  end

  # A signed change ("+₹0.75 cr", "−₹0.70 cr"), or a dash when nothing changed
  def allocation_change(cents, currency)
    return "—" if cents.to_d.zero?

    sign = cents.to_d.negative? ? "−" : "+"
    "#{sign}#{allocation_money(cents.to_d.abs, currency)}"
  end

  # At most five names, then "and N more" — a call can cap dozens of investors
  def allocation_names(names)
    list = Array(names).compact_blank.uniq
    return list.join(", ") if list.size <= CapitalCallAllocationPlan::NAME_LIMIT

    "#{list.first(CapitalCallAllocationPlan::NAME_LIMIT).join(', ')} and #{list.size - CapitalCallAllocationPlan::NAME_LIMIT} more"
  end

  # Lines for the preview, from CapitalCallAllocationPlan rows (largest first, then the excluded)
  def allocation_lines_from_plan(plan, limit: 50)
    rows = plan.top(limit) + plan.excluded_rows
    rows.map do |r|
      AllocationLine.new(name: r.investor_name, folio_id: r.folio_id, commitment_cents: r.folio_committed_cents,
                         room_cents: r.excluded? ? nil : r.room_cents, base_cents: r.base_cents,
                         excluded_share_cents: r.excluded? ? -r.base_cents : r.excluded_share_cents,
                         cap_cut_cents: r.cap_cut_cents, capped_share_cents: r.capped_share_cents, rounding_cents: r.rounding_cents,
                         final_cents: r.final_cents, excluded: r.excluded?,
                         own_pct: r.excluded? || !r.folio_committed_cents.positive? ? nil : r.final_folio_cents * 100 / r.folio_committed_cents)
    end
  end

  # Lines for the Allocation tab, from plucked remittances + the summary's excluded rows (first page only)
  def allocation_lines_from_remittances(rows, summary, first_page:)
    lines = rows.map do |name, folio_id, committed, computed, _percentage, breakdown, _id|
      b = breakdown || {}
      AllocationLine.new(name:, folio_id:, commitment_cents: committed, room_cents: b["room_cents"],
                         base_cents: b["base_cents"] || computed, excluded_share_cents: b["excluded_share_cents"].to_d,
                         cap_cut_cents: b["cap_cut_cents"].to_d, capped_share_cents: Array(b["capped_share_cents"]).map(&:to_d),
                         rounding_cents: b["rounding_cents"].to_d, final_cents: computed, excluded: false,
                         own_pct: committed.to_d.positive? ? (b["capital_cents"] || computed).to_d * 100 / committed : nil)
    end
    return lines unless first_page

    lines + Array(summary&.dig("excluded")).map do |e|
      AllocationLine.new(name: e["investor_name"], folio_id: e["folio_id"], commitment_cents: e["folio_committed_cents"],
                         base_cents: e["base_cents"], excluded_share_cents: -e["base_cents"].to_d, cap_cut_cents: 0,
                         capped_share_cents: [], rounding_cents: 0, final_cents: 0, excluded: true, own_pct: nil)
    end
  end

  # The checkbox's companion line (H10, E17, E23). shortfall: { "excluded" => cents, "capped" => cents, "no_room" => cents }
  def allocation_total_line(called_cents:, shortfall:, excluded_names:, capped_names:, currency:)
    sf = shortfall.transform_keys(&:to_s).transform_values(&:to_d)
    total = sf.values.sum(BigDecimal(0))
    return "Total stays #{allocation_money(called_cents, currency)}" if total.zero?

    parts = []
    parts << "#{allocation_money(sf['excluded'], currency)} excluded (#{allocation_names(excluded_names)})" if sf["excluded"].to_d.positive?
    parts << "#{allocation_money(sf['capped'], currency)} capped (#{allocation_names(capped_names)})" if sf["capped"].to_d.positive?
    parts << "#{allocation_money(sf['no_room'], currency)}: no investor has undrawn commitment left" if sf["no_room"].to_d.positive?
    "Total drops to #{allocation_money(called_cents, currency)}. Shortfall #{allocation_money(total, currency)}: #{parts.join(', ')}"
  end

  # Names of investors capped in the plan (for the unticked line, where nothing was spread)
  def allocation_capped_names(plan)
    plan.rows.select(&:capped?).map(&:investor_name)
  end

  # The investor-facing card never names other investors (E26)
  def allocation_card_names(names, investor_view)
    investor_view ? "other investors" : allocation_names(names)
  end

  def allocation_pct(value)
    value.nil? ? "—" : "#{number_with_precision(value, precision: 4, strip_insignificant_zeros: true)}%"
  end
end
