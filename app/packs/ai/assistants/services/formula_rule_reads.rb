# frozen_string_literal: true

# Which entries a rule reads by name or type, and for which day: the part of FormulaRuleText about figures. Read as text, never evaluated.
module FormulaRuleReads
  # kind: :field ("@net_income"), :name (an entry by its name) or :type (all entries of a type)
  # day:  the day it is read for. :now (the run's last day, or a range up to it), :eve (the day before the period starts), :first (the day it
  #       starts), :earlier, or :unknown. Only :now needs a rule that has already run: "YTD Opening Balance" reads the last period's closing
  # stops: the rule raises when there is no such entry up to that day. guarded: the rule says what to do when it is empty
  Read = Struct.new(:kind, :name, :type, :helper, :day, :stops, :guarded, keyword_init: true) do
    def now? = day == :now
    # These take the newest entry up to the day, so an older one stands in for a missing one
    def newest? = helper.to_s.start_with?("get_", "cumulative_", "start_of_")
  end

  NOW = /\A\(*@?end_date\)*(?:\.to_date|\.end_of_\w+)*\)*\z/
  EVE = /\A\(*@?start_date\)*(?:\.to_date)?\s*-\s*1(?:\.days?)?\)*\z|\A@?start_date\.(?:yesterday|prev_day)\z/
  FIRST = /\A\(*@?start_date\)*(?:\.to_date)?\z/
  EARLIER = /start_|beginning_of|prev|last_|ago|yesterday|-|<</
  # Other funds' entries are not made by this fund's rules
  OTHER_FUND = /master|feeder/i
  # Text conditions ("name = ?") on entries: which name is meant is not worked out
  TEXT_CONDITION = /\b(?:name|entry_type)\b/

  private

  # @return [Boolean] whether the call reads entries by name
  def note_read(node, name, arguments)
    if FormulaReferenceScanner::WINDOW_HELPERS.key?(name) then window_read(node, name, arguments)
    elsif FormulaReferenceScanner::ENTRY_READERS.include?(name) then entry_read(node, name, arguments)
    elsif %w[cumulative_account_entry start_of_financial_year].include?(name) && arguments.any? then latest_read(node, name, arguments)
    elsif %w[where find_by].include?(name) then where_read(node, arguments)
    else false
    end
  end

  def window_read(node, helper, arguments)
    # on_date(name, type, day); the others (name, type, first day, last day)
    day = day_of(arguments[helper.end_with?("on_date") ? 2 : 3])
    names = texts(arguments[0])
    types = texts(arguments[1])
    return not_followed! if names.nil? || types.nil? || (names.empty? && types.empty?)

    add(node, names, types, helper:, day:)
  end

  # The newest running total in a range, or the figure as the year began. Neither raises when there is none
  def latest_read(node, helper, arguments)
    names = texts(arguments[0])
    return not_followed! if names.blank?

    add(node, names, [], helper:, day: helper.start_with?("start_of") ? :earlier : day_of(arguments[3]))
  end

  def entry_read(node, helper, arguments)
    names = texts(arguments[0])
    return not_followed! if names.blank?

    # get_account_entry raises when there is none, unless it is told not to
    stops = helper != "get_account_entry_or_zero" && !words_of(node).match?(/raise_error:\s*false/)
    add(node, names, [], helper:, day: day_of(arguments[1]), stops:)
  end

  # `…account_entries.where(name: "Management Fees", reporting_date: …)`
  def where_read(node, arguments)
    pairs = arguments.grep(Parser::AST::Node).select { |argument| argument.type == :hash }.flat_map(&:children).select { |pair| pair.type == :pair }
    by_key = pairs.to_h { |pair| [pair.children[0].children[0].to_s, pair.children[1]] }
    return false unless words_of(node.children[0]).match?(/entries|AccountEntry/)
    return (words_of(node).match?(TEXT_CONDITION) && arguments.first&.type == :str ? not_followed! : false) unless by_key.key?("name") || by_key.key?("entry_type")

    names = by_key["name"] ? texts(by_key["name"]) : []
    types = by_key["entry_type"] ? texts(by_key["entry_type"]) : []
    return not_followed! if names.nil? || types.nil?

    add(node, names, types, helper: "where", day: day_of(by_key["reporting_date"]))
  end

  def add(node, names, types, helper:, day:, stops: false)
    # Asked of what it is called on: an entry may have "Feeder" in its own name
    return true if words_of(node.children[0]).match?(OTHER_FUND)

    type = types.first if types.one?
    if names.any? then names.each { |name| @reads << Read.new(kind: :name, name:, type:, helper:, day:, stops:, guarded: true) }
    else types.each { |one| @reads << Read.new(kind: :type, name: one, helper:, day:, stops: false, guarded: true) }
    end
    true
  end

  # A name put together while the rule runs cannot be read from its text
  def not_followed!
    @not_followed += 1
    true
  end

  # [] for nothing given, nil when it is worked out during the run
  def texts(node)
    node = meant(node)
    return [] if node.nil? || node.type == :nil
    return [node.children[0]] if node.type == :str
    return node.children.map { |child| child.children[0] } if node.type == :array && node.children.all? { |child| child.type == :str }

    nil
  end

  def day_of(node)
    node = meant(node)
    # A range counts by the day it ends
    node = meant(node.children.last) if node.is_a?(Parser::AST::Node) && node.type == :irange
    source = node ? words_of(node) : ""
    return :now if source.match?(NOW)
    return :eve if source.match?(EVE)
    return :first if source.match?(FIRST)

    source.match?(EARLIER) ? :earlier : :unknown
  end

  # What a name of the rule's own stands for, when it is given a value once
  def meant(node)
    node.is_a?(Parser::AST::Node) && node.type == :lvar ? @values.fetch(node.children[0], node) : node
  end
end
