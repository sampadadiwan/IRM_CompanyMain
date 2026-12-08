# Every 5 minutes (config/initializers/sidekiq.rb): re-sends submissions still waiting to send whose
# retry time has come, and reads Digio's status for submitted ones (design ⑧, D5). Each submission
# backs off on its own schedule (CkycSubmission#next_poll_time); one failing row never stops the rest.
class CkycStatusPollJob < ApplicationJob
  queue_as :default

  def perform
    return unless Ckyc.v2? # CKYC 2.0 only (CKYC_VERSION=2); a cron entry left from before still does nothing

    CkycSubmission.due_for_poll.includes(:entity, :ckyc_identity).find_each do |submission|
      poll(submission)
    rescue StandardError => e
      Rails.logger.error("CKYC poll failed for submission #{submission.id}: #{e.class}: #{e.message}")
    end
  end

  def poll(submission)
    return CkycSubmitJob.perform_now(submission.id) if submission.status == "waiting_to_send"

    client = begin
      submission.entity.ckyc_connection&.client
    rescue Ckyc::NotUsable
      nil # the connection failed its test or was switched off: look again later, quietly
    end
    return submission.update!(next_poll_at: submission.next_poll_time) if client.nil?

    begin
      body = client.customer_status(submission.ckyc_identity.customer_ref)
      outcome = submission.apply_digio_status!(body)
      fetch_matches(submission, client) if outcome == :awaiting_decision
    rescue Ckyc::NotUsable, Ckyc::Client::Error => e
      # The registry keeps the submission; we simply look again later
      Rails.logger.warn("CKYC status unavailable for submission #{submission.id}: #{e.message}")
      submission.update!(next_poll_at: submission.next_poll_time)
    ensure
      submission.log_calls!(client.calls)
    end
  end

  # H24: the possible duplicates the registry reported, kept on the submission for the matches page.
  # If they can't be read now, the page reads them when opened (CkycSubmissionsController#matches).
  def fetch_matches(submission, client)
    submission.update!(matches: client.probable_matches(submission.ckyc_identity.customer_ref))
  rescue Ckyc::Client::Error => e
    Rails.logger.warn("CKYC matches unavailable for submission #{submission.id}: #{e.message}")
  end
end
