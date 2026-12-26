# frozen_string_literal: true

# FP-G1 / G9: collects the working of ONE ratio while its calculator computes it, so FundRatiosJob can store it
# (FundRatioWorking) beside the FundRatio. Nothing here changes a figure: the calculator only reports what it just
# used (the totals it was handed, the entries a formula took, the cash flows it built) and the job writes it down.
#
# Hooks (each a single `working_recorder&.` line in FundRatioCalcs): pre_formulas / fmv_backed_out / formula_entries /
# post_formulas around apply_static_formulas, formula_entries again from apply_formula_cashflows, irr_flows from xirr and
# gross_portfolio_irr, moic_parts from moic_components.
#
# Shape (version 1), a plain Hash that is stored as JSON:
#   kind: "multiple" (DPI RVPI TVPI) | "ratio" (Paid In to Committed Capital, Portfolio Value to Cost) | "moic" | "irr"
#   multiples: parts { numerator: [{part, cents}], denominator: [{part, cents}] } as the engine had them BEFORE the
#     formulas, formula_adjustments [{ratio_formula_id, name, applies_to, cents (signed), entry_ids}], result
#   irr: flows [{date, kind, cents, count}] summed by (date, kind) the way RatioReview::FlowSummary groups them,
#     end_values {fmv_cents, cash_in_hand_cents, nca_cents}, formula_adjustments, result (nil = "Not defined", FP-G3)
#   every kind: inputs {remittance_ids, remittance_payment_ids, distribution_payment_ids, value_entry_ids, holding_ids,
#     portfolio_investment_ids, commitment_ids} (only the sets the ratio reads; a set over MAX_IDS is dropped and named
#     in ids_truncated), inputs_fingerprint (SHA-256 of the whole working, so a truncated set still counts)
#
# Worked examples H1, H4, E5 — docs/modules/ai/support_assistant_engine_fixes.md §4 FP-G1
class FundRatioWorkingRecorder
  MAX_IDS = 20_000

  # Remembers an owner's input id lists across the ratios computed for it (one query per list per owner, not per ratio)
  class InputIds
    def initialize(calc)
      @calc = calc
      @memo = {}
    end

    def remittance_ids = @memo[:remittance_ids] ||= ids_of(@calc.collected_remittances)
    def commitment_ids = @memo[:commitment_ids] ||= ids_of(@calc.committed_commitments)
    def distribution_payment_ids = @memo[:distribution_payment_ids] ||= ids_of(@calc.completed_distribution_payments)

    # The latest entry of each named value line the ratio reads (a folio / the fund: one each; an investor: one per folio)
    def value_entry_ids(names)
      @memo[[:value_entry_ids, names]] ||= names.flat_map do |name|
        if @calc.respond_to?(:value_entries)
          @calc.value_entries(name).unscope(:order).pluck(:id)
        else
          # The exact lookup the figure used: an id-only query can pick a different row when two entries share the
          # latest date (MySQL chooses another index), and the working must cite the entry whose amount was used.
          # At most one row per name per owner, so the wide columns cost little.
          [@calc.value_entry(name)&.id].compact
        end
      end
    end

    # The fund's holdings: what its portfolio value is read from
    def holding_ids = @memo[:holding_ids] ||= ids_of(@calc.aggregate_portfolio_investments)

    private

    def ids_of(relation)
      relation.unscope(:order).pluck(relation.klass.arel_table[:id])
    end
  end

  # How each ratio's stored name maps to its working's kind
  KINDS = { "DPI" => "multiple", "RVPI" => "multiple", "TVPI" => "multiple", "PIC" => "ratio",
            "Portfolio Value to Cost" => "ratio", "MOIC" => "moic" }.freeze

  attr_reader :ratio_name

  # @param calc [FundRatioCalcs] the calculator the ratio is computed with
  # @param input_ids [InputIds] the owner's shared id lists
  def initialize(calc, input_ids)
    @calc = calc
    @input_ids = input_ids
    @adjustments = []
    @fmv_backed_out = nil
  end

  # --- hooks, called by the calculator -------------------------------------------------------------------------------

  # The totals apply_static_formulas was handed, before any formula
  def pre_formulas(ratio_name, numerator, denominator, fmv)
    @ratio_name = ratio_name
    @pre_numerator = numerator
    @pre_denominator = denominator
    @fmv = fmv
  end

  # The portfolio value a skip_portfolio_fmv formula took out of the numerator (once per ratio)
  def fmv_backed_out(fmv)
    @adjustments << { ratio_formula_id: nil, name: "Portfolio value left out (skip portfolio FMV)", applies_to: "numerator",
                      cents: -fmv.to_d.to_f, entry_ids: [] }
  end

  # The entries one formula took, and what they did to the ratio (signed cents on the side it adjusts)
  def formula_entries(formula, entries, use_tracking_currency)
    amount = entries.sum { |ae| use_tracking_currency ? ae.tracking_amount_cents : ae.amount_cents }
    sign = formula.action.to_s.start_with?("add") ? 1 : -1
    # A list over MAX_IDS is dropped and flagged (the fingerprint still covers the cents and the count)
    too_many = entries.size > MAX_IDS
    @adjustments << { ratio_formula_id: formula.id, name: formula_name(formula), applies_to: formula.action.to_s,
                      cents: (sign * amount).to_d.to_f, entry_count: entries.size,
                      entry_ids: too_many ? [] : entries.map(&:id), entry_ids_truncated: too_many }
  end

  def post_formulas(numerator, denominator)
    @post_numerator = numerator
    @post_denominator = denominator
  end

  # The cash flows an IRR was worked out from, as finished, and the end-date values it added
  def irr_flows(cash_flows, end_values)
    @cash_flows = cash_flows.to_a
    @end_values = end_values
  end

  # MOIC's totals before the formulas
  def moic_parts(fmv:, sold:, bought:, investment_ids:)
    @moic = { fmv:, sold:, bought: }
    @investment_ids = investment_ids
  end

  # --- the working -----------------------------------------------------------------------------------------------------

  # @param name [String] the stored FundRatio name
  # @param label [String, nil]
  # @param tracking [Boolean]
  # @param value [Numeric, nil] the value stored (nil = Not defined)
  # @return [Hash, nil] { working:, inputs_fingerprint: } or nil when nothing was recorded
  def build(base:, label:, tracking:, value:)
    working = if @cash_flows
                irr_working(base)
              elsif @ratio_name
                multiple_working
              end
    return unless working

    working = { v: FundRatioWorking::CURRENT_VERSION, ratio: base, label:, tracking_currency: tracking,
                result: value.nil? ? nil : value.to_d.to_f }.merge(working)
    # Ids last: bounded, and the fingerprint covers the full lists
    inputs = working.delete(:inputs_full)
    working[:inputs], truncated = bounded(inputs)
    working[:ids_truncated] = truncated if truncated.any?
    fingerprint = Digest::SHA256.hexdigest(JSON.generate(working.merge(inputs:)))
    working[:inputs_fingerprint] = fingerprint
    { working:, inputs_fingerprint: fingerprint }
  end

  private

  def formula_name(formula)
    "#{formula.ratio} #{formula.action} #{Array(formula.account_entry_names).join(', ')}".strip
  end

  # --- IRR ---

  def irr_working(_base)
    formula_prefixes = (self.class.formula_prefixes ||= RatioReview::FlowSummary.formula_prefixes)
    kinds = @cash_flows.map { |t| RatioReview::FlowSummary.kind_of(t, formula_prefixes:) }
    grouped = @cash_flows.zip(kinds).group_by { |t, kind| [t.date, kind] }
    flows = grouped.map do |(date, kind), pairs|
      { date: date.to_s, kind: kind.to_s, cents: pairs.sum { |t, _| t.amount }.round(4), count: pairs.size }
    end.sort_by { |f| [f[:date], f[:kind]] }

    remittance_payment_ids = ids_in_notes("Remittance ")
    distribution_payment_ids = ids_in_notes("Gross Payable from Distribution ", "Reinvestment from Distribution ")
    inputs = { remittance_payment_ids:, distribution_payment_ids: }
    inputs[:holding_ids] = @input_ids.holding_ids if kinds.include?(:fmv) && @calc.is_a?(FundPortfolioCalcs)
    entry_names = value_names(kinds)
    inputs[:value_entry_ids] = @input_ids.value_entry_ids(entry_names) if entry_names.any?

    { kind: "irr", flows:, end_values: @end_values, formula_adjustments: @adjustments, inputs_full: inputs.compact }
  end

  # The value lines (account entries) an IRR's end-date flows came from
  def value_names(kinds)
    names = []
    names << "Portfolio FMV" if kinds.include?(:fmv) && !@calc.is_a?(FundPortfolioCalcs)
    names << "Cash In Hand" if kinds.include?(:cash_in_hand)
    names << "Net Current Assets" if kinds.include?(:net_current_assets)
    names << "Estimated Carry" if kinds.include?(:estimated_carry)
    names
  end

  # The record ids the engine wrote into its flow notes ("Remittance 5531")
  def ids_in_notes(*prefixes)
    @cash_flows.filter_map { |t| RatioReview::FlowSummary.record_id(t) if prefixes.any? { |p| t.notes.to_s.start_with?(p) } }.uniq.sort
  end

  # --- multiples and ratios ---

  def multiple_working
    num, den, inputs = parts_for
    # The parts are the engine's own totals; any difference to the total it was handed shows as its own line, so the
    # parts always add up to what the formulas were applied to
    rest_n = @pre_numerator.to_d - num.sum { |p| p[:cents].to_d }
    num << { part: "Other", cents: rest_n.to_f } unless rest_n.zero?
    rest_d = @pre_denominator.to_d - den.sum { |p| p[:cents].to_d }
    den << { part: "Other", cents: rest_d.to_f } unless rest_d.zero?
    { kind: KINDS.fetch(@ratio_name, "ratio"), parts: { numerator: num, denominator: den },
      formula_adjustments: @adjustments, inputs_full: inputs.compact }
  end

  # @return [Array] numerator parts, denominator parts, input id lists
  def parts_for
    c = @calc
    fmv_part = { part: "Portfolio value (FMV)", cents: @fmv.to_d.to_f }
    nca = { part: "Net Current Assets", cents: c.net_current_assets_cents.to_d.to_f }
    # A line of its own, only when the fund has loan interest (H69)
    loans = c.respond_to?(:loan_interest_cents) ? c.loan_interest_cents : 0
    nca = [nca]
    nca = [nca.first.merge(cents: (c.net_current_assets_cents.to_d - loans).to_f), { part: "Loan interest receivable", cents: loans.to_d.to_f }] unless loans.zero?
    cih = { part: "Cash In Hand", cents: c.cash_in_hand_cents.to_d.to_f }
    dist = { part: "Distributions", cents: c.distribution_cents.to_d.to_f }
    paid_in = [{ part: "Capital paid in", cents: @pre_denominator.to_d.to_f }]
    fund_level = c.is_a?(FundPortfolioCalcs)
    values = fund_level ? [] : ["Portfolio FMV"]

    case @ratio_name
    when "DPI"
      [[{ part: "Distributions", cents: @pre_numerator.to_d.to_f }], paid_in,
       { remittance_ids: @input_ids.remittance_ids, distribution_payment_ids: @input_ids.distribution_payment_ids }]
    when "RVPI"
      [[fmv_part, *nca, cih], paid_in, { remittance_ids: @input_ids.remittance_ids }.merge(value_inputs(values + ["Net Current Assets", "Cash In Hand"], fund_level))]
    when "TVPI"
      [[dist, fmv_part, *nca, cih], paid_in,
       { remittance_ids: @input_ids.remittance_ids, distribution_payment_ids: @input_ids.distribution_payment_ids }
         .merge(value_inputs(values + ["Net Current Assets", "Cash In Hand"], fund_level))]
    when "PIC"
      [[{ part: "Capital paid in", cents: @pre_numerator.to_d.to_f }], [{ part: "Committed capital", cents: @pre_denominator.to_d.to_f }],
       { remittance_ids: @input_ids.remittance_ids, commitment_ids: @input_ids.commitment_ids }]
    when "Portfolio Value to Cost"
      [[fmv_part], [{ part: "Cost of the holdings still held", cents: @pre_denominator.to_d.to_f }], { holding_ids: @input_ids.holding_ids }]
    when "MOIC"
      [[{ part: "Portfolio value (FMV)", cents: @moic[:fmv].to_d.to_f }, { part: "Sold", cents: @moic[:sold].to_d.to_f }],
       [{ part: "Bought", cents: @moic[:bought].to_d.to_f }], { portfolio_investment_ids: @investment_ids }]
    else
      [[{ part: @ratio_name, cents: @pre_numerator.to_d.to_f }], [{ part: "Denominator", cents: @pre_denominator.to_d.to_f }], {}]
    end
  end

  # An FMV at fund level is read from the holdings, at folio / investor level from the entries
  def value_inputs(names, fund_level)
    inputs = { value_entry_ids: @input_ids.value_entry_ids(names) }
    inputs[:holding_ids] = @input_ids.holding_ids if fund_level
    inputs
  end

  # Keeps each id list whole up to MAX_IDS; a longer one is dropped from the stored working (and named)
  def bounded(inputs)
    truncated = []
    kept = (inputs || {}).transform_values(&:sort).each_with_object({}) do |(key, ids), h|
      if ids.size > MAX_IDS
        truncated << key.to_s
      else
        h[key] = ids
      end
    end
    [kept, truncated]
  end

  class << self
    # The words the engine writes in front of a formula's flow notes, read once
    attr_accessor :formula_prefixes
  end
end
