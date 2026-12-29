# frozen_string_literal: true

# The 30 second mark of a deep run (add-jarvis-slow-brain D37, E341-E343). One run, one timer: if the run is still going the card says
# "This needs longer. I'll keep working and put the answer under Ready answers." and the run continues; if it finished, nothing.
class JarvisDeepRunTimerJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 0
  discard_on ActiveRecord::RecordNotFound

  QUICK_MARK = 30.seconds
  LONG_LINE = "This needs longer. I'll keep working and put the answer under Ready answers."

  # @param run_id [Integer]
  def perform(run_id)
    # Announced once, and only while the run is still going (a conditional UPDATE: two timers cannot both announce)
    announced = JarvisDeepRun.where(id: run_id, long_announced: false, status: %w[queued running]).update_all(long_announced: true)
    return if announced.zero?

    JarvisDeepBroadcast.replace(JarvisDeepRun.find(run_id))
  end
end
