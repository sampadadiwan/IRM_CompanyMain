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

  # Lines for the Allocation tab, from plucked remittances + the summary's excluded rows
  def allocation_lines_from_remittances(rows, summary)
    lines = rows.map do |name, folio_id, committed, computed, _percentage, breakdown, _id|
      b = breakdown || {}
      AllocationLine.new(name:, folio_id:, commitment_cents: committed, room_cents: b["room_cents"],
                         base_cents: b["base_cents"] || computed, excluded_share_cents: b["excluded_share_cents"].to_d,
                         cap_cut_cents: b["cap_cut_cents"].to_d, capped_share_cents: Array(b["capped_share_cents"]).map(&:to_d),
                         rounding_cents: b["rounding_cents"].to_d, final_cents: computed, excluded: false,
                         own_pct: committed.to_d.positive? ? (b["capital_cents"] || computed).to_d * 100 / committed : nil)
    end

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
    parts << "#{allocation_money(sf['no_room'], currency)} with no investor left who has undrawn commitment" if sf["no_room"].to_d.positive?
    "Total drops to #{allocation_money(called_cents, currency)}. Shortfall #{allocation_money(total, currency)}: #{parts.join(', ')}"
  end

  # Names of investors capped in the plan (for the unticked line, where nothing was spread)
  def allocation_capped_names(plan)
    plan.rows.select(&:capped?).map(&:investor_name)
  end

  # The Allocation tab's "How these amounts were worked out" steps, written from this call's own settings
  # and stored totals, so each step names the real figures and the steps that did not apply are left out.
  # lines: the tab's AllocationLines (excluded rows included). Returns [[marker, sentence], ...]
  def allocation_explanation(capital_call, summary, lines, currency)
    totals = summary["totals"] || {}
    shortfall = (summary["shortfall"] || {}).transform_values(&:to_d)
    cover = capital_call.cover_shortfall
    excluded = lines.select(&:excluded)
    capped = lines.select { |l| !l.excluded && l.cap_cut_cents.to_d.positive? }
    money = ->(cents) { allocation_money(cents.to_d, currency) }
    steps = [["Base", "#{allocation_base_rule(capital_call).upcase_first}, as if nobody were excluded or capped. " \
                      "Together that is #{money.call(summary['target_cents'])}, the amount the call asks for."]]
    if excluded.any?
      share = excluded.sum { |l| l.base_cents.to_d }
      steps << ["+ Excluded share", if cover
                                      "#{allocation_names(excluded.map(&:name))} #{excluded.one? ? 'pays' : 'pay'} nothing. Their #{money.call(share)} is spread over the " \
                                        "other investors in proportion to their base share, because \"Other investors make up any shortfall\" is on."
                                    else
                                      "#{allocation_names(excluded.map(&:name))} #{excluded.one? ? 'pays' : 'pay'} nothing. \"Other investors make up any shortfall\" " \
                                        "is off, so their #{money.call(share)} is not called and everyone else pays only their base."
                                    end]
    end
    if capped.any?
      steps << ["− Cap cut", "Nobody is asked for more than their undrawn commitment (commitment minus capital called " \
                             "in other calls). #{allocation_names(capped.map(&:name))} would have gone over, so " \
                             "#{money.call(totals['cap_cut_cents'])} is cut."]
      steps << ["+ Capped share", if totals["capped_share_cents"].to_d.positive?
                                    passes = summary["passes"].to_i
                                    "The #{money.call(totals['capped_share_cents'])} cut is spread over the investors who still have " \
                                      "undrawn commitment, in proportion to their base share" \
                                      "#{", in #{passes} rounds (an investor pushed over their own limit by a round is capped too)" if passes > 1}."
                                  elsif cover
                                    "No investor has undrawn commitment left to take the cut, so it is not called."
                                  else
                                    "\"Other investors make up any shortfall\" is off, so the cut is not called."
                                  end]
    end
    # Only the steps this call used, so the sum names nothing that is not on the screen
    used = ["Base"]
    used << "Excluded share" if excluded.any? && cover
    used << "Cap cut" if capped.any?
    used << "Capped share" if totals["capped_share_cents"].to_d.positive?
    final = used.one? ? "Base (nothing changed it)" : used.join(" + ").sub("+ Cap cut", "− Cap cut")
    steps << ["= Final", "#{final}, for each investor, rounded to whole paise. Own % is the final amount as a " \
                         "share of the investor's own commitment. Hover over ⓘ next to a final amount to see that investor's working."]
    not_called = shortfall.values.sum(BigDecimal(0))
    steps << ["", "Called #{money.call(summary['called_cents'])}#{"; not called #{money.call(not_called)}" if not_called.positive?}."]
    steps
  end

  # One row's working for its tooltip, as HTML lines (each line escaped): base, each adjustment, final.
  # cover: the call's "make up any shortfall" switch (nil in the new-call preview's compact table)
  def allocation_row_working(line, currency, cover: nil)
    # Exact figures: a tooltip has room, and crore/lakh units hide small amounts as 0.00
    money = ->(cents) { money_to_currency(Money.new(cents.to_d.abs, currency), params) }
    commitment = line.commitment_cents.to_d
    base_pct = commitment.positive? ? line.base_cents.to_d * 100 / commitment : nil
    base = "Base: #{"#{allocation_pct(base_pct.round(4))} of #{money.call(commitment)} commitment = " if base_pct}#{money.call(line.base_cents)}"
    out = [base]
    if line.excluded
      out << "Excluded from this call: pays nothing"
      out << case cover
             when true then "Their #{money.call(line.base_cents)} is spread over the other investors"
             when false then "Their #{money.call(line.base_cents)} is not called (make up any shortfall is off)"
             else "Their #{money.call(line.base_cents)} moves away from them"
             end
    else
      ex = line.excluded_share_cents.to_d
      out << "+ #{money.call(ex)} share of excluded investors" if ex.round.nonzero?
      if line.cap_cut_cents.to_d.round.nonzero?
        room = line.room_cents ? " of #{money.call(line.room_cents)}" : ""
        out << "− #{money.call(line.cap_cut_cents)} cut to the undrawn commitment#{room}"
      end
      Array(line.capped_share_cents).each_with_index do |c, i|
        next if c.to_d.round.zero?

        out << "+ #{money.call(c)} share of capped investors#{" (round #{i + 1})" if Array(line.capped_share_cents).size > 1}"
      end
      out << "#{line.rounding_cents.to_d.negative? ? '−' : '+'} #{money.call(line.rounding_cents)} rounding" if line.rounding_cents.to_d.abs >= 100
      out << "= #{money.call(line.final_cents)}#{" (#{allocation_pct(line.own_pct.to_d.round(4))} of commitment)" if line.own_pct}"
    end
    # A plain (unsafe) String on purpose: each line is escaped here for the tooltip's HTML (data-bs-html), and ERB
    # escapes the whole value again for the title attribute, which the browser decodes once. An investor name
    # therefore reaches the tooltip as text, never as markup.
    out.map { |l| ERB::Util.html_escape(l).to_str }.join("<br>")
  end

  # Base in words, for the call's basis
  def allocation_base_rule(capital_call)
    case capital_call.call_basis
    when "Percentage of Commitment"
      pcts = capital_call.close_percentages.to_h.select { |close, _| capital_call.fund_closes.include?(close) || capital_call.fund_closes.include?("All") }
      pcts = capital_call.close_percentages.to_h if pcts.empty?
      uniq = pcts.values.map(&:to_d).uniq
      rule = if uniq.size == 1 then "#{allocation_pct(uniq.first)} of"
             else "#{pcts.map { |close, pct| "#{allocation_pct(pct.to_d)} (#{close})" }.join(', ')} of"
             end
      "each investor pays #{rule} their commitment"
    when "Investable Capital Percentage"
      "each investor pays their investable capital percentage of #{allocation_money(capital_call.amount_to_be_called_cents, capital_call.fund.currency)}"
    else
      "each investor pays their share under the call basis (#{capital_call.call_basis})"
    end
  end

  # The investor-facing card never names other investors (E26)
  def allocation_card_names(names, investor_view)
    investor_view ? "other investors" : allocation_names(names)
  end

  def allocation_pct(value)
    value.nil? ? "—" : "#{number_with_precision(value, precision: 4, strip_insignificant_zeros: true)}%"
  end
end
