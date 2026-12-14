# Sends a waiting CKYC submission to the fund's hosted service (design ⑧). Runs once when the user
# registers, then again from CkycStatusPollJob while the service can't be reached (X17), up to
# CkycSubmission::MAX_SEND_ATTEMPTS. Does nothing unless the submission is still waiting to send.
class CkycSubmitJob < ApplicationJob
  queue_as :default

  # Digio's answer when it already holds an in-flight submission for the customer (X19): our earlier
  # attempt reached it, so the submission is treated as sent
  ALREADY_PROCESSING = /already in process/i
  # X30: shown to the user; the error itself goes to the log only
  UNEXPECTED_MESSAGE = "Something went wrong on CapHive's side while sending. CapHive support can see the details.".freeze

  def perform(submission_id)
    return unless Ckyc.v2? # CKYC 2.0 only (CKYC_VERSION=2); a cron entry left from before still does nothing

    submission = CkycSubmission.find_by(id: submission_id)
    return unless submission&.status == "waiting_to_send"

    send_submission(submission)
  end

  private

  def send_submission(submission)
    identity = submission.ckyc_identity
    client = submission.entity.ckyc_connection&.client || raise(Ckyc::NotUsable, Ckyc::NotUsable::MESSAGE)
    payload = Ckyc::RegistrationPayload.new(submission.investor_kyc, kind: submission.kind)
    return submission.reject!(Ckyc::RegistrationPayload::TOO_LARGE_MESSAGE) if payload.too_large?

    # A document swapped after Register (or a submission queued before the check existed) is caught here
    wrong_type = payload.details.file_type_problems
    return submission.reject!(wrong_type.join("; ")) if wrong_type.any?

    ensure_search_key(client, identity) unless submission.update?
    response = payload.with_files { |files| client.register(customer_ref: identity.customer_ref, payload: payload.payload, files:) }
    record_answer(submission, response, client)
  rescue Ckyc::NotUsable, Ckyc::Client::Unavailable => e
    submission.send_failed!(e.message)
  rescue Ckyc::Client::Refused => e
    refused(submission, e)
  rescue StandardError => e
    # Anything else (a file that can't be read, a database hiccup) still counts as one failed send, so
    # the submission is retried and ends Failed after MAX_SEND_ATTEMPTS instead of waiting forever
    Rails.logger.error("CKYC send failed for submission #{submission.id}: #{e.class}: #{e.message}")
    submission.send_failed!(UNEXPECTED_MESSAGE)
  ensure
    submission.log_calls!(client&.calls)
  end

  # A registration needs a search from the last 15 days: the service stamps its search key on the
  # customer and sends it with the registration
  def ensure_search_key(client, identity)
    return if identity.last_searched_at.present? && identity.last_searched_at > CkycIdentity::SEARCH_REUSE_FOR.ago

    response = client.search(customer_ref: identity.customer_ref, customer_type: identity.customer_type, pan: identity.pan)
    # A refused search proves nothing: leave the identity's search as it was
    return if client.refused_answer?(response)

    # The stamp must not make an older reference look fresh: keep this search's reference when it found
    # exactly one record, otherwise none, so the next lookup searches again
    refs = Array(response["search_results"]).filter_map { |r| r["ckyc_reference_id"].presence if r.is_a?(Hash) }.uniq
    identity.update!(last_searched_at: Time.current, ckyc_reference_id: (refs.first if refs.one?))
  end

  # Any 4xx counts as refused, whatever the body says (Digio's validation errors carry only code + message)
  def record_answer(submission, response, client)
    message = (response["error_message"] || response["message"]).to_s
    if !client.refused_answer?(response)
      submission.mark_submitted!(reference_id: response["reference_id"] || response["id"])
    elsif message.match?(ALREADY_PROCESSING)
      submission.mark_submitted!(note: "The registry already had this submission in progress")
    else
      submission.reject!(message.presence || "The CKYC service refused the submission")
    end
  end

  # X11 for registrations: the fund's service refused our API login
  def refused(submission, error)
    connection = submission.entity.ckyc_connection
    Rails.logger.error("CKYC login refused for entity #{submission.entity_id}: #{error.message}")
    connection.record_test!(ok: false, message: Ckyc::ConnectionTest::MESSAGES[:refused])
    CkycOpsMailer.with(ckyc_connection_id: connection.id).login_refused.deliver_later
    submission.send_failed!(Ckyc::NotUsable::MESSAGE)
  end
end
