class CapitalCommitmentAction < Trailblazer::Operation
  def set_orig_amounts(_ctx, capital_commitment:, **)
    if capital_commitment.orig_committed_amount_cents.zero?
      capital_commitment.set_orig_amounts
    else
      true
    end
  end

  def set_committed_amount(_ctx, capital_commitment:, **)
    capital_commitment.set_committed_amount
  end

  # Two commitments saved at once in an auto_folio_id fund can generate the same folio ID; the
  # unique_commitment index rejects the second, which then takes the number after it (up to 3 times).
  # Only that index: a duplicate anywhere else (slug, a callback's insert) may come after the row
  # was written inside an outer transaction (imports), where retrying would insert it twice.
  FOLIO_ID_CLASH = /unique_commitment|capital_commitments\.folio_id/

  def save(_ctx, capital_commitment:, **)
    attempts = 0
    begin
      capital_commitment.save
    rescue ActiveRecord::RecordNotUnique => e
      raise unless capital_commitment.folio_id_auto_assigned? && FOLIO_ID_CLASH.match?(e.message) && (attempts += 1) <= 3

      capital_commitment.folio_id_skip = attempts
      retry
    end
  end

  def compute_percentage(ctx, capital_commitment:, **)
    capital_commitment.compute_percentage if capital_commitment.saved_change_to_committed_amount_cents? && ctx[:import_upload].blank?
    true
  end

  def touch_investor(ctx, capital_commitment:, **)
    capital_commitment.investor.touch if ctx[:import_upload].blank? # unless capital_commitment.destroyed?
    true
  end

  def handle_errors(ctx, capital_commitment:, **)
    unless capital_commitment.valid?
      ctx[:errors] = capital_commitment.errors.full_messages.join(", ")
      Rails.logger.error capital_commitment.errors.full_messages
    end
    capital_commitment.valid?
  end
end
