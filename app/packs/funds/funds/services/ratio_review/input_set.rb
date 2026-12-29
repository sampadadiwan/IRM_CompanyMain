# frozen_string_literal: true

# list_ratio_inputs: the records behind one figure of a ratio, so a user can check it (plan §3.0). Every set comes back
# in one shape: `figure` (the engine's own number), `total` (what the lines add up to, for the WHOLE set, never just the
# page), `ties` (+ `difference` when they do not), `rule`, `lines` (each with a link), `more` (lines on the next page)
# and `left_out` (records the rule excludes that a reviewer would expect to see). `ties: false` is a finding, not an
# error: it means the input set and the engine disagree.
#
# One class with a case per input. Each is read from the rebuild's own calculator (same instance, same caches), inside
# RatioRebuild.read_only (X9: a derived exchange rate the engine stores is rolled back).
#
# G8: the calculators expose their record scopes, date column and distribution basis, and the paid_in, distributions,
# entry and committed sets read them (RatioParts), so their total and the figure share one scope. What RatioParts still
# builds is the left-out sets; the closure check (figure + left-out = every remittance / payment of the level) guards
# those, and a gap shows as `ties: false` (R9, E36).
#
# Visibility: lines are limited to Pundit.policy_scope of each record type; the records outside it are one "N other
# records" line with their total, so a set still ties without naming them (E32, §8 row 3).
#
# `effect` and `irr_step` come with explain_ratio_change (T5).
#
# Worked examples H7, H8, H17-H20, H24-H26, E28-E36, X9 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class InputSet
    include Formatting

    PAGE = 50

    INPUTS = %w[cash_flows paid_in distributions fmv cash_in_hand net_current_assets folio_value committed formula moic
                changed_since left_out effect irr_step].freeze

    LEFT_OUT = %w[paid_in_not_verified paid_in_after_date distributions_not_completed distributions_after_date].freeze

    # What a flow of the IRR is, in the words of the answer; order is the order within a day
    KIND_LABELS = {
      paid_in: "Capital paid in", distribution_gross: "Distribution (gross)", reinvested: "Reinvested from distribution",
      fmv: "Portfolio value (FMV)", cash_in_hand: "Cash In Hand", net_current_assets: "Net Current Assets",
      estimated_carry: "Estimated Carry", adjustment_cash: "Adjustment cash", investment: "Investment or sale",
      bought: "Purchase of a holding", sold: "Sale of a holding", stock_conversion: "Stock conversion",
      portfolio_income: "Portfolio income", formula: "Ratio formula adjustment", other: "Other"
    }.freeze

    DISTRIBUTION_KINDS = %i[distribution_gross reinvested].freeze

    FOLIO_ENTRY_NAMES = ["Portfolio FMV", "Cash In Hand", "Net Current Assets"].freeze

    # Which stored id sets (FundRatioWorking inputs) hold the records each input lists, and the model they belong to
    STORED_SETS = { "paid_in" => { "remittance_ids" => CapitalRemittance, "remittance_payment_ids" => CapitalRemittancePayment },
                    "distributions" => { "distribution_payment_ids" => CapitalDistributionPayment },
                    "cash_flows" => { "remittance_payment_ids" => CapitalRemittancePayment, "distribution_payment_ids" => CapitalDistributionPayment } }.freeze

    # ₹1 in cents: how far the present values of a proven IRR may sit from zero (the rate is rounded, plan §3.0)
    VERIFY_TOLERANCE_CENTS = 100

    # @param user [User]
    # @param ratio [FundRatio] a stored row the user may see
    # @param input [String] one of INPUTS
    # @param group [String, nil] "date_and_kind" (default) or "record", for cash_flows
    # @param verify [Boolean] cash_flows only: prove the IRR
    # @param offset [Integer] lines to skip
    # @param ratio_formula_id [Integer, nil] for `formula`
    # @param of [String, nil] for `left_out` (LEFT_OUT) or `folio_value` (an entry name)
    # @param kind [String, nil] for `effect`: one of explain_ratio_change's effect kinds
    # @param step [String, nil] for `irr_step`: "A", "B" or "C"
    # @param from_date [String, Date, nil] for `effect` and `irr_step`: the earlier date the change is measured from
    def initialize(user, ratio, input:, group: nil, verify: false, offset: 0, ratio_formula_id: nil, of: nil, kind: nil, step: nil, from_date: nil)
      @user = user
      @ratio = ratio
      @input = input.to_s
      @group = group.to_s.presence || "date_and_kind"
      @verify = verify
      @offset = [offset.to_i, 0].max
      @ratio_formula_id = ratio_formula_id
      @of = of.to_s.presence
      @kind = kind.to_s.presence
      @step = step.to_s.upcase.presence
      @from_date = from_date.presence&.to_date
    end

    # @return [Hash]
    def call
      return { error: "input must be one of: #{INPUTS.join(', ')}" } unless INPUTS.include?(@input)

      RatioRebuild.read_only { build }
    end

    private

    def build
      result = RatioRebuild.call(@ratio)
      head = header(result)
      case result.mode
      when :uploaded
        # E34 — nothing was computed here, so there is nothing to list
        head.merge(message: "This ratio was uploaded; CapHive did not compute it, so there are no inputs to list",
                   upload: ({ view_link: "/import_uploads/#{@ratio.import_upload_id}" } if @ratio.import_upload_id)).compact
      when :scenario_run then head.merge(message: "This ratio comes from a scenario or cross-fund run; it is not rebuilt here")
      when :could_not_rebuild then head.merge(reason: result.error, stored: shown_as)
      else head.merge(set_for(result)).merge(freshness(result))
      end
    end

    def header(result)
      # B10-1 — which level the ratio is at, and the other level's figure for the same date
      ratio = { name: @ratio.name, shown_as: shown_as, as_of: date(@ratio.end_date), level: level_label(@ratio),
                view_link: fund_ratio_link(@ratio.id) }.merge(other_level_keys(@user, @ratio))
      { ratio:, mode: result.mode.to_s, input: @input }
    end

    def shown_as = @ratio.display_value.presence || @ratio.value.to_s

    # E33 — an out-of-date ratio's inputs are today's records, not the ones it was worked out from
    def freshness(result)
      return {} if result.matches?

      out = { note: "These are today's records; the stored figure was computed from an earlier set",
              changed_since: { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: "changed_since" } }
      stored = stored_inputs(result)
      out[:stored_inputs] = stored if stored
      out
    end

    # FP-G1 (review finding 5), mode "stored": for an out-of-date figure, the records the STORED figure itself read, from the
    # ids kept with it (what the lines above are not: those are today's). Bounded as every list here: one page of linked ids
    # within the user's scope, the counts, and a note when the working kept no ids (set too big).
    def stored_inputs(result)
      sets = STORED_SETS[@input]
      return unless sets

      stored = StoredWorking.new(@ratio, result, @parts)
      return unless stored.stored

      lines = sets.filter_map do |key, klass|
        if stored.ids_truncated.include?(key)
          { records: key.tr("_", " "), ids_truncated: true, note: "The stored working kept only the count of these records, not their ids" }
        elsif (ids = stored.input_ids[key])
          visible_ids = ids.each_slice(1000).flat_map { |slice| Pundit.policy_scope(@user, klass).unscope(:order).where(id: slice).pluck(:id) }.sort
          page = visible_ids.slice(@offset, PAGE) || []
          { records: key.tr("_", " "), count: ids.size, more: [visible_ids.size - @offset - PAGE, 0].max,
            you_cannot_open: ids.size - visible_ids.size, lines: page.map { |id| { view_link: stored_link(key, id) } } }.compact
        end
      end
      { mode: "stored", note: "The records the stored figure was worked out from when it was computed on #{date(@ratio.created_at)}", sets: lines } if lines.any?
    end

    def stored_link(key, id)
      case key
      when "remittance_payment_ids" then remittance_payment_link(id)
      when "remittance_ids" then remittance_link(id)
      else distribution_payment_link(id)
      end
    end

    def set_for(result)
      @result = result
      @parts = RatioParts.new(result)
      case @input
      when "cash_flows" then @verify ? cash_flows.merge(verify: verification) : cash_flows
      when "paid_in" then paid_in
      when "distributions" then distributions
      when "fmv" then fmv
      when "cash_in_hand" then entries("Cash In Hand", @parts.cash_in_hand_cents)
      when "net_current_assets" then entries("Net Current Assets", @parts.net_current_assets_cents - @parts.loan_interest_cents)
      when "folio_value" then folio_value
      when "committed" then committed
      when "formula" then formula
      when "moic" then moic
      when "changed_since" then changed_since
      when "left_out" then left_out
      when "effect" then effect
      when "irr_step" then irr_step
      end
    end

    def fund_currency = @parts.fund.currency

    # --- the one result shape -------------------------------------------------------------------------------

    # @param figure [Numeric] the engine's figure in cents
    # @param total [Numeric] the whole set's total in cents
    # @param closure_gap [Numeric] review finding 1: what the figure plus the left-out sets miss of every record of the level
    #   (RatioParts#paid_in_closure_gap); a gap makes the set not tie even when the total equals the figure
    def money_result(figure:, total:, cur:, rule:, lines:, more: 0, left_out: [], closure_gap: 0, **extra)
      difference = total.to_d - figure.to_d
      closed = closure_gap.to_d.abs < 1
      ties = difference.abs < 1 && closed
      out = { figure: money(figure, cur), total: money(total, cur), ties:, rule:, lines:, more:, left_out: }
      out[:difference] = money(difference.abs < 1 ? closure_gap.to_d : difference, cur) unless ties
      out[:closure_difference] = money(closure_gap, cur) unless closed
      out.merge(extra)
    end

    # The lines of a page and how many more there are
    def page(lines)
      [lines.slice(@offset, PAGE) || [], [lines.size - @offset - PAGE, 0].max]
    end

    # "N other records" for what the user's scope hides (E32): one line, with its total, no names
    def other_line(count, cur, cents)
      { other_records: count, total: money(cents, cur), note: "#{count} other #{count == 1 ? 'record' : 'records'} you cannot open" }
    end

    # The relation limited to the records the user may open (E32). A subquery on the policy scope keeps it one query
    def visible(relation, klass)
      relation.where(id: Pundit.policy_scope(@user, klass).unscope(:order).select(:id))
    end

    # --- paid in (H17, H25, E28, E31, E32, E36) ---------------------------------------------------------------

    def paid_in
      relation = @parts.paid_in
      list = remittance_lines(relation)
      money_result(figure: @parts.collected_cents, total: list[:total], cur: fund_currency,
                   rule: "Verified remittances: collected amount, #{date_column_name} on or before #{date(@parts.end_date)}",
                   lines: list[:lines], more: list[:more], left_out: paid_in_left_out, closure_gap: @parts.paid_in_closure_gap)
    end

    # The words for the calculator's own paid-in date column (payment_date -> "payment date")
    def date_column_name = @parts.paid_in_date_column.to_s.humanize.downcase

    # Remittances as lines (page), with the whole set's total
    def remittance_lines(relation)
      cur = fund_currency
      column = @parts.paid_in_date_column
      count, cents = @parts.remittance_stats(relation)
      visible_rel = visible(relation, CapitalRemittance)
      vis_count, vis_cents = @parts.remittance_stats(visible_rel)
      rows = visible_rel.order(column, :id).offset(@offset).limit(PAGE)
                        .pluck(:id, :folio_id, :investor_name, :capital_call_id, column, :collected_amount_cents)
      calls = CapitalCall.where(id: rows.pluck(3)).pluck(:id, :name).to_h
      lines = rows.map do |id, folio, investor, call_id, on, collected|
        { date: date(on), folio_id: folio, investor:, call: ({ name: calls[call_id], view_link: capital_call_link(call_id) } if call_id),
          collected: money(collected, cur), view_link: remittance_link(id) }.compact
      end
      other = count - vis_count
      lines << other_line(other, cur, cents - vis_cents) if other.positive? && @offset + PAGE >= vis_count
      { lines:, more: [vis_count - @offset - PAGE, 0].max, total: cents }
    end

    def paid_in_left_out
      cur = fund_currency
      @parts.paid_in_left_out.filter_map do |kind, relation|
        count, cents = @parts.remittance_stats(relation)
        next if count.zero?

        why = kind == :not_verified ? "Remittance not verified" : "Remittance dated after #{date(@parts.end_date)}"
        { why:, count:, total: money(cents, cur), inputs: { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: "left_out", of: "paid_in_#{kind}" } }
      end
    end

    # --- distributions (E29) -------------------------------------------------------------------------------

    def distributions
      list = distribution_lines(@parts.distributions)
      basis = @parts.fund_level? ? "gross payable less reinvested" : "net payable"
      money_result(figure: @parts.distribution_cents, total: list[:total], cur: fund_currency,
                   rule: "Distribution payments marked completed, payment date on or before #{date(@parts.end_date)}: #{basis}",
                   lines: list[:lines], more: list[:more], left_out: distributions_left_out, closure_gap: @parts.distributions_closure_gap)
    end

    def distribution_lines(relation)
      cur = fund_currency
      count = relation.count
      cents = @parts.distribution_cents_of(relation)
      visible_rel = visible(relation, CapitalDistributionPayment)
      vis_count = visible_rel.count
      vis_cents = @parts.distribution_cents_of(visible_rel)
      rows = visible_rel.order(:payment_date, :id).offset(@offset).limit(PAGE)
                        .pluck(:id, :folio_id, :investor_name, :capital_distribution_id, :payment_date, :gross_payable_cents,
                               :reinvestment_with_fees_cents, :net_payable_cents)
      lines = rows.map { |row| distribution_line(row, cur) }
      other = count - vis_count
      lines << other_line(other, cur, cents - vis_cents) if other.positive? && @offset + PAGE >= vis_count
      { lines:, more: [vis_count - @offset - PAGE, 0].max, total: cents }
    end

    def distribution_line(row, cur)
      id, folio, investor, distribution_id, on, gross, reinvested, net = row
      line = { date: date(on), folio_id: folio, investor:,
               distribution: ({ view_link: capital_distribution_link(distribution_id) } if distribution_id), view_link: distribution_payment_link(id) }
      if @parts.fund_level?
        line.merge!(gross: money(gross, cur), reinvested: money(reinvested, cur), counted: money(gross - reinvested, cur))
      else
        line[:net_payable] = money(net, cur)
      end
      line.compact
    end

    def distributions_left_out
      cur = fund_currency
      @parts.distributions_left_out.filter_map do |kind, relation|
        count, cents = @parts.distribution_stats(relation)
        next if count.zero?

        why = kind == :not_completed ? "Payment not marked completed" : "Payment dated after #{date(@parts.end_date)}"
        { why:, count:, total: money(cents, cur), inputs: { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: "left_out", of: "distributions_#{kind}" } }
      end
    end

    # `left_out` (+ of): the excluded records themselves (E28, E29)
    def left_out
      return { error: "of must be one of: #{LEFT_OUT.join(', ')}" } unless LEFT_OUT.include?(@of)

      kind = @of.delete_prefix("paid_in_").delete_prefix("distributions_").to_sym
      if @of.start_with?("paid_in")
        relation = @parts.paid_in_left_out.fetch(kind)
        # Review finding 1: the figure is the grouped left-out query's (its own conditions), the total is the relation's lines,
        # so the tie compares two different reads; it used to compare the relation with itself
        figure = @parts.paid_in_left_out_stats.fetch(kind).last
        list = remittance_lines(relation)
      else
        relation = @parts.distributions_left_out.fetch(kind)
        figure = @parts.distribution_left_out_stats.fetch(kind).last
        list = distribution_lines(relation)
      end
      money_result(figure:, total: list[:total], cur: fund_currency, rule: left_out_rule(kind), lines: list[:lines], more: list[:more])
    end

    def left_out_rule(kind)
      { not_verified: "Remittances with a collected amount that are not verified, so paid in leaves them out (an IRR still counts their payments)",
        after_date: "Dated after #{date(@parts.end_date)}, so not counted yet",
        not_completed: "Payments not marked completed, so DPI and TVPI leave them out" }.fetch(kind)
    end

    # --- committed -----------------------------------------------------------------------------------------

    def committed
      return { error: "Committed capital is only used by Paid In to Committed Capital, a fund-level ratio" } unless @parts.fund_level?

      cur = fund_currency
      relation = @parts.commitments
      total = relation.sum(:committed_amount_cents)
      visible_rel = visible(relation, CapitalCommitment)
      vis_count = visible_rel.count
      vis_total = visible_rel.sum(:committed_amount_cents)
      rows = visible_rel.order(:id).offset(@offset).limit(PAGE).pluck(:id, :folio_id, :investor_name, :committed_amount_cents)
      lines = rows.map { |id, folio, investor, cents| { folio_id: folio, investor:, committed: money(cents, cur), view_link: commitment_link(id) }.compact }
      other = relation.count - vis_count
      lines << other_line(other, cur, total - vis_total) if other.positive? && @offset + PAGE >= vis_count
      money_result(figure: @parts.committed_cents, total:, cur:, rule: "Every commitment of the fund: committed amount", lines:,
                   more: [vis_count - @offset - PAGE, 0].max)
    end

    # --- entries: Cash In Hand, Net Current Assets, Portfolio FMV (H19) --------------------------------------

    def entries(name, figure_cents)
      data = entry_data(name)
      money_result(figure: figure_cents, total: data[:total], cur: fund_currency, rule: entry_rule(name), lines: data[:lines], left_out: data[:left_out],
                   **tracking_extra(figure_cents))
    end

    def entry_rule(name)
      if @parts.kyc_level?
        "The latest #{name} entry of each of the investor's folios on or before #{date(@parts.end_date)}"
      else
        "The latest #{name} entry on or before #{date(@parts.end_date)}"
      end
    end

    # The entries the calculator picked for one name, as lines (the user's own; the rest one "other records" line), with the
    # whole set's total and the later-dated entries the rule leaves out
    def entry_data(name)
      cur = fund_currency
      picks = @parts.entry_picks(name)
      ids = Pundit.policy_scope(@user, AccountEntry).unscope(:order).where(id: picks.map(&:id)).pluck(:id)
      seen, hidden = picks.partition { |entry| ids.include?(entry.id) }
      lines = seen.map { |entry| entry_line(entry, cur) }
      lines << other_line(hidden.size, cur, hidden.sum(&:amount_cents)) if hidden.any?
      later_count, later_cents = @parts.entries_after_date(name)
      left = later_count.positive? ? [{ why: "Entry dated after #{date(@parts.end_date)}", count: later_count, total: money(later_cents, cur) }] : []
      { lines:, total: picks.sum(&:amount_cents), left_out: left }
    end

    def entry_line(entry, cur)
      trace = { lookup: "trace_allocation_figure", name: entry.name, period_end: entry.reporting_date.iso8601, folio_id: entry.folio_id }.compact
      { name: entry.name, date: date(entry.reporting_date), amount: money(entry.amount_cents, cur), folio_id: entry.folio_id,
        view_link: account_entry_link(entry.id), trace: }.compact
    end

    # H19, E22 — a folio's value: its Portfolio FMV, Cash In Hand and Net Current Assets entries
    def folio_value
      return { error: "folio_value is for an investor's ratio; use fmv, cash_in_hand or net_current_assets for the fund's" } if @parts.fund_level?

      names = @of ? [@of] : FOLIO_ENTRY_NAMES
      return { error: "of must be one of: #{FOLIO_ENTRY_NAMES.join(', ')}" } unless names.all? { |name| FOLIO_ENTRY_NAMES.include?(name) }

      figures = { "Portfolio FMV" => @parts.fmv_cents, "Cash In Hand" => @parts.cash_in_hand_cents, "Net Current Assets" => @parts.net_current_assets_cents }
      data = names.map { |name| entry_data(name) }
      # E22 — an entry the calculator found none of, while the fund has a formula named like it: say which
      names.each_with_index { |name, index| data[index][:left_out].concat(similar_name_left_out(name, data[index])) }
      money_result(figure: names.sum { |name| figures[name] }, total: data.sum { |set| set[:total] }, cur: fund_currency,
                   rule: "The latest #{names.join(', ')} #{names.size == 1 ? 'entry' : 'entries'} on or before #{date(@parts.end_date)}",
                   lines: data.flat_map { |set| set[:lines] }, left_out: data.flat_map { |set| set[:left_out] })
    end

    # E22 — "no <name> entry on or before the date, but the fund has formulas named <x>": the calculator reads the exact
    # name only. Only when it picked nothing, so a set that ties never carries a false lead.
    def similar_name_left_out(name, data)
      return [] if data[:lines].any?

      similar = @parts.similar_names(name)
      return [] if similar.empty?

      [{ why: "No #{name} entry on or before #{date(@parts.end_date)}; the calculator reads that exact name only, and this fund has formulas with similar names",
         count: similar.size, names: similar }]
    end

    # --- FMV, per holding (H18, E30, X9) ----------------------------------------------------------------------

    def fmv
      return { error: "fmv is for the fund's ratio; an investor's value is read from its entries: use folio_value" } unless @parts.fund_level?

      cur = fund_currency
      calc = @parts.calc
      holdings = @parts.fund.aggregate_portfolio_investments.unscope(:order).order(:id).to_a
      # The engine's own quantity and FMV per holding (cached in the calculator, so this adds no query)
      held = holdings.map { |api| [api, api.net_quantity_on(@parts.end_date, parts: calc.quantity_parts_for(api))] }
      shares = held.reject { |_api, qty| qty.zero? }
      total = shares.sum { |api, _qty| calc.holding_fmv_cents(api) }
      zero = held.size - shares.size
      list = fmv_page(shares, cur)
      left = zero.positive? ? [{ why: "No shares held on #{date(@parts.end_date)}", count: zero, total: money(0, cur) }] : []
      money_result(figure: calc.fmv_cents, total:, cur:, rule: "Each holding: quantity on #{date(@parts.end_date)} × the valuation this fund accepts, converted to #{cur}",
                   lines: list[:lines], more: list[:more], left_out: left, **tracking_extra(calc.fmv_cents))
    end

    def fmv_page(shares, cur)
      calc = @parts.calc
      ids = Pundit.policy_scope(@user, AggregatePortfolioInvestment).unscope(:order).where(id: shares.map { |api, _qty| api.id }).pluck(:id)
      visible_shares = shares.select { |api, _qty| ids.include?(api.id) }
      hidden = shares - visible_shares
      slice, more = page(visible_shares)
      ActiveRecord::Associations::Preloader.new(records: slice.map(&:first), associations: :investment_instrument).call
      lines = slice.map { |api, qty| fmv_line(api, qty, cur) }
      lines << other_line(hidden.size, cur, hidden.sum { |api, _qty| calc.holding_fmv_cents(api) }) if hidden.any? && more.zero?
      { lines:, more: }
    end

    # One holding: quantity × price, the valuation and the rate behind the price (the FMV is the engine's own number)
    def fmv_line(api, quantity, cur)
      calc = @parts.calc
      date_text = date(@parts.end_date)
      valuation = api.accepted_valuation_on(@parts.end_date)
      rate = valuation && rate_for(valuation, cur)
      fmv_cents = calc.holding_fmv_cents(api)
      per_share = valuation && money(valuation.per_share_value_cents, valuation.currency)
      qty_text = quantity.to_d.to_s("F").delete_suffix(".0")
      working = rate ? "#{qty_text} × (#{per_share} × #{rate[:rate]}) = #{money(fmv_cents, cur)}" : "#{qty_text} × #{per_share} = #{money(fmv_cents, cur)}"
      { holding: [api.portfolio_company_name, api.investment_instrument&.name].compact_blank.join(" - "), quantity: qty_text,
        view_link: holding_link(api.id),
        valuation: valuation && { date: date(valuation.valuation_date), source: valuation.source, per_share:,
                                  view_link: valuation_link(valuation.id) },
        rate:, price: valuation && money(fmv_cents.to_d / quantity, cur), fmv: money(fmv_cents, cur), arithmetic: working,
        on: date_text }.compact
    end

    # The rate FxRateResolver picks for a pair, with how it was derived (E30). Reads through the engine's own resolver; a
    # derived rate it stores is rolled back, so a derived rate links its legs (they exist), never its own row (X9)
    def rate_hash(from, to, entity_id)
      return if from == to

      resolution = FxRateResolver.lookup(entity_id:, from:, to:, as_of: @parts.end_date, policy: SourcePolicy.for(@parts.fund))
      return unless resolution

      row = resolution.row
      out = { pair: "#{from} → #{to}", rate: resolution.rate.to_d.round(8).to_s("F"), date: date(resolution.as_of),
              kind: resolution.kind.to_s, source: resolution.source }
      if resolution.kind == :direct
        out[:view_link] = exchange_rate_link(row.id) if row&.persisted?
      else
        out[:legs] = [row&.leg1_id, row&.leg2_id].compact.map { |id| { view_link: exchange_rate_link(id) } }
      end
      out
    end

    def rate_for(valuation, cur) = rate_hash(valuation.currency, cur, valuation.entity_id)

    # An IRR in the tracking currency converts the end-date values at the end-date rate (fund_ratio_calcs.rb): show it
    def tracking_extra(figure_cents)
      return {} unless @parts.tracking? && %i[xirr gross_irr].include?(@result.base)

      fund = @parts.fund
      rate = rate_hash(fund.currency, fund.tracking_currency, fund.entity_id)
      return {} unless rate

      converted = figure_cents.to_d * rate[:rate].to_d
      { tracking_rate: rate,
        in_tracking_currency: { value: money(converted, fund.tracking_currency),
                                arithmetic: "#{money(figure_cents, fund.currency)} × #{rate[:rate]} = #{money(converted, fund.tracking_currency)}" } }
    end

    # --- formula (H24, R3) ----------------------------------------------------------------------------------

    def formula
      formulas = @parts.formulas
      cur = @parts.flow_currency
      formula = formulas.find { |candidate| candidate.id == @ratio_formula_id.to_i }
      unless formula
        return { error: "Pass ratio_formula_id of a ratio formula that adjusts this ratio",
                 formulas: formulas.map { |candidate| { ratio_formula_id: candidate.id, formula: candidate.to_s, action: candidate.action_text } } }
      end

      entries = @parts.formula_entries(formula).sort_by { |entry| [entry.reporting_date, entry.id] }
      sign = @parts.formula_sign(formula)
      ids = Pundit.policy_scope(@user, AccountEntry).unscope(:order).where(id: entries.map(&:id)).pluck(:id)
      visible_entries = entries.select { |entry| ids.include?(entry.id) }
      slice, more = page(visible_entries)
      lines = slice.map do |entry|
        { name: entry.name, date: date(entry.reporting_date), amount: money(sign * formula_amount(entry), cur), view_link: account_entry_link(entry.id) }
      end
      hidden = entries - visible_entries
      lines << other_line(hidden.size, cur, hidden.sum { |entry| sign * formula_amount(entry) }) if hidden.any? && more.zero?
      total = entries.sum { |entry| sign * formula_amount(entry) }
      # The figure is the engine's own reading of the formula's entries, not the lines this set shows
      figure = @parts.formula_entries(formula).sum { |entry| sign * formula_amount(entry) }
      money_result(figure:, total:, cur:, rule: "#{formula.action_text}: entries named #{formula.account_entry_names.join(', ')} dated on or before #{date(@parts.end_date)}",
                   lines:, more:, formula: { ratio_formula_id: formula.id, ratio: formula.ratio, label: formula.label, level: formula.level,
                                             side: @parts.formula_side(formula).to_s, skip_portfolio_fmv: formula.skip_portfolio_fmv || nil }.compact)
    end

    def formula_amount(entry) = @parts.tracking? ? entry.tracking_amount_cents : entry.amount_cents

    # --- MOIC (H6) --------------------------------------------------------------------------------------------

    def moic
      return { error: "MOIC is only worked out for the whole fund" } unless @parts.fund_level? && @result.base == :moic

      cur = @result.tracking_currency || fund_currency
      parts = MoicParts.new(@parts)
      holdings = parts.holdings.values.sort_by(&:id)
      ids = Pundit.policy_scope(@user, AggregatePortfolioInvestment).unscope(:order).where(id: holdings.map(&:id)).pluck(:id)
      visible_holdings = holdings.select { |holding| ids.include?(holding.id) }
      slice, more = page(visible_holdings)
      lines = slice.map { |holding| moic_line(holding, cur) }
      hidden = holdings - visible_holdings
      lines << { other_records: hidden.size, bought: money(hidden.sum(&:bought), cur), sold: money(hidden.sum(&:sold), cur), fmv: money(hidden.sum(&:fmv), cur) } if hidden.any? && more.zero?
      ties = parts.moic == @result.rebuilt.to_d.round(2)
      out = { figure: multiple(@result.rebuilt), total: multiple(parts.moic), ties:,
              rule: "(FMV + proceeds sold) ÷ cost bought, over the portfolio investments dated on or before #{date(@parts.end_date)}",
              lines:, more:, left_out: [],
              arithmetic: "#{money(parts.numerator, cur)} ÷ #{money(parts.denominator, cur)} = #{multiple(parts.moic)}" }
      out[:difference] = multiple(parts.moic - @result.rebuilt.to_d) unless ties
      out
    end

    def moic_line(holding, cur)
      records = holding.investments.first(5).map do |investment|
        { date: date(investment[:date]), kind: investment[:kind].to_s, amount: money(investment[:amount], cur),
          view_link: portfolio_investment_link(investment[:id]) }
      end
      { holding: holding.name, view_link: holding_link(holding.id), bought: money(holding.bought, cur), sold: money(holding.sold, cur),
        fmv: money(holding.fmv, cur), records:, more_records: [holding.investments.size - 5, 0].max }
    end

    # --- changed since (H26, E33) -----------------------------------------------------------------------------

    def changed_since
      changes = ChangedSince.new(fund: @parts.fund, commitment: @parts.commitment, end_date: @parts.end_date, computed_at: @ratio.created_at)
      summary = changes.call
      cur = fund_currency
      linked = ChangedSince::LISTED.keys.select { |kind| summary[:changes].key?(kind) }
      records = linked.flat_map { |kind| changes.changed_rows(kind, limit: @offset + PAGE) }
      records = records.sort_by { |row| [row[:entered], row[:id]] }.reverse
      slice = records.slice(@offset, PAGE) || []
      lines = slice.map do |row|
        { kind: row[:kind].to_s, date: date(row[:date]), entered: date(row[:entered]), edited: (date(row[:edited]) if row[:edited]),
          view_link: row[:view_link] }.compact
      end
      # The kinds without a screen to link to are one line each, with their counts
      (summary[:changes].keys - ChangedSince::LISTED.keys).each do |kind|
        change = summary[:changes][kind]
        lines << { kind: kind.to_s, added: change[:added], edited: change[:edited], removed: change[:removed], total: change[:total] }.compact if @offset.zero?
      end
      listed = linked.sum { |kind| summary[:changes][kind][:count] }
      more = [listed - @offset - PAGE, 0].max
      { figure: summary[:total_changes].to_s, total: (listed + (summary[:changes].keys - linked).sum { |kind| summary[:changes][kind][:count] }).to_s,
        ties: true, rule: "Records dated on or before #{date(@parts.end_date)} added, edited or deleted after #{date(@ratio.created_at)}, when the ratio was computed",
        lines:, more:, left_out: [], computed_on: date(@ratio.created_at), currency: cur }
    end

    # --- an effect or an IRR step of explain_ratio_change (H22, H23) -----------------------------------------------

    # Both ends of the change: the earlier ratio (same owner and name, on from_date) rebuilt, with this one
    # @return [Array(ChangeEffects, nil), Array(nil, Hash)]
    def change_effects
      return [nil, { error: "Pass from_date (YYYY-MM-DD): the earlier date the change is measured from" }] unless @from_date

      row = Pundit.policy_scope(@user, FundRatio).unscope(:order)
                  .where(fund_id: @ratio.fund_id, name: @ratio.name, end_date: @from_date, capital_commitment_id: @ratio.capital_commitment_id,
                         owner_type: @ratio.owner_type, scenario: "Default", computation_context_type: nil).order(id: :desc).first
      return [nil, { error: "No #{@ratio.name} is stored for #{date(@from_date)}" }] unless row

      earlier = RatioRebuild.call(row)
      return [nil, { error: earlier.error || "The earlier ratio is not rebuilt, so its change is not explained" }] unless earlier.rebuilt?

      # Review finding 4: an IRR that is Not defined (nil) on either side has no rate to compare; say so, as
      # explain_ratio_change does, instead of counting it as 0 %
      if earlier.rebuilt.nil? || @result.rebuilt.nil?
        undefined = [[row, earlier], [@ratio, @result]].select { |_r, res| res.rebuilt.nil? }.map { |r, _| date(r.end_date) }.join(" and ")
        return [nil, { reason: "irr_not_defined",
                       message: "#{@ratio.name} is Not defined on #{undefined} (every cash flow runs one way), so there is no rate to compare and no change to break into steps" }]
      end

      [ChangeEffects.new(earlier, @result), nil]
    end

    # The records between the two dates behind one effect; they add to the effect's amount (H22)
    def effect
      effects, error = change_effects
      return error unless effects
      return { error: "effect is for a TVPI, DPI or RVPI change; use irr_step for an IRR" } unless effects.multiple?

      found = effects.effects.find { |candidate| candidate.kind == @kind }
      return { error: "kind must be one of: #{effects.effects.map(&:kind).join(', ')}" } unless found

      body = case found.kind
             when "distributions" then effect_distributions(effects, found)
             when "paid_in" then effect_paid_in(effects, found)
             when "fmv_new_investments" then effect_new_investments(effects, found)
             when "fmv_revalued" then @parts.fund_level? ? effect_holdings(effects, found) : effect_entries(effects, found, "Portfolio FMV")
             when "cash_in_hand" then effect_entries(effects, found, "Cash In Hand")
             when "net_current_assets" then effect_entries(effects, found, "Net Current Assets")
             when "formula_adjustments" then effect_formulas(effects, found)
             else return { error: "#{found.kind} has no records to list: it is the ratio being 0 on one side" }
             end
      body.merge(effect: found.kind, label: found.label, from_date: date(effects.from.end_date), to_date: date(effects.to.end_date))
    end

    def window_text(effects) = "from #{date(effects.window.begin)} to #{date(effects.window.end)}"

    # The distribution payments completed between the two dates
    def effect_distributions(effects, found)
      relation = effects.to_parts.distributions.where(payment_date: effects.window)
      list = distribution_lines(relation)
      money_result(figure: found.cents, total: list[:total], cur: fund_currency, lines: list[:lines], more: list[:more],
                   rule: "Distribution payments marked completed with a payment date #{window_text(effects)}: #{@parts.fund_level? ? 'gross payable less reinvested' : 'net payable'}")
    end

    # The remittances verified between the two dates, and what ratio formulas changed in paid in
    def effect_paid_in(effects, found)
      c0 = effects.components(effects.from_parts)
      c1 = effects.components(effects.to_parts)
      relation = effects.to_parts.paid_in.where(@parts.paid_in_date_column => effects.window)
      list = remittance_lines(relation)
      formula_cents = (c1.adj_denominator - c1.denominator) - (c0.adj_denominator - c0.denominator)
      lines = list[:lines]
      lines += [{ label: "Ratio formula adjustment to paid in", amount: money(formula_cents, fund_currency) }] if formula_cents.nonzero? && @offset.zero?
      money_result(figure: found.cents, total: list[:total] + formula_cents, cur: fund_currency, lines:, more: list[:more],
                   rule: "Verified remittances: collected amount, #{date_column_name} #{window_text(effects)}")
    end

    # Holdings bought between the two dates, at cost (the fund's portfolio investments, buys)
    def effect_new_investments(effects, found)
      cur = fund_currency
      relation = effects.new_investments
      total = relation.sum(:amount_cents)
      visible_rel = visible(relation, PortfolioInvestment)
      vis_total = visible_rel.sum(:amount_cents)
      rows = visible_rel.order(:investment_date, :id).offset(@offset).limit(PAGE).pluck(:id, :portfolio_company_name, :investment_date, :quantity, :amount_cents)
      lines = rows.map { |id, company, on, quantity, cents| { holding: company, date: date(on), quantity: quantity.to_d.to_s("F").delete_suffix(".0"), cost: money(cents, cur), view_link: portfolio_investment_link(id) } }
      hidden = total - vis_total
      lines << other_line(relation.count - visible_rel.count, cur, hidden) if hidden.nonzero? && @offset + PAGE >= visible_rel.count
      money_result(figure: found.cents, total:, cur:, lines:, more: [visible_rel.count - @offset - PAGE, 0].max,
                   rule: "Purchases of holdings dated #{window_text(effects)}, at cost. Shares that came from a conversion are not a purchase")
    end

    # Each holding's value at both dates: what was bought at cost is its own effect, the rest is the revaluation (or sale)
    def effect_holdings(effects, found)
      cur = fund_currency
      rows = effects.holdings.select { |row| [row[:from], row[:to], row[:new_cost], row[:converted]].any?(&:nonzero?) }.sort_by { |row| row[:api].id }
      ids = Pundit.policy_scope(@user, AggregatePortfolioInvestment).unscope(:order).where(id: rows.map { |row| row[:api].id }).pluck(:id)
      shown, hidden = rows.partition { |row| ids.include?(row[:api].id) }
      slice, more = page(shown)
      ActiveRecord::Associations::Preloader.new(records: slice.pluck(:api), associations: %i[investment_instrument portfolio_company]).call
      lines = slice.map { |row| holding_effect_line(row, effects, cur) }
      lines << other_line(hidden.size, cur, hidden.sum { |row| row[:revalued] }) if hidden.any? && more.zero?
      money_result(figure: found.cents, total: effects.holdings.sum { |row| row[:revalued] }, cur:, lines:, more:,
                   rule: "Each holding's value on #{date(effects.to.end_date)} less its value on #{date(effects.from.end_date)}, less what was bought in between at cost")
    end

    def holding_effect_line(row, effects, cur)
      api = row[:api]
      before = api.accepted_valuation_on(effects.from.end_date)
      after = api.accepted_valuation_on(effects.to.end_date)
      { holding: [api.portfolio_company_name, api.investment_instrument&.name].compact_blank.join(" - "), view_link: holding_link(api.id),
        from: money(row[:from], cur), to: money(row[:to], cur), bought_at_cost: (money(row[:new_cost], cur) if row[:new_cost].nonzero?),
        converted_cost: (money(row[:converted], cur) if row[:converted].nonzero?), revalued: money(row[:revalued], cur),
        was: before && { date: date(before.valuation_date), per_share: money(before.per_share_value_cents, before.currency), view_link: valuation_link(before.id) },
        valuation: after && { date: date(after.valuation_date), per_share: money(after.per_share_value_cents, after.currency), view_link: valuation_link(after.id) },
        arithmetic: "#{money(row[:to], cur)} − #{money(row[:from], cur)}#{" − #{money(row[:new_cost], cur)} bought at cost" if row[:new_cost].nonzero?}#{" − #{money(row[:converted], cur)} moved by a conversion" if row[:converted].nonzero?} = #{money(row[:revalued], cur)}" }.compact
    end

    # Cash In Hand, Net Current Assets or a folio's Portfolio FMV: the entry picked at each date
    def effect_entries(effects, found, name)
      cur = fund_currency
      later = effects.to_parts.entry_picks(name)
      earlier = effects.from_parts.entry_picks(name)
      lines = later.map { |entry| entry_effect_line(entry, cur, 1, "on #{date(effects.to.end_date)}") } +
              earlier.map { |entry| entry_effect_line(entry, cur, -1, "on #{date(effects.from.end_date)}") }
      total = later.sum(&:amount_cents) - earlier.sum(&:amount_cents)
      money_result(figure: found.cents, total:, cur:, lines:, rule: "The latest #{name} entry on or before each date: later less earlier")
    end

    def entry_effect_line(entry, cur, sign, when_text)
      { name: entry.name, date: date(entry.reporting_date), counted: money(sign * entry.amount_cents, cur), as_at: when_text, view_link: account_entry_link(entry.id) }
    end

    # What ratio formulas add to (or take off) the numerator, at both dates
    def effect_formulas(effects, found)
      cur = fund_currency
      parts1 = effects.to_parts
      parts0 = effects.from_parts
      lines = parts1.formulas.select { |formula| parts1.formula_side(formula) == :numerator }.map do |formula|
        sign = parts1.formula_sign(formula)
        later = parts1.formula_entries(formula).sum { |entry| sign * formula_entry_amount(parts1, entry) }
        earlier = parts0.formula_entries(formula).sum { |entry| sign * formula_entry_amount(parts0, entry) }
        { formula: formula.to_s, action: formula.action_text, at_later: money(later, cur), at_earlier: money(earlier, cur), change: money(later - earlier, cur),
          inputs: { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: "formula", ratio_formula_id: formula.id }, cents: later - earlier }
      end
      # skip_portfolio_fmv: the formula takes the portfolio value out of the numerator once, whatever it adds back
      skip = parts1.formulas.any?(&:skip_portfolio_fmv)
      fmv_change = effects.components(effects.to_parts).fmv - effects.components(effects.from_parts).fmv
      lines << { formula: "Portfolio value left out (skip_portfolio_fmv)", change: money(-fmv_change, cur), cents: -fmv_change } if skip
      money_result(figure: found.cents, total: lines.sum { |line| line[:cents] }, cur:, lines: lines.map { |line| line.except(:cents) },
                   rule: "Ratio formulas on the numerator: their entries on or before each date, later less earlier")
    end

    def formula_entry_amount(parts, entry) = parts.tracking? ? entry.tracking_amount_cents : entry.amount_cents

    # One step of an IRR change: the flow list it was worked out from and the rate the service returned for it (H23)
    def irr_step
      effects, error = change_effects
      return error unless effects
      return { error: "irr_step is for an IRR change; use effect for a TVPI, DPI or RVPI change" } unless effects.irr?

      steps = effects.irr_steps
      return { error: effects.irr_error } unless steps

      found = steps.find { |candidate| candidate[:step] == @step }
      return { error: "step must be one of: #{steps.pluck(:step).join(', ')}" } unless found

      cur = flow_cur
      list = found[:flows].to_a
      groups = list.group_by { |flow| [flow.date, kind_of(flow)] }
      order = KIND_LABELS.keys
      lines = groups.sort_by { |(on, kind), _| [on, order.index(kind) || order.size] }.map do |(on, kind), items|
        { date: date(on), kind: KIND_LABELS.fetch(kind), count: items.size, amount: money(items.sum { |flow| flow.amount.to_d }, cur) }
      end
      slice, more = page(lines)
      net = list.sum { |flow| flow.amount.to_d }
      money_result(figure: net, total: groups.values.flatten.sum { |flow| flow.amount.to_d }, cur:, lines: slice, more:,
                   rule: "Step #{found[:step]}: #{found[:label]}",
                   step: found[:step], rate: percent(found[:rate]), points: format("%.2f", found[:points]), arithmetic: found[:arithmetic],
                   flows: list.size, from_date: date(effects.from.end_date))
    end

    # --- IRR cash flows (H7, H8, H20, E35) ----------------------------------------------------------------------

    def flows
      @flows ||= @result.cash_flows.to_a
    end

    def prefixes = @prefixes ||= FlowSummary.formula_prefixes

    def kind_of(flow) = FlowSummary.kind_of(flow, formula_prefixes: prefixes)

    def flow_cur = @parts.flow_currency

    def cash_flows
      return { error: "#{@result.name} has no cash flows; open its other inputs" } unless flows.any? || %i[xirr gross_irr moic].include?(@result.base)

      @group == "record" ? record_flows : grouped_flows
    end

    # The whole flow set's net, as the explanation shows it
    def net_cents = flows.sum { |flow| flow.amount.to_d }

    def grouped_flows
      cur = flow_cur
      groups = flows.group_by { |flow| [flow.date, kind_of(flow)] }
      order = KIND_LABELS.keys
      lines = groups.sort_by { |(on, kind), _| [on, order.index(kind) || order.size] }.map do |(on, kind), items|
        line = { date: date(on), kind: KIND_LABELS.fetch(kind), count: items.size, amount: money(items.sum { |flow| flow.amount.to_d }, cur) }
        line[:inputs] = end_value_inputs(kind)
        line.compact
      end
      slice, more = page(lines)
      # FP-G10: XirrCashflow#sum works now, so no `to_a` workaround
      figure = @result.cash_flows&.sum { |flow| flow.amount.to_d } || 0
      money_result(figure:, total: groups.values.flatten.sum { |flow| flow.amount.to_d }, cur:,
                   rule: "Every remittance payment and distribution payment on or before #{date(@parts.end_date)}, then the value on #{date(@parts.end_date)}",
                   lines: slice, more:, ratio_rate: percent(@result.rebuilt), flows: flows.size, stored_cash_flows_document: stored_document)
    end

    # The end-date value flows open their own sets
    def end_value_inputs(kind)
      name = { fmv: "Portfolio FMV", cash_in_hand: "Cash In Hand", net_current_assets: "Net Current Assets" }[kind]
      return unless name

      if @parts.fund_level?
        { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: { fmv: "fmv", cash_in_hand: "cash_in_hand", net_current_assets: "net_current_assets" }.fetch(kind) }
      else
        { lookup: RatioExplanation::LOOKUP, fund_ratio_id: @ratio.id, input: "folio_value", of: name }
      end
    end

    # Each payment as a line, with its folio and investor as the screens show them to this user (H8, E32, E35)
    def record_flows
      cur = flow_cur
      flows_sorted = flows.each_with_index.sort_by { |flow, index| [flow.date, KIND_LABELS.keys.index(kind_of(flow)) || 99, FlowSummary.record_id(flow).to_i, index] }.map(&:first)
      visible_ids = visible_record_ids
      visible_flows, hidden_flows = flows_sorted.partition { |flow| record_visible?(flow, visible_ids) }
      slice, more = page(visible_flows)
      details = record_details(slice)
      lines = slice.map { |flow| record_line(flow, details, cur) }
      lines << other_line(hidden_flows.size, cur, hidden_flows.sum { |flow| flow.amount.to_d }) if hidden_flows.any? && more.zero?
      money_result(figure: net_cents, total: flows.sum { |flow| flow.amount.to_d }, cur:,
                   rule: "Every remittance payment and distribution payment on or before #{date(@parts.end_date)}, then the value on #{date(@parts.end_date)}",
                   lines:, more:, flows: flows.size, stored_cash_flows_document: stored_document)
    end

    # Ids of payments the user may open, among the flows' records (the policy scope is asked once per kind)
    def visible_record_ids
      remittance_ids = flows.select { |flow| kind_of(flow) == :paid_in }.filter_map { |flow| FlowSummary.record_id(flow) }.uniq
      distribution_ids = flows.select { |flow| DISTRIBUTION_KINDS.include?(kind_of(flow)) }.filter_map { |flow| FlowSummary.record_id(flow) }.uniq
      { paid_in: scoped_ids(CapitalRemittancePayment, remittance_ids), distribution: scoped_ids(CapitalDistributionPayment, distribution_ids) }
    end

    def scoped_ids(klass, ids)
      ids.each_slice(1000).flat_map { |slice| Pundit.policy_scope(@user, klass).unscope(:order).where(id: slice).pluck(:id) }.to_set
    end

    def record_visible?(flow, visible_ids)
      case kind_of(flow)
      when :paid_in then visible_ids[:paid_in].include?(FlowSummary.record_id(flow))
      when :distribution_gross, :reinvested then visible_ids[:distribution].include?(FlowSummary.record_id(flow))
      else true
      end
    end

    # Folio, investor and (tracking currency) the fund-currency amount for the page's payments
    def record_details(slice)
      remittance_ids = slice.select { |flow| kind_of(flow) == :paid_in }.filter_map { |flow| FlowSummary.record_id(flow) }
      distribution_ids = slice.select { |flow| DISTRIBUTION_KINDS.include?(kind_of(flow)) }.filter_map { |flow| FlowSummary.record_id(flow) }
      payments = CapitalRemittancePayment.where(id: remittance_ids).joins(:capital_remittance)
                                         .pluck("capital_remittance_payments.id", "capital_remittances.folio_id", "capital_remittances.investor_name",
                                                "capital_remittance_payments.amount_cents", "capital_remittance_payments.tracking_amount_cents")
                                         .to_h { |id, folio, investor, amount, tracking| [[:paid_in, id], { folio:, investor:, amount:, tracking: }] }
      payouts = CapitalDistributionPayment.where(id: distribution_ids)
                                          .pluck(:id, :folio_id, :investor_name, :gross_payable_cents, :tracking_gross_payable_cents)
                                          .to_h { |id, folio, investor, amount, tracking| [[:distribution, id], { folio:, investor:, amount:, tracking: }] }
      payments.merge(payouts)
    end

    def record_line(flow, details, cur)
      kind = kind_of(flow)
      id = FlowSummary.record_id(flow)
      line = { date: date(flow.date), kind: KIND_LABELS.fetch(kind), amount: money(flow.amount, cur) }
      case kind
      when :paid_in
        line.merge!(record_fields(details[[:paid_in, id]], cur), { view_link: remittance_payment_link(id) })
      when :distribution_gross, :reinvested
        line.merge!(record_fields(details[[:distribution, id]], cur), { view_link: distribution_payment_link(id) })
      else line[:inputs] = end_value_inputs(kind)
      end
      line.compact
    end

    # E35 — in tracking currency the flow is the stored tracking amount; show the fund-currency amount and the rate between them
    def record_fields(detail, cur)
      return {} unless detail

      fields = { folio_id: detail[:folio], investor: detail[:investor] }
      if @parts.tracking? && detail[:amount].to_d.nonzero?
        fields[:in_fund_currency] = money(detail[:amount], fund_currency)
        fields[:rate_used] = (detail[:tracking].to_d / detail[:amount].to_d).round(6).to_s("F")
      end
      fields.merge(currency: cur).except(:currency)
    end

    def stored_document
      scope = Pundit.policy_scope(@user, Document).unscope(:order).where(owner_type: "FundRatio", owner_id: @ratio.id)
      id, name = scope.where("documents.name LIKE ?", "Cash Flows -%").order(id: :desc).pick(:id, :name)
      { name:, view_link: "/documents/#{id}" } if id
    end

    # --- verify: prove the IRR (H20) ----------------------------------------------------------------------------

    # Act/365 from the first flow, in BigDecimal. The service returns the rate rounded to 2 dp, so the exact rate that
    # nets the flows to zero is solved here (Newton with a bisection fallback); it is then shown beside the rate the
    # engine returned, and the present values add up to within ₹1 of zero.
    def verification
      return { error: "No IRR to prove: #{@result.name} is not an IRR" } unless %i[xirr gross_irr].include?(@result.base)

      cur = flow_cur
      sorted = flows.sort_by(&:date)
      return { rate: percent(@result.rebuilt) || "Not defined", defined: false, note: "Fewer than two cash flows: no rate can be worked out (the stored IRR is Not defined, not 0 %)" } if sorted.size < 2

      by_day = sorted.group_by(&:date).transform_values { |items| items.sum { |flow| flow.amount.to_d } }
      first = by_day.keys.min
      years = by_day.keys.sort.index_with { |on| BigDecimal((on - first).to_i) / 365 }
      amounts = by_day.keys.sort.map { |on| by_day[on] }
      # Review finding 3: the engine now gives NULL "Not defined" for this, not 0 % (an older stored 0.0 row may mean the same)
      return { rate: percent(@result.rebuilt) || "Not defined", defined: false, note: "All cash flows are one sign: no rate can be worked out, so the IRR is Not defined (an older stored 0.0 % may mean the same)" } unless amounts.any?(&:positive?) && amounts.any?(&:negative?)

      rate = solve_rate(years.values.map(&:to_f), amounts.map(&:to_f), @result.rebuilt.to_f / 100)
      verify_lines(by_day, years, rate, cur)
    end

    def verify_lines(by_day, years, rate, cur)
      base = BigDecimal(rate.to_s) + 1
      log = BigMath.log(base, 40)
      rows = by_day.keys.sort.map do |on|
        t = years[on]
        factor = BigMath.exp(-t * log, 40)
        { on:, t:, factor:, present: by_day[on] * factor }
      end
      sum = rows.sum { |row| row[:present] }
      lines = rows.map { |row| { date: date(row[:on]), years: row[:t].round(4).to_s("F"), factor: row[:factor].round(4).to_s("F"), present_value: money(row[:present], cur) } }
      slice, more = page(lines)
      ties = sum.abs <= VERIFY_TOLERANCE_CENTS
      { rate: percent(@result.rebuilt), rate_exact: BigDecimal(rate.to_s).round(8).to_s("F"), day_count: "Actual/365 from #{date(by_day.keys.min)}",
        matches_engine: (BigDecimal(rate.to_s) * 100).round(2) == @result.rebuilt.to_d.round(2),
        lines: slice, more:, sum: money(sum, cur), ties:,
        arithmetic: "#{rows.map { |row| money(row[:present], cur) }.first(8).join(' + ')}#{' + …' if rows.size > 8} = #{money(sum, cur)} (zero within ₹1 at the rate shown)" }
    end

    # The rate r with sum(a_i / (1 + r)^t_i) = 0: Newton from the engine's rate, bisection if it leaves the bracket
    def solve_rate(times, amounts, guess)
      npv = ->(r) { times.zip(amounts).sum { |t, a| a * ((1 + r)**-t) } }
      slope = ->(r) { times.zip(amounts).sum { |t, a| -t * a * ((1 + r)**(-t - 1)) } }
      r = guess
      100.times do
        break if (1 + r) <= 0

        value = npv.call(r)
        step = value / slope.call(r)
        break if step.nan? || step.infinite?

        r -= step
        return r if step.abs < 1e-15
      end
      bisect(npv)
    end

    def bisect(npv)
      low = -0.999999
      high = 1000.0
      200.times do
        mid = (low + high) / 2
        (npv.call(low) * npv.call(mid)).negative? ? high = mid : low = mid
      end
      (low + high) / 2
    end
  end
end
