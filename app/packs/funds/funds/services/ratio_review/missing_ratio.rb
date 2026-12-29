# frozen_string_literal: true

# why_no_fund_ratio: why a ratio is missing, blank or 0 for a fund, a date or an investor. Gives the FIRST reason that
# holds, in the order of plan §3.5 (each test is a fact read from the stored rows and the engine's own rules, never a
# guess):
#
#   not_for_this_level -> kyc_other_folio -> has_ratio -> folios_not_generated -> name_not_stored ->
#   not_computed_for_date -> nothing_paid_in / remittances_not_verified -> no_distributions / distributions_not_completed
#   -> no_folio_value_entries -> irr_not_defined (-> could_not_rebuild / no_reason_found)
#
# Every count in a reason carries `inputs` (left_out of paid_in / distributions, or cash_flows) so the records can be
# listed with list_ratio_inputs. Read-only: the one probe (what the job would hit on a date with no rows) runs inside
# RatioRebuild.read_only, like every rebuild.
#
# Worked examples H16, E1-E4, E10, E19-E22 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class MissingRatio
    include Formatting

    LOOKUP = RatioExplanation::LOOKUP

    # How many neighbouring dates to offer (H16)
    NEAREST = 5

    # @param user [User]
    # @param fund_id [Integer]
    # @param name [String] "IRR", "TVPI (EUR)", "Net IRR", ...
    # @param end_date [String, Date, nil] default: the latest date stored for the fund (or folio)
    # @param folio_id [String, nil] / @param investor_name [String, nil] for an investor's ratio
    def initialize(user, fund_id:, name:, end_date: nil, folio_id: nil, investor_name: nil)
      @user = user
      @fund_id = fund_id
      @name = RatioFinder.stored_name(name)
      @end_date = end_date.presence&.to_date
      @folio_id = folio_id
      @investor_name = investor_name
      @finder = RatioFinder.new(user)
    end

    # @return [Hash] { reason:, detail:, what_to_do:, ... } or { error: } / { candidates: } / { closest_names: }
    def call
      return { error: "Pass fund_id and name" } if @fund_id.blank? || @name.blank?

      # X1 — another firm's fund reads as missing
      @fund, message = @finder.fund_for(@fund_id)
      return { error: message } unless @fund

      # E17, X3 — the investor's folio, by folio id or part of the name
      if @folio_id.present? || @investor_name.present?
        @commitment, other = CallReview::InvestorFinder.new(@user).commitment_in_fund(@fund.id, investor_name: @investor_name, folio_id: @folio_id)
        return (other.is_a?(Hash) ? other : { error: other }) unless @commitment
      end
      @base = base_of(@name)
      @on = @end_date || @finder.latest_date(@fund, @commitment) || @finder.latest_date(@fund, nil)
      # Everything below reads through the engine's calculators: inside the rolled-back block (X9)
      RatioRebuild.read_only { diagnose }
    end

    private

    def currency = @fund.currency

    # --- the reasons, in order ------------------------------------------------------------------------------

    def diagnose
      # E21 — MOIC, Gross Portfolio IRR, Portfolio Value to Cost and Paid In to Committed Capital are fund-only
      return not_for_this_level if @commitment && RatioRebuild::FUND_ONLY.include?(@base)
      # E19 — the investor's ratios are on another folio of theirs
      return kyc_other_folio if @commitment && @fund.kyc_level_data_gen? && @commitment.skip_doc_gen?
      return not_computed_for_date if @on.nil?

      row = stored_row
      return has_ratio(row) if row && row.value.to_d.nonzero?
      return no_row(row) unless row

      zero_value(row)
    end

    # E21 — fund_ratios_job.rb: MOIC and the calc_only_fund block run only when there is no commitment
    def not_for_this_level
      { reason: "not_for_this_level", ratio: { name: @name },
        detail: "#{@name} is only worked out for the whole fund, never for one investor's folio, so an investor has no #{@name} row.",
        what_to_do: "Ask for the fund's #{@name} instead (explain_fund_ratio with the fund and no investor)" }
    end

    # E19 — a KYC-level fund keeps one set of ratios per investor, on the first folio that generates documents
    def kyc_other_folio
      others = @fund.capital_commitments.where(investor_kyc_id: @commitment.investor_kyc_id).where.not(id: @commitment.id).order(:id).to_a
      keepers = others.reject(&:skip_doc_gen?)
      { reason: "kyc_other_folio", folio: folio_hash(@commitment),
        detail: "This fund reports at investor level, and folio #{@commitment.folio_id} is marked to skip document generation, which also skips its ratios. " \
                "The investor's ratios cover all of their folios and are stored on #{keepers.any? ? "folio #{keepers.first.folio_id}" : 'another folio'}.",
        on_folio: keepers.first(3).map { |folio| folio_hash(folio) },
        what_to_do: keepers.any? ? "Ask for the ratio on folio #{keepers.first.folio_id}" : "Set one of the investor's folios to generate documents, then press Compute Ratios" }
    end

    # The stored row of the fund's own level (or the folio's) on the date, by name; the newest if several
    def stored_row
      @finder.level_rows(@fund, @commitment, @on).where("LOWER(fund_ratios.name) = ?", @name.downcase).order(id: :desc).first
    end

    # A row exists and is not 0: there is nothing missing
    def has_ratio(row)
      { reason: "has_ratio", ratio: ratio_hash(row),
        detail: "#{@name} is stored for #{date(@on)} and is not 0.",
        what_to_do: "Use explain_fund_ratio to see how it was worked out" }
    end

    # No row of this name at this owner and date
    def no_row(_row)
      fund_rows = @commitment && @finder.level_rows(@fund, nil, @on).exists?
      # E20 — the fund's rows are there, this investor's are not: Generate For Each Folio was not ticked (or this folio is new)
      return folios_not_generated if fund_rows && !@finder.level_rows(@fund, @commitment, @on).exists?

      others = @finder.level_rows(@fund, @commitment, @on).distinct.order(:name).limit(RatioFinder::MAX_NAMES).pluck(:name)
      # Rows exist on the date but not this name: a label or tracking name the fund does not have
      return name_not_stored(others) if others.any?

      not_computed_for_date
    end

    # E20 — folio rows come from FundRatiosJob only when Generate For Each Folio was ticked
    def folios_not_generated
      own = @finder.level_rows(@fund, @commitment, nil).distinct.order(end_date: :desc).limit(NEAREST).pluck(:end_date)
      { reason: "folios_not_generated", folio: folio_hash(@commitment),
        detail: "The fund's ratios for #{date(@on)} were computed, but without Generate For Each Folio, so no investor has ratios for that date." +
          (own.any? ? " This investor has ratios for #{own.map { |d| date(d) }.join(', ')}." : ""),
        nearest_dates: own.map { |d| date(d) },
        what_to_do: "On the fund's Ratios tab press Compute Ratios for #{date(@on)} with Generate For Each Folio ticked" }
    end

    def name_not_stored(names)
      { reason: "name_not_stored", detail: "No ratio named #{@name} is stored for #{date(@on)}; the names stored are listed.", names_on_date: names,
        what_to_do: "Use one of the names stored, or press Compute Ratios if the fund's ratio formulas have changed" }
    end

    # H16, E4, E10 — no rows on the date: the dates there are, and what the job would hit
    def not_computed_for_date
      near = nearest_dates
      out = { reason: "not_computed_for_date",
              detail: if @on
                        "No ratios are stored for #{date(@on)}#{' for this investor' if @commitment}."
                      else
                        "No ratios are stored for #{@commitment ? 'this investor' : @fund.name} yet."
                      end,
              nearest_dates: near.map { |d| date(d) } }
      stop = @on && probe
      out[:probe] = stop if stop
      out[:what_to_do] = what_to_compute(stop)
      # An open-ended fund is followed by its price per unit, and most firms never run ratios for it
      out[:other_measure] = "#{@fund.name} is open-ended: its price per unit (NAV) is in list_fund_navs. Do not turn it into an IRR" if @fund.evergreen?
      out.compact
    end

    # With no date at all (no ratio was ever stored, none was asked about) the sentence says to choose one
    def what_to_compute(stop)
      press = "ress Compute Ratios on the fund's Ratios tab #{@on ? "for #{date(@on)}" : 'and choose the date'}"
      stop ? "Fix what the message names, then p#{press}" : "P#{press}"
    end

    # The dates ratios are stored for, nearest first (up to NEAREST)
    def nearest_dates
      return [] unless @on

      rows = @finder.level_rows(@fund, @commitment, nil)
      before = rows.where(end_date: ...@on).distinct.order(end_date: :desc).limit(NEAREST).pluck(:end_date)
      after = rows.where(end_date: (@on + 1)..).distinct.order(end_date: :asc).limit(NEAREST).pluck(:end_date)
      (before + after).sort_by { |d| (d - @on).abs }.first(NEAREST).sort
    end

    # E4, E10 — read what the job reads first and report where it would stop, in the engine's own words
    # @return [Hash, nil]
    def probe
      calc, = RatioRebuild.calculator(@fund, @commitment, @on)
      # E4 — the fund's FMV raises when a holding has no valuation on the date
      calc.fmv_cents if calc.is_a?(FundPortfolioCalcs)
      # E10 — a ratio in the tracking currency needs a rate on the date
      return { error: "No exchange rate found for #{@fund.currency} to #{@fund.tracking_currency} on #{@on}", stops_at: "the tracking-currency conversion" } if @fund.has_tracking_currency? && @name.end_with?(" (#{@fund.tracking_currency})") && @fund.get_exchange_rate(@fund.currency, @fund.tracking_currency, @on).nil?

      nil
    rescue FxRateResolver::MissingRate, RuntimeError => e
      { error: e.message, stops_at: "the fund's portfolio value" }
    end

    # --- a stored 0 ------------------------------------------------------------------------------------------

    def zero_value(row)
      # FP-G3: has_row: a NULL value is a stored "Not defined" (and an older 0.0 % row matches its rebuild too)
      result = RatioRebuild.new(fund: @fund, commitment: @commitment, name: row.name, end_date: @on, stored: row.value, has_row: true).call
      return could_not_rebuild(row, result) unless result.rebuilt?

      @row = row
      @parts = RatioParts.new(result)
      @result = result
      # A 0 that working the ratio out again no longer gives is out of date, whatever else is true of the inputs
      return stored_out_of_date if result.mode == :rebuilt_differs

      reason = zero_multiple_reasons || zero_irr_reason
      reason || no_reason_found
    end

    def could_not_rebuild(row, result)
      { reason: "could_not_rebuild", ratio: ratio_hash(row), detail: result.error,
        what_to_do: "Fix what the message names, then press Compute Ratios on the fund's Ratios tab for #{date(@on)}" }
    end

    # DPI, RVPI, TVPI, Paid In to Committed Capital
    def zero_multiple_reasons
      return unless %i[dpi rvpi tvpi pic].include?(@base)

      if @parts.collected_cents.to_d.zero?
        # §3.5 — the multiples divide by verified paid in; with none verified they are 0
        count, cents = @parts.paid_in_left_out_stats[:not_verified]
        return remittances_not_verified(count, cents) if count.positive?

        return nothing_paid_in
      end
      return dpi_zero if @base == :dpi && @parts.distribution_cents.to_d.zero?

      folio_value_missing if %i[rvpi tvpi].include?(@base) && !@parts.fund_level?
    end

    def nothing_paid_in
      { reason: "nothing_paid_in", ratio: ratio_hash(@row),
        detail: "#{@name} is #{@row.display_value.presence || '0'} because no verified capital was paid in on or before #{date(@on)}, and every multiple divides by that.",
        what_to_do: "Record and verify the remittances, then press Compute Ratios" }
    end

    # The multiples count only verified remittances; an IRR counts the payments either way
    def remittances_not_verified(count, cents)
      { reason: "remittances_not_verified", ratio: ratio_hash(@row), count:, total: money(cents, currency),
        detail: "#{@name} is 0 because paid in counts only verified remittances, and #{count} remittance#{'s' unless count == 1} with #{money(cents, currency)} collected " \
                "#{count == 1 ? 'is' : 'are'} not verified.",
        inputs: left_out_inputs("paid_in_not_verified"),
        what_to_do: "Verify the remittances (Verify on the capital call), then press Compute Ratios" }
    end

    # E1, E2 — DPI is 0 with money paid in: no payments, or payments not marked completed
    def dpi_zero
      count, cents = @parts.distribution_left_out_stats[:not_completed]
      if count.positive?
        first = @parts.distribution_base_pending_first
        return { reason: "distributions_not_completed", ratio: ratio_hash(@row), count:, total: money(cents, currency), first: (distribution_payment_link(first) if first),
                 detail: "DPI is 0 because only distribution payments marked completed count, and #{count} payment#{'s' unless count == 1} (#{money(cents, currency)}) " \
                         "dated on or before #{date(@on)} #{count == 1 ? 'is' : 'are'} not marked completed.",
                 inputs: left_out_inputs("distributions_not_completed"),
                 what_to_do: "Mark the payments completed on the distribution, then press Compute Ratios" }.compact
      end

      { reason: "no_distributions", ratio: ratio_hash(@row),
        detail: "DPI is 0 because no distribution payment was completed on or before #{date(@on)}. That is not a problem if nothing has been paid out yet.",
        inputs: { lookup: LOOKUP, input: "distributions", fund_ratio_id: @row.id } }
    end

    # E22 — a folio's value is read from entries of three exact names
    def folio_value_missing
      names = InputSet::FOLIO_ENTRY_NAMES
      return unless names.all? { |name| @parts.entry_picks(name).empty? }

      similar = names.index_with { |name| @parts.similar_names(name) }.reject { |_name, list| list.empty? }
      { reason: "no_folio_value_entries", ratio: ratio_hash(@row), folio: folio_hash(@commitment),
        detail: "#{@name} is 0 because this investor has none of the entries the calculator reads for value (#{names.join(', ')}) on or before #{date(@on)}. " \
                "It matches those names exactly." + (similar.any? ? " The fund has formulas with similar names: #{similar.values.flatten.uniq.join(', ')}." : ""),
        similar_names: similar.presence,
        inputs: { lookup: LOOKUP, input: "folio_value", fund_ratio_id: @row.id },
        what_to_do: "Run the allocation that writes #{names.join(', ')} for this investor, or rename the entry to match, then press Compute Ratios" }.compact
    end

    # E3 — an IRR stored as Not defined (FP-G3: value NULL; rows from before it say 0.0 %) means "no rate can be worked out"
    # when every flow has the same sign
    def zero_irr_reason
      return unless %i[xirr gross_irr].include?(@base)

      flows = @result.cash_flows.to_a.reject { |flow| flow.amount.to_d.zero? }
      return unless flows.none? { |flow| flow.amount.positive? } || flows.none? { |flow| flow.amount.negative? }

      total = flows.sum { |flow| flow.amount.to_d }
      cur = @parts.flow_currency
      paid_in = flows.any? && flows.first.amount.negative?
      # FP-G3: a row stored as NULL says "Not defined"; an older row stored as 0.0 % keeps its old wording
      meaning = @row.value.nil? ? "the IRR is stored as Not defined" : "0.0 % here means not defined"
      detail = if flows.empty?
                 "There are no cash flows on or before #{date(@on)} at all (no payments, distributions or value), so no rate can be worked out; #{meaning}."
               else
                 "All #{flows.size} cash flow#{'s' unless flows.size == 1} up to #{date(@on)} #{flows.size == 1 ? 'is' : 'are'} #{paid_in ? 'money paid in' : 'money received'} (#{money(total, cur)}). " \
                   "There is no #{paid_in ? 'value or distribution' : 'money paid in'} to set against #{flows.size == 1 ? 'it' : 'them'}, so no rate can be worked out; #{meaning}."
               end
      { reason: "irr_not_defined", ratio: ratio_hash(@row), detail:, flows: flows.size, total: money(total, cur),
        inputs: { lookup: LOOKUP, input: "cash_flows", fund_ratio_id: @row.id },
        what_to_do: if paid_in
                      "Enter the holdings' valuations or the Cash In Hand entry for #{date(@on)}, then press Compute Ratios"
                    else
                      "Check the remittance payments dated on or before #{date(@on)}, then press Compute Ratios"
                    end }
    end

    # The stored 0 was computed from an earlier set of records: working it out now gives something else
    def stored_out_of_date
      { reason: "stored_out_of_date", ratio: ratio_hash(@row),
        detail: "#{@name} is stored as #{@row.display_value.presence || '0'} for #{date(@on)}, but working it out again now gives #{shown(@result)}: the records changed after it was computed.",
        inputs: { lookup: "explain_fund_ratio", fund_ratio_id: @row.id },
        what_to_do: "Press Compute Ratios on the fund's Ratios tab for #{date(@on)}" }
    end

    # Every test passed and the figure is still 0: say what was read, never guess
    def no_reason_found
      { reason: "no_reason_found", ratio: ratio_hash(@row),
        detail: "#{@name} is stored as #{@row.display_value.presence || '0'} for #{date(@on)}. Working it out again now gives #{shown(@result)}; none of the usual reasons for a 0 applies.",
        inputs: { lookup: "explain_fund_ratio", fund_ratio_id: @row.id },
        what_to_do: "Use explain_fund_ratio to see the working" }
    end

    # --- helpers ---------------------------------------------------------------------------------------------

    def shown(result)
      # FP-G3: a rebuilt IRR can be Not defined (nil)
      return "Not defined" if result.rebuilt.nil?

      %i[xirr gross_irr].include?(result.base) ? percent(result.rebuilt) : multiple(result.rebuilt)
    end

    def ratio_hash(row)
      { name: row.name, shown_as: row.display_value.presence || row.value.to_s, as_of: date(row.end_date), view_link: fund_ratio_link(row.id) }
    end

    def folio_hash(commitment)
      { investor: commitment.investor_name, folio_id: commitment.folio_id, view_link: commitment_link(commitment.id) }
    end

    def left_out_inputs(of)
      { lookup: LOOKUP, input: "left_out", of:, fund_ratio_id: @row.id }
    end

    # The base ratio a user's name means: "TVPI (EUR)" is TVPI; "Net IRR" is the ratio the fund's formula labels so
    def base_of(name)
      stem = name.to_s
      suffix = " (#{@fund.tracking_currency})"
      stem = stem.delete_suffix(suffix) if @fund.has_tracking_currency? && stem.end_with?(suffix)
      return RatioRebuild::BASES[stem] if RatioRebuild::BASES.key?(stem)

      ratio = @fund.ratio_formulas.unscope(:order).where(label: stem).pick(:ratio)
      ratio && RatioRebuild::BASES[RatioRebuild::FORMULA_RATIO_BASE.fetch(ratio, ratio)]
    end
  end
end
