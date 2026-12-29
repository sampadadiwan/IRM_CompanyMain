class CapitalCommitmentCreate < CapitalCommitmentAction
  step :set_orig_amounts
  step :set_committed_amount
  step :save
  left :handle_errors, Output(:failure) => End(:failure)
  step :give_access_rights
  step :compute_percentage
  step :touch_investor
  step :create_remittance
  step :tell_spv_member

  # A new member of an SPV is told what to do next: from an opportunity's conversion or added directly, but not when
  # imported (openspec/changes/us-spv-vehicle-and-conversion H16). Queued after the commit, so an undone save tells nobody
  def tell_spv_member(ctx, capital_commitment:, **)
    member_added = ctx[:import_upload].blank? && capital_commitment.fund.spv?
    DeferJobsToCommit.during { SpvMemberNoticeJob.perform_later(capital_commitment.id) } if member_added
    true
  end

  def create_remittance(ctx, capital_commitment:, **)
    # The import check first: an imported row never generates here, so it needn't ask whether the fund has calls
    if ctx[:import_upload].blank? && capital_commitment.fund.capital_calls.any?
      # If we have pre existing calls, then we need to generate the remittances for those.
      CapitalCommitmentRemittanceJob.perform_later(capital_commitment.id)
    end
    true
  end

  def give_access_rights(ctx, capital_commitment:, **)
    # Note that when commitments are imported this causes deadlock issues
    # ImportCapitalCommitment will handle this at the end of the import
    capital_commitment.grant_access_to_fund if ctx[:import_upload].blank?
    true
  end
end
