# frozen_string_literal: true

# The rows of a capital account that the firm stores under names of its own (CapitalAccountLines): "Quarterly X", "YTD X" and "Since Inception X" on one
# row, "X as on date" on its date, percentages, and any figure asked for by words in its name. Each is read as it is, and none is added to another.
module CapitalAccountStored
  STORED = "stored"
  MAX_STORED = 40
  # Of one kind: some firms keep a name for each class and each company
  MAX_OF_A_KIND = 8
  # Lines whose amounts the closing balance needs: never left out unless they are zero
  NEVER_LEFT_OUT = %i[fee tax cost income].freeze
  SHOWN_KINDS = %i[called collected distributed realised unrealised income fee tax cost unfunded carry].freeze
  # sums: nil for a percentage. zero: nothing in any period
  Line = Struct.new(:name, :sums, :zero, :row)
  PERCENTAGE = /\bpercent(?:age)?\b|%/i
  # Balances that a firm keeps under a name of its own
  DATED = %i[called collected distributed unfunded].freeze
  PERIODS = { quarter: "the quarter", year: "the year to date", start: "since inception" }.freeze
  NOT_TOTALLED = "The firm's own stored figures: some may be totals of others, so never add these rows"

  private

  # ---- What the firm stores under the name of a period -----------------------------------------------------------------------------------

  # [name without its period] => { quarter:, year:, start: => the full name }
  def by_base
    @by_base ||= stored_names.each_with_object({}) do |name, found|
      basis, base = CapitalAccountNames.split(name)
      (found[base.downcase] ||= { base: })[basis] = name if basis
    end
  end

  def period_names = by_base.values.flat_map { |parts| parts.values_at(:quarter, :year, :start).compact }

  # By its words, or by the type of its entries: "Setup Fees" typed Expense is a cost
  def kind_of(parts)
    @kinds_of ||= {}
    @kinds_of.fetch(parts[:base]) do
      dated
      @kinds_of[parts[:base]] = CapitalAccountNames.period_kind(parts[:base], parts.values_at(:quarter, :year, :start).compact.filter_map { |name| ledger.entry_types[name.downcase] }.first)
    end
  end

  # Read on one date and stored so by the firm: "Capital Collected as on date", "Undrawn capital commitment as on date"
  def dated_names
    @dated_names ||= stored_names.select { |name| CapitalAccountNames.split(name).first.nil? && DATED.include?(CapitalAccountNames.kind(name)) && CapitalAccountNames.on_a_date?(name) }
  end

  # Every line the firm stores of a kind, with its amounts
  # @return [Array<Line>]
  def stored_lines(kind)
    (@stored_lines ||= {})[kind] ||= begin
      own = by_base.values.select { |parts| kind_of(parts) == kind }.filter_map { |parts| period_line(parts, kind) }
      own + dated_names.select { |name| CapitalAccountNames.kind(name) == kind }.filter_map { |name| dated_line(name) }
    end
  end

  # Those of them that are shown. A cost or an income that is not zero always is; what is left out is named
  def stored_rows(kind)
    # The plain names first: they are the shortest
    zero, own = stored_lines(kind).sort_by { |line| line.name.size }.partition(&:zero)
    shown = NEVER_LEFT_OUT.include?(kind) ? own : own.first(MAX_OF_A_KIND)
    shown += zero.first([MAX_OF_A_KIND - shown.size, 0].max)
    rows = shown.map { |line| line.row.dup }
    rows.last[:note] = sentence(rows.last[:note], left_words("Zero and not shown", zero - shown), left_words("Not zero and not shown, ask for them with name", own - shown)) if rows.any?
    rows
  end

  def left_words(said, lines) = ("#{said}: #{named(lines.map(&:name))}" if lines.any?)
  def named(names) = "#{names.first(MAX_STORED).join(', ')}#{" and #{names.size - MAX_STORED} more" if names.size > MAX_STORED}"

  # @return [Line, nil] nil when it is not kept on this day
  def period_line(parts, kind = nil)
    found = %i[quarter year start].index_with { |basis| at(parts[basis], as_of) }
    return if found.values.none?

    missing = found.select { |_, value| value.nil? }.keys
    sums = CapitalAccountMoney::Sums.new(*found.values)
    row = { line: parts[:base], effect: (CapitalAccountLines::EFFECT[CapitalAccountLines::MOVEMENTS.dig(kind, 1)] if kind), **three(sums, parts[:base]), source: STORED,
            note: sentence((NOT_TOTALLED if kind), ("Not stored for #{PERIODS.values_at(*missing).join(' and ')}" if missing.any?)) }
    Line.new(parts[:base], (sums unless parts[:base].match?(PERCENTAGE)), found.values.compact.all?(&:zero?), row)
  end

  # A balance: its change over a period is the difference of two dates
  def dated_row(name) = dated_line(name)&.row

  def dated_line(name)
    now = at(name, as_of)
    return unless now

    changes = %i[quarter year].map { |basis| days[basis] ? at(name, days[basis])&.then { |before| now - before } : now }
    # A percentage is given as it stands; the change of one is no share of anything
    return Line.new(name, nil, now.zero?, { line: name, on_date: AllocationReview::RunFacts.percent(now), source: STORED }) if name.match?(PERCENTAGE)

    row = { line: name, **three(CapitalAccountMoney::Sums.new(*changes, nil)), on_date: cents(now), source: "#{STORED} for the date; the changes are worked out", note: "Read on one date: never added up over quarters" }
    # All of it by the day is what it came to since the start
    Line.new(name, CapitalAccountMoney::Sums.new(*changes, now), now.zero? && changes.compact.all?(&:zero?), row)
  end

  # What an investor's costs and gains are shared by, where the firm stores the percentage
  def percentages = @percentages ||= books.whole? ? [] : stored_names.select { |name| name.match?(PERCENTAGE) && CapitalAccountNames.split(name).first.nil? }.sort_by(&:size).first(MAX_OF_A_KIND)
  def percentage_rows = percentages.filter_map { |name| dated_row(name) }

  # The firm's other figures of three periods, that are none of the lines above
  def other_stored
    used = [closing_name(as_of), *opening_names].compact.map { |name| CapitalAccountNames.split(name).last.downcase }
    left = by_base.values.reject { |parts| SHOWN_KINDS.include?(kind_of(parts)) || used.include?(parts[:base].downcase) }.filter_map { |parts| period_line(parts) }
    return [] if left.empty?

    zero, own = left.partition(&:zero)
    [{ line: "Other stored figures", source: STORED, made_of: (named(own.map(&:name)) if own.any?),
       note: sentence("#{left.size} more figures are stored for the three periods, #{own.size} of them not zero. None was taken for a line of this account: ask for one with name", left_words("Zero", zero)) }]
  end

  # ---- By name ---------------------------------------------------------------------------------------------------------------------------

  def named_rows
    # "%" is looked for as it is: without a word every name would fit
    words = @name.downcase.scan(/[[:alnum:]]+/).presence || [@name.downcase]
    like = stored_names.select { |name| words.all? { |word| name.downcase.include?(word) } }
    raise CapitalAccount::Refused, "#{books.fund.name} records no figure with those words. #{nearest(words)}" if like.empty?

    bases = by_base.values.select { |parts| parts.values_at(:quarter, :year, :start).intersect?(like) }
    plain = like.reject { |name| CapitalAccountNames.split(name).first }
    read([[[*bases.flat_map { |parts| parts.values_at(:quarter, :year, :start).compact }, *plain].uniq, [as_of, *days.values.compact].uniq]])
    found = [*bases.filter_map { |parts| period_line(parts)&.row }, *plain_rows(plain - bases.pluck(:base))]
    raise CapitalAccount::Refused, "#{books.fund.name} stores #{like.first(CapitalAccountLines::MAX_NAMES).join(', ')}, but nothing under it for #{books.whole? ? 'the whole fund' : books.who} by #{date(as_of)}." if found.empty?

    found.size > MAX_STORED ? CutList.new(found.first(MAX_STORED), total_count: found.size) : found
  end

  def plain_rows(names)
    adding = ledger.flows(names, spans).group_by { |flow| flow.name.downcase }
    names.filter_map do |name|
      own = adding[name.downcase]
      next { line: name, **three(CapitalAccountMoney::Sums.new(*PERIODS.keys.map { |span| own.sum(&span) })), source: "worked out from the entries of each period, not stored" } if own

      dated_row(name)
    end
  end

  def nearest(words)
    near = stored_names.map { |name| [name, words.count { |word| name.downcase.include?(word) }] }.select { |_, hits| hits.positive? }.sort_by { |name, hits| [-hits, name.size] }.first(CapitalAccountLines::MAX_NAMES).map(&:first)
    near.any? ? "The nearest are #{near.join(', ')}." : "Nothing recorded is near it."
  end
end
