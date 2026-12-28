# frozen_string_literal: true

# Refuses an argument that would silently widen a lookup. Ransack drops a condition whose value is blank, and drops or
# misreads one it cannot cast ("yesterday" as a date, "two crore" as an amount), so the lookup answers with rows the
# question excluded and the answer reads as a filtered one. An empty list of ids likewise means "no limit" to the tools.
#
# Every ontology lookup passes through here before it runs (ApplicationMcpTool::AsUser).
#
# @example
#   McpArgumentCheck.problem(McpOntology.tool("list_capital_calls"), { query: { "due_date_lt" => "yesterday" } })
#   # => "`due_date_lt` needs a date as YYYY-MM-DD, not \"yesterday\"."
module McpArgumentCheck
  # Predicates whose value is only a yes/no switch
  SWITCHES = %w[null not_null true false present blank].freeze
  BOOLEANS = [true, false, "true", "false", "1", "0", 1, 0].freeze
  NUMBERS = %w[money decimal percent integer reference].freeze

  module_function

  # @param tool [McpOntology::Tool]
  # @param args [Hash] the arguments as the tool will receive them
  # @return [String, nil] why the call must not run, in words the model can act on
  def problem(tool, args)
    empty = args.find { |name, value| value.is_a?(Array) && value.compact_blank.empty? && name.to_s.end_with?("_ids") }
    return "`#{empty.first}` is an empty list. Leave it out to search everything, or give the ids." if empty

    conflict_problem(args) || scope_problem(tool, args[:scope]) || query_problem(tool, args[:query])
  end

  # fund_ids [366] with query fund_id_in [367]: the data managers wrote the parameter over the condition and answered with
  # Fund 366's rows as if they were 367's (and the page limit adds fund_ids the same way). Refused instead of guessing.
  def conflict_problem(args)
    query = args[:query].to_h.stringify_keys
    args.each do |name, value|
      base = name.to_s[/\A(\w+)_ids?\z/, 1]
      next if base.nil? || value.blank?

      given = Array(value).map(&:to_s)
      %W[#{base}_id_eq #{base}_id_in].each do |key|
        next unless query.key?(key)

        asked = Array(query[key]).map(&:to_s)
        return "`#{name}` (#{given.join(', ')}) and `#{key}` (#{asked.join(', ')}) name different records. Pass it once, in `#{name}`." unless (asked - given).empty?
      end
    end
    nil
  end

  # Compound scopes are a comma list that the tools split; an unknown part was simply skipped
  def scope_problem(tool, scope)
    return if scope.blank? || !tool.entity.compound_scopes?

    unknown = scope.to_s.split(",").map(&:strip) - tool.entity.scope_names
    "`#{unknown.join(', ')}` is not a valid scope for #{tool.name}. Valid scopes: #{tool.entity.scope_names.join(', ')}." if unknown.any?
  end

  def query_problem(tool, query)
    return if query.blank?

    types = tool.entity.fields.transform_values { |spec| spec["type"] }.merge(McpModelFilters.for(tool.entity))
    query.to_h.each do |key, value|
      # due_date_matches is refused for its predicate, by the ontology's own validation: asked for a better date, the model tries it again
      next if tool.entity.condition_error(key.to_s)

      problem = condition_problem(types, key.to_s, value)
      return problem if problem
    end
    nil
  end

  def condition_problem(types, key, value)
    # An unknown name or predicate is refused by the ontology's own validation
    field = types.keys.select { |name| key.start_with?("#{name}_") }.max_by(&:length)
    return unless field

    predicate = key.delete_prefix("#{field}_")
    return ("`#{key}` takes true or false." unless BOOLEANS.include?(value)) if SWITCHES.include?(predicate)

    values = predicate.end_with?("in") ? Array(value) : [value]
    return "`#{key}` has no value, which would match everything. Give a value, or use `#{field}_null`." if values.empty? || values.any? { |v| v.nil? || v.to_s.strip.empty? }

    # "Investor A" sent as investor_name_cont "A" matched 128 commitments and was answered as that investor's
    short = values.find { |v| %w[cont start end i_cont].include?(predicate) && v.to_s.strip.length < 3 }
    return too_short(key, short) if short

    wanted = expected(types[field], values)
    "`#{key}` needs #{wanted}, not #{value.to_json}." if wanted
  end

  # A number is a call or a distribution ("Call 5"), which has no resolve tool: the word with it finds it
  def too_short(key, value)
    lead = "`#{key}` \"#{value}\" is too short to search by: it matches almost every name."
    return "#{lead} Give the word with the number, such as \"Call #{value}\" or \"Distribution #{value}\"." if value.to_s.strip.match?(/\A\d+\z/)

    "#{lead} Find the record with its resolve tool and filter by its id."
  end

  # @return [String, nil] what the field needs, when a value is not that
  def expected(type, values)
    case type
    when "boolean" then "true or false" unless values.all? { |v| BOOLEANS.include?(v) }
    when "date", "datetime" then "a date as YYYY-MM-DD" unless values.all? { |v| date?(v) }
    when *NUMBERS then "a plain number" unless values.all? { |v| Float(v.to_s, exception: false) }
    end
  end

  def date?(value)
    text = value.to_s
    text.match?(/\A\d{4}-\d{2}-\d{2}/) && !Date.parse(text).nil?
  rescue Date::Error
    false
  end
end
