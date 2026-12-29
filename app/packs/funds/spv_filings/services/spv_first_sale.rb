# ① The day the filing clock starts. CapHive proposes it from the first e-signed investor document; only a person's
# decision writes funds.first_sale_date (design D4).
# Worked examples H1, H2, H12, E1–E3, E27, X1, X2 — openspec/changes/us-spv-filings/business-rules.md
class SpvFirstSale
  Result = Struct.new(:error) do
    def success? = error.nil?
  end

  class << self
    # Keeps the earliest signature a person has not dealt with as the proposal. Called by the sync, inside its lock.
    # Returns the offering, whose previous_changes say whether the proposal moved
    def propose(fund)
      offering = SpvOffering.for(fund)
      document_id, signed_at = earliest_signature(fund, offering)
      date = signed_at && UsBusinessDay.day_of(signed_at)
      # E2 — once confirmed, only a signature older than the confirmed day is worth a warning
      document_id = date = nil if date && fund.first_sale_date && date >= fund.first_sale_date

      offering.assign_attributes(proposed_first_sale_date: date, proposed_document_id: document_id)
      # A fund nobody has signed for gets no row
      offering.save! if offering.persisted? ? offering.changed? : date.present?
      offering
    end

    # H12, H2, E3 — confirm the proposal, enter another date, or change a confirmed one
    # entered: the person typed the date, so a missing one is an error and never read as "take the proposal"
    def confirm(fund, user:, date: nil, reason: nil, entered: false)
      offering = SpvOffering.for(fund)
      date ||= offering.proposed_first_sale_date unless entered
      error = refusal(fund, offering, date, reason)
      return Result.new(error) if error

      fund.with_lock { save_decision(fund, offering, user, date, reason) }
      SpvFilingSync.call(fund)
      Result.new
    rescue ActiveRecord::RecordInvalid => e
      Result.new(e.record.errors.full_messages.to_sentence)
    end

    # E27 — "not a sale": the document is remembered and the next earliest is proposed
    def reject(fund, user:, reason:)
      offering = SpvOffering.for(fund)
      return Result.new(I18n.t("spv_filings.errors.nothing_to_reject")) if offering.proposed_document_id.nil?
      return Result.new(I18n.t("spv_filings.errors.reject_reason")) if reason.blank?

      # The audit names the person and the reason
      offering.update!(rejected_document_ids: offering.rejected_ids | [offering.proposed_document_id], audit_comment: "Not a sale: #{reason}")
      Rails.logger.info("[SpvFirstSale] fund #{fund.id}: signature rejected by user #{user.id}")
      SpvFilingSync.call(fund)
      Result.new
    end

    private

    # [document id, signed at] of the earliest signed copy of a live commitment's e-signed document. The copy is made when
    # the last person signs (WithESignatures#signature_completed), so its created_at is the signature time
    def earliest_signature(fund, offering)
      known = offering.rejected_ids + [offering.first_sale_document_id].compact
      Document.where(owner_type: "CapitalCommitment", owner_id: fund.capital_commitments.select(:id), owner_tag: "Signed")
              .where(from_template_id: Document.where(esign_status: "completed", entity_id: fund.entity_id).select(:id))
              .where.not(id: known).order(:created_at, :id).pick(:id, :created_at)
    end

    # X1, X2 — why this date can't be taken, or nil
    def refusal(fund, offering, date, reason)
      return I18n.t("spv_filings.errors.date_missing") if date.nil?
      return I18n.t("spv_filings.errors.date_future") if date > Time.zone.today

      # Confirming the proposal as it is, or the first date typed in where nothing was proposed, needs no reason
      expected = fund.first_sale_date || offering.proposed_first_sale_date
      I18n.t("spv_filings.errors.change_reason") if expected && date != expected && reason.blank?
    end

    def save_decision(fund, offering, user, date, reason)
      # Taken as proposed, it came from the signature; anything else was a person's own date
      as_proposed = date == offering.proposed_first_sale_date
      offering.update!(first_sale_source: as_proposed ? "esign" : "manual", first_sale_reason: reason.presence,
                       # The document the decision was about is dealt with: it is not proposed again (E2)
                       first_sale_document_id: offering.proposed_document_id || offering.first_sale_document_id,
                       first_sale_confirmed_by: user, first_sale_confirmed_at: Time.current,
                       proposed_first_sale_date: nil, proposed_document_id: nil)
      # H2 — one audit row holds the old date, the new one and the reason
      fund.update!(first_sale_date: date, audit_comment: reason.presence || "First sale date confirmed")
    end
  end
end
