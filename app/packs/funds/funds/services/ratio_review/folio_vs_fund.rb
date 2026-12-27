# frozen_string_literal: true

# compare_folio_with_fund: why an investor's ratio differs from the fund's. Both are rebuilt on the same date with the
# engine's own calculators (RatioRebuild), set side by side figure by figure, and the differences between the two
# calculators' own rules are reported as FACTS with their evidence (plan §3.4), never as a guess at "the" cause:
#
#   timing, distribution_basis, value_source, value_older_than_ratio / no_value_entries, paid_in_basis, kyc_level,
#   formulas, computed_at_different_times, currency; then the reasons in the records themselves (FolioReasons).
#
# Every `side_by_side` value carries `inputs` for the folio and for the fund (list_ratio_inputs on each side's own
# ratio), so any figure can be opened and ties to its records (§3.0).
#
# Read-only, inside RatioRebuild.read_only (X9).
#
# Worked examples H14, H15, H25, E8, E17, E18, E23, E24 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class FolioVsFund
    include Formatting

    LOOKUP = RatioExplanation::LOOKUP

    # @param user [User]
    # @param fund_id [Integer]
    # @param name [String] "IRR", "TVPI", ...
    # @param end_date [String, Date, nil] default: the latest date stored for the folio
    # @param folio_id [String, nil] / @param investor_name [String, nil] the investor (several matches come back as candidates)
    def initialize(user, fund_id:, name:, end_date: nil, folio_id: nil, investor_name: nil)
      @user = user
      @fund_id = fund_id
      @name = name
      @end_date = end_date.presence&.to_date
      @folio_id = folio_id
      @investor_name = investor_name
      @finder = RatioFinder.new(user)
    end

    # @return [Hash]
    def call
      return { error: "Pass folio_id or investor_name: this compares one investor with the fund" } if @folio_id.blank? && @investor_name.blank?

      # E17, X3 — the investor's own row (candidates when several match)
      @folio_row, other = @finder.call(fund_id: @fund_id, name: @name, end_date: @end_date, folio_id: @folio_id, investor_name: @investor_name)
      return other.is_a?(Hash) ? other.merge(what_to_do: "Use why_no_fund_ratio to see why this investor has no #{@name}") : { error: other } unless @folio_row

      # The fund's row of the same name on the same date
      @fund_row, other = @finder.call(fund_id: @fund_id, name: @folio_row.name, end_date: @folio_row.end_date)
      return { folio: folio_hash, error: "The fund has no #{@folio_row.name} stored for #{date(@folio_row.end_date)}" }.merge(other.is_a?(Hash) ? other : {}) unless @fund_row

      RatioRebuild.read_only { compare }
    end

    private

    def compare
      @folio = rebuild(@folio_row)
      @fund = rebuild(@fund_row)
      out = header
      return out.merge(reason: broken.error) if broken
      # E12, E13 — rows CapHive did not compute here
      return out.merge(message: "A ratio from an upload or a scenario run is not rebuilt, so it is not compared here") unless @folio.rebuilt? && @fund.rebuilt?

      @folio_parts = RatioParts.new(@folio)
      @fund_parts = RatioParts.new(@fund)
      out[:side_by_side] = side_by_side
      out[:differences] = differences
      out
    end

    # An uploaded ratio is not CapHive's own working, but its records are still there: the comparison uses what the
    # calculator gives for the same ratio now (E12); a scenario run's row is not rebuilt at all
    def rebuild(row)
      return RatioRebuild.call(row) unless RatioRebuild.not_rebuilt_mode(row) == :uploaded

      RatioRebuild.new(fund: row.fund, commitment: row.capital_commitment, name: row.name, end_date: row.end_date, stored: row.value).call
    end

    def uploaded?(row) = row.import_upload_id.present?

    def broken = [@folio, @fund].find { |result| result.mode == :could_not_rebuild }

    def header
      out = { as_of: date(@folio_row.end_date), ratio: @folio_row.name,
              folio: { **folio_hash, stored: shown_as(@folio_row), view_link: commitment_link(@folio_row.capital_commitment_id) },
              fund: { stored: shown_as(@fund_row), view_link: fund_ratio_link(@fund_row.id) } }
      out[:folio][:uploaded] = true if uploaded?(@folio_row)
      out[:fund][:uploaded] = true if uploaded?(@fund_row)
      out[:folio][:rebuilt] = shown(@folio) if @folio.rebuilt?
      out[:fund][:rebuilt] = shown(@fund) if @fund.rebuilt?
      # A side whose stored figure no longer matches its records is said first: the comparison is of the rebuilt figures
      out[:uploaded_note] = "A stored ratio that was uploaded is not CapHive's own working: it is compared with what the records give now" if uploaded?(@folio_row) || uploaded?(@fund_row)
      out[:folio_out_of_date] = "The investor's stored #{@folio_row.name} no longer matches its records; the comparison below uses what the records give now" if @folio.mode == :rebuilt_differs
      out[:fund_out_of_date] = "The fund's stored #{@fund_row.name} no longer matches its records; the comparison below uses what the records give now" if @fund.mode == :rebuilt_differs
      out
    end

    def folio_hash
      commitment = @folio_row.capital_commitment
      { investor: commitment.investor_name, folio_id: commitment.folio_id }
    end

    def shown_as(row) = row.display_value.presence || row.value.to_s

    # Review finding 2: a Not defined (nil) IRR reads "Not defined", not blank
    def shown(result) = (%i[xirr gross_irr].include?(result.base) ? percent(result.rebuilt) : multiple(result.rebuilt)) || "Not defined"

    def irr? = %i[xirr gross_irr].include?(@folio.base)

    def cur = @fund_parts.fund.currency

    def flow_cur = @fund_parts.flow_currency

    def date_text = date(@folio_row.end_date)

    # --- side by side ----------------------------------------------------------------------------------------

    def side_by_side
      irr? ? irr_rows : multiple_rows
    end

    # An IRR: the money in, the money out and the value at the end, from each side's own cash flows (H14, H25)
    def irr_rows
      folio = flow_facts(@folio)
      fund = flow_facts(@fund)
      c = flow_cur
      [
        row("Capital paid in (payments in the IRR)", money(-folio[:paid_in], c), money(-fund[:paid_in], c), share(-folio[:paid_in], -fund[:paid_in]), "cash_flows"),
        row("First money in", date(folio[:first_in]), date(fund[:first_in]), nil, "cash_flows"),
        row("Last money in", date(folio[:last_in]), date(fund[:last_in]), nil, "cash_flows"),
        row("Distributions in the IRR (gross)", money(folio[:gross], c), money(fund[:gross], c), share(folio[:gross], fund[:gross]), "cash_flows"),
        row("Reinvested from distributions", money(-folio[:reinvested], c), money(-fund[:reinvested], c), nil, "cash_flows"),
        *value_rows,
        { label: @folio_row.name, folio: shown(@folio), fund: shown(@fund),
          arithmetic: irr_gap_text,
          inputs: both_inputs("cash_flows") }
      ].compact
    end

    # Review finding 2: the points gap only when both sides have a rate; a Not defined side has none to subtract
    def irr_gap_text
      return "No points gap: #{@folio.rebuilt.nil? ? 'the investor' : 'the fund'}'s IRR is Not defined" if @folio.rebuilt.nil? || @fund.rebuilt.nil?

      "#{percent(@folio.rebuilt)} − #{percent(@fund.rebuilt)} = #{format('%.2f', @folio.rebuilt.to_d - @fund.rebuilt.to_d)} points"
    end

    # The sums of an IRR's flows by what each is
    def flow_facts(result)
      flows = result.cash_flows.to_a
      by = flows.group_by { |flow| FlowSummary.kind_of(flow) }
      sum = ->(kind) { (by[kind] || []).sum { |flow| flow.amount.to_d } }
      paid = by[:paid_in] || []
      { paid_in: sum.call(:paid_in), first_in: paid.map(&:date).min, last_in: paid.map(&:date).max, gross: sum.call(:distribution_gross), reinvested: sum.call(:reinvested),
        value: ChangeEffects::END_VALUE_KINDS.sum { |kind| sum.call(kind) } }
    end

    # DPI, RVPI, TVPI: paid in, distributions, value, and the sum each ratio divides (H15)
    def multiple_rows
      base = @folio.base
      rows = []
      rows << row("Paid in (verified remittances, collected)", money(@folio_parts.collected_cents, cur), money(@fund_parts.collected_cents, cur),
                  share(@folio_parts.collected_cents, @fund_parts.collected_cents), "paid_in")
      if %i[dpi tvpi].include?(base)
        rows << row("Distributions counted", money(@folio_parts.distribution_cents, cur), money(@fund_parts.distribution_cents, cur),
                    share(@folio_parts.distribution_cents, @fund_parts.distribution_cents), "distributions")
      end
      rows.concat(value_rows) if %i[rvpi tvpi].include?(base)
      rows << { label: @folio_row.name, folio: multiple(@folio.rebuilt), fund: multiple(@fund.rebuilt),
                arithmetic: { folio: ratio_sum(@folio_parts, base), fund: ratio_sum(@fund_parts, base) }, inputs: both_inputs("paid_in") }
      rows.compact
    end

    def value_cents(parts) = parts.fmv_cents + parts.cash_in_hand_cents + parts.net_current_assets_cents

    # "₹x ÷ ₹y = z" as each side's calculator worked it, before ratio formulas (shown in explain_fund_ratio's working)
    def ratio_sum(parts, base)
      numerator = (%i[dpi tvpi].include?(base) ? parts.distribution_cents : 0) + (%i[rvpi tvpi].include?(base) ? value_cents(parts) : 0)
      "#{money(numerator, cur)} ÷ #{money(parts.collected_cents, cur)} = #{multiple(parts.result.rebuilt)}"
    end

    # The value on the date, one row per part so each opens its own records: the fund's holdings and entries, the
    # investor's three entries (E22, E24)
    def value_rows
      [["Portfolio value (FMV) on #{date_text}", :fmv_cents, "fmv", "Portfolio FMV"],
       ["Cash In Hand on #{date_text}", :cash_in_hand_cents, "cash_in_hand", "Cash In Hand"],
       ["Net Current Assets on #{date_text}", :net_current_assets_cents, "net_current_assets", "Net Current Assets"]].map do |label, reader, fund_input, entry|
        folio = @folio_parts.public_send(reader)
        fund = @fund_parts.public_send(reader)
        row(label, money(folio, cur), money(fund, cur), share(folio, fund), [:value, fund_input, entry])
      end
    end

    def row(label, folio, fund, share, input)
      { label:, folio:, fund:, folio_share: share, arithmetic: share && "#{folio} ÷ #{fund} = #{share}", inputs: both_inputs(input) }.compact
    end

    # The folio's and the fund's own input set for one figure, each on that side's own ratio
    def both_inputs(input)
      side = lambda do |row, name, extra = {}|
        uploaded?(row) ? { note: "This ratio was uploaded; there are no records of its working to open" } : { lookup: LOOKUP, fund_ratio_id: row.id, input: name, **extra }
      end
      # A value part: the investor's entry of that name, the fund's own input set for it
      return { folio: side.call(@folio_row, "folio_value", { of: input[2] }), fund: side.call(@fund_row, input[1]) } if input.is_a?(Array)

      { folio: side.call(@folio_row, input == :value ? "folio_value" : input), fund: side.call(@fund_row, input == :value ? "fmv" : input) }
    end

    # "10.00%" — the folio's share of the fund's figure (only when the fund's is not 0)
    def share(folio, fund)
      return if fund.to_d.zero?

      "#{format('%.2f', folio.to_d * 100 / fund.to_d)}%"
    end

    # --- differences: the calculators' own rules, as facts -----------------------------------------------------

    def differences
      list = []
      list << timing if irr?
      list << distribution_basis
      list.concat(value_facts)
      list << paid_in_basis
      list << kyc_level
      list << formulas
      list << computed_at_different_times
      list << currency
      # The calculators' rules above say how the two figures are worked out; these say why this investor is ahead or behind
      list.concat(reasons).compact
    end

    # Facts about the records of this fund: shares of money and value, unpaid calls, a raised commitment, an unfinished payment, a class with no fee
    def reasons
      commitments = @folio.level == :kyc ? @fund_parts.fund.capital_commitments.where(investor_kyc_id: @folio_parts.commitment.investor_kyc_id).order(:id).to_a : [@folio_parts.commitment]
      FolioReasons.new(user: @user, fund: @fund_parts.fund, commitments:, end_date: @folio_row.end_date,
                       paid_in: [@folio_parts.collected_cents, @fund_parts.collected_cents], companies: [@folio_parts.fmv_cents, @fund_parts.fmv_cents]).call
    end

    # H14 — when each side's first and last money came in
    def timing
      folio = flow_facts(@folio)
      fund = flow_facts(@fund)
      return if folio[:first_in].nil? || fund[:first_in].nil?
      return if folio[:first_in] == fund[:first_in] && folio[:last_in] == fund[:last_in]

      { kind: "timing",
        detail: "#{investor} paid in from #{date(folio[:first_in])} to #{date(folio[:last_in])}; the fund's money came in from #{date(fund[:first_in])} to #{date(fund[:last_in])}",
        evidence: { folio: { first: date(folio[:first_in]), last: date(folio[:last_in]) }, fund: { first: date(fund[:first_in]), last: date(fund[:last_in]) } },
        inputs: both_inputs("cash_flows") }
    end

    def investor = @folio_parts.commitment.investor_name

    # H15 — the folio's DPI and TVPI count net payable; the fund's DPI and every IRR count gross less reinvested
    def distribution_basis
      return unless %i[dpi tvpi xirr].include?(@folio.base)

      gross, reinvested, net = folio_distribution_sums
      return if gross.zero? && net.zero?

      counted = @folio_parts.fund_level? ? gross - reinvested : net
      # Gross less reinvested equals net when nothing was withheld: then both calculators count the same money
      withheld = gross - reinvested - net
      return if withheld.zero?

      detail = if %i[dpi tvpi].include?(@folio.base)
                 "#{money(withheld, cur)} of #{investor}'s distributions was withheld (tax or expenses): the investor's #{@folio_row.name} counts the net #{money(net, cur)}, " \
                   "the fund's counts gross less reinvested (#{money(gross - reinvested, cur)} for this investor)"
               else
                 "The IRR counts each distribution gross less reinvested (#{money(gross - reinvested, cur)} for this investor); his DPI and TVPI count the net #{money(net, cur)}"
               end
      { kind: "distribution_basis", detail:, evidence: { gross: money(gross, cur), reinvested: money(reinvested, cur), net: money(net, cur), withheld: money(withheld, cur),
                                                         counted_in_folio_ratio: money(counted, cur) },
        inputs: both_inputs("distributions") }
    end

    # The investor's completed distribution payments up to the date: gross, reinvested and net
    def folio_distribution_sums
      scope = @folio_parts.distributions
      scope.pick(Arel.sql("COALESCE(SUM(gross_payable_cents), 0)"), Arel.sql("COALESCE(SUM(reinvestment_with_fees_cents), 0)"), Arel.sql("COALESCE(SUM(net_payable_cents), 0)")).map(&:to_i)
    end

    # The investor's value is read from three entries, the fund's from valuations (value_source); when the entry is old or
    # missing, that is the likelier reason (value_older_than_ratio / no_value_entries)
    def value_facts
      return [] unless %i[xirr rvpi tvpi].include?(@folio.base)

      names = InputSet::FOLIO_ENTRY_NAMES
      picks = names.index_with { |name| @folio_parts.entry_picks(name) }
      facts = [{ kind: "value_source",
                 detail: "The investor's value is the latest #{names.join(', ')} entries on or before #{date_text} (#{money(value_cents(@folio_parts), cur)}); " \
                         "the fund's is each holding's quantity × its valuation on #{date_text} (#{money(value_cents(@fund_parts), cur)})",
                 inputs: both_inputs(:value) }]
      if picks.values.all?(&:empty?)
        similar = names.index_with { |name| @folio_parts.similar_names(name) }.reject { |_name, list| list.empty? }
        facts << { kind: "no_value_entries",
                   detail: "#{investor} has no #{names.join(', ')} entry on or before #{date_text}, so the investor's value is 0" + (similar.any? ? "; the fund has formulas with similar names: #{similar.values.flatten.uniq.join(', ')}" : ""),
                   similar_names: similar.presence, inputs: both_inputs(:value) }.compact
      else
        older = picks.flat_map { |name, entries| entries.select { |entry| entry.reporting_date < @folio_row.end_date }.map { |entry| [name, entry] } }
        if older.any?
          facts << { kind: "value_older_than_ratio",
                     detail: "#{older.map { |name, entry| "#{name} is dated #{date(entry.reporting_date)}" }.join('; ')}, before #{date_text}: the investor's value is as of the last allocation run, not #{date_text}",
                     evidence: older.map { |name, entry| { name:, date: date(entry.reporting_date), view_link: account_entry_link(entry.id) } },
                     inputs: both_inputs(:value) }
        end
      end
      facts
    end

    # The folio counts a remittance by the call's remittance date; the fund by the payment date
    def paid_in_basis
      return unless %i[dpi rvpi tvpi].include?(@folio.base)

      day = @folio_row.end_date
      relation = @folio_parts.paid_in_base.unscope(:order).verified.where.not(collected_amount_cents: 0)
      straddling = relation.where("(capital_remittances.remittance_date <= :d) <> (capital_remittances.payment_date <= :d)", d: day)
      count, cents = @folio_parts.remittance_stats(straddling)
      return if count.zero?

      { kind: "paid_in_basis",
        detail: "The investor's paid in counts a remittance by the call's remittance date, the fund's by the payment date; #{count} verified remittance#{'s' unless count == 1} (#{money(cents, cur)}) " \
                "fall on one side of #{date_text} by one date and the other side by the other",
        evidence: { count:, total: money(cents, cur) } }
    end

    # E18 — at investor level the ratio covers all of the investor's folios in the fund
    def kyc_level
      return unless @folio.level == :kyc

      folios = @fund_parts.fund.capital_commitments.where(investor_kyc_id: @folio_parts.commitment.investor_kyc_id).order(:id).to_a
      { kind: "kyc_level", detail: "This fund reports at investor level: the investor's ratio covers all #{folios.size} of their folios in the fund (#{folios.map(&:folio_id).join(', ')})",
        evidence: folios.map { |folio| { folio_id: folio.folio_id, view_link: commitment_link(folio.id) } } }
    end

    # Folio-level against fund-level ratio formulas for this ratio
    def formulas
      folio = @folio_parts.formulas
      fund = @fund_parts.formulas
      return if folio.empty? && fund.empty?

      { kind: "formulas",
        detail: "Ratio formulas adjust this ratio at the investor level (#{folio.size}) and at the fund level (#{fund.size}) separately",
        evidence: { folio: folio.map { |formula| { formula: formula.to_s, action: formula.action_text } }, fund: fund.map { |formula| { formula: formula.to_s, action: formula.action_text } } } }
    end

    # E23 — two rows of one date, worked out on different days
    def computed_at_different_times
      folio_day = @folio_row.created_at.to_date
      fund_day = @fund_row.created_at.to_date
      return if folio_day == fund_day

      how = ->(row) { uploaded?(row) ? "uploaded on" : "computed on" }
      { kind: "computed_at_different_times",
        detail: "The investor's #{@folio_row.name} for #{date_text} was #{how.call(@folio_row)} #{date(folio_day)}; the fund's #{how.call(@fund_row)} #{date(fund_day)}. Records entered between the two runs are in one and not the other.",
        evidence: { folio_computed_on: date(folio_day), fund_computed_on: date(fund_day), folio: fund_ratio_link(@folio_row.id), fund: fund_ratio_link(@fund_row.id) } }
    end

    # E8 — a folio in another currency: its ratios are in the fund's
    def currency
      folio_currency = @folio_parts.commitment.folio_currency.presence
      return if folio_currency.nil? || folio_currency == cur

      { kind: "currency",
        detail: "#{investor} invests in #{folio_currency}; the fund's currency is #{cur}. Every ratio of the fund, the investor's included, is worked out in #{cur}: each payment counts at the rate it was converted at.",
        evidence: { folio_currency:, fund_currency: cur } }
    end
  end
end
