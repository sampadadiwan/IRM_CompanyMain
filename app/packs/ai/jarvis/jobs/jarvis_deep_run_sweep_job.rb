# frozen_string_literal: true

# Fails the runs a dead worker left "running" (add-jarvis-slow-brain ④, X315): older than 6 minutes (the job's own limit is 5), so the user
# sees the failure card instead of a progress bar for ever. Every ten minutes (sidekiq-cron, config/initializers/sidekiq.rb).
class JarvisDeepRunSweepJob < ApplicationJob
  queue_as :low
  sidekiq_options retry: 0

  LOST_AFTER = 6.minutes

  def perform
    JarvisDeepRun.where(status: "running").where(started_at: ...LOST_AFTER.ago).find_each do |run|
      run.transition!("failed", failure: "lost", finished_at: Time.current)
      JarvisDeepBroadcast.replace(run)
    rescue JarvisDeepRun::InvalidTransition
      next
    end
  end
end
