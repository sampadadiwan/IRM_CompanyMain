# ⑦ Decides a maker–checker request. The approver must be an eligible approver (Compliance approver or
# company admin) other than the requester — unless the entity has exactly one eligible user, who then
# self-approves and the request is labelled "Self-approved — single approver" (R11, E109, E111, X18, X30, X57, X64).
# The approved change is applied in the same transaction; a second decision changes nothing (X31).
# A request whose breach closed or whose pack was removed is refused as "No longer needed" (X4, E20). Rejecting needs a
# reason (X3). An explanation is approved for the names the approver saw: if a run added one since, they look again (E54).
# H6, H7, E17, E22, E54, X3, X4, X6 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
# Worked examples H14, H15, H16, H26, H50, H55, H59, E12, E39 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
class ComplianceRequestDecide < Trailblazer::Operation
  step :lock_pending
  step :check_decider
  step :check_reason
  step :apply
  step :notify
  left :report

  def lock_pending(ctx, request:, **)
    # An early answer for a page left open; #apply checks again under the lock, which is what stops a double click (E22)
    request.reload
    ctx[:error] = refusal(request)
    ctx[:error].nil?
  end

  def check_decider(ctx, request:, decider:, **)
    unless ComplianceAccess.approver?(decider) && decider.entity_id == request.entity_id
      ctx[:error] = "Only a Compliance approver can decide this request"
      return false
    end
    return true unless decider.id == request.requested_by_id

    # Single eligible user may approve their own request, labelled everywhere (E109)
    eligible = ComplianceAccess.eligible_approvers(request.entity)
    if eligible.size == 1 && eligible.first.id == decider.id
      ctx[:self_approved] = true
      return true
    end
    ctx[:error] = "Another approver must approve your request"
    false
  end

  # X3: the maker needs to know what to change
  def check_reason(ctx, decision:, note: nil, **)
    return true if decision.to_s == "approve" || note.present?

    ctx[:error] = "Say why you are rejecting this"
    false
  end

  # seen_result_id: the item's latest result when the approver opened the request (E54); only compared, never stored
  def apply(ctx, request:, decider:, decision:, note: nil, seen_result_id: nil, **)
    ActiveRecord::Base.transaction do
      # Item first, then request: the order a closing item takes them in, so the two never wait for each other
      item = request.explanation? ? request.target&.lock! : nil
      request.lock!
      ctx[:error] = refusal(request)
      # X4: found out of date here means it waited past the breach: withdraw it rather than leave it in the list
      if ctx[:error].nil? && !request.still_needed?
        ctx[:error] = ComplianceRequest::NO_LONGER_NEEDED
        request.drop!("The breach closed or the pack changed before a decision")
      end
      ctx[:error] ||= names_changed(item, seen_result_id) if decision.to_s == "approve"
      next if ctx[:error]

      status = decision.to_s == "approve" ? "approved" : "rejected"
      request.update!(status:, decided_by: decider, decided_at: Time.current, decision_note: note,
                      self_approved: ctx[:self_approved] || false)
      status == "approved" ? approve_effects(request) : reject_effects(request)
    end
    ctx[:error].nil?
  end

  def notify(_ctx, request:, **)
    ComplianceNotices.request_decided(request)
    true
  end

  def report(ctx, **)
    ctx[:error] ||= "Could not decide the request"
  end

  private

  def refusal(request)
    return nil if request.pending?

    request.status == "dropped" ? ComplianceRequest::NO_LONGER_NEEDED : "Already decided"
  end

  # E54: a run between opening the request and approving it added a name or made one worse
  def names_changed(item, seen_result_id)
    return nil if item.nil? || seen_result_id.blank? || seen_result_id.to_i == item.last_result_id

    # Only a result of this item's own check counts as seen
    seen = ComplianceResult.find_by(id: seen_result_id, fund_compliance_pack_id: item.fund_compliance_pack_id, check_key: item.check_key)
    return nil if seen && ComplianceFailures.new(item.last_result, item.check).changes_since(seen).nil?

    "The names have changed. Look again"
  end

  def approve_effects(request)
    fp = request.fund_compliance_pack
    today = Time.zone.today
    case request.kind
    when "explanation"
      item = request.target
      # H1: the result whose names are accepted, and when to look again (H3)
      item.update!(status: "explained", approved_figure: item.last_result&.figure, approved_result: item.last_result,
                   review_on: request.review_on, reopened_reason: nil, reopened_worse: false)
    when "disable"
      # H15: the check stops running; its open item closes "Check disabled"
      fp.compliance_register_items.open_items.where(check_key: request.check_key).find_each { |i| i.close!("disabled", on: today) }
      fp.drop_pending_requests!("The check was switched off", except: request, check_key: request.check_key)
    when "detach"
      # H16: open items close "Pack detached"; history stays readable
      fp.update!(status: "detached")
      fp.compliance_register_items.open_items.find_each { |i| i.close!("detached", on: today) }
      # E20: nothing is left to decide about a pack that is gone
      fp.drop_pending_requests!("The pack was removed from the fund", except: request)
    when "early_adoption"
      fp.update!(compliance_pack_version_id: request.payload_hash["version_id"])
    when "classification"
      fp.update!(classification: request.payload_hash["classification"])
    end
  end

  # E39: a rejected explanation returns the item to In progress; E12: a rejected override is discarded
  def reject_effects(request)
    return unless request.kind == "explanation"

    request.target.update!(status: "in_progress")
  end
end
