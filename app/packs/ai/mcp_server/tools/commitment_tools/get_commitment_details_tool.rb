# frozen_string_literal: true

# MCP tool to get one capital commitment's full position.
# Surface generated from the `capital_commitment` ontology.
#
# Queries the Pundit-scoped CapitalCommitment directly rather than through
# CapitalCommitmentAssistantDataManager, which requires a pre-bound commitment instance.
class GetCommitmentDetailsTool < ApplicationMcpTool
  ontology "get_commitment_details"

  def self.call(server_context:, commitment_id:)
    # S-2 — scope + show?, as the commitment's show screen
    commitment = AssistantRecordAccess.find(server_context[:user],
                                            Pundit.policy_scope(server_context[:user], CapitalCommitment).includes(:fund, :investor),
                                            commitment_id)
    return error("Commitment #{commitment_id} not found, or you do not have access to it.") unless commitment

    json(
      id: commitment.id,
      folio_id: commitment.folio_id,
      investor: commitment.investor_name,
      fund: commitment.fund&.name,
      unit_type: commitment.unit_type,
      commitment_date: commitment.commitment_date,
      committed_amount: commitment.committed_amount.format,
      call_amount: commitment.call_amount.format,
      uncalled: (commitment.committed_amount - commitment.call_amount).format,
      collected_amount: commitment.collected_amount.format,
      distribution_amount: commitment.distribution_amount.format,
      onboarding_completed: commitment.onboarding_completed,
      fund_close: commitment.fund_close,
      currency: commitment.folio_currency,
      **extra_columns(server_context[:user], commitment),
      view_link: "/capital_commitments/#{commitment.id}"
    )
  end

  # The folio's own currency, and what only the fund's staff are told
  def self.extra_columns(user, commitment)
    waiting, folio_called, folio_waiting = calls(user, commitment)
    # A share tells the size of the whole fund, and an unapproved call is not announced to investors
    staff = !LoanPolicy.outsider?(user)
    columns = folio_amounts(commitment, folio_called)
    return columns unless staff

    fund_currency = commitment.fund.currency
    columns[:folio_call_amount_not_approved] = Money.new(folio_waiting, commitment.folio_currency).format if columns.any?
    columns[:units_held] = commitment.total_fund_units_quantity if McpAreas.open?(user, "units")
    columns.merge(percentage: commitment.percentage&.round(2), call_amount_not_approved: Money.new(waiting, fund_currency).format)
  end

  # As stored with each call: a conversion at today's rate would give another figure
  def self.folio_amounts(commitment, called)
    return {} if commitment.folio_currency.blank? || commitment.folio_currency == commitment.fund.currency

    called = Money.new(called, commitment.folio_currency)
    { folio_committed_amount: commitment.folio_committed_amount.format, folio_call_amount: called.format,
      folio_uncalled: (commitment.folio_committed_amount - called).format, folio_collected_amount: commitment.folio_collected_amount.format }
  end

  # @return [Array<BigDecimal>] cents called on calls not approved; then in the folio's currency, all calls and those not approved - one query
  def self.calls(user, commitment)
    waiting = "CASE WHEN capital_calls.approved THEN 0 ELSE"
    # An investor with two access rights gets each row twice from the scope: the ids only, so that nothing is added twice
    mine = Pundit.policy_scope(user, CapitalRemittance).unscope(:order).where(capital_commitment_id: commitment.id).reselect(:id)
    CapitalRemittance.unscope(:order).where(id: mine).joins(:capital_call)
                     .pick(Arel.sql("SUM(#{waiting} capital_remittances.call_amount_cents END)"), Arel.sql("SUM(capital_remittances.folio_call_amount_cents)"),
                           Arel.sql("SUM(#{waiting} capital_remittances.folio_call_amount_cents END)")).map(&:to_d)
  end
end
