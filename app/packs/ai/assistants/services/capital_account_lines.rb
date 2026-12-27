# frozen_string_literal: true

# One capital account, a row for each line, over the quarter, the financial year and since the start (CapitalAccount).
#
# A line the firm stores is read, each name on a row of its own: some of a firm's names are totals of others, so they are never added.
# Any other line is worked out, and `source` says from what.
class CapitalAccountLines
  include CapitalAccountStored
  include CapitalAccountBeside
  include CapitalAccountTieOut

  WORKED_OUT = "worked out, not stored"
  RECORDS = "worked out from calls and payments, not stored"
  # The lines between the two balances, in reading order, and what they do to the balance
  MOVEMENTS = { called: ["Capital called", 1], distributed: ["Distributions paid", -1], realised: ["Realised gain", 1], unrealised: ["Change in unrealised gain", 1],
                income: ["Income", 1], fee: ["Management fee", -1], tax: ["Tax on the fee (GST or VAT)", -1], cost: ["Other costs", -1] }.freeze
  EFFECT = { 1 => "adds", -1 => "takes off" }.freeze
  MAX_NAMES = 8
  # The three figures are of three periods that lie inside each other
  THREE = "Three periods inside each other: never add them together"

  Sums = CapitalAccountMoney::Sums

  # @param books [CapitalAccount::Books]
  # @param name [String, nil] only figures with these words in their name
  def initialize(books, name: nil)
    @books = books
    @name = name
  end

  def rows
    found = @name ? named_rows : account_rows
    # Said once, on the first row
    first = found.first
    first[:periods] = periods
    first[:note] = sentence(first[:note], THREE, *books.notes)
    full = found.map { |row| { fund: books.fund.name, account_of: books.who, accounts_to: books.as_of, **row, row_type: nil } }
    found.is_a?(CutList) ? CutList.new(full, total_count: found.total_count) : full
  end

  private

  attr_reader :books

  delegate :ledger, :money, :days, :as_of, :spans, to: :books

  def account_rows
    [opening_row, *movement_rows, left_over_row, closing_row, *carry_rows, *other_money_rows, *commitment_rows, share_row, *percentage_rows, *other_stored].compact
  end

  def periods
    from = [money.called, money.collected].any?(&:any?) ? "from the first call" : "from the start"
    "quarter: #{date(spans[:quarter].first)} to #{date(as_of)}. year to date: from #{date(spans[:year].first)}, when the fund's financial year starts. since inception: #{from}"
  end

  # ---- Balances --------------------------------------------------------------------------------------------------------------------------

  def stored_names = ledger.names

  # Every dated figure the lines need, read together
  def dated
    @dated || read([[[*balance_names, *dated_names, *percentages].uniq, [as_of, *days.values.compact].uniq], [period_names, [as_of]]])
  end

  # @param asks [Array<Array(Array<String>, Array<Date>)>] names, and the days they are wanted on
  def read(asks)
    @dated = asks.map { |names, on| ledger.on_days(names, on) }.reduce(:merge).transform_keys { |name, day| [name.downcase, day] }
    # What the fund has that day and this account has not is nothing, not unknown
    @kept = if books.whole?
              Set.new
            else
              asks.map { |names, on| ledger.kept_on(names.reject { |name| on.all? { |day| @dated.key?([name.downcase, day]) } }, on) }.reduce(:merge)
            end
    @dated
  end

  # One figure on one day. MySQL gives a name back as it was first spelt
  def at(name, day)
    return unless name && day

    key = [name.downcase, day]
    dated[key] || (0.to_d if @kept.include?(key) && !name.match?(PERCENTAGE))
  end

  def balance_names = [closing_name(as_of), *days.values.map { |day| closing_name(day) }, *opening_names, carry_name].compact.uniq
  def closing_name(day) = ledger.balance_name(:closing, day)
  def opening_names = [ledger.balance_name(:opening, as_of, [nil, :quarter]), ledger.balance_name(:opening, as_of, [:year])]

  # Which carry figure is the one owed is chosen as fund_fees chooses it; nil when that is not known
  def carry_choice = @carry_choice ||= FundFeeCarryNames.new(books.data)
  def carry_name = carry_choice.of(books.fund.id)

  def closing = nothing_now? ? nil : at(closing_name(as_of), as_of)

  # The account had a balance the period before and has no entry now: that is a gap in the ledger and not a balance of zero
  def nothing_now?
    name = closing_name(as_of)
    name && !dated.key?([name.downcase, as_of]) && days[:quarter] && at(closing_name(days[:quarter]), days[:quarter]).to_d.nonzero?
  end

  # The firm's own opening entry, else the closing balance of the period before
  def opening(basis)
    own = at(opening_names[basis == :year ? 1 : 0], as_of)
    return own if own

    days[basis] ? at(closing_name(days[basis]), days[basis]) : 0.to_d
  end

  def opening_stored? = at(opening_names.first, as_of)

  def opening_row
    return { line: "Opening balance of capital", source: "not recorded", note: "No closing balance is stored for the period before" } if opening(:quarter).nil? && opening(:year).nil?

    before = { quarter: "the quarter", year: "the year" }.map { |basis, words| days[basis] ? "for #{words}, the closing balance of #{date(days[basis])}" : "nothing before #{words}" }
    { line: "Opening balance of capital", **three(Sums.new(opening(:quarter), opening(:year), 0.to_d)), source: opening_stored? ? STORED : "the closing balance of the period before",
      note: ("Opening: #{before.join('; ')}" unless opening_stored?) }
  end

  def closing_row
    return { line: "Closing balance of capital", source: "not recorded", note: no_closing_words } unless closing

    { line: "Closing balance of capital", **three(Sums.new(closing, closing, closing)), on_date: cents(closing), source: STORED, made_of: closing_name(as_of), note: not_joined_words }
  end

  def no_closing_words
    return "This fund stores no closing balance of capital for that date. Never work one out" unless closing_name(as_of)

    "The fund stores closing balances for that date, and none for #{books.who}, who had one before. Say so; never call it zero"
  end

  def not_joined_words
    joined = books.folios&.filter_map(&:committed_on)&.min&.to_date
    "#{books.who} joined on #{date(joined)}, after that date" if joined && joined > as_of
  end

  # ---- Movements -------------------------------------------------------------------------------------------------------------------------

  def movement_rows
    MOVEMENTS.flat_map do |kind, (label, effect)|
      # The money that the closing balance counts stands among its movements, the other one below it
      next received_rows.map { |row| row.merge(effect: EFFECT[1]) } if kind == :called && follows == :collected

      own = stored_rows(kind)
      own.presence || [worked_out_row(kind, label, effect)]
    end
  end

  def worked_out_row(kind, label, effect)
    return { line: label, source: "not known", note: "Which of these names is it is not recorded, so none is given: #{unsure(kind).join(', ')}. Ask for one with name" } if unsure(kind).any?
    # Zero would say that there were none
    return { line: label, source: "not recorded", note: (kind == :tax && books.data.tax_inside?(books.fund.id) ? "The fee is stored with its tax in it" : "No entry of this kind is recorded up to then") } if %i[income fee tax cost].include?(kind) && flows_of(kind).empty?

    sums = movement(kind)
    label = "Capital called (calls not marked approved)" if kind == :called && money.unmarked?
    { line: label, effect: EFFECT[effect], **three(sums), source: %i[called distributed].include?(kind) || (kind == :realised && flows_of(kind).empty?) ? RECORDS : WORKED_OUT, made_of: made_of(kind), note: movement_note(kind, sums) }
  end

  # @return [Sums, nil] nil when it is not known
  def movement(kind)
    (@movements ||= {}).fetch(kind) do
      @movements[kind] = case kind
                         when :called, :distributed then of_folios(money.public_send(kind))
                         when :realised then flow_sums(:realised) || (books.whole? ? money.realised : none_realised)
                         when :unrealised then flow_sums(:unrealised) || unrealised_change
                         when :fee, :tax then unsure(kind).any? ? nil : flow_sums(kind) || Sums.none
                         else flow_sums(kind) || Sums.none
                         end
    end
  end

  # The fund's sales are not kept for each investor. A period in which it sold nothing is zero for everybody
  def none_realised = Sums.new(*money.realised.to_a.map { |cents| 0.to_d if cents.zero? })

  def of_folios(by_folio) = (books.whole? ? by_folio.values : by_folio.values_at(*books.folios.map(&:id)).compact).sum(Sums.none)

  # Only of the kinds the firm does not store for the three periods itself
  def flows = @flows ||= ledger.flows(stored_names, spans, kinds: (MOVEMENTS.keys - %i[called distributed]).reject { |kind| stored_lines(kind).any? })

  def flows_of(kind)
    own = flows.select { |flow| CapitalAccountNames.kind(flow.name, flow.type) == kind }
    # A firm keeps the management fee under several names: only the ones fund_fees counts
    %i[fee tax].include?(kind) ? own.select { |flow| books.data.choice.counted?(books.fund.id, flow.name) } : own
  end

  # The names it can't be decided between, for the fee and its tax
  def unsure(kind)
    return [] unless %i[fee tax].include?(kind) && stored_lines(kind).empty?

    chosen = books.data.choice.of(books.fund.id)
    return chosen.unknown if kind == :fee

    # Without knowing the fee, no tax is known to be the tax on it
    chosen.unsure_taxes.presence || (chosen.unknown.any? ? flows.map(&:name).select { |name| CapitalAccountNames.tax?(name) }.uniq : [])
  end

  # Costs are kept as amounts above zero by most, and below it by some: a minus on all of them is only their way of writing
  def flow_sums(kind)
    found = flows_of(kind)
    return if found.empty?

    sums = Sums.new(*%i[quarter year start].map { |span| found.sum(&span) })
    %i[fee tax cost].include?(kind) && sums.start.negative? ? Sums.new(*sums.to_a.map(&:-@)) : sums
  end

  # Value less cost of the companies held, against the same on the day before each period
  def unrealised_change
    now = unrealised_on(as_of)
    return unless now

    Sums.new(*%i[quarter year].map { |basis| days[basis] ? unrealised_on(days[basis])&.then { |before| now - before } : now }, now)
  end

  def unrealised_on(day)
    @companies ||= ledger.companies([as_of, *days.values.compact].uniq)
    value, cost = @companies.values_at(:value, :cost).map { |list| list.select { |(_, _, on), _| on == day }.values }
    return value.sum - cost.sum if value.any?

    # The fund has companies that day, and this account no part in them
    0.to_d if !books.whole? && ledger.kept_on(ledger.company_names.flatten, [day]).any?
  end

  def made_of(kind)
    names = flows_of(kind).map(&:name).uniq
    return "#{names.first(MAX_NAMES).join(', ')}#{" and #{names.size - MAX_NAMES} more" if names.size > MAX_NAMES}" if names.any?

    @companies[:names].join(" less ").presence if kind == :unrealised && movement(kind)
  end

  def movement_note(kind, sums)
    case kind
    when :called then sentence(money.unmarked? ? CapitalAccountMoney::UNMARKED : "Approved calls dated by then", FOLLOWS[follows])
    when :fee then not_counted_words
    when :distributed then "#{books.amount(waiting)} more is not marked completed, so it is still in the balance" if waiting.positive?
    when :realised then realised_note(sums)
    when :unrealised then sums ? "The companies' value less their cost, against the same before. New purchases are not a gain" : "Cost and value are not kept for each company, so this is not known"
    end
  end

  def not_counted_words
    others = books.data.choice.others(books.fund.id)
    "Not counted, as they may be the same money again: #{others.first(MAX_NAMES).join(', ')}#{" and #{others.size - MAX_NAMES} more" if others.size > MAX_NAMES}" if others.any?
  end

  def waiting = @waiting ||= (books.whole? ? money.not_completed.values : money.not_completed.values_at(*books.folios.map(&:id)).compact).sum(0.to_d)

  def realised_note(sums)
    return "Sales up to then: #{money.sales.map { |company, day| "#{company} (#{date(day)})" }.first(MAX_NAMES).join(', ')}" if books.whole? && sums && money.sales.any? && flows_of(:realised).empty?
    return if books.whole? || flows_of(:realised).any? || sums.to_a.all?

    fund = money.realised
    "Not recorded for one investor. The whole fund made #{books.amount(fund.quarter)} in the quarter, #{books.amount(fund.year)} in the year and #{books.amount(fund.start)} since the start; " \
      "this investor's part is in the line not explained"
  end

  # ---- Words -----------------------------------------------------------------------------------------------------------------------------

  # @param name [String] of a stored figure: a percentage is not an amount of money
  def three(sums, name = nil)
    return {} unless sums

    { quarter: shown(sums.quarter, name), year_to_date: shown(sums.year, name), since_inception: shown(sums.start, name) }
  end

  def shown(value, name) = name.to_s.match?(PERCENTAGE) ? value && AllocationReview::RunFacts.percent(value) : cents(value)

  def cents(value) = value && books.amount(value)
  def percent(value) = value && "#{value.round(2).to_s('F')}%"
  def date(day) = I18n.l(day)
  def sentence(*parts) = parts.compact.join(". ").presence
end
