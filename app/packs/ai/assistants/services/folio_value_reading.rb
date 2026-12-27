# frozen_string_literal: true

# One figure of a folio on a day ("Portfolio FMV"), from however many entries the firm keeps for it. Read by InvestorPositionWorth and TransferFacts.
#
# Firms store the same figure in three ways, and taking the last entry, or adding them all, was wrong for two of them (Dec 27, 2026: an investor was
# "worth" minus 3.7 billion because the value of one company, 0, stood for its whole portfolio of 84):
#   one entry for the folio                  read as it is
#   one entry for each company               added up: of one entry type and of its newest run
#   both, or the same figure under two types the folio's own entry, never both; when they do not agree, no figure at all
class FolioValueReading
  # What to read of account_entries, in the order Row takes it
  COLUMNS = %w[entry_type parent_type parent_id parent_name allocation_run_id id amount_cents].map { |name| "account_entries.#{name}" }.freeze
  Row = Struct.new(:type, :parent_type, :parent_id, :parent_name, :run, :id, :cents) do
    # An entry of one company hangs on its investment, or only names it
    def part? = parent_type.present? ? WHOLE_PARENTS.exclude?(parent_type) : parent_name.present?
    def part = [parent_type, parent_id, parent_name]
  end
  WHOLE_PARENTS = %w[CapitalCommitment Fund].freeze
  Reading = Struct.new(:cents, :problem)
  # Ten rupees, or a hundred-thousandth of the amount: shares of many companies are rounded one by one
  ROUNDING = 1000
  ROUNDING_PART = BigDecimal("0.00001")

  # @param rows [Array<Array>] of one name, folio and day, each with COLUMNS
  # @return [Reading, nil] cents, or why there are none; nil without entries
  def self.of(rows) = (new(rows.map { |values| Row.new(*values) }).reading if rows.any?)

  def initialize(rows)
    # A part of the portfolio and the whole of it are two readings, and so is each type
    @sets = rows.group_by { |row| [row.part?, row.type] }.transform_values { |own| newest_run(own) }
  end

  def reading
    # Several entries with no company on them: neither the last one nor their sum is known to be the figure
    unclear = @sets.find { |(part, _), own| !part && own.size > 1 && !same?(own.map { |row| row.cents.to_d }) }
    return Reading.new(nil, "has #{unclear.last.size} different entries of one type for the day, and none says which company it is of") if unclear

    wholes, parts = @sets.partition { |(part, _), _| !part }
    amounts = wholes.map { |_, own| own.last.cents.to_d } + parts.map { |_, own| sum_of_parts(own) }
    return Reading.new(amounts.first, nil) if same?(amounts)

    Reading.new(nil, "is stored more than once for the day, under #{@sets.keys.map { |part, type| "#{type.presence || 'no type'}#{' for each company' if part}" }.uniq.join(' and ')}, and the amounts differ")
  end

  private

  # A period run again may have left the older run's entries
  def newest_run(rows)
    last = rows.map { |row| row.run.to_i }.max
    rows.select { |row| row.run.to_i == last }.sort_by(&:id)
  end

  # One company twice in one run is the same money: the later one
  def sum_of_parts(rows) = rows.index_by(&:part).values.sum { |row| row.cents.to_d }

  def same?(amounts)
    low, high = amounts.minmax
    high - low <= [ROUNDING, high.abs * ROUNDING_PART].max
  end
end
