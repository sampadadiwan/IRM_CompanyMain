# Loads, in a fixed number of queries, what the allocation needs for every commitment in the call:
# its base share (exactly what today's per-remittance call-basis formula gives) and its room
# (undrawn commitment, without this call's own remittance).
#
# design.md card ③ (D7, D8, D9). Worked examples E5, E6, E7, E12, E14 — business-rules.md.
#
# All amounts are in cents. base_cents / room_cents are in the fund's currency (the allocation spreads
# in one unit, D7); base_folio_cents / room_folio_cents in the commitment's own currency.
class CapitalCallAllocationInputs
  def self.call(capital_call)
    new(capital_call).rows
  end

  def initialize(capital_call)
    @call = capital_call
    @fund = capital_call.fund
    @rates = {}
  end

  def rows
    # Only commitments a remittance can be saved for (CapitalRemittance needs a positive folio commitment)
    commitments = @call.applicable_to.where("capital_commitments.committed_amount_cents > 0")
                       .where("capital_commitments.folio_committed_amount_cents > 0").order(:id)
                       .pluck(:id, :investor_name, :folio_id, :fund_close, :folio_currency, :folio_committed_amount_cents)
    return [] if commitments.empty?

    ids = commitments.map(&:first)
    excluded = @call.excluded_commitment_ids.to_set
    entries = @call.account_entry_basis? ? latest_entries(ids) : {}
    called = CapitalCallAllocation.cap?(@call) ? called_in_other_calls(ids) : {}

    commitments.map do |id, name, folio_id, fund_close, folio_currency, folio_committed|
      base, base_folio = base_share(id, fund_close, folio_currency, folio_committed.to_d, entries)
      # D9 — room = commitment − capital called in other calls (fees included, as the commitment's own
      # call_amount rolls up); never below zero. E12: this call's own remittance is not counted.
      room_folio = [folio_committed.to_d - called.fetch(id, 0).to_d, 0].max
      CapitalCallAllocationPlan::Row.new(
        commitment_id: id, investor_name: name, folio_id:, folio_currency:,
        folio_committed_cents: folio_committed.to_d, excluded: excluded.include?(id),
        base_cents: base, base_folio_cents: base_folio,
        room_folio_cents: room_folio, room_cents: room_folio * rate(folio_currency, @fund.currency),
        to_fund_rate: rate(folio_currency, @fund.currency)
      )
    end
  end

  private

  # The same arithmetic as CapitalRemittanceCallBasis, so an unadjusted row equals today's amount (D2, E4, E5)
  def base_share(id, fund_close, folio_currency, folio_committed, entries)
    if @call.account_entry_basis?
      # call_basis_account_entry: amount_to_be_called × entry / 100, in the fund's currency.
      # E14 — no entry on or before the due date gives a zero base.
      base = @call.amount_to_be_called_cents.to_d * entries.fetch(id, 0).to_d / 100.0
      [base, base * rate(@fund.currency, folio_currency)]
    else
      # call_basis_percentage_commitment: close percentage × folio commitment, converted to the fund's currency
      pct = @call.close_percentages&.dig(fund_close).present? ? @call.close_percentages[fund_close].to_d : BigDecimal(0)
      base_folio = pct * folio_committed / 100.0
      [base_folio * rate(folio_currency, @fund.currency), base_folio]
    end
  end

  # Latest account entry named after the call basis, on or before the due date, per commitment — one
  # query, two columns (CLAUDE.md account_entries rule). Ties on the reporting date: the highest id wins.
  def latest_entries(ids)
    latest = AccountEntry.where(fund_id: @fund.id, name: @call.call_basis, capital_commitment_id: ids,
                                reporting_date: ..@call.due_date)
    latest_dates = latest.group(:capital_commitment_id).select("capital_commitment_id, MAX(reporting_date) AS max_date")

    latest.joins("INNER JOIN (#{latest_dates.to_sql}) latest_ae ON latest_ae.capital_commitment_id = account_entries.capital_commitment_id " \
                 "AND latest_ae.max_date = account_entries.reporting_date")
          .order(:id).pluck(:capital_commitment_id, :amount_cents).to_h
  end

  # Capital called from each commitment in the fund's other calls, in folio currency (one grouped sum)
  def called_in_other_calls(ids)
    scope = CapitalRemittance.where(fund_id: @fund.id, capital_commitment_id: ids)
    scope = scope.where.not(capital_call_id: @call.id) if @call.persisted?
    scope.group(:capital_commitment_id).sum(:folio_call_amount_cents)
  end

  # One FX lookup per currency pair, at the call date, with the fund's accepted sources (D7). Raises
  # FxRateResolver::MissingRate like convert_currency does.
  def rate(from, to)
    return 1 if from.blank? || to.blank? || from == to

    @rates[[from, to]] ||= FxRateResolver.resolve(entity_id: @fund.entity_id, from:, to:, as_of: @call.call_date || Time.zone.today,
                                                  policy: SourcePolicy.for(@fund)).then { |r| r.row&.rate || r.rate }
  end
end
