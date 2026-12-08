# Daily (config/initializers/sidekiq.rb): a possible-duplicate decision not made by the registry's
# deadline (15 days) ends the submission as failed, so the team can resubmit (E42). Digio fails it on
# its side too (guide 6.7).
class CkycDecisionExpiryJob < ApplicationJob
  queue_as :default

  def perform
    return unless Ckyc.v2? # CKYC 2.0 only (CKYC_VERSION=2); a cron entry left from before still does nothing

    CkycSubmission.where(status: "awaiting_decision").where(decision_deadline_on: ...Time.zone.today).find_each do |submission|
      submission.decision_expired!
    rescue StandardError => e
      Rails.logger.error("CKYC decision expiry failed for submission #{submission.id}: #{e.class}: #{e.message}")
    end
  end
end
