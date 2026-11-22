# The part of Salesforce's query language the simulated org answers (salesforce-connector D9):
#   SELECT f[, f…] FROM Object [WHERE c (AND c)*] [ORDER BY f [ASC|DESC]] [LIMIT n]
#   c := f (= | != | < | > | <= | >= | LIKE) literal  |  f IN (literal, …)
#   f := Name | Relation.Name (one level); literal := 'text' | number | true | false | null | date | datetime
# Anything else is a MalformedQuery — Salesforce's MALFORMED_QUERY. A whitelist grammar: input is only
# ever matched and compared, never evaluated. Worked example E23.
class SoqlSubset
  class MalformedQuery < StandardError; end

  Query = Data.define(:fields, :from, :where, :order, :limit)

  FIELD = /[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)?/
  OPS = %w[<= >= != = < > LIKE IN].freeze

  def self.parse(text) = new(text).parse

  def initialize(text)
    @s = StringScanner.new(text.to_s.strip)
  end

  def parse
    keyword!("SELECT")
    fields = [field!]
    fields << field! while comma?
    keyword!("FROM")
    from = ident!
    where = []
    if keyword?("WHERE")
      where << condition!
      where << condition! while keyword?("AND")
    end
    order = nil
    if keyword?("ORDER")
      keyword!("BY")
      order = [field!, keyword?("DESC") ? :desc : (keyword?("ASC") && :asc) || :asc]
    end
    limit = keyword?("LIMIT") ? integer! : nil
    skip_space
    raise MalformedQuery, "unexpected '#{@s.rest.first(30)}'" unless @s.eos?

    Query.new(fields:, from:, where:, order:, limit:)
  end

  # Records matching the query. row(record) → { "Field" => value, "Account.Name" => … } for every name used.
  def self.run(query, rows)
    selected = rows.select { |row| query.where.all? { |field, op, value| matches?(row[field], op, value) } }
    if query.order
      field, dir = query.order
      selected = selected.sort_by { |row| sortable(row[field]) }
      selected.reverse! if dir == :desc
    end
    query.limit ? selected.first(query.limit) : selected
  end

  def self.matches?(actual, op, expected)
    return expected.any? { |v| equal?(actual, v) } if op == "IN"
    return like?(actual, expected) if op == "LIKE"
    return equal?(actual, expected) if op == "="
    return !equal?(actual, expected) if op == "!="

    left = comparable(actual, expected)
    right = comparable(expected, expected)
    return false if left.nil? || right.nil?

    case op
    when "<" then left < right
    when ">" then left > right
    when "<=" then left <= right
    else left >= right
    end
  end

  def self.equal?(actual, expected)
    return actual.nil? || actual.to_s.empty? if expected.nil?
    # Salesforce compares text without regard to case (= and IN), as LIKE does
    return actual.to_s.casecmp?(expected) if expected.is_a?(String)

    comparable(actual, expected) == comparable(expected, expected)
  end

  def self.like?(actual, pattern)
    regex = Regexp.new("\\A#{Regexp.escape(pattern.to_s).gsub('%', '.*').tr('_', '.')}\\z", Regexp::IGNORECASE)
    regex.match?(actual.to_s)
  end

  def self.comparable(value, like)
    return nil if value.nil?

    case like
    when Time then value.is_a?(Time) ? value : Time.zone.parse(value.to_s)
    when Date then value.is_a?(Date) ? value : Date.parse(value.to_s)
    when Numeric then BigDecimal(value.to_s)
    when true, false then value.to_s == "true"
    else value.to_s
    end
  rescue ArgumentError, TypeError
    nil
  end

  def self.sortable(value)
    value.nil? ? "" : value
  end

  private

  def skip_space = @s.skip(/\s+/)

  def keyword?(word)
    skip_space
    !@s.scan(/#{word}\b/i).nil?
  end

  def keyword!(word)
    raise MalformedQuery, "expected #{word}" unless keyword?(word)
  end

  def comma?
    skip_space
    !@s.scan(',').nil?
  end

  def field!
    skip_space
    @s.scan(FIELD) || raise(MalformedQuery, "expected a field near '#{@s.rest.first(20)}'")
  end

  def ident!
    skip_space
    @s.scan(/[A-Za-z][A-Za-z0-9_]*/) || raise(MalformedQuery, "expected an object")
  end

  def integer!
    skip_space
    (@s.scan(/\d{1,5}/) || raise(MalformedQuery, "expected a number")).to_i
  end

  def condition!
    field = field!
    skip_space
    op = OPS.find { |candidate| @s.scan(/#{Regexp.escape(candidate)}#{'\b' if candidate.match?(/\A[A-Z]/)}/i) }
    raise MalformedQuery, "expected an operator after #{field}" unless op

    value = op == "IN" ? list! : literal!
    [field, op.upcase, value]
  end

  def list!
    skip_space
    raise MalformedQuery, "expected (" unless @s.scan('(')

    values = [literal!]
    values << literal! while comma?
    skip_space
    raise MalformedQuery, "expected )" unless @s.scan(')')

    values
  end

  def literal!
    skip_space
    if @s.scan(/'((?:[^'\\]|\\.)*)'/) then @s[1].gsub(/\\(.)/, '\1')
    elsif (t = @s.scan(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})/)) then Time.zone.parse(t)
    elsif (d = @s.scan(/\d{4}-\d{2}-\d{2}/)) then Date.iso8601(d)
    elsif (n = @s.scan(/-?\d+(?:\.\d+)?/)) then BigDecimal(n)
    elsif @s.scan(/true\b/i) then true
    elsif @s.scan(/false\b/i) then false
    elsif @s.scan(/null\b/i) then nil
    else raise MalformedQuery, "expected a value near '#{@s.rest.first(20)}'"
    end
  end
end
