# frozen_string_literal: true

# The cash flows an IRR was worked out from (the rebuild's XirrCashflow), grouped by what each is, with the count, the
# total and the first and last date: the lines of explain_fund_ratio's `cash_flows` block (plan §3.1).
#
# What each flow is comes from the `notes` the engine writes on every XirrTransaction ("Remittance 5531", "Gross
# Payable from Distribution 77", "FMV", ...; fund_ratio_calcs.rb), the same text the stored CSV carries. Those notes
# are the only record of the kind, so a change to their wording shows up here as an "Other" line, never as a wrong
# total (R5; H7 and H8 guard it).
#
# Worked examples H1, H7, E11, E15, E35 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class FlowSummary
    include Formatting

    # kind => the line's label (%{on} is the ratio's end date)
    KINDS = {
      paid_in: "Capital paid in (remittance payments)",
      distribution_gross: "Distributions paid (gross)",
      reinvested: "Reinvested from distributions",
      fmv: "Portfolio value (FMV) on %<on>s",
      cash_in_hand: "Cash In Hand on %<on>s",
      net_current_assets: "Net Current Assets on %<on>s",
      estimated_carry: "Estimated Carry on %<on>s",
      adjustment_cash: "Adjustment cash on %<on>s",
      investment: "Investments and sales (portfolio investments)",
      bought: "Purchases of holdings (Bought Amount)",
      sold: "Sales of holdings (Sold Amount)",
      stock_conversion: "Stock conversions",
      portfolio_income: "Portfolio income",
      formula: "Ratio formula adjustment",
      other: "Other"
    }.freeze

    # The notes of the end-date values the engine writes (not tied to a record)
    END_VALUE_NOTES = {
      "FMV" => :fmv, "Cash in Hand" => :cash_in_hand, "Net Current Assets" => :net_current_assets,
      "Estimated Carry" => :estimated_carry, "Adjustment Cash" => :adjustment_cash,
      # Gross Portfolio IRR writes its value flow as "FMV on Date" (fund_portfolio_calcs.rb gross_portfolio_irr)
      "FMV on Date" => :fmv
    }.freeze

    # Gross Portfolio IRR's other flows, by the note the engine writes (fund_portfolio_calcs.rb gross_portfolio_irr)
    PORTFOLIO_NOTES = { "Bought Amount" => :bought, "Sold Amount" => :sold, "Portfolio Income" => :portfolio_income }.freeze

    # A MOIC flow's note is the portfolio investment's own text: "<company> <instrument> Buy|Sell <date>"
    INVESTMENT_NOTE = /\s(?:Buy|Sell)\s\S+\z/

    # @param cash_flows [Array<XirrTransaction>] a rebuild's cash flows
    # @param currency [String] the currency the flows are in (the fund's, or its tracking currency)
    # @param end_date [Date] the ratio's date
    # @param formula_prefixes [Array<String>] how a flow a ratio formula added begins: the formula's action in words
    #   ("Add Cashflow ..."), which is how the engine writes its note (fund_ratio_calcs.rb apply_formula_cashflows)
    def initialize(cash_flows, currency:, end_date:, formula_prefixes: self.class.formula_prefixes)
      # A plain Array: XirrCashflow#sum calls itself (fund_ratio_calcs' XirrCashflow, G6), so never sum on it directly
      @flows = cash_flows.to_a
      @currency = currency
      @end_date = end_date
      @formula_prefixes = formula_prefixes
    end

    # The words the engine puts in front of a formula flow's note: RatioFormula's `action_text` for each action
    # @return [Array<String>]
    def self.formula_prefixes
      RatioFormula.action.values.map { |value| RatioFormula.action.find_value(value).text }
    end

    # What kind of flow a transaction is
    # @return [Symbol] one of KINDS' keys
    def self.kind_of(transaction, formula_prefixes: [])
      note = transaction.notes.to_s
      return END_VALUE_NOTES[note] if END_VALUE_NOTES.key?(note)
      return PORTFOLIO_NOTES[note] if PORTFOLIO_NOTES.key?(note)
      return :stock_conversion if note.start_with?("StockConversion ")
      return :paid_in if note.start_with?("Remittance ")
      return :distribution_gross if note.start_with?("Gross Payable from Distribution ")
      return :reinvested if note.start_with?("Reinvestment from Distribution ")
      return :formula if formula_prefixes.any? { |prefix| note.start_with?(prefix) }

      note.match?(INVESTMENT_NOTE) ? :investment : :other
    end

    # The id of the record a flow came from ("Remittance 5531" → 5531), nil for the end-date values
    def self.record_id(transaction)
      transaction.notes.to_s[/\d+\z/]&.to_i
    end

    # @return [Hash] { lines: [{label, kind, count, total, first, last}], flows:, paid_in:, paid_out_and_value: }
    def call
      groups = @flows.group_by { |flow| self.class.kind_of(flow, formula_prefixes: @formula_prefixes) }
      lines = KINDS.keys.filter_map { |kind| line(kind, groups[kind]) if groups[kind] }
      # H1 — money in against money out and value, as one total each (all exact: summed on the flows' own cents)
      paid_in = @flows.sum { |flow| flow.amount.negative? ? flow.amount : 0 }
      paid_out = @flows.sum { |flow| flow.amount.positive? ? flow.amount : 0 }
      { lines:, flows: @flows.size, paid_in: money(paid_in, @currency), paid_out_and_value: money(paid_out, @currency) }
    end

    private

    def line(kind, flows)
      dates = flows.filter_map(&:date)
      { label: format(KINDS[kind], on: date(@end_date)), kind: kind.to_s, count: flows.size,
        total: money(flows.sum(&:amount), @currency), first: date(dates.min), last: date(dates.max) }
    end
  end
end
