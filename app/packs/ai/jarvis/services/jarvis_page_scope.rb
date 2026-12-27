# frozen_string_literal: true

# "This page" for a Jarvis session: when the owner opens Jarvis on Fund 1's page, lookups are limited to Fund 1.
#
# Why the server holds it (owner, 2026-12-19): on /funds/11 the owner asked for the portfolio investments by value and got rows of
# every fund. The page record used to be only a hint in Gemini's instruction, so nothing stopped the model answering across funds.
# Now the scope lives on the JarvisSession (page_scope: { type, id, label, on }), is set from the page the panel opened on only
# after the record was re-checked as the user (SupportAssistantPageRef), is flipped only by the pill's PATCH, and JarvisToolRunner
# injects it into every MCP lookup BEFORE it runs. The model cannot widen it: the injected key replaces whatever it sent.
#
# The mapping is read from the MCP ontology (nothing is listed per tool). For the page record's type, a tool is limited by, in order:
#   1. its entity IS the record's entity: a list takes `id_eq`; a detail tool replaces its one `<x>_id` argument (get_fund_details)
#   2. a parameter named for the record: `fund_ids: [id]`, `fund_id: id`, `portfolio_company_id(s)`; a commitment's `commitment_id`
#   3. `record_type` + `record_id` parameters (list_tasks)
#   4. a filterable field `<record>_id` (a reference field, or a plain one) on a queryable tool: `query { "fund_id_eq": id }`
#   5. `owner_type` + `owner_id` parameters (list_deleted_documents: what a document was filed on), for any record the page shows
#   6. THROUGH the fund (a fund page only): a portfolio company belongs to a fund through its investments, an investor and its KYCs
#      through its commitments. Their tools have no fund field, so the limit is the names of the fund's own companies / investors
#      (`investor_name_in`: names are unique within a firm, and the filter is an advertised one). A detail tool is run only for a
#      company the fund holds. (Owner, Dec 19, 2026: on Fund 1's page "why have these gone to zero" was refused because the four
#      companies were looked up by name, and a company is not owned by a fund. See docs/modules/ai/jarvis/jarvis_cfo_review.md B6.)
# A tool matching none of them cannot be limited, so it is NOT run: the model is told to ask the user to switch "This page" off.
module JarvisPageScope
  Applied = Struct.new(:args, :refusal, keyword_init: true)

  # Record-type quirks the ontology does not carry: the id parameter a tool of another entity names the record by
  PARAM_ALIASES = { "capital_commitment" => %w[commitment_id] }.freeze
  # Ransack combinators that could OR the injected condition away
  QUERY_COMBINATORS = %w[m g c].freeze

  module_function

  # @param ref [SupportAssistantPageRef, nil] already re-checked as the user
  # @return [Hash, nil] the scope to store: only a page that is one record has one
  def for_ref(ref)
    return nil unless ref&.record?

    { "type" => ref.type, "id" => ref.id.to_i, "label" => ref.label, "on" => true }
  end

  # @return [Hash, nil] the session's scope when it is on
  def active(session)
    scope = session.page_scope
    scope if scope.is_a?(Hash) && scope["on"] && scope["id"].present?
  end

  # "Fund 1" — what the table header and the model are told
  def label(scope) = scope["label"].to_s

  # @param scope [Hash] the session's page_scope
  # @param tool [#name] an MCP tool (McpToolBridge::Tool)
  # @param args [Hash] the model's arguments (string keys)
  # @return [Applied] args with the record's filter forced in, or a refusal sentence
  def apply(scope, tool, args)
    definition = McpOntology.tools[tool.name]
    return Applied.new(refusal: refusal_for(scope)) unless definition

    forced = forced_filters(definition, scope)
    return through(definition, scope, args) unless forced
    # The model named a DIFFERENT record (Fund II while on Fund 1's page). Swapping in the page's record would run, and Jarvis would
    # read Fund 1's figures out as Fund II's: a wrong answer that looks right. Refuse instead and say why (review, 2026-12-18).
    return Applied.new(refusal: other_record_refusal(scope)) if names_other_record?(args, forced, scope["id"].to_i)

    Applied.new(args: merge(args, forced))
  end

  # The entities a fund page reaches through its investments and commitments, and the field their list tools are limited on
  THROUGH_FIELD = { "portfolio_company" => "investor_name", "investor" => "investor_name", "investor_kyc" => "investor_name" }.freeze

  # Rule 6. @return [Applied]
  def through(tool, scope, args)
    field = THROUGH_FIELD[tool.entity.name]
    return Applied.new(refusal: refusal_for(scope)) unless scope["type"] == "Fund" && field

    names = through_names(tool.entity.name, scope["id"].to_i)
    return Applied.new(refusal: "#{label(scope)} has no #{tool.entity.name == 'portfolio_company' ? 'portfolio companies' : 'investors'} yet.") if names.empty?

    company_id = args["portfolio_company_id"]
    if company_id.present?
      held = through_company_ids(scope["id"].to_i).include?(company_id.to_i)
      return held ? Applied.new(args: args) : Applied.new(refusal: other_record_refusal(scope))
    end
    return Applied.new(refusal: refusal_for(scope)) unless tool.list? && tool.queryable?

    Applied.new(args: limit_names(args, field, names))
  end

  def through_company_ids(fund_id) = PortfolioInvestment.where(fund_id: fund_id).distinct.pluck(:portfolio_company_id)

  # The names of the fund's companies (held through investments) or investors (through commitments). An empty list is refused by the
  # caller: Ransack drops an empty `_in`, which would answer for every record.
  def through_names(entity, fund_id)
    ids = entity == "portfolio_company" ? through_company_ids(fund_id) : CapitalCommitment.where(fund_id: fund_id).distinct.pluck(:investor_id)
    Investor.where(id: ids).distinct.pluck(:investor_name)
  end

  # The model's own name conditions narrow the fund's list, never widen it: `_eq` / `_in` are intersected with it, other conditions on
  # the name (`_cont`, `_start`) are kept as they only narrow, and the combinators go so an `or` cannot undo the limit.
  def limit_names(args, field, names)
    query = (args["query"].is_a?(Hash) ? args["query"].stringify_keys : {}).except(*QUERY_COMBINATORS)
    asked = %W[#{field}_eq #{field}_in].flat_map { |key| Array(query.delete(key)) }.map(&:to_s).compact_blank
    allowed = asked.empty? ? names : names & asked
    # None of the names asked for is in the fund: a name that cannot match keeps the answer empty instead of unfiltered
    allowed = ["(none in this fund)"] if allowed.empty?
    args.merge("query" => query.merge("#{field}_in" => allowed))
  end

  def refusal_for(scope)
    "That lookup can't be limited to #{label(scope)}. Ask the user to switch off 'This page' to look across records."
  end

  def other_record_refusal(scope)
    "That asks about a record other than #{label(scope)}, and 'This page' limits lookups to #{label(scope)}. " \
      "Ask the user to switch off 'This page' to look at other records."
  end

  # True when the model's own arguments point at a record other than the page's: a different id in the forced argument
  # (fund_ids: [12], fund_id: 12), or an equality / list condition on the forced query field that names another id. Conditions
  # that only narrow (fund_id_not_eq, a date range) are not a conflict; merge drops or keeps them as before.
  def names_other_record?(args, forced, id)
    query = args["query"].is_a?(Hash) ? args["query"].stringify_keys : {}
    forced[:args].each_key do |key|
      next if %w[record_type owner_type].include?(key.to_s)

      # fund_ids is forced; the model may still name another fund inside query (fund_id_in [367])
      base = key.to_s[/\A(\w+)_ids?\z/, 1]
      # and beside it: a second record to compare with (other_fund_id) is outside the page too
      asked = [args[key.to_s], *([args["other_#{base}_id"]] if base), *(base ? query.values_at("#{base}_id_eq", "#{base}_id_in") : [])]
      return true if asked.compact.flat_map { |given| Array(given) }.map(&:to_s).compact_blank.any? { |value| value != id.to_s }
    end
    forced[:query].each_key do |key|
      field = key.delete_suffix("_eq")
      %W[#{field}_eq #{field}_in].each do |condition|
        next unless query.key?(condition)
        return true if Array(query[condition]).flatten.map(&:to_s).compact_blank.any? { |value| value != id.to_s }
      end
    end
    false
  end

  # @return [Hash, nil] { args: {name => value}, query: {condition => value} } or nil when the tool cannot be limited
  def forced_filters(tool, scope)
    id = scope["id"].to_i
    model = McpRecordLookup::TYPES.dig(scope["type"].to_s, :model)
    return nil unless model

    bases = McpOntology.entities.values.select { |entity| entity.model_name == model }.map(&:name)
    return nil if bases.empty?

    own_entity(tool, bases, id) || named_param(tool, bases, id) || record_params(tool, scope) || owner_params(tool, scope) ||
      reference_filter(tool, bases, id)
  end

  def own_entity(tool, bases, id)
    return nil unless bases.include?(tool.entity.name)
    return { args: {}, query: { "id_eq" => id } } if tool.list? && tool.entity.fields.key?("id")

    # An id that names another kind of record is not the page's own: check_before_paying shares the capital call's model and asks for a
    # capital_distribution_id, and the call's id there would answer about an unrelated distribution
    ids = tool.required_params.select { |name| name.end_with?("_id") }.reject { |name| (other = name.delete_suffix("_id")).in?(McpOntology.entities.keys.map(&:to_s)) && bases.exclude?(other) }
    { args: { ids.first => id }, query: {} } if ids.one?
  end

  def named_param(tool, bases, id)
    bases.each do |base|
      names = ["#{base}_id", *PARAM_ALIASES[base]]
      return { args: { "#{base}_ids" => [id] }, query: {} } if tool.param_names.include?("#{base}_ids")

      found = names.find { |name| tool.param_names.include?(name) }
      return { args: { found => id }, query: {} } if found
    end
    nil
  end

  def record_params(tool, scope)
    return nil unless tool.param_names.include?("record_type") && tool.param_names.include?("record_id")

    { args: { "record_type" => scope["type"], "record_id" => scope["id"].to_i }, query: {} }
  end

  # list_deleted_documents on a remittance, commitment, payment... page: only what was filed on that record. (A fund, capital call or
  # investor page is limited earlier by its own fund_id / capital_call_id / investor_id; a folder is not a page record, so no limit is on.)
  def owner_params(tool, scope)
    return nil unless tool.param_names.include?("owner_type") && tool.param_names.include?("owner_id")

    { args: { "owner_type" => scope["type"], "owner_id" => scope["id"].to_i }, query: {} }
  end

  def reference_filter(tool, bases, id)
    return nil unless tool.queryable?

    bases.each do |base|
      field = tool.entity.fields.find { |name, spec| name == "#{base}_id" || (spec["type"] == "reference" && spec["target"] == base) }&.first
      return { args: {}, query: { "#{field}_eq" => id } } if field
    end
    nil
  end

  # The forced values replace the model's: any condition of the model on the same field (fund_id_in, fund_id_not_eq...) is dropped
  # and the combinators go too, so an `or` cannot undo the filter.
  def merge(args, forced)
    merged = args.merge(forced[:args].transform_keys(&:to_s))
    return merged if forced[:query].empty?

    fields = forced[:query].keys.map { |key| key.delete_suffix("_eq") }
    query = (merged["query"].is_a?(Hash) ? merged["query"].stringify_keys : {}).reject do |key, _|
      QUERY_COMBINATORS.include?(key) || fields.any? { |field| key == field || key.start_with?("#{field}_") }
    end
    merged.merge("query" => query.merge(forced[:query]))
  end
end
