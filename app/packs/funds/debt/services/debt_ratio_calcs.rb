# ⑤ Works out the loan ratios of a fund on a date: top figure ÷ bottom figure, as config/debt_ratios.yml defines them.
# Saves nothing. FundRatiosJob saves the results, and the Overview's cards show two of them, so a card and a saved ratio
# always agree (H62).
#
# value nil has two meanings, and text says which: "n/a" when there is nothing to measure (E51, E54), and "Can't be
# calculated" when a loan that counts has a figure missing (E53). reason then names what is missing and whose.
# Worked examples H57, H58, H60–H62, E51–E54 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class DebtRatioCalcs
  NOTHING = "n/a".freeze
  UNKNOWN = "Can't be calculated".freeze
  # Borrowers named before "and 2 more"
  NAMED = 3

  Result = Struct.new(:definition, :value, :text, :reason, :working, keyword_init: true) do
    def top_cents = working.dig("top", "amount").to_d
    def bottom_cents = working.dig("bottom", "amount").to_d
    def unknown? = working["missing"].any?
  end

  # @param only [Array<String>, nil] the keys wanted; nil for every ratio
  # @param loans [Array<Loan>, nil] when the caller has already loaded the fund's loans
  # @return [Array<Result>] a ratio that failed is left out and reported, so it never costs the others. Empty when the
  #   fund had lent nothing by the date
  def self.call(fund, end_date, only: nil, loans: nil)
    figures = DebtRatioFigures.call(fund, end_date, loans:)
    return [] if figures.loans.empty?

    wanted = only ? only.map { |key| DebtRatioDefinitions.find(key) } : DebtRatioDefinitions.all
    wanted.filter_map do |definition|
      new(definition, figures).result
    rescue StandardError => e
      Rails.logger.error { "DebtRatioCalcs: #{definition.key} of fund #{fund.id} on #{end_date}: #{e.class}: #{e.message}" }
      ErrorReport.notify(e, entity_id: fund.entity_id, fund_id: fund.id, end_date:, ratio: definition.key)
      nil
    end
  end

  # "13.6%", "2.2 years". A share is never rounded to 0% or 100% when it is neither
  def self.text(definition, value)
    number = value.round(definition.precision)
    return "#{ActiveSupport::NumberHelper.number_to_rounded(number, precision: definition.precision)} years" if definition.as == "years"
    return "0%" if value.zero?

    step = BigDecimal(10)**-definition.precision
    shown = ->(limit) { ActiveSupport::NumberHelper.number_to_percentage(limit, precision: definition.precision) }
    return "<#{shown.call(step)}" if value.positive? && value < step
    return ">#{shown.call(100 - step)}" if value > 100 - step && value < 100

    shown.call(number)
  end

  def initialize(definition, figures)
    @definition = definition
    @figures = figures
  end

  def result
    rows = loan_rows
    missing = rows.flat_map { |row| row[:missing] }.uniq
    top = total(@definition.top, rows, :top)
    bottom = total(@definition.bottom, rows, :bottom)
    # A missing figure comes first: with one, nothing below it means anything
    value = ratio(top, bottom) if missing.empty? && bottom.positive?
    text = if missing.any? then UNKNOWN
           else value ? self.class.text(@definition, value) : NOTHING
           end
    Result.new(definition: @definition, value:, text:, reason: reason_for(missing), working: working(rows, top, bottom, missing, value))
  end

  private

  def ratio(top, bottom)
    share = top / bottom
    (@definition.as == "percent" ? share * 100 : share).round(8)
  end

  # Every loan either part is about, with whether it counts in each
  def loan_rows
    covered = [@definition.top, @definition.bottom].map { |part| @figures.covered(part.figure) }
    @figures.loans.filter_map do |loan|
      parts = [@definition.top, @definition.bottom].zip(covered).map { |part, about| about.include?(loan) ? [@figures.amount(part.figure, loan), counts?(part, loan)] : [0.to_d, false] }
      row = row_for(loan, parts)
      # A loan with nothing on either side says nothing about the ratio
      row unless parts.all? { |amount, _| amount.is_a?(BigDecimal) && amount.zero? }
    end
  end

  def row_for(loan, parts)
    (top, top_counted), (bottom, bottom_counted) = parts
    # Only a loan that counts can make the ratio unknown: running yield never needs the interest of a loan in non-accrual
    missing = parts.filter_map { |amount, counted| { loan_id: loan.id, borrower: loan.borrower_name, what: amount.what } if counted && amount.is_a?(DebtRatioFigures::Missing) }
    { loan:, top:, top_counted:, bottom:, bottom_counted:, missing:, reason: reason_of(loan) }
  end

  def counts?(part, loan)
    return loan.portfolio_company_id == @figures.largest_borrower_id if part.figure == "largest_borrower"

    @figures.counted?(part.filter, loan)
  end

  # From whichever part leaves loans out
  def reason_of(loan)
    if @definition.top.figure == "largest_borrower"
      return counts?(@definition.top, loan) ? nil : { code: "other_borrower" }
    end

    filter = [@definition.top, @definition.bottom].map(&:filter).find { |name| name != "all" }
    @figures.reason(filter, loan) if filter
  end

  def total(part, rows, side)
    return @figures.fund_amount(part.figure) if DebtRatioDefinitions::FUND_FIGURES.include?(part.figure)

    rows.select { |row| row[:"#{side}_counted"] }.pluck(side).grep_v(DebtRatioFigures::Missing).sum(0.to_d)
  end

  # "no value for Kaveri Logistics"; several borrowers share one "no value for"
  def reason_for(missing)
    return if missing.empty?

    missing.group_by { |m| m[:what] }.map do |what, list|
      names = list.pluck(:borrower).uniq
      shown = names.size > NAMED ? [*names.first(NAMED), "#{names.size - NAMED} more"] : names
      "no #{what} for #{shown.to_sentence}"
    end.join("; ")
  end

  # What How it's worked out shows. Amounts are hundredths of the fund's currency, as text so nothing is rounded
  def working(rows, top, bottom, missing, value)
    { kind: DebtRatioWorking::KIND, key: @definition.key, definition_version: @definition.version, as_of: @figures.on.iso8601, currency: @figures.fund.currency,
      top: { **@definition.top.to_h, amount: plain(top) }, bottom: { **@definition.bottom.to_h, amount: plain(bottom) },
      loans: rows.map { |row| { loan_id: row[:loan].id, borrower: row[:loan].borrower_name, top: plain(row[:top]), top_counted: row[:top_counted], bottom: plain(row[:bottom]), bottom_counted: row[:bottom_counted], reason: row[:reason] } },
      missing:, result: value && plain(value) }.deep_stringify_keys
  end

  # nil for a figure that isn't known
  def plain(number) = number.is_a?(DebtRatioFigures::Missing) ? nil : number.to_d.round(8).to_s("F").delete_suffix(".0")
end
