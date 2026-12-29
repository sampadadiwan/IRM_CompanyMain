class EoiAction < Trailblazer::Operation
  def save(_ctx, expression_of_interest:, **)
    expression_of_interest.save
  end

  def handle_errors(ctx, expression_of_interest:, **)
    unless expression_of_interest.valid?
      ctx[:errors] = expression_of_interest.errors.full_messages.join(", ")
      Rails.logger.error expression_of_interest.errors.full_messages
    end
    expression_of_interest.valid?
  end

  private

  # The one way a KYC moves to another investor by itself: between a relationship manager and their client, when the
  # RM's interest is approved or unapproved. Everywhere else InvestorKyc refuses it (M28, attr_readonly :investor_id),
  # so update_all, as an investor merge does. `from` is in the WHERE: a KYC that is no longer theirs is not taken.
  # Tests H19-8 to H19-11 — features/funds/spv/spv_rm_interest.feature
  def move_kyc(kyc, from:, to:, comment:)
    return if from.id == to.id || from.entity_id != to.entity_id

    moved = InvestorKyc.where(id: kyc.id, entity_id: to.entity_id, investor_id: from.id)
                       .update_all(investor_id: to.id, investor_name: to.investor_name, updated_at: Time.current)
    return if moved.zero?

    # update_all skips the callbacks, so the audit row and the search entry are written here
    kyc.audits.create!(action: "update", comment:,
                       audited_changes: { "investor_id" => [from.id, to.id], "investor_name" => [kyc.investor_name, to.investor_name] })
    kyc.reload
    InvestorKycIndex.import([kyc.id]) unless Rails.env.test?
    # Since the kyc investor is changing we need to update the document folder path
    UpdateDocumentFolderPathJob.perform_now("InvestorKyc", kyc.id)
  end
end
