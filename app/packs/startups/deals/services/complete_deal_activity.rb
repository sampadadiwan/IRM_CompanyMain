class CompleteDealActivity < Trailblazer::Operation
  step :save_activity!
  step :find_next_activity
  step :perform_next_action!

  private

  def save_activity!(_ctx, deal_activity:, params:, **)
    deal_activity.assign_attributes(params)
    return false if waiting_for_kyc?(deal_activity)

    deal_activity.save
  end

  # Marking the step an investor is on as done moves them on, so it waits for their KYC. Nothing is saved
  def waiting_for_kyc?(deal_activity)
    deal_investor = deal_activity.deal_investor
    return false unless deal_investor && deal_activity.Complete? && deal_activity.status_changed?
    return false unless deal_investor.deal_activity_id == deal_activity.template_id && deal_investor.waiting_for_kyc?

    deal_activity.errors.add(:base, deal_investor.kyc_wait_message)
    true
  end

  # Find the next sequential activity after the one just completed
  def find_next_activity(ctx, deal_activity:, **)
    deal_investor = deal_activity.deal_investor
    return true if deal_investor.nil? || !deal_activity.Complete?

    ctx[:next_activity] = deal_investor.deal_activities
                                       .where(status: :Incomplete)
                                       .where("sequence > ?", deal_activity.sequence)
                                       .first
    true
  end

  def perform_next_action!(ctx, deal_activity:, next_activity: nil, **)
    return true if next_activity.nil?

    deal_investor = deal_activity.deal_investor
    is_current_step = deal_investor.deal_activity_id == deal_activity.template_id

    if is_current_step
      # FULL TRANSITION: Move investor + Generate tasks + Broadcast
      PerformActivityAction.call(
        deal_investor: deal_investor,
        deal_activity: deal_activity,
        initial_deal_activity_id: deal_investor.deal_activity.id,
        target_deal_activity_id: next_activity.id,
        user_id: ctx[:user_id]
      )
    else
      # PARTIAL ACTION: Just generate tasks for the next step relative to this one
      GenerateDealStepTasksJob.perform_later(deal_investor.id, ctx[:user_id], next_activity.id)
    end
    true
  end
end
