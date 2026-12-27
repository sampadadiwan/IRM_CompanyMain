# frozen_string_literal: true

# What the text of one fund formula says, read as text: which figures it reads and for which day, what it divides by, the names, dates and
# rates typed into it, and the conditions that keep it to some investors.
#
# Nothing is evaluated and nothing is read from the database. FormulaReferenceScanner stays the one place that knows the helpers' names and
# reads "@field" references; this adds what a check needs beside the names: the day a figure is read for, whether the rule stops without it,
# and names given as a list.
class FormulaRuleText
  include FormulaRuleReads

  Division = Struct.new(:by, :guarded)

  # Numbers that are how a year, a quarter, a percentage or a unit of money is written, not a rate somebody chose
  PLAIN_NUMBERS = [0, 1, 2, 3, 4, 10, 12, 30, 90, 100, 360, 364, 365, 366, 1_000, 10_000, 100_000, 1_000_000, 10_000_000].freeze
  # Reads that say what an empty figure counts as
  EMPTY_TESTS = %i[to_d to_f to_i to_a to_s nil? blank? present? presence try].freeze
  ZERO_TESTS = %i[zero? positive? nonzero?].freeze
  COMPARED = %i[> >= < <= == !=].freeze
  DIVIDERS = %i[/ div fdiv quo % modulo].freeze
  NUMBER_CASTS = %i[to_d to_f to_i to_r abs round].freeze

  attr_reader :error, :reads, :divisions, :rates, :strings, :numbers, :typed_days, :conditions, :methods_called, :not_followed

  def initialize(source)
    @source = source.to_s
    @reads = []
    @divisions = []
    @rates = []
    @strings = []
    @numbers = []
    @typed_days = []
    @conditions = []
    @methods_called = Set.new
    @not_followed = 0
    @set_here = Set.new
    @numeric_locals = Set.new
    @empty_guarded = Set.new
    # Its own names given a value once
    @values = {}
    read
  end

  def calls?(*names) = names.any? { |name| @methods_called.include?(name.to_s) }
  def mentions?(pattern) = @source.match?(pattern)

  private

  def read
    scan = FormulaReferenceScanner.new(@source).call
    # The scanner is the judge of whether the text can be read at all
    return @error = "its text cannot be read" if scan.parse_error

    parser = Parser::CurrentRuby.new
    parser.diagnostics.consumer = ->(_) {}
    buffer = Parser::Source::Buffer.new("(rule)", source: @source)
    @tree = parser.parse(buffer)
    find_assignments(@tree)
    walk(@tree)
    # A figure the rule sets itself is not read from another rule
    (scan.field_names - @set_here.to_a).each { |field| @reads << Read.new(kind: :field, name: field, day: :now, guarded: @empty_guarded.include?(field)) }
    @conditions = @conditions.uniq.sort
    @reads.uniq!
  rescue Parser::SyntaxError, EncodingError
    @error = "its text cannot be read"
  rescue SystemStackError
    # A sum of thousands of terms: the rule may be fine, and what it reads is not known
    @reads.clear
    @not_followed += 1
  end

  # Names the rule gives a value itself, and those that are plain numbers
  def find_assignments(node)
    given = Hash.new(0)
    each_node(node) do |found|
      name, value = found.children
      given[name] += 1 if %i[lvasgn op_asgn].include?(found.type)
      @values[name] = value if found.type == :lvasgn && value
      @set_here << name.to_s.delete_prefix("@") if found.type == :ivasgn
      @numeric_locals << name if found.type == :lvasgn && value && fixed_number(value)
    end
    @values.select! { |name, _| given[name] == 1 }
  end

  def each_node(node, &)
    return unless node.is_a?(Parser::AST::Node)

    yield node
    node.children.each { |child| each_node(child, &) }
  end

  def walk(node, inside_name: false)
    return unless node.is_a?(Parser::AST::Node)

    case node.type
    when :str then note_text(node.children[0]) unless inside_name
    when :int then @numbers << node.children[0] if node.children[0].abs > 366
    when :if, :while, :until, :when, :case then @conditions << words_of(node.children[0])
    when :or then guard(node.children[0])
    when :send, :csend then return walk_call(node)
    end
    node.children.each { |child| walk(child) }
  end

  def walk_call(node)
    receiver, name, *arguments = node.children
    @methods_called << name.to_s
    guard(receiver) if EMPTY_TESTS.include?(name) || node.type == :csend
    @divisions << division(arguments.first) if DIVIDERS.include?(name) && receiver && !text?(receiver) && arguments.one? && !fixed_number(arguments.first)
    note_rate(receiver, name, arguments)
    note_day(node, receiver, name, arguments)
    # An entry's name is not a name typed in: its texts are left out of the strings
    names_entries = note_read(node, name.to_s, arguments)
    walk(receiver)
    # "1 Apr 2025" is a date when it is given to Date.parse
    outer = @reading_day
    @reading_day ||= receiver&.type == :const && %i[Date DateTime Time].include?(receiver.children[1]) && %i[parse iso8601 strptime].include?(name)
    arguments.each { |argument| walk_argument(argument, names_entries) }
    @reading_day = outer
  end

  # '%s' % name puts text together and divides nothing
  def text?(node) = %i[str dstr].include?(node.type)

  def walk_argument(argument, names_entries)
    return walk(argument) unless names_entries && %i[str array].include?(argument.type)

    argument.children.each { |child| walk(child, inside_name: true) if child.is_a?(Parser::AST::Node) }
  end

  # ---- Numbers, dates and names typed in ---------------------------------------------------------------------------------------------------

  def note_text(text)
    text = text.to_s.strip
    return if text.empty?

    return @typed_days << text if @reading_day

    text.match?(%r{\A\d{4}-\d{1,2}-\d{1,2}\z|\A\d{1,2}/\d{1,2}/\d{4}\z}) ? @typed_days << text : @strings << text
  end

  # Date.new(2025, 4, 1): the numbers are a day, not an id
  def note_day(node, receiver, name, arguments)
    return unless %i[new civil].include?(name) && receiver&.type == :const && receiver.children[1] == :Date && arguments.first&.type == :int

    @typed_days << words_of(node)
  end

  # A number something is multiplied or divided by
  def note_rate(receiver, name, arguments)
    return unless %i[* / fdiv div].include?(name) && arguments.one?

    [receiver, arguments.first].each do |side|
      number = side && plain_literal(side)
      @rates << number if number && PLAIN_NUMBERS.exclude?(number.abs)
    end
  end

  # ---- Division ----------------------------------------------------------------------------------------------------------------------------

  def division(divisor)
    key = core(divisor)
    Division.new(divisor_words(divisor), key.present? && (zero_tested.include?(key) || divisor.type == :if || rescued? || words_of(divisor).match?(/\.max\b/)))
  end

  # Every figure of the rule that is tested against zero, wherever: which division a test guards is not worked out
  def zero_tested
    @zero_tested ||= Set.new.tap do |found|
      each_node(@tree) do |node|
        case node.type
        when :send, :csend then found.merge(tested_for_zero(node))
        when :case then found << core(node.children[0]) if node.children[0] && node.children.grep(Parser::AST::Node).any? { |branch| branch.type == :when && branch.children.any? { |value| nought?(value) } }
        end
      end
    end
  end

  def tested_for_zero(node)
    left, name, right = node.children
    return [core(left)] if left && ZERO_TESTS.include?(name)
    return [] unless COMPARED.include?(name) && left && right

    [[left, right], [right, left]].filter_map { |figure, against| core(figure) if nought?(against) }
  end

  def nought?(node) = node.is_a?(Parser::AST::Node) && %i[int float].include?(node.type) && node.children[0].zero?

  # A rescue anywhere: the rule says what to do when it fails
  def rescued? = defined?(@rescued) ? @rescued : (@rescued = false.tap { each_node(@tree) { |node| return @rescued = true if node.type == :rescue } })

  # What is divided by, without brackets and casts: "(total.to_d)" is "total"
  def core(node)
    node = node.children.last while node.type == :begin && node.children.one?
    return core(node.children[0]) if node.type == :send && NUMBER_CASTS.include?(node.children[1]) && node.children[0]

    words_of(node)
  end

  # "units", "Total Commitment on that day": what a reader calls it, never the rule's text
  def divisor_words(node)
    node = node.children.last while node.type == :begin && node.children.any?
    case node.type
    when :ivar, :lvar then node.children[0].to_s.delete("@").tr("_", " ")
    when :send, :csend
      return divisor_words(node.children[0]) if node.children[0] && (NUMBER_CASTS + %i[sum amount_cents]).include?(node.children[1])

      texts(node.children[2])&.first || (%i[+ - * /].include?(node.children[1]) ? "a figure worked out in the rule" : node.children[1].to_s.delete_suffix("_cents").tr("_", " "))
    else "a figure worked out in the rule"
    end
  end

  # A number that cannot be zero by surprise: a literal, or literals put together, or a name the rule gave one
  def fixed_number(node)
    node = node.children.first while node.type == :begin && node.children.one?
    return !node.children[0].zero? if %i[int float].include?(node.type)
    return @numeric_locals.include?(node.children[0]) if node.type == :lvar
    return false unless node.type == :send && node.children[0]

    [node.children[0], *node.children[2..]].all? { |part| part.is_a?(Parser::AST::Node) && fixed_number(part) }
  end

  def plain_literal(node)
    # rate = 0.18, then amount * rate
    node = meant(node)
    node = node.children.first while node.type == :begin && node.children.one?
    node.children[0] if %i[int float].include?(node.type)
  end

  def guard(node) = each_node(node) { |found| @empty_guarded << found.children[0].to_s.delete_prefix("@") if found.type == :ivar }

  def words_of(node) = node.respond_to?(:location) ? node.location.expression&.source.to_s.squish : ""
end
