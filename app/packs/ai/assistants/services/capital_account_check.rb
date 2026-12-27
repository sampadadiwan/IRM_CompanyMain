# frozen_string_literal: true

# Whether the opening balance and the lines of a capital account make up its closing balance, and which money the balance follows: called or received
# (CapitalAccountLines). Only amounts already read are compared.
#
# A firm's stored lines cannot simply be added: "Opex and stamp" may be the total of two others. So a line that is exactly the sum of others, or the
# same as another, is tried both with and without; the account ties only when some choice gives the closing balance in a period, to a few rupees.
class CapitalAccountCheck
  SPANS = %i[quarter year start].freeze
  # A few rupees are rounding
  ROUNDING = 1000
  # For the search of the parts of one total
  MAX_STEPS = 5000
  # Lines that may be in others: every choice of them is tried
  MAX_DOUBTFUL = 10

  # sums: what the line does to the balance, taken off below zero; nil in a period where it is not known.
  # optional: why the balance may not count it at all, in words; nil for most
  Line = Struct.new(:name, :sums, :optional) do
    def in(span) = sums.public_send(span)
    def nothing? = SPANS.all? { |span| self.in(span).to_d.abs <= ROUNDING }
  end
  # stream: :called or :collected. left_out: the lines that were not added, as they are in others already
  Choice = Struct.new(:stream, :left_out, :tied)

  # @param opening [Sums] / @param closing [BigDecimal]
  # @param streams [Hash{Symbol => Array<Sums>}] :called and :collected, each as many ways as it is kept
  # @param lines [Array<Line>] every other line; those with `optional` may not be in the balance
  def initialize(opening:, closing:, streams:, lines:)
    @opening = opening
    @closing = closing
    @streams = streams.flat_map { |kind, all| all.map { |sums| [kind, sums] } }
    @lines = lines.reject(&:nothing?)
  end

  # The choice that reaches the closing balance in the most periods, with the fewest lines left out
  # @return [Choice, nil] nil when none does in any period
  def best = @best ||= choices.select { |choice| choice.tied.any? }.min_by { |choice| [-choice.tied.size, choice.left_out.size] }

  # @return [Symbol, nil] :called or :collected; nil when both fit, or neither does
  def follows
    return unless best

    fit = choices.select { |choice| choice.tied.size == best.tied.size && choice.left_out.size == best.left_out.size }.map(&:stream).uniq
    fit.first if fit.one?
  end

  # The lines that may already be in others: name => the names it adds up
  def totals = @totals ||= @lines.each_with_index.with_object({}) { |(line, place), found| (parts = parts_of(place)) && found[line] = parts }

  # With one line at most of costs, income and gains there is nothing a line could be the total of: what is missing is really missing
  def certain? = @lines.none? { |line| line.sums.to_a.any?(&:nil?) } && @lines.partition { |line| SPANS.sum { |span| line.in(span).to_d }.negative? }.all? { |side| side.size <= 1 }

  private

  def choices
    @choices ||= begin
      doubtful = (totals.keys + @lines.select(&:optional)).uniq.first(MAX_DOUBTFUL)
      (0..doubtful.size).flat_map { |size| doubtful.combination(size).to_a }.product(@streams).map { |out, (kind, sums)| Choice.new(kind, out, tied(sums, @lines - out)) }
    end
  end

  # The periods in which every amount is known and they add up
  def tied(stream, lines)
    SPANS.select do |span|
      amounts = [@opening.public_send(span), stream.public_send(span), *lines.map { |line| line.in(span) }]
      amounts.none?(&:nil?) && (amounts.sum - @closing).abs <= ROUNDING
    end
  end

  # The other lines this one is the sum of, in every period it is known for. A line equal to an earlier one is that one again
  def parts_of(place)
    line = @lines[place]
    twin = @lines.first(place).find { |other| sum?(line, [other]) }
    # Or as a later one that is known for more periods, and so is not found to be this one again
    twin ||= @lines.drop(place + 1).find { |other| sum?(line, [other]) && !sum?(other, [line]) }
    return [twin.name] if twin

    # A line that is nothing in the periods compared is no part of a total: with it, one equal line would read as "these two together"
    known = SPANS.reject { |span| line.in(span).nil? }
    others = (@lines - [line]).reject { |other| known.all? { |span| other.in(span).to_d.abs <= ROUNDING } }
    # Expenses less income is a total of two that work against each other
    (sum_of_same_side(line, others) || others.combination(2).find { |two| sum?(line, two) })&.map(&:name)
  end

  def sum?(line, others)
    SPANS.all? do |span|
      amounts = others.map { |other| other.in(span) }
      line.in(span).nil? || (amounts.none?(&:nil?) && (amounts.sum - line.in(span)).abs <= ROUNDING)
    end
  end

  # Two or more lines on the same side of the account that add up to this one, the largest tried first. A part is never larger than the total, so most
  # sums are given up early; after MAX_STEPS the search ends without an answer
  def sum_of_same_side(line, others)
    spans = SPANS.reject { |span| line.in(span).nil? }
    side = line.in(spans.last).to_d.negative? ? -1 : 1
    wanted = spans.map { |span| line.in(span) * side }
    able = others.select { |other| spans.all? { |span| other.in(span) } }.map { |other| [other, spans.map { |span| other.in(span) * side }] }
                 .select { |_, amounts| amounts.zip(wanted).all? { |amount, whole| amount.between?(0, whole + ROUNDING) } }.sort_by { |_, amounts| -amounts.last }
    @steps = 0
    search(able, 0, wanted, [])
  end

  # @param left [Array<BigDecimal>] what is still missing, in each period
  def search(able, from, left, taken)
    return taken if taken.size > 1 && left.all? { |cents| cents.abs <= ROUNDING }

    place = from
    while place < able.size && @steps < MAX_STEPS
      @steps += 1
      other, amounts = able[place]
      rest = left.zip(amounts).map { |cents, amount| cents - amount }
      place += 1
      next if rest.any? { |cents| cents < -ROUNDING }

      found = search(able, place, rest, taken + [other])
      return found if found
    end
    nil
  end
end
