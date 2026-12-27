# frozen_string_literal: true

# MCP tool to list the fund units issued against one capital commitment.
# Surface generated from the `fund_unit` ontology.
#
# Queries Pundit-scoped FundUnit directly. The commitment scoping is a Ransack condition on
# capital_commitment_id, which only became effective once that attribute was added to
# FundUnit.ransackable_attributes -- before that Ransack dropped it and the tool returned
# every unit in the user's scope.
class ListFundUnitsTool < ApplicationMcpTool
  ontology "list_fund_units"

  def self.call(server_context:, commitment_id:, query: {}, sort: nil,
                limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    if (message = validation_error(query: query, sort: sort, aggregate: aggregate,
                                   aggregate_field: aggregate_field, group_by_field: group_by_field,
                                   commitment_id: commitment_id))
      return error(message)
    end

    user = server_context[:user]
    # S-2 — the commitment guard is scope + show?
    commitment = AssistantRecordAccess.find(user, CapitalCommitment, commitment_id)
    return error("Commitment #{commitment_id} not found, or you do not have access to it.") unless commitment

    q = ransack_query(query, aggregate_field: aggregate_field, group_by_field: group_by_field)
    q[:s] ||= sort if sort.present?
    # Replacing another commitment asked for in `query` would answer about this one as if it were that one
    other = q[:capital_commitment_id_eq]
    return error("Pass the commitment in commitment_id only: it differs from capital_commitment_id_eq.") if other.present? && other.to_i != commitment.id

    q[:capital_commitment_id_eq] = commitment.id

    results = Pundit.policy_scope(user, FundUnit).ransack(q).result

    if aggregate.present?
      return json FundAssistantDataManager.new(user: user)
                                          .send(:perform_aggregation, results, aggregate,
                                                field: q[:aggregate_field], group_by: q[:group_by])
    end

    # Each row reads its folio and its fund's currency
    results = results.includes(:fund, :capital_commitment).limit(FundAssistantDataManager.row_cap(limit))

    json(CutList.map(results) do |unit|
      {
        id: unit.id,
        unit_type: unit.unit_type,
        quantity: unit.quantity,
        price: unit.price.format,
        premium: unit.premium.format,
        amount: unit.amount.format,
        issue_date: unit.issue_date,
        owner_type: unit.owner_type,
        cause: cause(unit),
        folio_id: unit.capital_commitment.folio_id,
        view_link: "/fund_units/#{unit.id}"
      }
    end)
  end

  # Why the units moved, from the record behind them. The typed reason is not returned: it is somebody's free text
  def self.cause(unit)
    return "call" if unit.owner_type == "CapitalRemittance"
    return "distribution" if unit.owner_type.to_s.start_with?("CapitalDistribution")

    { "in" => "transfer in", "out" => "transfer out" }[unit.transfer] || "not recorded"
  end
end
