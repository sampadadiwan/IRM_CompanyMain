# frozen_string_literal: true

# explain_ratio_change: why a fund's or an investor's ratio rose or fell between two dates. Both ratios are rebuilt with
# the engine's own calculator (RatioRebuild); the change is then split into effects that ADD UP to it exactly
# (ChangeEffects) and `check` says so. An IRR is moved in three steps (irr_steps). Every effect carries `inputs` to
# open its records with list_ratio_inputs `effect` / `irr_step`.
#
# The earlier ratio is checked first: when its stored figure no longer matches what its records give today (E7: the
# 18/05 TVPI of 6.63x rebuilds as 1.73x), that is said before anything else, because then most of the "change" the
# user sees is a recompute, not the market. The effects explain the REBUILT figures.
#
# Worked examples H11, H12, H13, E7, E27 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class RatioChange
    include Formatting

    LOOKUP = RatioExplanation::LOOKUP

    # How many holdings an effect names before "more" (the rest open with list_ratio_inputs)
    NAMED_HOLDINGS = 5

    # @param user [User]
    # @param fund_id [Integer]
    # @param name [String] "TVPI", "IRR", ...
    # @param from_date [String, Date, nil] default: the date stored just before to_date
    # @param to_date [String, Date, nil] default: the latest date stored
    # @param folio_id [String, nil] / @param investor_name [String, nil] for an investor's ratio
    def initialize(user, fund_id:, name:, from_date: nil, to_date: nil, folio_id: nil, investor_name: nil)
      @user = user
      @fund_id = fund_id
      @name = name
      @from_date = from_date.presence&.to_date
      @to_date = to_date.presence&.to_date
      @folio_id = folio_id
      @investor_name = investor_name
      @finder = RatioFinder.new(user)
    end

    # @return [Hash]
    def call
      to_row, other = @finder.call(fund_id: @fund_id, name: @name, end_date: @to_date, folio_id: @folio_id, investor_name: @investor_name)
      return other.is_a?(Hash) ? other : { error: other } unless to_row

      # X2 — a ratio the user may not open reads as missing (the finder applied Pundit)
      from_row, answer = earlier_row(to_row)
      return answer unless from_row

      RatioRebuild.read_only { explain(from_row, to_row) }
    end

    private

    # E27 — the row before: the one asked for, else the date stored just before
    # @return [Array(FundRatio, nil), Array(nil, Hash)]
    def earlier_row(to_row)
      fund = to_row.fund
      commitment = to_row.capital_commitment
      dates = @finder.level_rows(fund, commitment, nil).where(fund_ratios: { end_date: ...to_row.end_date })
      on = @from_date || dates.maximum(:end_date)
      return [nil, only_one_date(fund, commitment, to_row)] unless on
      return [nil, { error: "from_date must be before #{date(to_row.end_date)}" }] if on >= to_row.end_date

      row, other = @finder.call(fund_id: fund.id, name: to_row.name, end_date: on, folio_id: commitment&.folio_id)
      if row
        [row, nil]
      else
        [nil, other.is_a?(Hash) ? other.merge(on: date(on)) : { error: other }]
      end
    end

    # E27 — only one date is stored: there is nothing to compare with
    def only_one_date(fund, commitment, to_row)
      dates = @finder.level_rows(fund, commitment, nil).distinct.order(:end_date).limit(10).pluck(:end_date)
      { reason: "only_one_date", ratio: { name: to_row.name, as_of: date(to_row.end_date), view_link: fund_ratio_link(to_row.id) },
        detail: "Ratios are stored for one date only (#{dates.map { |d| date(d) }.join(', ')}), so there is no earlier figure to compare #{to_row.name} with.",
        dates: dates.map { |d| date(d) },
        what_to_do: "Press Compute Ratios on the fund's Ratios tab for the earlier date, then ask again" }
    end

    def explain(from_row, to_row)
      from = RatioRebuild.call(from_row)
      to = RatioRebuild.call(to_row)
      head = header(from_row, to_row, from, to)
      # E12, E13 — rows CapHive did not compute here
      return head.merge(message: "A ratio from an upload or a scenario run is not rebuilt, so its change is not explained here") unless from.rebuilt? && to.rebuilt?

      # FP-G3: an IRR that is Not defined on either date has no rate to compare, so no change to explain
      undefined = [[from_row, from], [to_row, to]].select { |_row, result| result.rebuilt.nil? }
      return head.merge(message: "#{to_row.name} is Not defined on #{undefined.map { |row, _| date(row.end_date) }.join(' and ')} (every cash flow runs one way), so there is no rate to compare and no change to explain", reason: "irr_not_defined") if undefined.any?

      head.merge(change_for(from, to, from_row, to_row))
    end

    def header(from_row, to_row, from, to)
      fund = to_row.fund
      out = { ratio: to_row.name, level: level_name(to_row), fund: { name: fund.name, currency: fund.currency, view_link: fund_link(fund.id) } }
      out[:folio] = folio_hash(to_row.capital_commitment) if to_row.capital_commitment
      # E7 — an earlier ratio that no longer matches its records is said first
      out[:earlier_ratio_out_of_date] = stale_note(from_row, from, "earlier") if from.mode == :rebuilt_differs
      out[:later_ratio_out_of_date] = stale_note(to_row, to, "later") if to.mode == :rebuilt_differs
      out[:from] = side(from_row, from)
      out[:to] = side(to_row, to)
      out
    end

    # B10-1 — shared wording (a company row and a holding row are told apart)
    def level_name(row) = level_label(row)

    def folio_hash(commitment) = { investor: commitment.investor_name, folio_id: commitment.folio_id, view_link: commitment_link(commitment.id) }

    def side(row, result)
      out = { as_of: date(row.end_date), stored: row.display_value.presence || row.value.to_s, view_link: fund_ratio_link(row.id) }
      out[:rebuilt] = shown(result.base, result.rebuilt) if result.rebuilt?
      out[:matches] = result.matches? if result.rebuilt?
      out[:reason] = result.error if result.mode == :could_not_rebuild
      out
    end

    def stale_note(row, result, which)
      "The #{which} ratio (#{date(row.end_date)}) was stored as #{row.display_value.presence || row.value} but its records now give #{shown(result.base, result.rebuilt)}. " \
        "The change below is worked out between the rebuilt figures; the difference from what the Ratios tab shows is a recompute, not a movement in the fund."
    end

    # FP-G3: nil is a Not defined IRR
    def shown(base, value)
      if value.nil?
        "Not defined"
      else
        (%i[xirr gross_irr].include?(base) ? percent(value) : multiple(value))
      end
    end

    # --- the change and its working -------------------------------------------------------------------------

    def change_for(from, to, from_row, to_row)
      # Each end must have been worked out, or the engine's own reason is the answer
      broken = [from, to].find { |result| !result.rebuilt? }
      return { message: broken.error } if broken

      effects = ChangeEffects.new(from, to)
      if effects.multiple? then multiple_change(from, to, effects, from_row, to_row)
      elsif effects.irr? then irr_change(from, to, effects, from_row, to_row)
      else { message: "#{to.name} is rebuilt for both dates (#{shown(to.base, from.rebuilt)} then #{shown(to.base, to.rebuilt)}), but its change is explained for IRR, TVPI, DPI and RVPI only" }
      end
    end

    # H11, H13 — a multiple: exact, additive effects
    def multiple_change(from, to, effects, from_row, to_row)
      out = { change: points_text(effects.shown_change), rebuilt_change: "#{multiple(to.rebuilt)} − #{multiple(from.rebuilt)}" }
      out[:stored_change] = stored_change(from, to, from_row, to_row, multiple(to_row.value), multiple(from_row.value))
      # Only what moved is listed; the rest are named, so "nothing else changed" is visible and can still be opened
      moved, still = effects.effects.partition { |effect| effect.points.nonzero? || effect.cents.nonzero? }
      out[:effects] = moved.map { |effect| effect_hash(effect, effects, from, to_row) }
      out[:unchanged] = still.map(&:kind) if still.any?
      out[:check] = multiple_check(effects, from, to, moved)
      out[:main_cause] = main_cause(effects)
      out[:note] = effects.note if effects.note
      out.compact
    end

    # What the Ratios tab shows, when it differs from what the records give (E7)
    def stored_change(from, to, from_row, to_row, to_text, from_text)
      return if from.matches? && to.matches?

      "#{to_text} − #{from_text} (as stored: #{to_row.display_value.presence || to_text} and #{from_row.display_value.presence || from_text})"
    end

    def effect_hash(effect, effects, from, to_row)
      shown_points = effects.shown_points.fetch(effect)
      fund_level = effects.to_parts.fund_level?
      out = { kind: effect.kind, label: effect.label, points: points_text(shown_points), amount: money(effect.cents, effects.currency),
              arithmetic: "#{effect.arithmetic}#{points_text(shown_points)}" }
      out[:holdings] = holding_lines(effects) if effect.kind == "fmv_revalued" && fund_level
      out[:inputs] = { lookup: LOOKUP, fund_ratio_id: to_row.id, input: "effect", kind: effect.kind, from_date: from.end_date.iso8601 } unless effect.kind == "no_paid_in"
      out.compact
    end

    # The holdings that moved most (revalued or sold), with both valuations (H11)
    def holding_lines(effects)
      moved = effects.holdings.select { |row| row[:revalued].nonzero? }.sort_by { |row| -row[:revalued].abs }
      named = moved.first(NAMED_HOLDINGS)
      ActiveRecord::Associations::Preloader.new(records: named.pluck(:api), associations: %i[investment_instrument portfolio_company]).call
      lines = named.map { |row| holding_line(row, effects) }
      { lines:, more: [moved.size - named.size, 0].max }
    end

    def holding_line(row, effects)
      cur = effects.currency
      api = row[:api]
      before = api.accepted_valuation_on(effects.from.end_date)
      after = api.accepted_valuation_on(effects.to.end_date)
      { name: [api.portfolio_company_name, api.investment_instrument&.name].compact_blank.join(" - "), from: money(row[:from], cur), to: money(row[:to], cur),
        bought_at_cost: (money(row[:new_cost], cur) if row[:new_cost].nonzero?), converted_cost: (money(row[:converted], cur) if row[:converted].nonzero?),
        revalued: money(row[:revalued], cur), view_link: holding_link(api.id),
        valuation: after && { date: date(after.valuation_date), view_link: valuation_link(after.id) },
        was: before && { date: date(before.valuation_date), view_link: valuation_link(before.id) } }.compact
    end

    # H11 — the effects add up to the change: shown (4 dp) and exact (Rational)
    def multiple_check(effects, from, to, moved)
      # The unchanged effects are 0 exactly, so leaving them out of the sum changes nothing
      shown = moved.map { |effect| effects.shown_points.fetch(effect) }
      total = effects.shown_change
      sum = shown.empty? ? "Nothing moved" : signed_sum(shown.map { |value| points_text(value) })
      { arithmetic: "#{sum} = #{points_text(total)} = #{multiple(to.rebuilt)} − #{multiple(from.rebuilt)}", ties: effects.ties? && shown.sum == total }
    end

    def main_cause(effects)
      top = effects.effects.max_by { |effect| effect.points.abs }
      top&.points&.nonzero? ? top.kind : nil
    end

    # --- an IRR: three steps ---------------------------------------------------------------------------------

    # H12 — A, B and C add up to the change in the rate
    def irr_change(from, to, effects, from_row, to_row)
      steps = effects.irr_steps
      return { message: effects.irr_error, reason: effects.irr_error } unless steps

      change = pct(to.rebuilt) - pct(from.rebuilt)
      points = steps.pluck(:points)
      out = { change: plain(change), rebuilt_change: "#{percent(to.rebuilt)} − #{percent(from.rebuilt)}" }
      out[:stored_change] = stored_change(from, to, from_row, to_row, percent(to_row.value), percent(from_row.value))
      out[:irr_steps] = steps.map do |step|
        { step: step[:step], label: step[:label], points: plain(step[:points]), rate: percent(step[:rate]), arithmetic: step[:arithmetic],
          inputs: { lookup: LOOKUP, fund_ratio_id: to_row.id, input: "irr_step", step: step[:step], from_date: from.end_date.iso8601 } }
      end
      out[:in_words] = irr_in_words(effects)
      out[:check] = { arithmetic: "#{signed_sum(points.map { |value| plain(value) })} = #{plain(points.sum)} = #{percent(to.rebuilt)} − #{percent(from.rebuilt)}",
                      ties: points.sum == change }
      out[:main_cause] = steps.max_by { |step| step[:points].abs }&.then { |step| step[:points].nonzero? ? { "A" => "time", "B" => "calls_and_distributions", "C" => "value" }.fetch(step[:step]) : nil }
      out.compact
    end

    # The steps say how far the rate moved; people ask what happened: "30.02 crore came in and the value rose by 29.04 crore"
    def irr_in_words(effects)
      moved = effects.irr_money
      say = ->(cents) { ComplianceFormat.amount_cr(cents.abs.to_d / 100, effects.currency) }
      rose = moved[:value_change].negative? ? "fell by" : "rose by"
      back = moved[:given_back].round.zero? ? "" : ", #{say[moved[:given_back]]} was given back"
      came = moved[:put_in].round.zero? ? "No new money came in" : "#{say[moved[:put_in]]} was put in"
      "Between the two dates: #{came}#{back}, and the value of what is held #{rose} #{say[moved[:value_change]]}"
    end

    # --- text ------------------------------------------------------------------------------------------------

    def pct(value) = BigDecimal(value.to_d.round(2).to_s)

    def plain(value) = format("%.2f", value)

    # Points as shown: 4 dp, sign first ("-0.2050x")
    def points_text(value) = "#{'-' if value.negative?}#{format('%.4f', value.abs)}x"

    # "-3.08 + 0.00 - 9.41"
    def signed_sum(texts)
      texts.each_with_index.map do |text, index|
        if index.zero?
          text
        else
          (text.start_with?("-") ? "- #{text.delete_prefix('-')}" : "+ #{text}")
        end
      end.join(" ")
    end
  end
end
