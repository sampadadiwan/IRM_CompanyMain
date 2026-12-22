# frozen_string_literal: true

# Tells the staff member who sent an email in where it went, once (smart-email-filing design.md, 6 Confirm).
class IncomingEmailConfirmationJob < ApplicationJob
  queue_as :default

  def perform(incoming_email_id)
    email = IncomingEmail.find_by(id: incoming_email_id)
    # Deleted since, or sent by someone outside the team (E16)
    return if email.nil? || email.sender_user_id.nil?

    # E15 — Edge case: the job runs twice. Claim the row first; only one run gets it
    #   openspec/changes/smart-email-filing/business-rules.md#3-confirmations--phase-2
    unsent = IncomingEmail.where(id: email.id, confirmation_sent_at: nil)
    return unless unsent.update_all(confirmation_sent_at: Time.current) == 1

    begin
      IncomingEmailMailer.with(entity_id: email.entity_id, user_id: email.sender_user_id, incoming_email_id: email.id)
                         .confirmation.deliver_now
    rescue StandardError
      # Not sent: let the claim go, so the retry can send it
      IncomingEmail.where(id: email.id).update_all(confirmation_sent_at: nil)
      raise
    end
  end
end
