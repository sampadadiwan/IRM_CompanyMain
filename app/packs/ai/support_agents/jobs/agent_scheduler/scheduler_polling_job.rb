# Sidekiq job that polls for agent schedules that are due and enqueues AgentRunnerJob.
#
# Designed to run on a short interval (e.g. every minute via a cron). It uses the
# next_run_at column on AgentSchedule to determine which schedules are due, so it
# is safe to run frequently — a schedule is only picked up once because next_run_at
# is advanced immediately after enqueuing.
#
# @see AgentRunnerJob
# @see AgentSchedule#due
class SchedulerPollingJob
  include Sidekiq::Job

  sidekiq_options queue: 'agents'

  # A run still queued/running after this long has lost its worker (a deploy or crash killed it).
  # Generous on purpose: a large batch can legitimately run for hours.
  STALE_AFTER = 24.hours

  # Stale runs older than this are closed without an email (e.g. the backlog found on first deploy)
  NOTIFY_WITHIN = 3.days

  # Finds all due schedules, creates execution logs, advances next_run_at, and
  # enqueues AgentRunnerJob for each.
  #
  # @return [void]
  def perform
    # First close runs whose worker died: an open run blocks its schedule (currently_running?)
    # for good, so without this the agent would never run again and nobody would be told
    fail_stale_runs

    AgentSchedule.due.includes(:support_agent, :entity).find_each do |schedule|
      process_schedule(schedule)
    rescue StandardError => e
      Rails.logger.error("[SchedulerPollingJob] Error processing schedule #{schedule.id}: #{e.message}")
    end
  end

  private

  # Marks every queued/running log older than STALE_AFTER as failed, and notifies (as a failed
  # run would) for the recent ones. No retry from here: the schedule's next run picks it up.
  #
  # @return [void]
  def fail_stale_runs
    AgentExecutionLog.active.where(created_at: ...STALE_AFTER.ago).find_each do |log|
      log.mark_failed!("Run did not finish within #{STALE_AFTER.inspect} — the worker running it stopped. " \
                       "It will run again at the next scheduled time.")
      next if log.created_at < NOTIFY_WITHIN.ago

      begin
        AgentFailureNotifier.new(log).notify_failure
      rescue StandardError => e
        # A mail problem must not stop the schedules below from being polled
        Rails.logger.error("[SchedulerPollingJob] Could not notify for stale execution_log #{log.id}: #{e.message}")
      end
    rescue StandardError => e
      Rails.logger.error("[SchedulerPollingJob] Could not close stale execution_log #{log.id}: #{e.message}")
    end
  end

  def process_schedule(schedule)
    return if schedule.currently_running?

    execution_log = AgentExecutionLog.create!(
      agent_schedule: schedule,
      support_agent: schedule.support_agent,
      entity: schedule.entity,
      trigger_type: 'scheduled',
      status: 'queued',
      attempt_number: 1
    )

    # Advance next_run_at before enqueuing so a second poll in the same minute
    # does not create a duplicate execution log.
    schedule.update_column(:next_run_at, NextRunCalculator.new(schedule).calculate)

    AgentRunnerJob.perform_async(execution_log.id)

    Rails.logger.info("[SchedulerPollingJob] Enqueued execution_log #{execution_log.id} for schedule #{schedule.id}")
  end
end
