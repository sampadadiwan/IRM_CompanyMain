# frozen_string_literal: true

# The header line of an answer table, written by CapHive from the lookup actually made (never from the model's words):
# "Capital remittances · Fund II · Call 4 · status = Pending". Ids in the arguments are turned into record names through
# McpRecordLookup as the user, so a name is never shown for a record the user may not see; at most MAX_NAMES names are
# looked up (design lld Method Contracts).
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑤ Result cache and ⑥ Answer table)
module JarvisFilterLabel
  MAX_NAMES = 3
  OPERATORS = { "eq" => "=", "not_eq" => "≠", "gt" => ">", "gteq" => "≥", "lt" => "<", "lteq" => "≤", "cont" => "contains",
                "not_cont" => "does not contain", "in" => "in", "not_in" => "not in", "start" => "starts with", "end" => "ends with",
                "null" => "is empty", "not_null" => "is set", "true" => "is yes", "false" => "is no" }.freeze
  PREDICATE = /\A(?<field>.+?)_(?<op>#{OPERATORS.keys.sort_by { |k| -k.length }.join('|')})\z/
  # Fields that name a record: the argument (or <name>_id_eq) → the McpRecordLookup type
  # Every argument that narrows the rows must show in the header, or a filtered table reads as the whole set (review finding 6)
  ID_ARGS = { "fund_ids" => "Fund", "fund_id" => "Fund", "investor_id" => "Investor", "portfolio_company_id" => "Investor",
              "portfolio_company_ids" => "Investor", "capital_call_id" => "CapitalCall", "commitment_id" => "CapitalCommitment",
              "capital_distribution_ids" => "CapitalDistribution", "capital_distribution_id" => "CapitalDistribution",
              "capital_commitment_id" => "CapitalCommitment", "side_letter_id" => "SideLetter",
              "deal_id" => "Deal", "deal_investor_id" => "DealInvestor" }.freeze
  # Shown as they are, never looked up
  PLAIN_ARGS = { "folio_ids" => "folio", "from_date" => "from", "to_date" => "to", "period_end" => "period ending", "tag" => "tag", "sector" => "sector",
                 "by" => "by", "from" => "from", "as_of" => "as of", "since" => "since", "price_older_than_months" => "months since the price, over",
                 "what_if_change_percent" => "what if, value change in percent:", "what_if_multiple" => "what if, total multiple:" }.freeze
  # Choices named by a fixed word: what a KPI figure is made of, said as words ("last 12 months")
  WORD_ARGS = %w[about add_up combine view status who].freeze
  AGAINST = { "budget" => "against budget", "investment_case" => "against the investment case", "year_ago" => "against a year earlier", "previous" => "against the period before" }.freeze
  # A long `_in` list is summarised, not printed in full
  MAX_LISTED = 3
  # Yes/no arguments that narrow the rows, so the header says so
  FLAG_ARGS = { "awaiting_my_approval" => "waiting for my approval", "failed_only" => "failed only", "annualise" => "annualised", "late_only" => "late only" }.freeze
  ID_FIELDS = { "fund_id" => "Fund", "capital_call_id" => "CapitalCall", "capital_commitment_id" => "CapitalCommitment",
                "investor_id" => "Investor", "capital_distribution_id" => "CapitalDistribution" }.freeze

  module_function

  # @param user [User]
  # @param tool_name [String]
  # @param args [Hash] the lookup's arguments
  # @return [String]
  def call(user:, tool_name:, args:)
    budget = [MAX_NAMES]
    parts = [tool_label(tool_name)]
    args = args.to_h.stringify_keys
    parts << listed(Array(args["kpis"])) if args["kpis"].present?
    ID_ARGS.each { |arg, type| parts << names_of(user, type, Array(args[arg]), budget) if args[arg].present? }
    PLAIN_ARGS.each { |arg, words| parts << "#{words} #{listed(Array(args[arg]))}" if args[arg].present? }
    parts << "about #{args['record_type'] || args['owner_type']} ##{args['record_id'] || args['owner_id']}" if (args["record_id"] || args["owner_id"]).present?
    args["query"].to_h.each { |key, value| parts << query_part(user, key.to_s, value, budget) unless key.to_s == "s" }
    parts << args["scope"].to_s.humanize.downcase if args["scope"].present?
    FLAG_ARGS.each { |arg, words| parts << words if args[arg] }
    parts << AGAINST[args["compare_with"]]
    parts << "last #{args['periods']} periods" if args["periods"].to_i > 1
    WORD_ARGS.each { |arg| parts << args[arg].to_s.humanize.downcase if args[arg].present? }
    parts << "first #{args['limit']}" if args["limit"].present?
    parts.compact_blank.join(" · ")
  end

  def tool_label(tool_name)
    McpOntology.tool(tool_name).entity.label.to_s
  rescue McpOntology::UnknownTool
    tool_name.to_s.humanize
  end

  def query_part(user, key, value, budget)
    match = PREDICATE.match(key)
    return "#{key.humanize.downcase}: #{value}" unless match

    field = match[:field]
    return record_name(user, ID_FIELDS[field], value, budget) if match[:op] == "eq" && ID_FIELDS.key?(field)
    return names_of(user, ID_FIELDS[field], Array(value), budget) if match[:op] == "in" && ID_FIELDS.key?(field)

    "#{field.humanize.downcase} #{OPERATORS.fetch(match[:op])} #{value.is_a?(Array) ? listed(value) : value}".strip
  end

  def names_of(user, type, ids, budget)
    listed(ids.map { |id| record_name(user, type, id, budget) })
  end

  # "A, B, C and 7 more"
  def listed(values)
    shown = values.first(MAX_LISTED).join(", ")
    values.size > MAX_LISTED ? "#{shown} and #{values.size - MAX_LISTED} more" : shown
  end

  # The record's own name as the user may see it; the id alone when the budget of lookups is spent or it is not visible
  def record_name(user, type, id, budget)
    return "#{type.underscore.humanize} ##{id}" if budget[0] <= 0

    budget[0] -= 1
    record, _error = McpRecordLookup.find(user, type, id)
    record.try(:name) || record.try(:investor_name) || "#{type.underscore.humanize} ##{id}"
  end
end
