# frozen_string_literal: true

# The stored returns the fund_performance lookup reads, with the amounts behind them (FundPerformance).
#
# Only the real figures: scenario Default and no what-if behind the row. The `latest` mark is never used, because publishing a what-if
# takes it off the real rows (Banyan Fund I, Dec 27, 2026). The newest date is worked out from the real rows instead.
#
# How a ratio was made up is stored beside it (FundRatioWorking), so paid in, given back and value held come from the same run as the
# figure and always agree with it. Two reads for all rows, whatever their number: the rows, and the parts of their workings.
class FundPerformanceRatios
  IRR = "XIRR"
  MULTIPLE = "TVPI"
  BEFORE_FEES = "Gross Portfolio IRR"
  NAMES = [IRR, MULTIPLE, "DPI", "RVPI", BEFORE_FEES].freeze
  PAID_IN = "Capital paid in"
  GIVEN_BACK = "Distributions"
  COMPANIES = "Portfolio value (FMV)"
  INVESTOR_OWNERS = %w[CapitalCommitment InvestorKyc].freeze
  Row = Struct.new(:id, :fund_id, :commitment_id, :owner_type, :owner_id, :name, :value, :end_date, :created_at, :upload_id)

  # The returns of one fund, or of one investor in a fund, on one date
  class Reading
    attr_reader :fund_id, :commitment_id, :owner_type, :owner_id, :date

    # @param rows [Hash{String => Row}] by ratio name
    # @param workings [Hash{Integer => Hash}] ratio id => { parts:, flows:, formulas: }
    def initialize(rows, workings)
      @rows = rows
      @workings = workings
      first = rows.values.first
      @fund_id, @commitment_id, @owner_type, @owner_id, @date = first.to_h.values_at(:fund_id, :commitment_id, :owner_type, :owner_id, :end_date)
    end

    def value(name) = @rows[name]&.value
    def irr = value(IRR)
    def multiple = value(MULTIPLE)
    def id(name) = @rows[name]&.id
    def uploaded? = @rows.values.any?(&:upload_id)

    # nil when the working was not kept (rows older than the stored workings): not known is not zero
    def paid_in = parts && sum(parts["denominator"]) { |part| part == PAID_IN }
    def given_back = parts && sum(parts["numerator"]) { |part| part == GIVEN_BACK }
    # The companies alone, without cash: this part is shared by commitment
    def companies = parts && sum(parts["numerator"]) { |part| part == COMPANIES }
    def held = parts && sum(parts["numerator"]) { |part| part != GIVEN_BACK }
    def above_paid_in = parts && (given_back + held - paid_in)

    # The money of an IRR, a line for each day and kind: [{ "date", "kind", "cents" }]
    def flows(name) = @workings.dig(id(name), :flows).presence
    def first_paid_on = flows(IRR)&.select { |flow| flow["kind"] == "paid_in" }&.map { |flow| flow["date"].to_date }&.min
    def gain_on_investments = flows(BEFORE_FEES)&.sum { |flow| flow["cents"].to_d }
    # The firm's own ratio formulas changed one of the figures
    def formulas? = @rows.values.any? { |row| @workings.dig(row.id, :formulas).present? }

    private

    def parts = @workings.dig(id(MULTIPLE), :parts).presence
    def sum(lines) = Array(lines).select { |line| yield line["part"] }.sum { |line| line["cents"].to_d }
  end

  # @param rows [ActiveRecord::Relation<FundRatio>] what the user may see
  def initialize(rows)
    @rows = rows.where(scenario: "Default", computation_context_type: nil, name: NAMES).unscope(:order)
  end

  # @return [Hash{Integer => Array<Date>}] fund id => the dates with stored returns, oldest first
  def dates(fund_ids)
    fund_level(fund_ids).where(name: [IRR, MULTIPLE]).distinct.pluck(:fund_id, :end_date).group_by(&:first).transform_values { |list| list.map(&:last).sort }
  end

  # @param commitments [Array<Integer>] those the user may see
  # @return [Hash{Integer => Array<Date>}] fund id => the dates with returns for each investor
  def investor_dates(commitments)
    @rows.where(owner_type: INVESTOR_OWNERS, capital_commitment_id: commitments, name: [IRR, MULTIPLE]).distinct.pluck(:fund_id, :end_date).group_by(&:first).transform_values { |list| list.map(&:last).sort }
  end

  # @param days [Hash{Integer => Date}] fund id => the date wanted
  # @return [Hash{Integer => Reading}] by fund id
  def funds(days) = readings(on(fund_level(days.keys), days)).index_by(&:fund_id)

  # @param commitments [ActiveRecord::Relation] the commitments the user may see
  def investor_rows(days, commitments) = on(@rows.where(owner_type: INVESTOR_OWNERS, capital_commitment_id: commitments), days)

  # @param flows [Boolean] also read the money of each IRR: only the fund's own rows need it
  # @return [Array<Reading>]
  def readings(relation, flows: true)
    # Two runs of one date can leave two rows: the later one is on the screen
    rows = relation.pluck(:id, :fund_id, :capital_commitment_id, :owner_type, :owner_id, :name, :value, :end_date, :created_at, :import_upload_id)
                   .map { |values| Row.new(*values) }.sort_by(&:id)
    workings = workings_of(rows, flows)
    rows.group_by { |row| [row.fund_id, row.owner_type, row.owner_id, row.end_date] }.values.map { |list| Reading.new(list.index_by(&:name), workings) }
  end

  # The money of a few IRRs, by ratio id
  def flows_of(ids) = workings_of(ids.map { |id| Row.new(id:, name: IRR) }, true).transform_values { |working| working[:flows] }

  private

  def fund_level(fund_ids) = @rows.where(fund_id: fund_ids, owner_type: "Fund", capital_commitment_id: nil)

  # Each fund on its own date, in one read
  def on(relation, days)
    return relation.none if days.empty?

    days.group_by(&:last).map { |day, list| relation.where(fund_id: list.map(&:first), end_date: day) }.reduce(:or)
  end

  # Only the parts wanted: a working also lists the id of every payment behind it, which is long for a large fund
  def workings_of(rows, flows)
    names = flows ? [MULTIPLE, IRR, BEFORE_FEES] : [MULTIPLE]
    ids = rows.select { |row| names.include?(row.name) }.map(&:id)
    columns = %w[parts flows formula_adjustments].map { |key| Arel.sql("JSON_EXTRACT(working, '$.#{key}')") }
    ids.each_slice(1_000).with_object({}) do |some, found|
      FundRatioWorking.where(fund_ratio_id: some).pluck(:fund_ratio_id, *columns).each do |id, parts, money, formulas|
        found[id] = { parts: parsed(parts), flows: parsed(money), formulas: parsed(formulas) }
      end
    end
  end

  # MySQL gives JSON as text
  def parsed(value) = value.is_a?(String) ? JSON.parse(value) : value
end
