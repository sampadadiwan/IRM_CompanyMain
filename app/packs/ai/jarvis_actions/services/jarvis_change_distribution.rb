# frozen_string_literal: true

# One change to a capital distribution as a step of a plan. What may be done, what it does and the figures held still are all
# DistributionActionPlan's, the same as the distribution card's (DistributionActionConfirm), and it always needs the passkey.
#
# One change to a distribution per plan: each one changes what the next would do, so the next is offered when this one has finished.
class JarvisChangeDistribution < JarvisAction
  KEY = "change_distribution"
  LABEL = "Change a distribution"
  ABOUT = "ONE change to a capital distribution as part of a bigger request (with a task or a note, say). For a change to a distribution alone use propose_distribution_action."
  DO = { "approve" => "approve", "request approval" => "request_approval", "generate notices" => "generate_notices", "mark payments completed" => "mark_payments_completed",
         "email investors" => "email_investors", "redeem units" => "redeem_units", "recompute fees" => "recompute_fees", "change name or date" => "edit_details" }.freeze
  FIELDS = [
    Field.new(name: "capital_distribution_id", type: "id", label: "Distribution", about: "the distribution's id from list_capital_distributions", required: true),
    Field.new(name: "change", type: "list", label: "What to do", about: "one of: #{DO.keys.join(', ')}", required: true, in: DO.keys),
    Field.new(name: "title", type: "line", label: "New name", about: "for change name or date only"),
    Field.new(name: "distribution_date", type: "date", label: "New date", about: "for change name or date only, YYYY-MM-DD")
  ].freeze
  # Saved with the plan, so a long list stays with the distribution's own card, whose job takes them one by one
  MAX_PAYMENTS = 50
  IN_BACKGROUND = %w[generate_notices email_investors redeem_units recompute_fees].freeze

  def self.risk = "changes a distribution"

  # Another firm's or a hidden distribution reads as missing
  def problem
    return "That distribution was not found, or you can't open it." unless dist
    return "Only one change to a distribution can be in a plan. Ask for the next one when this one is done." if earlier_change?
    return edit_problem if edit_problem
    return action.reason unless action.available?

    "That is #{facts.unpaid_count} payments, too many for one step. Use propose_distribution_action." if key == "mark_payments_completed" && facts.unpaid_count > MAX_PAYMENTS
  end

  def preview
    first, *rest = action.effects
    { "icon" => first.icon, "tone" => first.tone, "title" => "#{action.label}: #{dist}", "desc" => said(first),
      "notes" => [*rest.map { |effect| said(effect) }, ("It goes on in the background. You are told on screen when it finishes." if IN_BACKGROUND.include?(key))].compact,
      "emails" => key == "email_investors",
      "sources" => [source(dist.to_s, LOOKED_UP), (source("New values", HEARD) if key == "edit_details")].compact }
  end

  def apply
    # As the card's own confirm does (DistributionActionConfirm): held, then looked at once more, so nothing saved in between is missed
    shown = facts.fingerprint(key)
    dist.lock!
    @plan = @action = nil
    raise Failed, JarvisPlanStep::CHANGED unless facts.fingerprint(key) == shown

    send(:"apply_#{key}") || dist
  end

  def figures = { "facts" => facts.fingerprint(key) }

  private

  def key = DO.fetch(inputs["change"])

  def dist = defined?(@dist) ? @dist : (@dist = find_record("capital_distribution_id", CapitalDistribution))

  def plan = @plan ||= DistributionActionPlan.new(user, dist, inputs.slice("title", "distribution_date"))
  def action = @action ||= plan.action(key)
  def facts = plan.facts

  def said(effect) = [effect.title, effect.desc].compact_blank.map { |text| text.end_with?(".") ? text : "#{text}." }.join(" ")

  def earlier_change? = earlier.values.any? { |step| step.action.is_a?(self.class) && step.action.inputs["capital_distribution_id"] == inputs["capital_distribution_id"] }

  def edit_problem
    changes = inputs.slice("title", "distribution_date")
    return "Say the new name or the new date." if key == "edit_details" && changes.empty?
    return "A new name or date goes with change name or date only." if key != "edit_details" && changes.any?
    return if changes.empty?

    copy = CapitalDistribution.find(dist.id)
    copy.assign_attributes(changes)
    copy.changed? ? errors_of(copy) : "That is already so. Nothing would change."
  end

  # ---- As the page's own buttons do (DistributionActionConfirm) ----------------------------------------------------------------------

  def apply_approve
    dist.approved = true
    dist.approved_by_user = user
    save!(dist)
    dist.journey_progress!(actor: user)
    nil
  end

  def apply_edit_details
    dist.assign_attributes(inputs.slice("title", "distribution_date"))
    save!(dist)
    # The payments take the new date, and fees are worked out again
    CapitalDistributionDateChangeJob.perform_later(dist.id, user.id) if dist.saved_change_to_distribution_date?
    nil
  end

  def apply_request_approval
    result = MakerCheckerNotices.request(dist, user)
    raise Failed, MakerCheckerNotices.request_flash(result, dist).last unless result.sent?
  end

  # All of them or none: an amount that moved when its fees were worked out again is not the one on the card
  def apply_mark_payments_completed
    facts.unpaid.includes(:investor, :fund, :form_type, :documents, :capital_distribution, :capital_commitment).to_a.each do |payment|
      shown = payment.net_payable_cents
      payment.completed = true
      result = CapitalDistributionPaymentUpdate.call(capital_distribution_payment: payment)
      raise Failed, "#{payment.investor_name}'s payment could not be marked: #{payment.errors.full_messages.to_sentence}. None was marked." unless result.success?
      raise Failed, "The fees of #{payment.investor_name}'s payment have changed since the notice, so its amount would change. None was marked. Recompute the fees first." if payment.net_payable_cents != shown
    end
    dist.reload.journey_progress!(actor: user)
    nil
  end

  def apply_generate_notices = queued(CapitalDistributionPaymentDocJob, dist.id, nil, user.id)
  # Only the payments shown: one completed later was not
  def apply_email_investors = queued(CapitalDistributionPaymentNotificationJob, dist.id, user.id, facts.to_email.pluck(:id))
  def apply_redeem_units = queued(FundUnitsJob, dist.id, "CapitalDistribution", dist.title, user.id)
  def apply_recompute_fees = queued(CapitalDistributionPaymentRecomputeFeesJob, dist.id, user.id)

  def queued(job, *)
    job.perform_later(*)
    nil
  end
end
