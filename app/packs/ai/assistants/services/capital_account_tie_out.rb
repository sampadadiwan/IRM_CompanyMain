# frozen_string_literal: true

# What the rows of a capital account say about each other (CapitalAccountLines, with CapitalAccountCheck): whether they make up the closing balance, and
# whether the balance counts the money called or the money received.
module CapitalAccountTieOut
  CHECK = "Check against the closing balance"
  FOLLOWS = { called: "The closing balance counts money called, also what is not paid yet", collected: "The closing balance does not count this: it goes by money received",
              same: "The same amount was called and received, so the closing balance is the same by either", unknown: "Whether the closing balance counts money called or money received can't be told: say so" }.freeze
  RECEIVED = { called: "The balance counts what was called, not this", collected: "The closing balance goes by this, money received, and not by money called",
               same: FOLLOWS[:same], unknown: FOLLOWS[:unknown] }.freeze
  # Lines we worked out beside the firm's stored ones
  MAY_BE_LEFT_OUT = { unrealised: "the balance does not take it in", tax: "the stored fee has it already" }.freeze
  PERIODS_SAID = { quarter: "the quarter", year: "the year to date", start: "since inception" }.freeze

  # @return [Symbol] a key of FOLLOWS, or :no_balance. One investor whose own lines do not show it is answered from the whole fund's
  def follows
    # A fund without a closing balance has nothing to go by either
    @follows ||= closing_name(as_of).nil? ? :no_balance : follows_by_figures
  end

  def follows_by_figures
    check&.follows || (:same if money_sums(:called).to_a == money_sums(:collected).to_a) || (books.whole? || closing.nil? ? nil : whole_follows) || :unknown
  end

  private

  def whole_follows = CapitalAccountLines.new(books.whole.call).follows.then { |found| found if %i[called collected].include?(found) }

  # What one stream adds up to: worked out, and as the firm stores it
  def streams
    %i[called collected].index_with { |kind| [money_sums(kind), *stored_lines(kind).filter_map(&:sums)] }
  end

  def money_sums(kind) = of_folios(money.public_send(kind))

  def check
    return @check if defined?(@check)

    @check = (CapitalAccountCheck.new(opening: openings, closing:, streams:, lines: tie_lines) if closing)
  end

  def openings = CapitalAccountMoney::Sums.new(opening(:quarter), opening(:year), 0.to_d)

  # Every movement but the money in, as it changes the balance
  def tie_lines
    CapitalAccountLines::MOVEMENTS.except(:called).flat_map do |kind, (label, effect)|
      stored = stored_lines(kind).select(&:sums).map { |line| tie_line(line.name, line.sums, effect) }
      stored.presence || [tie_line(label, movement(kind), effect, optional: (MAY_BE_LEFT_OUT[kind] if movement_stored?))]
    end
  end

  def tie_line(name, sums, effect, optional: nil)
    CapitalAccountCheck::Line.new(name, CapitalAccountMoney::Sums.new(*(sums ? sums.to_a.map { |cents| cents && (cents * effect) } : [nil, nil, nil])), optional)
  end

  # What the lines above leave open. Worked-out lines are never totals of each other; a firm's own may be, and then no amount is given
  def left_over_row
    return if closing.nil?
    return check_row if movement_stored? && !check.certain?

    gaps = CapitalAccountMoney::Sums.new(*%i[quarter year start].map { |span| openings.public_send(span)&.then { |before| closing - before - net(span) } })
    return (check_row if movement_stored?) if gaps.to_a.compact.all? { |gap| gap.abs <= CapitalAccountCheck::ROUNDING }

    sold = "It holds this investor's part of gains on companies sold, and rounding. " if !movement_stored? && movement(:realised).to_a.any?(&:nil?)
    unsure = "The management fee or its tax is in it, as it is not known which stored name is the right one. " if %i[fee tax].any? { |kind| unsure(kind).any? }
    { line: "Not explained by the lines above", **three(gaps), source: CapitalAccountLines::WORKED_OUT, note: "The closing balance less everything above. #{sold}#{unsure}Say it as it is" }
  end

  def check_row
    best = check.best
    return { line: CHECK, source: CapitalAccountLines::WORKED_OUT, note: "The lines were not checked against the closing balance: some may be totals of others, and one may be missing. Say so; never say that they add up to it" } unless best

    tied = PERIODS_SAID.values_at(*best.tied).to_sentence
    open = PERIODS_SAID.except(*best.tied).values
    { line: CHECK, source: CapitalAccountLines::WORKED_OUT,
      note: sentence("The opening balance and the lines make up the closing balance for #{tied}", *best.left_out.map { |line| left_out_words(line) },
                     ("Not checked for #{open.to_sentence}: there the lines don't make it up, or one is not known. Say so" if open.any?)) }
  end

  def left_out_words(line)
    parts = check.totals[line]
    return "#{line.name} is not counted: #{line.optional}" unless parts

    "#{line.name} is not counted: it is #{parts.join(' and ')}#{' together' if parts.many?}"
  end

  def movement_stored? = CapitalAccountLines::MOVEMENTS.keys.any? { |kind| stored_lines(kind).any? }

  def net(span)
    CapitalAccountLines::MOVEMENTS.sum do |kind, (_, effect)|
      sums = kind == :called && follows == :collected ? money_sums(:collected) : line_sums(kind)
      (sums&.public_send(span) || 0.to_d) * effect
    end
  end

  # The one line of a kind (certain?), or what was worked out
  def line_sums(kind) = stored_lines(kind).filter_map(&:sums).find { |sums| sums.to_a.any? { |cents| cents.to_d.nonzero? } } || movement(kind)
end
