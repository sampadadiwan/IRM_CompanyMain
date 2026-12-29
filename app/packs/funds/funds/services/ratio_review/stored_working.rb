# frozen_string_literal: true

# FP-G1 / G9: what FundRatiosJob stored with a ratio (FundRatioWorking), for explain_fund_ratio: the flows or parts the
# value was computed from, the formula adjustments, and how many records of each kind it read. It is the ratio's OWN
# working, as it was when the ratio was computed, so it answers "what went into this figure" even after the records
# changed; the rebuild beside it says whether those records still give the same figure.
#
# When the rebuild no longer matches, `since` names the records that came or went between the stored working and today
# (by id, with links), so "which cash flows went into the 25.63 % IRR?" lists the stored five and then "1 remittance
# payment is new since 05/01/2026".
#
# Read-only. Ratios from before the working was stored have none: nil here, and the rebuilt working stands alone.
#
# Worked examples H1, H4, E5 — docs/modules/ai/support_assistant_engine_fixes.md §4 FP-G1 / G9
module RatioReview
  class StoredWorking
    include Formatting

    # @param ratio [FundRatio] the stored row
    # @param result [RatioRebuild::Result] its rebuild (today's records)
    # @param parts [RatioParts] the rebuild's records, for the currency and the calculator
    def initialize(ratio, result, parts)
      @ratio = ratio
      @result = result
      @parts = parts
    end

    # @return [Hash, nil]
    def call
      working = stored
      return unless working
      # A loan ratio's working lists loans, not flows or parts, and comes with no rebuild to compare
      return definition if working["kind"] == DebtRatioWorking::KIND

      cur = @parts.flow_currency
      out = { source: "Stored with the ratio when it was computed on #{date(@ratio.created_at)}", kind: working["kind"],
              result: stored_result(working), inputs: input_counts(working) }
      out[:flows] = flow_lines(working, cur) if working["flows"]
      out[:parts] = part_lines(working, cur) if working["parts"]
      out[:formula_adjustments] = adjustment_lines(working, cur) if working["formula_adjustments"].present?
      out[:reproduces_stored_value] = reproduces?(working) unless working["flows"]
      out[:since] = since(working) unless @result.matches?
      out.compact
    end

    # FP-G1 (review finding 5): the stored working itself (read once), for list_ratio_inputs to list the stored ids
    # @return [Hash, nil]
    def stored
      return @stored if defined?(@stored)

      record = FundRatioWorking.find_by(fund_ratio_id: @ratio.id)
      @stored = record && (record.working.is_a?(Hash) ? record.working : JSON.parse(record.working.to_s))
    end

    # @return [Hash{String=>Array<Integer>}] the id sets the stored working kept (a set over the cap was dropped: see ids_truncated)
    def input_ids = (stored && stored["inputs"]) || {}

    # @return [Array<String>] the id sets the recorder dropped for size
    def ids_truncated = Array(stored && stored["ids_truncated"]).map(&:to_s)

    private

    # H61: the two figures, their sum, and each loan with whether it counted and why. No claim that today's records
    # still give the same figure: nothing was checked again
    def definition
      working = DebtRatioWorking.new(stored)
      top = working.top
      bottom = working.bottom
      amount = ->(cents) { cents ? money(cents, working.currency) : "Not known" }
      { source: "Worked out on #{date(@ratio.created_at)}, from the records at that time", kind: DebtRatioWorking::KIND,
        question: working.definition&.question, rule: working.definition&.help, definition_version: working.version,
        top: { label: top.label, value: amount.call(top.cents) }, bottom: { label: bottom.label, value: amount.call(bottom.cents) },
        arithmetic: ("#{amount.call(top.cents)} / #{amount.call(bottom.cents)} = #{@ratio.display_value}" if @ratio.value),
        missing: working.missing.map { |_, what, fix| "#{what} #{fix}" }.presence,
        loans: working.rows.map do |row|
          { borrower: row.borrower, view_link: "/loans/#{row.loan_id}", top: amount.call(row.top), top_counted: row.top_counted,
            bottom: amount.call(row.bottom), bottom_counted: row.bottom_counted, why: row.note }.compact
        end.presence }.compact
    end

    def stored_result(working)
      working["result"].nil? ? "Not defined" : working["result"].to_s
    end

    # How many records of each kind the stored working read (the ids themselves are kept in the working)
    def input_counts(working)
      (working["inputs"] || {}).transform_values(&:size)
    end

    def flow_lines(working, cur)
      working["flows"].group_by { |f| f["kind"] }.map do |kind, rows|
        { label: format(FlowSummary::KINDS.fetch(kind.to_sym, "Other"), on: date(@ratio.end_date)), count: rows.sum { |r| r["count"] },
          total: money(rows.sum { |r| r["cents"].to_d }, cur), first: date(rows.map { |r| r["date"] }.min), last: date(rows.map { |r| r["date"] }.max) }
      end
    end

    def part_lines(working, cur)
      %w[numerator denominator].to_h { |side| [side.to_sym, working["parts"][side].map { |p| { part: p["part"], value: money(p["cents"], cur) } }] }
    end

    def adjustment_lines(working, cur)
      working["formula_adjustments"].map do |a|
        { name: a["name"], applies_to: a["applies_to"], value: money(a["cents"], cur), entries: a["entry_count"] || a["entry_ids"]&.size }.compact
      end
    end

    # The stored parts and formula adjustments give the stored value again (multiples to 0.0005, as the rebuild is compared)
    def reproduces?(working)
      num = working["parts"]["numerator"].sum { |p| p["cents"].to_d }
      den = working["parts"]["denominator"].sum { |p| p["cents"].to_d }
      working["formula_adjustments"].to_a.each do |a|
        a["applies_to"].to_s.end_with?("denominator") ? den += a["cents"].to_d : num += a["cents"].to_d
      end
      result = if working["kind"] == "moic"
                 den.zero? ? 0.to_d : (num / den).round(2)
               else
                 (den.positive? ? num / den : 0.to_d)
               end
      working["result"].nil? || (result - working["result"].to_d).abs <= RatioRebuild::MULTIPLE_TOLERANCE
    end

    # G9 — the records that are in today's set and not in the stored working (and the reverse), by kind, with links
    def since(working)
      stored = working["inputs"] || {}
      today = today_ids
      lines = today.filter_map do |key, ids|
        next unless stored.key?(key)

        added = ids - stored[key]
        removed = stored[key] - ids
        next if added.empty? && removed.empty?

        { records: key.tr("_", " "), new_since: added.first(10).map { |id| link_for(key, id) }, new_count: added.size,
          gone_since: removed.first(10).map { |id| link_for(key, id) }, gone_count: removed.size }
      end
      # Review finding 5: an id set too big to keep was dropped from the stored working; say so rather than skip it silently
      ids_truncated.each do |key|
        lines << { records: key.tr("_", " "), ids_truncated: true,
                   note: "The stored working kept only the count of these records, not their ids, so what came or went since cannot be listed" }
      end
      { changed: lines, note: "Records dated or created after the ratio was computed are in today's set but were not read by it" } if lines.any?
    end

    # Today's ids for the sets the stored working keeps (IRR: read from the rebuilt flows' notes, as the job did;
    # multiples: the calculator's own scopes)
    def today_ids
      if @result.cash_flows
        flows = @result.cash_flows.to_a
        { "remittance_payment_ids" => ids_in_notes(flows, "Remittance "),
          "distribution_payment_ids" => ids_in_notes(flows, "Gross Payable from Distribution ", "Reinvestment from Distribution ") }
      else
        ids = FundRatioWorkingRecorder::InputIds.new(@result.calc)
        { "remittance_ids" => ids.remittance_ids, "distribution_payment_ids" => ids.distribution_payment_ids }
      end
    end

    def ids_in_notes(flows, *prefixes)
      flows.filter_map { |t| FlowSummary.record_id(t) if prefixes.any? { |p| t.notes.to_s.start_with?(p) } }.uniq.sort
    end

    def link_for(key, id)
      case key
      when "remittance_payment_ids" then remittance_payment_link(id)
      when "remittance_ids" then remittance_link(id)
      else distribution_payment_link(id)
      end
    end
  end
end
