# The part of OData's $filter that the simulated Dataverse understands (crm-connectors-hubspot-dynamics ⑥): comparisons
# (eq ne gt ge lt le) of a column with a literal ('text' with '' for a quote, numbers, true/false/null, unquoted
# dates, times and GUIDs), and, or, not, parentheses and contains(column,'text'). Anything else is refused with
# MalformedQuery, never ignored — a filter silently dropped would return every row (worked example DY E16).
class ODataSubset
  class MalformedQuery < StandardError; end

  OPERATORS = %w[eq ne gt ge lt le].freeze
  KINDS = %i[lp rp comma str guid word lit].freeze
  # A GUID is tried before a word, so one starting with a letter (a5000000-…) is a literal, not a column
  TOKEN = /\s*(?:(?<lp>\()|(?<rp>\))|(?<comma>,)|(?<str>'(?:[^']|'')*')|(?<guid>\h{8}-\h{4}-\h{4}-\h{4}-\h{12}(?![\w-]))|(?<word>[A-Za-z_][\w.@]*)|(?<lit>[-0-9][0-9A-Za-z:.+-]*))/

  # @return a predicate: row (Hash of column → value) → true / false
  def self.parse(text)
    return ->(_row) { true } if text.to_s.strip.empty?

    new(text.to_s).send(:parse_all)
  end

  def initialize(text)
    @tokens = tokenize(text)
    @at = 0
  end

  private

  def parse_all
    predicate = expression
    raise MalformedQuery, "Syntax error at position #{@at} in '#{@tokens.map(&:last).join(' ')}'." if @at < @tokens.size

    predicate
  end

  def tokenize(text)
    tokens = []
    rest = text.dup
    until rest.strip.empty?
      match = TOKEN.match(rest)
      raise MalformedQuery, "Syntax error: character '#{rest.strip[0]}' is not valid." unless match&.begin(0)&.zero?

      kind = KINDS.find { |k| match[k] }
      tokens << [kind, match[kind]]
      rest = rest[match.end(0)..]
    end
    tokens
  end

  def peek = @tokens[@at]
  def take = @tokens[@at].tap { @at += 1 }

  def keyword?(word) = peek && peek[0] == :word && peek[1].casecmp?(word)

  # Each predicate is built in its own method call, so every lambda keeps its own operands
  def expression
    left = conjunction
    while keyword?("or")
      take
      left = either(left, conjunction)
    end
    left
  end

  def conjunction
    left = unary
    while keyword?("and")
      take
      left = both(left, unary)
    end
    left
  end

  def either(first, second) = ->(row) { first.call(row) || second.call(row) }
  def both(first, second) = ->(row) { first.call(row) && second.call(row) }

  def unary
    if keyword?("not")
      take
      inner = unary
      return ->(row) { !inner.call(row) }
    end
    primary
  end

  def primary
    token = take || raise(MalformedQuery, "Syntax error: the filter ends too soon.")
    case token
    in [:lp, _]
      inner = expression
      expect!(:rp)
      inner
    in [:word, "contains"] then contains
    in [:word, name] if peek&.first == :lp
      raise MalformedQuery, "The function '#{name}' is not supported." # E16
    in [:word, column] then comparison(column)
    else raise MalformedQuery, "Syntax error at '#{token.last}'."
    end
  end

  def contains
    expect!(:lp)
    column = expect!(:word)
    expect!(:comma)
    needle = string(expect!(:str)).downcase
    expect!(:rp)
    ->(row) { row[column].to_s.downcase.include?(needle) }
  end

  def comparison(column)
    operator = take
    raise MalformedQuery, "Syntax error: expected an operator after '#{column}'." unless operator && operator[0] == :word && OPERATORS.include?(operator[1].downcase)

    value = literal(take || raise(MalformedQuery, "Syntax error: expected a value after '#{operator[1]}'."))
    op = operator[1].downcase
    ->(row) { compare(row[column], value, op) }
  end

  def literal(token)
    case token
    in [:str, text] then string(text)
    in [:word, "null"] then nil
    in [:word, "true" | "false" => flag] then flag
    in [:lit | :guid, text] then text
    else raise MalformedQuery, "Syntax error at '#{token.last}'."
    end
  end

  def string(quoted) = quoted[1..-2].gsub("''", "'")

  def expect!(kind)
    token = take
    raise MalformedQuery, "Syntax error: expected #{kind} at position #{@at}." unless token && token[0] == kind

    token[1]
  end

  # Text compares ignoring case (Dataverse's collation); numbers as numbers; dates and times as times
  def compare(left, right, op)
    return op == "eq" ? left.nil? : !left.nil? if right.nil? && %w[eq ne].include?(op)
    return false if left.nil?

    order = ordered(left, right)
    case op
    when "eq" then order.zero?
    when "ne" then !order.zero?
    when "gt" then order.positive?
    when "ge" then order >= 0
    when "lt" then order.negative?
    else order <= 0
    end
  end

  def ordered(left, right)
    l = left.to_s
    r = right.to_s
    if l.match?(/\A-?\d+(\.\d+)?\z/) && r.match?(/\A-?\d+(\.\d+)?\z/)
      BigDecimal(l) <=> BigDecimal(r)
    elsif l.match?(/\A\d{4}-\d{2}-\d{2}/) && r.match?(/\A\d{4}-\d{2}-\d{2}/)
      Time.zone.parse(l) <=> Time.zone.parse(r)
    else
      l.downcase <=> r.downcase
    end
  end
end
