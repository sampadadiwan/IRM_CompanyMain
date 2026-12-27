# frozen_string_literal: true

# `navigate_to`: opens a record on the user's screen (add-jarvis-wow D71, H413, E428, X411, X413, X414). Three independent checks and no URL
# from the model or the browser:
#   1. the type is one of TYPES (a document, a task, ... is "that kind of record");
#   2. the id appeared in one of THIS session's lookups (the result cache): an id the model read in a document or was told elsewhere is not enough;
#   3. the record is looked up again as the user (McpRecordLookup: Pundit scope + show?).
# The path is built here from a route helper. The browser still opens it only if it starts with a single "/".
# Every surface (dashboard card, floating window, stage) opens it the same way: in a new tab, so the sitting carries on where it is
# (owner, Dec 19, 2026: "All jarvis should work the same"; the dashboard card used to have no navigate_to and Gemini said a fund was
# open when nothing had opened).
module JarvisNavigation
  # type the model names => [McpRecordLookup type, route helper, the `<x>_id` key rows carry for it]
  TYPES = {
    "fund" => ["Fund", :fund_path, "fund_id"],
    "capital_call" => ["CapitalCall", :capital_call_path, "capital_call_id"],
    "capital_commitment" => ["CapitalCommitment", :capital_commitment_path, "capital_commitment_id"],
    "capital_distribution" => ["CapitalDistribution", :capital_distribution_path, "capital_distribution_id"],
    "investor" => ["Investor", :investor_path, "investor_id"],
    "investor_kyc" => ["InvestorKyc", :investor_kyc_path, "investor_kyc_id"],
    "deal" => ["Deal", :deal_path, "deal_id"],
    "deal_investor" => ["DealInvestor", :deal_investor_path, "deal_investor_id"]
  }.freeze
  # Lookups that list ONE kind of record: their rows' plain `id` is that record's id (resolve_* are Jarvis's own lookups, not MCP tools)
  OWN_TOOLS = { "resolve_fund" => "Fund", "resolve_investor" => "Investor" }.freeze

  KIND = "I can't open that kind of record."
  NOT_FROM_SESSION = "I can only open records from this conversation's answers."
  NO_ACCESS = "I can't open that for you."

  Outcome = Struct.new(:path, :label, :type, :id, :refusal, keyword_init: true)

  module_function

  # @return [Outcome] a path to visit, or a refusal sentence
  def call(session:, type:, id:)
    model_type, helper, = TYPES[type.to_s]
    return Outcome.new(refusal: KIND) unless model_type

    record_id = Integer(id.to_s, exception: false)
    return Outcome.new(refusal: NOT_FROM_SESSION) unless record_id && session_ids(session, type.to_s).include?(record_id)

    record, = McpRecordLookup.find(session.user, model_type, record_id)
    return Outcome.new(refusal: NO_ACCESS) unless record

    Outcome.new(path: Rails.application.routes.url_helpers.public_send(helper, record.id), label: SupportAssistantPageRef.record_label(record),
                type: model_type, id: record.id)
  end

  # The ids this session's lookups carried for the type: `<type>_id` in any row, and `id` in rows of a lookup that lists that type
  def session_ids(session, type)
    model_type, _helper, id_key = TYPES.fetch(type)
    refs = JarvisLimits.redis.lrange(JarvisResultCache.list_key(session), 0, -1)
    refs.flat_map do |ref|
      entry = JarvisResultCache.read(session, ref)
      next [] unless entry

      lists_type = own_model(entry["tool"]) == model_type
      entry["rows"].to_a.flat_map { |row| [row[id_key], (row["id"] if lists_type)] }
    end.filter_map { |value| Integer(value.to_s, exception: false) }.uniq
  rescue Redis::BaseError
    []
  end

  def own_model(tool_name)
    OWN_TOOLS[tool_name] || McpOntology.tools[tool_name]&.entity&.model_name
  end
end
