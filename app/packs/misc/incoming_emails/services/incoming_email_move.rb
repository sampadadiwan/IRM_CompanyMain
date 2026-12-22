# frozen_string_literal: true

# Files a waiting email on a record, or moves a filed one to another record, with its files. The only way an
# email's record changes. No one is emailed; the change is in the email's audit trail.
# Design: openspec/changes/smart-email-filing/design.md#-needs-filing
class IncomingEmailMove < Trailblazer::Operation
  step :authorize_target
  step :check_not_there
  step :move
  left :handle_errors, Output(:failure) => End(:failure)

  # X6, X7 — Error cases: another firm's record, or one this user can't see
  #   openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1
  def authorize_target(ctx, user:, incoming_email:, owner:, **)
    return true if owner && IncomingEmailPolicy.new(user, incoming_email).file_to?(owner)

    ctx[:errors] = "Choose a record you have access to."
    false
  end

  # E12 — Edge case: this email is already on that record
  def check_not_there(ctx, incoming_email:, owner:, **)
    owner_key = { owner_type: owner.class.base_class.name, owner_id: owner.id }
    same = IncomingEmail.where(entity_id: incoming_email.entity_id, **owner_key)
    there = same.where(id: incoming_email.id)
    there = there.or(same.where(internet_message_id: incoming_email.internet_message_id)) if incoming_email.internet_message_id.present?
    return true if there.none?

    ctx[:errors] = "This email is already filed there."
    false
  end

  def move(ctx, user:, incoming_email:, owner:, **)
    # The lock: two people filing the same waiting email at once end up with one result, not a split one
    incoming_email.with_lock { incoming_email.file_on!(owner, user:) }
    true
  rescue ActiveRecord::RecordNotUnique
    ctx[:errors] = "This email is already filed there."
    false
  rescue ActiveRecord::RecordInvalid => e
    ctx[:errors] = e.record.errors.full_messages.to_sentence
    false
  end

  def handle_errors(ctx, **)
    ctx[:errors] ||= "Could not file this email."
    false
  end
end
