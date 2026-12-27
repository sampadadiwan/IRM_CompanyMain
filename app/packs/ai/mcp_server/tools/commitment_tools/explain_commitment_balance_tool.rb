# frozen_string_literal: true

# MCP tool: one commitment's committed, called, collected and uncalled, added up from its remittances (add-jarvis-slow-brain D40).
# Surface generated from the `commitment_balance` ontology.
#
#   called      every remittance's call amount
#   collected   VERIFIED remittances' collected amounts only (the rule the screens and the Support Assistant state)
#   uncalled    committed less called
#
# The sums are SQL aggregates and the listed remittances are capped, so a commitment with many calls is never loaded whole.
class ExplainCommitmentBalanceTool < ApplicationMcpTool
  ontology "explain_commitment_balance"

  MAX_LISTED = 50

  def self.call(server_context:, capital_commitment_id:)
    user = server_context[:user]
    # S-2 — scope + show?, as the commitment's own screen
    commitment = AssistantRecordAccess.find(user, CapitalCommitment, capital_commitment_id)
    # X319 — another firm's commitment, or one the user may not open, reads the same as a missing one
    return error("Commitment #{capital_commitment_id} #{McpRecordLookup::NOT_FOUND}") unless commitment

    # An investor with two access rights gets each row twice from the scope: the ids only, so that nothing is added or listed twice
    mine = Pundit.policy_scope(user, CapitalRemittance).unscope(:order).where(capital_commitment_id: commitment.id).reselect(:id)
    remittances = CapitalRemittance.where(id: mine)
    currency = commitment.fund.currency
    called, collected, count = totals(remittances)
    committed = commitment.committed_amount_cents.to_d
    json(
      commitment_id: commitment.id, investor: commitment.investor_name, fund: commitment.fund.name, folio_id: commitment.folio_id,
      committed: money(committed, currency), called: money(called, currency), collected: money(collected, currency),
      uncalled: money(committed - called, currency),
      remittances: listed(remittances, currency, staff: !LoanPolicy.outsider?(user)), remittance_count: count,
      # The commitment's own stored totals against the sums: a difference is what a "why is uncalled wrong" question is about
      matches_commitment_record: commitment.call_amount_cents.to_d == called && commitment.collected_amount_cents.to_d == collected
    )
  end

  # @return [Array<(BigDecimal, BigDecimal, Integer)>] called, collected (verified only), count — one query
  def self.totals(remittances)
    called, collected, count = remittances.pick(Arel.sql("SUM(capital_remittances.call_amount_cents)"),
                                                Arel.sql("SUM(CASE WHEN capital_remittances.verified THEN capital_remittances.collected_amount_cents ELSE 0 END)"),
                                                Arel.sql("COUNT(*)"))
    [called.to_d, collected.to_d, count.to_i]
  end

  # One query: the call's name comes in the same join (no per-row lookup)
  # @param staff [Boolean] the fund's own staff are also told which calls are not approved, and which payments an earlier owner of the folio made
  def self.listed(remittances, currency, staff: false)
    rows = remittances.joins(:capital_call).order("capital_calls.id")
                      .limit(MAX_LISTED)
                      .pluck("capital_remittances.id", "capital_calls.name", "capital_remittances.status", "capital_remittances.verified",
                             "capital_remittances.call_amount_cents", "capital_remittances.collected_amount_cents", "capital_calls.approved")
    copies = staff ? TransferredUnits.for_remittances(rows.map(&:first)).copies : {}
    rows.map do |id, call, status, verified, called, collected, approved|
      { id: id, capital_call: call, status: status, verified: verified ? true : false,
        called: money(called.to_d, currency), collected: money(collected.to_d, currency),
        counted_as_collected: verified ? true : false,
        **(staff ? { call_approved: approved == true, paid_by_earlier_owner: copies.key?(id) } : {}) }
    end
  end

  def self.money(cents, currency) = Money.new(cents, currency).format
end
