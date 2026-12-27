# frozen_string_literal: true

# The shared body of the add-support-assistant list tools: validate against the ontology, read the
# user's Pundit scope, optionally narrow to funds, sort, aggregate or limit, then serialise each row
# with the tool's own named fields (never the whole record — X40).
#
# @see openspec/changes/add-support-assistant/design.md (card ④ Data tools)
module McpListToolSupport
  # The asked funds the user may see, as a sub-select: naming a fund outside their scope matches nothing, so a fund
  # filter through commitments or investments cannot reveal what is in it
  def self.funds_for(user, fund_ids)
    Pundit.policy_scope(user, Fund).unscope(:order).where(id: Array(fund_ids)).select(:id)
  end

  # @param server_context [Hash] { user:, entity: }
  # @param model [Class] the model the ontology entity names
  # @param fund_ids [Array<Integer>, nil] narrows to these funds (models with fund_id)
  # @param base [#call, nil] user → the rows the user may see, for a model whose own policy scope does
  #   not cover listing (its screen lists it under a parent); defaults to the model's Pundit scope
  # @param wrap [#call, nil] the serialised rows (a CutList when cut) → what to answer instead of the bare list
  # @param prepare [#call, nil] given the loaded rows once, before they are serialised, to read what they need in one query
  # @yieldparam record [ActiveRecord::Base] one row
  # @yieldreturn [Hash] its named fields
  # @return [MCP::Tool::Response]
  def list_response(server_context:, model:, query: {}, sort: nil, limit: nil, aggregate: nil,
                    aggregate_field: nil, group_by_field: nil, fund_ids: nil, includes: [], base: nil, scope_name: nil, wrap: nil, prepare: nil, &serialize)
    # E13 — an attribute, predicate or sort the ontology does not advertise is refused with the valid ones
    if (message = validation_error(query: query, sort: sort, scope: scope_name, aggregate: aggregate,
                                   aggregate_field: aggregate_field, group_by_field: group_by_field))
      return error(message)
    end

    user = server_context[:user]
    q = ransack_query(query, aggregate_field: aggregate_field, group_by_field: group_by_field)
    q[:s] ||= sort if sort.present?
    # H8 — only what this user may see, through the model's own policy scope
    scope = base ? base.call(user) : Pundit.policy_scope(user, model)
    scope = scope.where(fund_id: Array(fund_ids)) if fund_ids.present?
    # validation_error has refused any name the ontology does not list, so only an advertised model scope is sent
    scope = scope.public_send(scope_name) if scope_name.present?
    results = scope.ransack(q.except(:aggregate_field, :group_by)).result

    if aggregate.present?
      return json FundAssistantDataManager.new(user: user)
                                          .send(:perform_aggregation, results, aggregate,
                                                field: q[:aggregate_field], group_by: q[:group_by])
    end

    rows = results.limit(FundAssistantDataManager.row_cap(limit))
    # .includes() with no arguments raises, so only when the tool names an association
    rows = rows.includes(*includes) if includes.any?
    prepare&.call(rows.to_a)
    list = CutList.map(rows, &serialize)
    json(wrap ? wrap.call(list) : list)
  end
end
