# Records a "Mark reviewed" confirmation on the current acknowledge step, then evaluates so the
# journey moves on. Authorisation (update rights on the record) is checked by the controller.
# Worked examples H4, X3 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
#
# Also reviews a current system step whose last evaluation marked its failure reviewable (e.g. "11 of 12
# remittances created" with an investor deliberately left out): a reason is required, and the step's
# earlier reviews are archived first so the same person can review again after a lapse.
# Worked examples H1, H2, X1–X3, X5 — openspec/changes/capital-call-journey-fixes/business-rules.md
class WorkflowAcknowledge < Trailblazer::Operation
  # The longest reason a review keeps (X2)
  REASON_MAX = 250
  NOT_WAITING = "This step is not waiting for a review.".freeze
  REASON_REQUIRED = "A reason is required (max #{REASON_MAX} characters).".freeze

  step :check_step
  step :check_reason
  step :record_confirmation
  step :evaluate

  def check_step(ctx, instance:, step_position:, **)
    step = instance.snapshot_steps.find { |s| s[:position].to_i == step_position.to_i }
    if waiting?(instance, step, step_position)
      ctx[:step] = step
      ctx[:review] = step[:kind].to_s == "system"
      return true
    end

    ctx[:errors] = NOT_WAITING
    false
  end

  # X1 empty, X2 too long — only a system-step review needs a reason; acknowledge steps never did
  def check_reason(ctx, note: nil, **)
    return true unless ctx[:review]

    ctx[:note] = note.to_s.strip
    return true if ctx[:note].length.between?(1, REASON_MAX)

    ctx[:errors] = REASON_REQUIRED
    false
  end

  def record_confirmation(ctx, instance:, step_position:, user:, **)
    ctx[:response] = ctx[:review] ? record_review(ctx, instance, step_position, user) : record_acknowledgement(instance, step_position, user)
    ctx[:response].present?
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    ctx[:errors] = "This step has already been reviewed."
    false
  end

  # After the transaction above has committed (the evaluator takes its own lock and sends email after commit)
  def evaluate(ctx, instance:, user:, **)
    ctx[:results] = WorkflowEvaluator.call(instance:, actor: user)[:results]
    true
  end

  private

  # A current acknowledge step, or a current system step whose last evaluation says its failure is reviewable (X3)
  def waiting?(instance, step, step_position)
    return false unless instance.evaluated && step && instance.instance_active? && instance.current_step_position == step_position.to_i

    case step[:kind].to_s
    when "acknowledge" then true
    when "system" then instance.step_result(step_position)&.dig("reviewable") == true
    else false
    end
  end

  def record_acknowledgement(instance, step_position, user)
    WorkflowActorResponse.create!(
      workflow_instance: instance, actor: user, step_position: step_position.to_i,
      state: WorkflowStep::ACKNOWLEDGE_STATES, channel: :ui, responded_at: Time.current
    )
  end

  # Locked so two reviewers (or a double submit, X5) can't both archive and record: the review clears the
  # step's reviewable flag before the lock is released, so a second request waiting on the lock finds the
  # step no longer waiting even before the first one's evaluation (after commit) has run (X17)
  def record_review(ctx, instance, step_position, user)
    ActiveRecord::Base.transaction do
      instance.lock!
      unless waiting?(instance.reload, ctx[:step], step_position)
        ctx[:errors] = NOT_WAITING
        raise ActiveRecord::Rollback
      end

      # H2 — an earlier review (lapsed, or by someone else) gives way to this one
      instance.workflow_actor_responses.active.for_step(step_position.to_i).update_all(archived: true, updated_at: Time.current)
      WorkflowActorResponse.create!(
        workflow_instance: instance, actor: user, step_position: step_position.to_i,
        state: ctx[:step][:states].to_s.split(",").first.to_s.strip.presence || WorkflowStep::SYSTEM_STATES,
        note: ctx[:note], channel: :ui, responded_at: Time.current
      ).tap { clear_reviewable(instance, step_position) }
    end
  end

  # The evaluation right after rewrites the whole result; this only closes the gap until it runs
  def clear_reviewable(instance, step_position)
    results = (instance.step_results || {}).deep_dup
    results[step_position.to_s] = results[step_position.to_s].except("reviewable")
    instance.update_columns(step_results: results)
  end
end
