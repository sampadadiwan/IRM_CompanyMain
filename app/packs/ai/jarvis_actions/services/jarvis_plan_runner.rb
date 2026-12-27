# frozen_string_literal: true

# Does an approved plan's steps, in order, as the person who approved it. No AI here: it reads only the stored steps.
#
# Each step is its own transaction, with "saved" written in the same one as the change, and the step locked. The plan itself
# is not locked while a step works, or pressing Stop would have to wait for it. So:
#   - a job that runs twice, or restarts partway, never does a step twice (E6)
#   - a step is saved whole or not at all, and what is saved is always correct on its own (D14)
#   - before each step: not stopped (H9), the person may still do it (X4), nothing altered (X5), and the figures are the ones they saw
# A saved step is "waiting" until it is settled: its background work has finished and the result matches the card (D4). While that work goes on
# the job hands its worker back and looks again in a few seconds (POLL). Only then is the step "done" and the next one started. When nothing moves for PATIENCE the plan stops and says what is missing.
#
# The first step that can't be done stops the plan. Finished steps stay; nothing is undone (D5).
class JarvisPlanRunner
  STOPPED_BY_YOU = "Stopped by you."
  NOT_CHECKED = "CapHive could not check its result."
  POLL = 3.seconds
  # Long enough for a busy queue; counted from the last thing that moved
  class_attribute :patience, default: 5.minutes

  def initialize(plan)
    @plan = plan
  end

  def call
    Chewy.strategy(:sidekiq) do
      while @plan.reload.running?
        waiting = @plan.steps.reset.find(&:waiting?)
        if waiting
          return look_again if settle(waiting) == :wait

          next
        end

        step = @plan.steps.find(&:open?)
        break unless step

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
    # Alerts and other jobs a save starts must not run before the save is committed
    DeferJobsToCommit.during do
      ApplicationRecord.transaction(isolation: isolation) { attempt(step) }
    end
  rescue JarvisAction::Failed => e
    fail_step(step, e.message)
  rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout
    # Nothing was saved here, though another copy of this job may be saving it: the job tries again
    raise
  rescue StandardError => e
    report(e, step)
    # An error in what follows a save (an alert) comes after the change was kept, so the step IS saved
    fail_step(step, "Something went wrong and nothing was saved for this step.") unless step.reload.saved?
  end

  # A step reads the loan, the policies and the figures before its service takes a lock. On MySQL those first reads would fix what the whole
  # transaction sees, so a receipt a colleague saved while the step waited for the lock would be missed, and money split over payments
  # already made. Read committed shows the service what is there once it has the lock. SQLite (the tests) has one writer and no such setting
  def isolation = ApplicationRecord.connection.adapter_name.match?(/mysql|trilogy/i) ? :read_committed : nil

  # A saved step becomes "done" only here, once its background work has finished and the result has been compared with the card (D4). It stays
  # "waiting" until then, so a restart, or an error while checking, can never go on to the next step unchecked.
  # @return [Symbol, nil] :wait when it can't be settled yet
  def settle(step)
    record = step.record
    return close_step(step, "Step #{step.position} is done, but what it made or changed is no longer there.") if record.nil? && step.record_id

    missing, difference = check(step, record)
    return close_step(step, difference && "Step #{step.position} is done, but not as shown: #{difference}") unless missing

    # Kept on the step: it is shown on the card, and only a change of it counts as a sign of life
    step.update!(message: missing) if step.message != missing
    return :wait unless step.updated_at < patience.ago

    # What can be gone on with is offered again by "Finish the rest"; a record that was created is never created twice
    close_step(step, "Step #{step.position} did not finish: #{missing}", status: step.action_class&.resumes? ? "failed" : "done", message: missing)
  end

  # @return [Array(String, nil)] what is still missing, and what is different from the card
  def check(step, record)
    return [nil, nil] unless record && step.action_class

    action = step.action(person)
    missing = action.waiting_for(record, step.shown)
    missing ? [missing.truncate(500), nil] : [nil, action.difference(record, step.shown)]
  rescue StandardError => e
    # Not known to be right, so not passed: it is tried again until PATIENCE runs out. Reported once, not at every look
    report(e, step) unless step.message == NOT_CHECKED
    [NOT_CHECKED, nil]
  end

  # @param problem [String, nil] why the plan stops here; nil when it goes on
  def close_step(step, problem, status: "done", message: nil)
    @plan.with_lock do
      step.lock!
      # Only the first of two copies of this job finds it waiting, and a plan the person has closed stays closed
      next unless @plan.running? && step.waiting?

      # Together, so a restart can't find the step done and the plan still going
      step.update!(status:, message:, finished_at: Time.current)
      problem ? finish("stopped", problem) : @plan.touch
    end
    JarvisPlanBroadcast.replace(@plan.reload)
    nil
  end

  def report(error, step)
    ExceptionNotifier.notify_exception(error, data: { jarvis_plan_id: @plan.id, step: step.position, what: "JarvisPlanRunner" })
  end

  def look_again
    @plan.touch
    JarvisPlanBroadcast.replace(@plan)
    JarvisPlanRunJob.set(wait: POLL).perform_later(@plan.id)
  end

  def attempt(step)
    step.lock!
    return unless @plan.reload.running? && step.open?

    # Read afresh for each step: a role or a switch may have gone since the last one
    @person = nil
    raise JarvisAction::Failed, "You no longer have access to do this with Jarvis." unless JarvisPlanPolicy.new(person, @plan).approve?
    raise JarvisAction::Failed, "This plan doesn't match what you approved." unless @plan.digest_intact?

    reason = step.refusal_for(person)
    raise JarvisAction::Failed, reason if reason

    record = Audited.audit_class.as_user(person) { step.action(person).apply }
    step.update!(status: "waiting", record:)
  end

  def person = @person ||= User.find(@plan.user_id)

  def fail_step(step, reason)
    @plan.with_lock do
      next unless @plan.running?

      # Locked and read again: another copy of this job may have saved it, and "failed" would have it done a second time
      step.lock!
      next unless step.open?

      step.update!(status: "failed", message: reason.truncate(500), finished_at: Time.current)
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
