# Figures for the LP folio cards (capital_commitments/_stats_card): Received, Due and the next due date,
# worked out for every card on a page in three queries instead of three per card. The figures are the same
# as each card worked out alone: CapitalDistributionPayment.lp_totals and CapitalRemittance.lp_totals over
# each folio's rows this user can see.
module CapitalCommitmentFolioTotalsHelper
  # { capital_commitment_id => { payments: lp_totals, due: cents, next_due_date: date or nil } }
  def lp_folio_totals(capital_commitments)
    ids = capital_commitments.map(&:id)
    # The folios' payments and remittances this user can see (ids first: the policy scopes may join)
    payments = CapitalDistributionPayment.where(id: policy_scope(CapitalDistributionPayment).where(capital_commitment_id: ids).select(:id))
    remittances = CapitalRemittance.where(id: policy_scope(CapitalRemittance).where(capital_commitment_id: ids).select(:id))

    # One query each, grouped by folio
    payment_totals = CapitalDistributionPayment.lp_totals_by_commitment(payments)
    remittance_totals = CapitalRemittance.lp_totals_by_commitment(remittances)
    # Earliest due date among each folio's calls still owing on the same verified basis (an unverified
    # payment still counts as due)
    next_due_dates = remittances.joins(:capital_call)
                                .where("capital_remittances.call_amount_cents + capital_remittances.other_fee_cents - " \
                                       "CASE WHEN capital_remittances.verified THEN capital_remittances.collected_amount_cents ELSE 0 END > 0")
                                .group(:capital_commitment_id).minimum("capital_calls.due_date")

    ids.index_with do |id|
      # A folio with no rows gets the totals of nothing, as the per-card query gave it
      due = (remittance_totals[id] || CapitalRemittance.grid_totals_for_rows([], verified_basis: true))[:due]
      { payments: payment_totals[id] || CapitalDistributionPayment.lp_totals_for_rows([]),
        due:,
        # Only asked for when something is due, as before
        next_due_date: (next_due_dates[id] if due.positive?) }
    end
  end
end
