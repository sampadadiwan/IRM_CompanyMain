# Figures for the LP folio cards (capital_commitments/_stats_card and _card), worked out for every card on a page
# in a few queries instead of a few per card:
#   lp_folio_totals            - Received, Due and the next due date (3 queries, 2 without the next due date)
#   lp_folio_recent_documents  - the plain card's Recent Documents (2 queries)
# The figures are the same as each card worked out alone: CapitalDistributionPayment.lp_totals and
# CapitalRemittance.lp_totals over each folio's rows this user can see, and each folio's / data room's 2 latest
# documents. A card rendered without the batch calls these with just its own folio.
module CapitalCommitmentFolioTotalsHelper
  # { capital_commitment_id => { payments: lp_totals, due: cents, next_due_date: date or nil } }
  # next_due_dates: false skips the next-due-date query for cards that do not show it (the plain folio card)
  def lp_folio_totals(capital_commitments, next_due_dates: true)
    ids = capital_commitments.map(&:id)
    # No folio cards on the page: nothing to read
    return {} if ids.empty?

    # The folios' payments and remittances this user can see (ids first: the policy scopes may join)
    payments = CapitalDistributionPayment.where(id: policy_scope(CapitalDistributionPayment).where(capital_commitment_id: ids).select(:id))
    remittances = CapitalRemittance.where(id: policy_scope(CapitalRemittance).where(capital_commitment_id: ids).select(:id))

    # One query each, grouped by folio
    payment_totals = CapitalDistributionPayment.lp_totals_by_commitment(payments)
    remittance_totals = CapitalRemittance.lp_totals_by_commitment(remittances)
    next_due_by_folio = next_due_dates ? folio_next_due_dates(remittances) : {}

    ids.index_with do |id|
      # A folio with no rows gets the totals of nothing, as the per-card query gave it
      due = (remittance_totals[id] || CapitalRemittance.grid_totals_for_rows([], verified_basis: true))[:due]
      { payments: payment_totals[id] || CapitalDistributionPayment.lp_totals_for_rows([]),
        due:,
        # Only asked for when something is due, as before
        next_due_date: (next_due_by_folio[id] if due.positive?) }
    end
  end

  # The plain folio card's Recent Documents (capital_commitments/_card), for every card on a page in two queries
  # instead of two per card: each folio's 2 latest documents the LP may see (docs_for_investor), and each fund
  # data room's 2 latest documents.
  # { folio: { capital_commitment_id => [docs] }, data_room: { folder_id => [docs] } }, newest first, as before
  def lp_folio_recent_documents(capital_commitments)
    # No folio cards on the page: nothing to read
    return { folio: {}, data_room: {} } if capital_commitments.empty?

    folio_docs = CapitalCommitment.investor_visible_documents(Document.where(owner: capital_commitments))
    folder_ids = capital_commitments.filter_map { |capital_commitment| capital_commitment.fund.data_room_folder_id }.uniq
    { folio: latest_documents_per(folio_docs, :owner_id),
      # No fund with a data room: no query
      data_room: folder_ids.empty? ? {} : latest_documents_per(Document.where(folder_id: folder_ids), :folder_id) }
  end

  private

  # Earliest due date among each folio's calls still owing on the same verified basis as the Due figure (an
  # unverified payment still counts as due): { capital_commitment_id => date }
  def folio_next_due_dates(remittances)
    remittances.joins(:capital_call)
               .where("capital_remittances.call_amount_cents + capital_remittances.other_fee_cents - " \
                      "CASE WHEN capital_remittances.verified THEN capital_remittances.collected_amount_cents ELSE 0 END > 0")
               .group(:capital_commitment_id).minimum("capital_calls.due_date")
  end

  # The latest documents (highest id first, as order(id: :desc).limit(count) gave) for each value of column, in one
  # query: rank the matching rows by id within each value (ROW_NUMBER), keep the top count, then load only those.
  # Only id and the rank are carried through the ranking, so the documents table's wide columns are read for the
  # kept rows alone. Grouped by column; a value with no documents is absent.
  def latest_documents_per(docs, column, count: 2)
    ranked = docs.unscope(:order, :select)
                 .select(:id, Arel.sql("ROW_NUMBER() OVER (PARTITION BY documents.#{column} ORDER BY documents.id DESC) AS doc_rank"))
    kept_ids = Document.unscoped.from(ranked, :documents).where(documents: { doc_rank: ..count }).select(:id)
    Document.where(id: kept_ids).order(id: :desc).group_by(&column)
  end
end
