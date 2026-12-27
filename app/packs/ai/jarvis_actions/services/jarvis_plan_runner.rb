# frozen_string_literal: true

# Does an approved plan's steps, in order, as the person who approved it. No AI here: it reads only the stored steps.
#
# Each step is its own transaction, with "done" saved in the same one as the change, and the step locked. The plan itself
# is not locked while a step works, or pressing Stop would have to wait for it. So:
#   - a job that runs twice, or restarts partway, never does a step twice (E6)
#   - a step is saved whole or not at all, and what is saved is always correct on its own (D14)
#   - before each step: not stopped (H9), the person may still do it (X4), nothing altered (X5), and the figures are the ones they saw
# The first step that can't be done stops the plan. Finished steps stay; nothing is undone (D5).
class JarvisPlanRunner
  STOPPED_BY_YOU = "Stopped by you."

  def initialize(plan)
    @plan = plan
  end

  def call
    Chewy.strategy(:sidekiq) do
      while @plan.reload.running? && (step = @plan.steps.reset.find(&:open?))
        # Read here, between steps: the last one has finished with all its work
        break finish("stopped", STOPPED_BY_YOU) if @plan.stop_requested_at

        # Only while it is still waiting: a second copy of this job must not turn a finished step back into an open one (E6)
        JarvisPlanStep.where(id: step.id, status: "pending").update_all(status: "running", updated_at: Time.current)
        JarvisPlanBroadcast.replace(@plan)
        run(step)
        # A sign of life (JarvisPlan#stalled?)
        @plan.touch
        JarvisPlanBroadcast.replace(@plan.reload)
      end
    end
    finish("done", nil) if @plan.running? && @plan.steps.all?(&:done?)
    tell
  end

  private

  def run(step)
    record = nil
    # Alerts and other jobs a save starts must not run before the save is committed
    DeferJobsToCommit.during do
      ApplicationRecord.transaction { record = attempt(step) }
    end
    difference = record && step.action(person).difference(record)
    finish("stopped", "Step #{step.position} is done, but not as shown: #{difference}") if difference
  rescue JarvisAction::Failed => e
    fail_step(step, e.message)
  rescue ActiveRecord::Deadlocked
    # Nothing was saved: the job tries again
    raise
  rescue StandardError => e
    ExceptionNotifier.notify_exception(e, data: { jarvis_plan_id: @plan.id, step: step.position, what: "JarvisPlanRunner" })
    # An error in what follows a save (an alert) comes after the change was kept, so the step IS done
    fail_step(step, "Something went wrong and nothing was saved for this step.") unless step.reload.done?
  end

  # @return [ApplicationRecord, nil] what was changed; nil when the plan stopped instead
  def attempt(step)
    step.lock!
    return unless @plan.reload.running? && step.open?

    # Read afresh for each step: a role or a switch may have gone since the last one
    @person = nil
    raise JarvisAction::Failed, "You no longer have access to do this with Jarvis." unless JarvisPlanPolicy.new(person, @plan).show?
    raise JarvisAction::Failed, "This plan doesn't match what you approved." unless @plan.digest_intact?

    reason = step.refusal_for(person)
    raise JarvisAction::Failed, reason if reason

    record = Audited.audit_class.as_user(person) { step.action(person).apply }
    step.update!(status: "done", record:, finished_at: Time.current)
    record
  end

  def person = @person ||= User.find(@plan.user_id)

  def fail_step(step, reason)
    @plan.with_lock do
      next unless @plan.running?

      step.reload.update!(status: "failed", message: reason.truncate(500), finished_at: Time.current)
      finish("stopped", "Step #{step.position} could not be done. #{reason}")
    end
  end

  def finish(status, outcome) = @plan.update!(status:, outcome: outcome&.truncate(500), finished_at: Time.current)

  # One alert a plan, wherever the person is in CapHive, and the card on an open panel
  def tell
    return unless @plan.reload.done? || @plan.stopped?

    JarvisPlanBroadcast.replace(@plan)
    UserAlert.new(user_id: @plan.user_id, message: JarvisPlanWords.outcome(@plan), level: @plan.done? ? "success" : "danger").broadcast
  end
end
