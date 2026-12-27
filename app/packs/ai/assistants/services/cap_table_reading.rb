# frozen_string_literal: true

# A portfolio company's cap table for a lookup (get_cap_table), as the cap table screen shows it.
#
# With no round named it is the screen's latest round (GenerateHorizontalCapTable). It used to read only the rounds of investment lines, so a
# cap table that had been uploaded came back empty; and adding every upload together counted holders who had since left, because each upload
# restates the whole table (Dec 21, 2026). With rounds named it is the holdings of those rounds, as before.
#
# Rows are built per holder and instrument, then added up to what was asked for. The firm's own lines come first and its whole share is on
# the total row: "what do we own?" is asked most, and a firm with two lines had left the model to add them.
class CapTableReading
  GROUPS = %w[investor_name funding_round category].freeze
  TOTAL = "total"
  # One holder's holding of one instrument. carried: no entry in this round, so the screen carries the last one forward into the totals
  Line = Struct.new(:holder, :category, :instrument, :quantity, :diluted, :share, :carried, keyword_init: true) do
    def own? = category == "Self"
  end

  def initialize(company:, funding_rounds: nil, group_by: nil)
    @company = company
    @named = Array(funding_rounds).map(&:to_s).compact_blank
    @group_by = group_by.to_s.presence || GROUPS.first
  end

  # @return [Array<Hash>, Hash] the rows with their total last, [] when there is no cap table, or { error: }
  def call
    # The word reaches a method call on each investment line in GenerateCapTable: only these three are ever passed on
    return { error: "group_by_field must be one of: #{GROUPS.join(', ')}." } if GROUPS.exclude?(@group_by)
    return [] if rounds.empty?

    unknown = @named - rounds - months
    return { error: "No such round: #{unknown.join(', ')}. This company's rounds are: #{rounds.join(', ')}." } if unknown.any?
    return by_round if @group_by == "funding_round"

    lines = @named.any? ? lines_of(@named) : latest_lines
    return [] if lines.empty?

    groups = lines.group_by { |line| @group_by == "category" ? line.category : [line.holder, line.category] }.values
    [*ordered(groups.map { |same| row(same, lines) }), total(lines)]
  end

  # In the screen's order: investment rounds by date, then uploads as they came
  def rounds = table[:funding_rounds]

  # The last column of the screen
  def latest_lines = lines_as_at(rounds.last)

  # One column of the screen: who held what once that round was done
  # @return [Array<Line>]
  def lines_as_at(round)
    names = table[:investors_by_category].values.flatten.index_by { |holder| [holder.category, holder.investor_name] }
    table[:table_data].flat_map do |category, holders|
      holders.filter_map do |name, cells|
        cell = cells[round]
        next unless cell

        # A cell an upload wrote over keeps the unrounded share of the line it replaced: the share on screen is the right one
        share = cell[:fully_diluted_percentage_value] unless cell.key?(:import_upload_id)
        Line.new(holder: names[[category, name]]&.display_name || name, category:, instrument: cell[:instrument], quantity: cell[:quantity].to_d, diluted: cell[:fully_diluted].to_d,
                 share: (share || cell[:fully_diluted_percentage].to_f).to_d, carried: cell[:carried_forward].present?)
      end
    end
  end

  # Whether that column has units, or only percentages typed in on upload
  def units_in?(round) = !!table.dig(:round_data, round, :fully_diluted_is_quantity)

  private

  def table = @table ||= GenerateHorizontalCapTable.call(params: { portfolio_company_id: @company.id })[:model]

  # By holder, category and instrument, as the screens group it: by fewer, an upload keeps only the last line of each group
  def lines_of(names)
    rows = GenerateCapTable.call(params: { funding_rounds: with_months(names), portfolio_company_id: @company.id, group_by_field: %i[investor_name category instrument] })[:model]
    Array(rows)[0...-1].map do |row|
      Line.new(holder: row[:grouping_field], category: row[:category], instrument: row[:instrument], quantity: row[:quantity].to_d, diluted: row[:fully_diluted].to_d,
               share: row[:fully_diluted_percentage_value].to_d, carried: false)
    end
  end

  # What each investment round issued, from its investment lines alone. An upload restates the whole table, so it is no round's issue
  def by_round
    asked = @named.presence || rounds
    issued = Investment.where(portfolio_company_id: @company.id, funding_round: asked).order(:investment_date, :id).group_by(&:funding_round)
    uploads = asked.select { |name| positions.any? { |position| GenerateCapTable.shareholder_position_matches_round?(position, with_months([name])) } }
    return { error: "These rounds are uploads of the whole cap table, not units issued: #{uploads.join(', ')}. Leave group_by_field out to see one." } if issued.empty?

    lines = issued.transform_values { |same| same.map { |investment| issued_line(investment) } }
    all = lines.values.flatten
    rows = lines.map { |name, same| row(same, all).merge(grouping_field: name, category: nil, is_self: false, **shares(same, same)) }
    [*rows, total(all).merge(note: ("Left out, because they are uploads of the whole table: #{uploads.join(', ')}." if uploads.any?))]
  end

  # GenerateCapTable's rule: a convertible's quantity is what it converts into, and its instrument quantity is what is held
  def issued_line(investment)
    held = investment.investment_type == "Equity" ? investment.quantity : investment.instrument_quantity
    Line.new(holder: investment.investor_name, category: investment.category, instrument: GenerateCapTable.investment_instrument_label(investment), quantity: held.to_d,
             diluted: investment.quantity.to_d, share: 0.to_d, carried: false)
  end

  def positions = @positions ||= ShareholderPosition.approved.where(portfolio_company_id: @company.id).where.not(position_amount: nil).to_a

  # An upload with a date and no round is known by its month: that is a name to match by, not a date for reading
  def months = @months ||= positions.reject { |position| position.round_name.present? }.filter_map { |position| position.position_date&.strftime("%B %Y") }.uniq

  # The screen puts such an upload under a round that has the month in its name ("As of March 2025"); the generator needs the month as well
  def with_months(names) = names | months.select { |month| names.any? { |name| name.downcase.include?(month.downcase) } }

  def row(same, all)
    first = same.first
    label = first.holder
    label = first.own? ? @company.entity.name : first.category if @group_by == "category"
    { grouping_field: label, category: first.category, is_self: first.own?,
      instrument: same.map(&:instrument).flat_map { |name| name.to_s.split(", ") }.uniq.reject { |name| name == "-" }.sort.join(", ").presence || "-",
      **amounts(same, all), row_type: "holder", note: ("No entry in #{rounds.last}: carried forward from an earlier round." if same.all?(&:carried)) }
  end

  def amounts(same, all)
    diluted = same.sum(&:diluted)
    # By round the lines come from several tables, each with shares of its own
    share = @group_by == "funding_round" ? percent(diluted, all.sum(&:diluted)) : same.sum(&:share).to_f
    # Many uploads give no units held today: the screen hides those columns, and 0% would read as owning nothing
    held = all.sum(&:quantity)
    { quantity: (same.sum(&:quantity).round(2).to_f if held.positive?), percentage: ("#{percent(same.sum(&:quantity), held).round(2)}%" if held.positive?),
      # An upload of percentages alone has no units
      fully_diluted: (diluted.round(2).to_f if units?), fully_diluted_percentage: "#{share.round(2)}%", fully_diluted_percentage_value: share }
  end

  def units? = @group_by == "funding_round" || (with_rounds(@named).presence || [rounds.last]).any? { |name| table.dig(:round_data, name, :fully_diluted_is_quantity) }

  # A month asked for by name, as the round the screen shows it under
  def with_rounds(names) = names.filter_map { |name| rounds.include?(name) ? name : rounds.find { |round| round.downcase.include?(name.downcase) } }

  def percent(part, whole) = whole.positive? ? (part / whole * 100).to_f : 0.0

  def total(lines)
    { grouping_field: "Total", category: nil, is_self: false, instrument: "-", **amounts(lines, lines), fully_diluted_percentage: "100.0%", fully_diluted_percentage_value: 100.0,
      row_type: TOTAL, note: sum_note(lines), as_at_round: (rounds.last if @named.empty? && @group_by != "funding_round"), **(@group_by == "funding_round" ? {} : shares(lines.select(&:own?), lines)) }
  end

  # The firm's own share of these lines, left out when no line is marked as the firm's
  def shares(some, all)
    own = some.select(&:own?)
    return {} if own.empty?

    diluted = @group_by == "funding_round" ? percent(own.sum(&:diluted), all.sum(&:diluted)) : own.sum(&:share).to_f
    held = all.sum(&:quantity)
    { our_percentage: ("#{percent(own.sum(&:quantity), held).round(2)}%" if held.positive?), our_fully_diluted_percentage: "#{diluted.round(2)}%" }
  end

  # Percentages typed in on upload are shown as typed, whatever they come to
  def sum_note(lines)
    sum = lines.sum(&:share).to_f.round(1)
    return if @group_by == "funding_round" || (sum - 100).abs <= 1

    why = @named.many? ? "An upload restates the whole table, so ask for one round at a time." : "Say they need checking."
    "The fully diluted percentages add up to #{sum}%, not 100%. #{why}"
  end

  # The firm's own first, then the largest holders
  def ordered(rows) = rows.sort_by { |row| [row[:is_self] ? 0 : 1, -row[:fully_diluted_percentage_value]] }
end
