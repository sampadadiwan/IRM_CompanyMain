class EoiUnapprove < EoiAction
  step :unapprove
  step :save
  step :repoint_investor_kyc_to_rm
  left :handle_errors, Output(:failure) => End(:failure)

  def unapprove(_ctx, expression_of_interest:, **)
    expression_of_interest.approved = false
    true
  end

  def repoint_investor_kyc_to_rm(_ctx, expression_of_interest:, **)
    # We only want to repoint the investor_kyc if the user is a relationship manager, as they can create ROIs for their clients. Here the eoi is being un approved, so in approve the kyc has been pointed to the investor
    # and now we need to point it back to the relationship manager. the investor_id in the expression_of_interest is always the RM if created by an RM
    kyc = expression_of_interest.investor_kyc
    if expression_of_interest.user&.has_cached_role?(:rm) && kyc && came_from_rm?(expression_of_interest, kyc)
      move_kyc(kyc, from: kyc.investor, to: expression_of_interest.investor,
                    comment: "Moved back to the relationship manager: expression of interest #{expression_of_interest.id} unapproved")
    end
    true
  end

  private

  # H19-11 — only a KYC that approving moved from this RM goes back; one the client always held is never handed over.
  # Its last change of investor, in the audit trail, says which it is
  def came_from_rm?(expression_of_interest, kyc)
    last_move = kyc.audits.reorder(id: :desc).detect { |audit| audit.audited_changes.key?("investor_id") }
    last_move&.audited_changes&.fetch("investor_id") == [expression_of_interest.investor_id, kyc.investor_id]
  end
end
